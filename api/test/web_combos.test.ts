import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webCheckout, webStock } from "../src/web_ops";
import { webCombos } from "../src/web_commerce";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}');
    INSERT INTO products(id,name,category,gender,school_level,school_year,updated_at) VALUES('p2','Quần','Quần','Unisex','Tiểu học','2026–2027','${stamp}');
    INSERT INTO product_variants(id,product_id,sku,size,color,unit,cost,price,updated_at,lww_key) VALUES('v2','p2','SKU2','M','Xanh','cái',30000,80000,'${stamp}','${stamp}|d1|k2');
    UPDATE product_variants SET lww_key='${stamp}|d1|k1' WHERE id='v1';
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES('v1','${stamp}|d1|k1',100000,50000),('v2','${stamp}|d1|k2',80000,30000);`,
  );
  const a = {
    ...actor,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  };
  return { ...f, a };
}

it("Web tạo combo rồi bán combo đúng giá, đổi giá combo thì phải chọn lại", async () => {
  const f = setup();
  try {
    for (const [n, v] of [
      [1, "v1"],
      [2, "v2"],
    ] as const)
      await webStock(f.db, f.a, base, {
        id: uid(n),
        kind: "receipt",
        reason: "Nhập",
        lines: [{ variant_id: v, quantity: 10 }],
      });
    const save = (n: number, price: number, extra = {}) =>
      webCombos(f.db, f.a, base, {
        id: uid(n),
        combo_id: "c1",
        name: "Bộ đồng phục",
        price,
        parts: [
          { product_id: "p1", quantity: 1 },
          { product_id: "p2", quantity: 1 },
        ],
        ...extra,
      });
    await save(10, 150000);
    expect(await json(await save(10, 150000))).toMatchObject({
      ok: true,
      repeated: true,
      id: "c1",
      request_id: uid(10),
    });
    await expect(save(10, 200000)).rejects.toMatchObject({
      status: 409,
      code: "IDEMPOTENCY_CONFLICT",
    });
    const list = await json(await webCombos(f.db, f.a, base));
    expect(list.rows[0]).toMatchObject({
      id: "c1",
      price: 150000,
      parts: [{ name: "Áo" }, { name: "Quần" }],
    });
    const sell = (n: number, extra = {}) =>
      webCheckout(f.db, f.a, {
        id: uid(n),
        items: [
          { variant_id: "v1", quantity: 1 },
          { variant_id: "v2", quantity: 1 },
        ],
        combos: [{ rule_id: "c1", picks: ["v1", "v2"], quantity: 1 }],
        received: 150000,
        ...extra,
      }).then(json);
    // Giá lẻ 180.000, combo 150.000.
    const quote = await json(
      await webCheckout(f.db, f.a, {
        id: uid(20),
        items: [
          { variant_id: "v1", quantity: 1 },
          { variant_id: "v2", quantity: 1 },
        ],
        combos: [{ rule_id: "c1", picks: ["v1", "v2"], quantity: 1 }],
        quote: true,
      }),
    );
    expect(quote.quote).toMatchObject({ regular: 180000, total: 150000 });
    expect(await sell(21)).toMatchObject({ total: 150000, debt: 0 });
    // Chọn sai sản phẩm cho món combo bị chặn.
    await expect(
      sell(22, {
        combos: [{ rule_id: "c1", picks: ["v2", "v1"], quantity: 1 }],
      }),
    ).rejects.toMatchObject({ status: 400 });
    // Ngừng bán combo: không bán được nữa.
    await save(11, 150000, { active: false });
    await expect(sell(23)).rejects.toMatchObject({
      status: 409,
      code: "COMBO_VERSION",
    });
  } finally {
    f.sqlite.close();
  }
});
