import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import {
  webCheckout,
  webCustomers,
  webDebts,
  webInvoices,
  webSellProducts,
  webStock,
} from "../src/web_ops";
const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}');
    UPDATE product_variants SET lww_key='${stamp}|d1|k1' WHERE id='v1';
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES('v1','${stamp}|d1|k1',100000,50000);`,
  );
  const a = {
    ...actor,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  };
  return { ...f, a };
}
type F = ReturnType<typeof setup>;
const stock = (f: F, quantity = 10) =>
  webStock(f.db, f.a, base, {
    id: uid(900 + quantity),
    kind: "receipt",
    reason: "Nhập đầu kỳ",
    lines: [{ variant_id: "v1", quantity }],
  });
const count = (f: F, sql: string) =>
  (f.sqlite.prepare(sql).get() as { n: number }).n;
const json = async (r: Response) => (await r.json()) as Record<string, any>;

it("Kho tìm đúng mã vạch, giữ số 0 đầu và không khớp một phần mã vạch", async () => {
  const f = setup();
  try {
    f.sqlite.exec(
      "UPDATE product_variants SET barcode='0089300001031' WHERE id='v1'",
    );
    const find = async (code: string) => {
      const url = new URL(base);
      url.searchParams.set("search", code);
      return (await json(await webStock(f.db, f.a, url))).rows;
    };
    expect(await find("0089300001031")).toMatchObject([{ id: "v1" }]);
    expect(await find("89300001031")).toEqual([]);
  } finally {
    f.sqlite.close();
  }
});

it("Web nhập kho rồi bán: tồn máy giảm, chứng từ/thanh toán/audit đủ và gửi lại không lặp", async () => {
  const f = setup();
  try {
    expect((await stock(f)).status).toBe(201);
    const list = await json(await webSellProducts(f.db, f.a, base));
    expect(list.rows[0]).toMatchObject({
      id: "v1",
      price: 100000,
      device_quantity: 10,
      store_quantity: 10,
    });
    const body = {
      id: uid(1),
      items: [{ variant_id: "v1", quantity: 2 }],
      manual_discount: 10000,
      received: 200000,
      method: "cash",
    };
    const sale = await json(await webCheckout(f.db, f.a, body));
    expect(sale).toMatchObject({
      total: 190000,
      paid: 190000,
      debt: 0,
      change: 10000,
    });
    expect(sale.code).toMatch(/^HD-CN01-WEB-\d{8}-001$/);
    const again = await json(await webCheckout(f.db, f.a, body));
    expect(again).toMatchObject({ ...sale, repeated: true });
    await expect(
      webCheckout(f.db, f.a, { ...body, received: 190000 }),
    ).rejects.toThrow(/khác/);
    await expect(
      webCheckout(f.db, f.a, { ...body, expected_total: 180000, id: uid(880) }),
    ).rejects.toThrow(/giá/i);
    expect(
      count(
        f,
        "SELECT quantity n FROM device_stock_allocations WHERE device_id='web-counter-s1'",
      ),
    ).toBe(8);
    expect(count(f, "SELECT COUNT(*) n FROM documents WHERE type='HD'")).toBe(
      1,
    );
    expect(count(f, "SELECT COUNT(*) n FROM payments")).toBe(1);
    expect(
      count(f, "SELECT COUNT(*) n FROM audit_logs WHERE action='INVOICE_SYNC'"),
    ).toBe(1);
    // Hóa đơn thứ hai trong ngày tăng số thứ tự.
    const second = await json(
      await webCheckout(f.db, f.a, {
        ...body,
        id: uid(2),
        manual_discount: 0,
        received: 100000,
        items: [{ variant_id: "v1", quantity: 1 }],
      }),
    );
    expect(second.code).toMatch(/-002$/);
    const detail = await json(
      await webInvoices(f.db, f.a, new URL(`${base}?id=${uid(1)}`)),
    );
    expect(detail.lines).toHaveLength(1);
    expect(detail.document).toMatchObject({ total: 190000 });
    const listing = await json(await webInvoices(f.db, f.a, base));
    expect(listing.rows).toHaveLength(2);
    for (const term of ["#1", "001", "hd 001", sale.code]) {
      const url = new URL(base);
      url.searchParams.set("search", term);
      const result = await json(await webInvoices(f.db, f.a, url));
      expect(result.rows.map((r: { code: string }) => r.code)).toEqual([
        sale.code,
      ]);
    }
    const older = new URL(`${base}?search=HD001&day=2000-01-01`);
    expect((await json(await webInvoices(f.db, f.a, older))).rows).toEqual([]);
  } finally {
    f.sqlite.close();
  }
});

it("Web bán nợ: tạo khách, thu nợ từng phần, chặn thu vượt và bán vượt tồn", async () => {
  const f = setup();
  try {
    await stock(f, 5);
    await expect(
      webCheckout(f.db, f.a, {
        id: uid(10),
        items: [{ variant_id: "v1", quantity: 6 }],
        received: 600000,
      }),
    ).rejects.toMatchObject({ status: 409, code: "STOCK_CONFLICT" });
    await expect(
      webCheckout(f.db, f.a, {
        id: uid(11),
        items: [{ variant_id: "v1", quantity: 1 }],
        received: 0,
      }),
    ).rejects.toMatchObject({ status: 400 });
    const original = {
      id: uid(12),
      items: [{ variant_id: "v1", quantity: 2 }],
      customer_name: "Phụ huynh An",
      phone: "0900000000",
      received: 50000,
      method: "bank",
      expected_total: 200000,
    };
    const sale = await json(await webCheckout(f.db, f.a, original));
    expect(sale).toMatchObject({ total: 200000, paid: 50000, debt: 150000 });
    const customers = await json(await webCustomers(f.db, f.a, base));
    expect(customers.rows[0]).toMatchObject({
      name: "Phụ huynh An",
      debt: 150000,
    });
    const debts = await json(await webDebts(f.db, f.a, base));
    expect(debts.rows[0]).toMatchObject({ debt: 150000 });
    const open = await json(
      await webDebts(
        f.db,
        f.a,
        new URL(`${base}?customer_id=${customers.rows[0].id}`),
      ),
    );
    expect(open.rows[0]).toMatchObject({ id: uid(12), outstanding: 150000 });
    await expect(
      webDebts(f.db, f.a, base, {
        id: uid(13),
        document_id: uid(12),
        amount: 150001,
      }),
    ).rejects.toMatchObject({ status: 409 });
    const paid = await json(
      await webDebts(f.db, f.a, base, {
        id: uid(14),
        document_id: uid(12),
        amount: 100000,
        method: "cash",
      }),
    );
    expect(paid.remaining).toBe(50000);
    // Phiếu thu nợ sau đó không được làm thay đổi biên nhận ban đầu.
    const replay = await json(await webCheckout(f.db, f.a, original));
    expect(replay).toMatchObject({ ...sale, repeated: true });
    expect(count(f, "SELECT COUNT(*) n FROM payments")).toBe(2);
    expect(
      count(f, "SELECT COUNT(*) n FROM audit_logs WHERE action='PAYMENT_SYNC'"),
    ).toBe(1);
    const left = await json(await webDebts(f.db, f.a, base));
    expect(left.rows[0].debt).toBe(50000);
  } finally {
    f.sqlite.close();
  }
});

it("Web kiểm quyền: thu ngân không nhập kho, giảm giá vượt quyền bị từ chối, native không dùng được", async () => {
  const f = setup();
  try {
    await stock(f);
    const cashier = {
      ...f.a,
      role: "cashier" as const,
      issued_role: "cashier" as const,
    };
    await expect(
      stock(f, 3).then(() =>
        webStock(f.db, cashier, base, {
          id: uid(30),
          kind: "receipt",
          reason: "x",
          lines: [{ variant_id: "v1", quantity: 1 }],
        }),
      ),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      webCheckout(f.db, cashier, {
        id: uid(31),
        items: [{ variant_id: "v1", quantity: 1 }],
        manual_discount: 50000,
        received: 50000,
      }),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      webCheckout(f.db, actor, {
        id: uid(32),
        items: [{ variant_id: "v1", quantity: 1 }],
        received: 100000,
      }),
    ).rejects.toMatchObject({ status: 403 });
    expect(count(f, "SELECT COUNT(*) n FROM documents")).toBe(0);
  } finally {
    f.sqlite.close();
  }
});

it("Web lưu khách hàng và chặn sửa khách của cửa hàng khác", async () => {
  const f = setup();
  try {
    const created = await json(
      await webCustomers(f.db, f.a, base, { name: "Chị Lan", phone: "0911" }),
    );
    const edited = await webCustomers(f.db, f.a, base, {
      id: created.id,
      name: "Chị Lan B",
      phone: "0922",
    });
    expect(edited.status).toBe(200);
    const list = await json(
      await webCustomers(f.db, f.a, new URL(`${base}?search=Lan`)),
    );
    expect(list.rows).toHaveLength(1);
    expect(list.rows[0]).toMatchObject({ name: "Chị Lan B", phone: "0922" });
    await expect(
      webCustomers(f.db, f.a, base, { id: "other-store-customer", name: "X" }),
    ).rejects.toMatchObject({ status: 404 });
  } finally {
    f.sqlite.close();
  }
});
