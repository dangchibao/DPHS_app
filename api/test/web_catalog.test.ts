import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webCatalog } from "../src/web_catalog";
const stamp = "2026-11-15T12:00:00.000Z";
const id = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const url = new URL("https://fixture.test/web/catalog");
function setup() {
  const f = fixture();
  f.sqlite.exec(
    "INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web')",
  );
  return {
    ...f,
    a: {
      ...actor,
      device_id: "web",
      device_kind: "web" as const,
      session_kind: "interactive" as const,
    },
  };
}
function body(f: ReturnType<typeof setup>) {
  const p = f.sqlite.prepare("SELECT * FROM products WHERE id=?").get("p1")!,
    v = f.sqlite
      .prepare("SELECT * FROM product_variants WHERE id=?")
      .get("v1")!;
  const key = `${stamp}|web|${id(1)}`;
  return {
    id: id(1),
    reason: "Cập nhật thử",
    records: [
      {
        table: "products",
        row: { ...p, updated_at: stamp, lww_key: key, version: 2 },
      },
      {
        table: "product_variants",
        row: {
          ...v,
          price: 125000,
          updated_at: stamp,
          lww_key: key,
          version: 2,
        },
      },
      {
        table: "stock_threshold_rules",
        row: {
          id: id(2),
          store_id: "s1",
          device_id: "web",
          user_id: "u1",
          variant_id: "v1",
          threshold: 8,
          version_key: `${stamp}|web|${id(2)}`,
          created_at: stamp,
        },
      },
    ],
  };
}
function addVariants(f: ReturnType<typeof setup>, count: number) {
  const insert = f.sqlite.prepare(
    "INSERT INTO product_variants(id,product_id,sku,size,color,unit,cost,price,updated_at) VALUES(?,'p1',?,?,'Trắng','cái',50000,100000,?)",
  );
  const ids: string[] = [];
  for (let n = 1; n <= count; n++) {
    const suffix = String(n).padStart(4, "0");
    const variant = `bulk-${suffix}`;
    insert.run(variant, `SKU-BULK-${suffix}`, suffix, stamp);
    ids.push(variant);
  }
  return ids;
}
type CatalogPage = {
  rows: {
    id: string;
    quantity: number;
    low_stock_threshold: number;
  }[];
  cursor: string;
  has_more: boolean;
  store_id: string;
};
it("Web lưu danh mục/ngưỡng và audit nguyên tử, retry không lặp; giá lịch sử có snapshot", async () => {
  const f = setup();
  try {
    const data = body(f);
    await webCatalog(f.db, f.a, url, data);
    await webCatalog(f.db, f.a, url, data);
    expect(
      f.sqlite
        .prepare("SELECT price FROM product_variants WHERE id=?")
        .get("v1")?.price,
    ).toBe(125000);
    expect(
      f.sqlite
        .prepare("SELECT low_stock_threshold FROM store_variant_settings")
        .get()?.low_stock_threshold,
    ).toBe(8);
    expect(
      f.sqlite
        .prepare(
          "SELECT COUNT(*) n FROM audit_logs WHERE action='PRODUCT_WEB_SAVE'",
        )
        .get()?.n,
    ).toBe(1);
    expect(
      f.sqlite
        .prepare(
          "SELECT COUNT(*) n FROM variant_price_history WHERE price=125000",
        )
        .get()?.n,
    ).toBe(1);
    expect(
      f.sqlite.prepare("SELECT COUNT(*) n FROM stock_movements").get()?.n,
    ).toBe(0);
    const list = (await (await webCatalog(f.db, f.a, url)).json()) as {
      rows: { price: number }[];
    };
    expect(list.rows[0].price).toBe(125000);
  } finally {
    f.sqlite.close();
  }
});
it("Web không nhận ledger hoặc audit giả, chặn quyền thấp/issued role và rollback khi audit lỗi", async () => {
  const f = setup();
  try {
    const data = body(f);
    await expect(
      webCatalog(f.db, { ...f.a, role: "cashier" }, url, data),
    ).rejects.toThrow();
    await expect(
      webCatalog(f.db, { ...f.a, issued_role: "cashier" }, url, data),
    ).rejects.toThrow();
    for (const table of [
      "stock_movements",
      "audit_logs",
      "payments",
      "employee_store_assignments",
    ])
      await expect(
        webCatalog(f.db, f.a, url, {
          ...data,
          records: [...data.records.slice(0, 2), { table, row: {} }],
        }),
      ).rejects.toThrow();
    f.sqlite.exec(
      "CREATE TRIGGER fail_web_catalog BEFORE INSERT ON audit_logs WHEN NEW.action='PRODUCT_WEB_SAVE' BEGIN SELECT RAISE(ABORT,'fixture'); END",
    );
    await expect(webCatalog(f.db, f.a, url, data)).rejects.toThrow();
    expect(
      f.sqlite
        .prepare("SELECT price FROM product_variants WHERE id=?")
        .get("v1")?.price,
    ).toBe(100000);
    expect(
      f.sqlite.prepare("SELECT COUNT(*) n FROM stock_threshold_rules").get()?.n,
    ).toBe(0);
    expect(
      f.sqlite.prepare("SELECT COUNT(*) n FROM processed_mutations").get()?.n,
    ).toBe(0);
  } finally {
    f.sqlite.close();
  }
});
it("Web đi hết danh mục hơn 200 biến thể không lặp hoặc mất bản ghi", async () => {
  const f = setup();
  try {
    const expected = [...addVariants(f, 205), "v1"];
    const seen: string[] = [];
    let cursor = "",
      more = true,
      pages = 0;
    while (more && pages < 10) {
      const pageUrl = new URL(url);
      pageUrl.searchParams.set("cursor", cursor);
      const page = (await (
        await webCatalog(f.db, f.a, pageUrl)
      ).json()) as CatalogPage;
      expect(page.rows.length).toBeLessThanOrEqual(50);
      expect(page.cursor > cursor).toBe(true);
      seen.push(...page.rows.map((r) => r.id));
      cursor = page.cursor;
      more = page.has_more;
      pages++;
    }
    expect(more).toBe(false);
    expect(pages).toBe(5);
    expect(seen).toEqual(expected);
    expect(new Set(seen).size).toBe(expected.length);
  } finally {
    f.sqlite.close();
  }
});
it("Web tìm không dấu trước phân trang cả khi khớp sau 200 hàng", async () => {
  const f = setup();
  try {
    const variants = addVariants(f, 205);
    f.sqlite
      .prepare("UPDATE product_variants SET sku=? WHERE id=?")
      .run("Tìm-Áo-Đích", variants[204]);
    const search = new URL(url);
    search.searchParams.set("search", "  TÌM-ÁO-ĐÍCH  ");
    const first = (await (
      await webCatalog(f.db, f.a, search)
    ).json()) as CatalogPage;
    expect(first.rows.map((r) => r.id)).toEqual([variants[204]]);
    expect(first.has_more).toBe(false);
    for (const query of [
      "tim-ao-dich",
      "tim-ao-dich  0205",
      "0205 trang",
      "  Tìm-Áo-Đích  ",
    ]) {
      search.searchParams.set("search", query);
      const page = (await (
        await webCatalog(f.db, f.a, search)
      ).json()) as CatalogPage;
      expect(page.rows.map((r) => r.id)).toEqual([variants[204]]);
    }
  } finally {
    f.sqlite.close();
  }
});
it("Web lọc hàng ngừng bán và giữ tồn/ngưỡng riêng cửa hàng trong danh mục chung", async () => {
  const f = setup();
  try {
    addVariants(f, 2);
    f.sqlite.exec(`
      UPDATE product_variants SET active=0 WHERE id='bulk-0001';
      INSERT INTO products(id,name,category,gender,school_level,school_year,active,updated_at)
        VALUES('inactive-product','Áo riêng','Áo sơ mi','Unisex','Tiểu học','2026–2027',0,'${stamp}');
      INSERT INTO product_variants(id,product_id,sku,size,color,unit,cost,price,updated_at)
        VALUES('inactive-parent-variant','inactive-product','SKU-INACTIVE','M','Trắng','cái',50000,100000,'${stamp}');
      INSERT INTO stores VALUES('s2','NT-CN02','CN02',1,'${stamp}');
      INSERT INTO devices(id,store_id,code,name,status,created_at,kind)
        VALUES('d2','s2','B2','Máy CN02','approved','${stamp}','native'),
              ('web2','s2','W2','Web CN02','approved','${stamp}','web');
      INSERT INTO stock_movements VALUES
        ('stock-s1','s1','d1','v1',7,'receipt',NULL,'Tồn thử CN01','u1','${stamp}'),
        ('stock-s2','s2','d2','v1',80,'receipt',NULL,'Tồn thử CN02','u1','${stamp}');
      INSERT INTO stock_threshold_rules VALUES
        ('threshold-s1','s1','d1','u1','v1',3,'${stamp}|d1|threshold-s1','${stamp}'),
        ('threshold-s2','s2','d2','u1','v1',20,'${stamp}|d2|threshold-s2','${stamp}');
    `);
    const active = (await (
      await webCatalog(
        f.db,
        f.a,
        new URL(`${url}?search=${encodeURIComponent("ÁO")}`),
      )
    ).json()) as CatalogPage;
    expect(active.rows.map((r) => r.id)).toEqual(["bulk-0002", "v1"]);
    expect(active.rows.find((r) => r.id === "v1")).toMatchObject({
      quantity: 7,
      low_stock_threshold: 3,
    });
    const all = (await (
      await webCatalog(f.db, f.a, new URL(`${url}?inactive=1`))
    ).json()) as CatalogPage;
    expect(all.rows.map((r) => r.id)).toEqual([
      "bulk-0001",
      "bulk-0002",
      "inactive-parent-variant",
      "v1",
    ]);
    const otherStore = (await (
      await webCatalog(f.db, { ...f.a, store_id: "s2", device_id: "web2" }, url)
    ).json()) as CatalogPage;
    expect(otherStore.store_id).toBe("s2");
    expect(otherStore.rows.find((r) => r.id === "v1")).toMatchObject({
      quantity: 80,
      low_stock_threshold: 20,
    });
  } finally {
    f.sqlite.close();
  }
});

it("Hai quầy sửa cùng lúc chỉ ghi một giá, một ngưỡng và một nhật ký", async () => {
  const f = setup();
  try {
    const page = async () =>
      (await (await webCatalog(f.db, f.a, url)).json()) as {
        rows: Record<string, unknown>[];
      };
    const row = (await page()).rows[0];
    const base = {
      products: row.product_lww_key,
      product_variants: row.lww_key,
      stock_threshold_rules: row.threshold_version,
    };
    const data = { ...body(f), base };
    const alt = structuredClone(data);
    alt.id = id(3);
    const later = "2026-11-16T12:00:00.000Z";
    for (const rec of alt.records.slice(0, 2)) {
      Object.assign(rec.row, {
        updated_at: later,
        lww_key: `${later}|web|${alt.id}`,
      });
    }
    Object.assign(alt.records[1].row, { price: 130000 });
    Object.assign(alt.records[2].row, {
      id: id(4),
      threshold: 13,
      created_at: later,
      version_key: `${later}|web|${id(4)}`,
    });
    const save = (request: typeof data) => webCatalog(f.db, f.a, url, request);
    const both = await Promise.allSettled([save(data), save(alt)]);
    expect(both.filter((r) => r.status === "fulfilled")).toHaveLength(1);
    const winner = both[0].status === "fulfilled" ? data : alt;
    const loser = winner === data ? alt : data;
    expect(both.find((r) => r.status === "rejected")).toMatchObject({
      reason: { status: 409, code: "STALE_EDIT" },
    });
    await save(winner);
    await expect(
      save({ ...winner, reason: "Đổi lý do" }),
    ).rejects.toMatchObject({ code: "IDEMPOTENCY_CONFLICT" });
    await expect(save(loser)).rejects.toMatchObject({ code: "STALE_EDIT" });
    expect((await page()).rows[0]).toMatchObject({
      price: winner === data ? 125000 : 130000,
      low_stock_threshold: winner === data ? 8 : 13,
    });
    for (const table of [
      "processed_mutations",
      "stock_threshold_rules",
      "audit_logs",
    ]) {
      expect(f.sqlite.prepare(`SELECT COUNT(*) n FROM ${table}`).get()?.n).toBe(
        1,
      );
    }
    expect(
      f.sqlite
        .prepare(
          "SELECT COUNT(*) n FROM variant_price_history WHERE price IN (125000,130000)",
        )
        .get()?.n,
    ).toBe(1);
  } finally {
    f.sqlite.close();
  }
});

it("Chỉ đổi ngưỡng ở quầy khác cũng chặn cập nhật từ biểu mẫu sản phẩm đã cũ", async () => {
  const f = setup();
  try {
    const before = (await (await webCatalog(f.db, f.a, url)).json()) as {
      rows: Record<string, unknown>[];
    };
    const row = before.rows[0];
    const base = {
      products: row.product_lww_key,
      product_variants: row.lww_key,
      stock_threshold_rules: row.threshold_version,
    };
    const older = "2026-11-14T12:00:00.000Z";
    f.sqlite
      .prepare(
        "INSERT INTO stock_threshold_rules (id,store_id,device_id,user_id,variant_id,threshold,version_key,created_at) VALUES (?,?,?,?,?,?,?,?)",
      )
      .run(id(6), "s1", "web", "u1", "v1", 11, `${older}|web|${id(6)}`, older);
    const data = { ...body(f), base };
    await expect(webCatalog(f.db, f.a, url, data)).rejects.toMatchObject({
      code: "STALE_EDIT",
    });
    expect(
      f.sqlite.prepare("SELECT price FROM product_variants WHERE id='v1'").get()
        ?.price,
    ).toBe(100000);
    expect(
      f.sqlite.prepare("SELECT COUNT(*) n FROM processed_mutations").get()?.n,
    ).toBe(0);
    const fresh = (await (await webCatalog(f.db, f.a, url)).json()) as {
      rows: Record<string, unknown>[];
    };
    base.stock_threshold_rules = fresh.rows[0].threshold_version;
    expect((await webCatalog(f.db, f.a, url, data)).status).toBe(200);
  } finally {
    f.sqlite.close();
  }
});
