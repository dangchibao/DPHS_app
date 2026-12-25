import { expect, it } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webCheckout, webStock } from "../src/web_ops";
import { webReservations, webTailoring } from "../src/web_orders";
import { webReturns } from "../src/web_returns";
import { webTransfers } from "../src/web_transfers";

// Gói Workers miễn phí cho 50 lượt gọi D1 mỗi yêu cầu, một batch tính một lượt.
// Xác thực phiên và đếm mức dùng cũng cần vài lượt nên nghiệp vụ dừng ở 40.
const budget = 40;
const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const items = (n: number, quantity = 1) =>
  Array.from({ length: n }, (_, i) => ({ variant_id: `x${i}`, quantity }));
const json = async (r: Response) => (await r.json()) as Record<string, any>;

function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO stores VALUES('s2','NT-CN02','CN02',1,'${stamp}');
    INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES
      ('web','s1','W1','Web','approved','2026-11-15','web'),('web2','s2','W2','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}'),('a2','s2','u1','owner',1,'${stamp}');
    INSERT INTO tailoring_rules(id,store_id,name,config_json,active,updated_at,lww_key) VALUES('r1','s1','Phụ thu chuẩn','{"base_fee":0,"rates":{},"options":{}}',1,'${stamp}','${stamp}|d1|r1');`,
  );
  const variant = f.sqlite.prepare(
      "INSERT INTO product_variants(id,product_id,sku,size,color,unit,cost,price,updated_at,lww_key) VALUES(?,'p1',?,?,'Trắng','cái',50000,100000,?,?)",
    ),
    price = f.sqlite.prepare(
      "INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES(?,?,100000,50000)",
    );
  for (let i = 0; i < 50; i++) {
    const version = `${stamp}|d1|x${i}`;
    variant.run(`x${i}`, `S${i}`, `${i}`, stamp, version);
    price.run(`x${i}`, version);
  }
  let calls = 0;
  const count = (statement: any): any => ({
    ...statement,
    bind: (...values: unknown[]) => count(statement.bind(...values)),
    ...Object.fromEntries(
      ["first", "all", "run"].map((name) => [
        name,
        () => {
          calls++;
          return statement[name]();
        },
      ]),
    ),
  });
  const db = {
    prepare: (sql: string) => count(f.db.prepare(sql)),
    batch: (statements: D1PreparedStatement[]) => {
      calls++;
      return f.db.batch(statements);
    },
  } as unknown as D1Database;
  const a = {
    ...actor,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  };
  return {
    ...f,
    a,
    db,
    /** Chạy một yêu cầu và trả về kết quả, chặn nếu vượt số lượt gọi. */
    async within(run: () => Promise<Response>) {
      calls = 0;
      const result = await json(await run());
      expect(calls).toBeLessThanOrEqual(budget);
      return result;
    },
  };
}

it("Phiếu dài nhất vẫn nằm trong số lượt gọi D1 của gói miễn phí", async () => {
  const f = setup();
  try {
    await f.within(() =>
      webStock(f.db, f.a, base, {
        id: uid(1),
        kind: "receipt",
        reason: "Nhập đầu kỳ",
        lines: items(50, 100),
      }),
    );
    // Đủ mọi bản ghi kèm theo: khách mới, tiền cọc và phần còn nợ.
    const order = {
      id: uid(2),
      items: items(48, 2),
      method: "cash",
      received: 1000000,
      customer_name: "Lan",
      phone: "0900000001",
    };
    const quoted = await f.within(() =>
      webCheckout(f.db, f.a, { ...order, quote: true }),
    );
    expect(quoted.quote.total).toBe(9600000);
    const sold = await f.within(() => webCheckout(f.db, f.a, order));
    expect(sold).toMatchObject({ total: 9600000, debt: 8600000 });
    await f.within(() =>
      webReservations(f.db, f.a, base, {
        id: uid(3),
        items: items(20, 3),
        customer_name: "Bình",
        phone: "0900000002",
        hours: 24,
      }),
    );
    // Phần đang giữ vẫn được trừ đúng cho từng size sau khi đọc gộp.
    const next = await f.within(() =>
      webCheckout(f.db, f.a, {
        ...order,
        id: uid(4),
        items: items(21),
        quote: true,
      }),
    );
    expect(
      next.quote.variants.map((v: Record<string, number>) => [
        v.device_quantity,
        v.reserved_quantity,
      ]),
    ).toEqual([...Array.from({ length: 20 }, () => [98, 3]), [98, 0]]);
    await expect(
      webCheckout(f.db, f.a, {
        ...order,
        id: uid(5),
        items: [{ variant_id: "x0", quantity: 96 }],
      }),
    ).rejects.toThrow("quầy chỉ còn 95 có thể bán (đang giữ cho khách 3)");
    await f.within(() =>
      webTransfers(f.db, f.a, base, {
        action: "send",
        id: uid(6),
        target_store_id: "s2",
        target_device_id: "web-counter-s2",
        reason: "Bổ sung hàng",
        items: items(20, 2),
      }),
    );
    await f.within(() =>
      webTailoring(f.db, f.a, base, {
        id: uid(9),
        rule_id: "r1",
        items: items(20),
        measurements: {
          chest: 900,
          waist: 700,
          hips: 900,
          shirt_length: 600,
          trousers_length: 900,
          shoulder: 400,
          height: 1500,
          weight: 40000,
        },
        options: [],
        due_date: "2099-01-01",
        customer_name: "Cúc",
        phone: "0900000003",
        method: "cash",
        received: 100000,
      }),
    );
    const other = { ...f.a, store_id: "s2", device_id: "web2" };
    const inbox = await f.within(() => webTransfers(f.db, other, base));
    await f.within(() =>
      webTransfers(f.db, other, base, {
        action: "receive",
        id: uid(7),
        offer_id: inbox.incoming[0].id,
        reason: "đủ",
        counts: Object.fromEntries(items(20).map((i) => [i.variant_id, 2])),
      }),
    );
    await f.within(() =>
      webTransfers(f.db, f.a, base, {
        action: "send",
        id: uid(10),
        target_store_id: "s2",
        target_device_id: "web-counter-s2",
        reason: "Gửi nhầm cửa hàng",
        items: items(20),
      }),
    );
    await f.within(() =>
      webTransfers(f.db, f.a, base, {
        action: "cancel",
        id: uid(11),
        document_id: uid(10),
        reason: "Gửi nhầm cửa hàng",
      }),
    );
    const lines = f.sqlite
      .prepare(
        "SELECT id FROM invoice_lines WHERE document_id=? ORDER BY rowid",
      )
      .all(sold.document_id) as { id: string }[];
    const exchange = {
      original_id: sold.document_id,
      reason: "Đổi size",
      method: "cash",
      received: 0,
    };
    await f.within(() =>
      webReturns(f.db, f.a, base, {
        ...exchange,
        id: uid(8),
        items: lines.slice(0, 28).map((l) => ({ line_id: l.id, quantity: 1 })),
        replacements: items(20),
      }),
    );
  } finally {
    f.sqlite.close();
  }
});

it("Đơn quá dài bị báo ngay lúc tính tiền, không đợi đến lúc thu", async () => {
  const f = setup();
  try {
    await webStock(f.db, f.a, base, {
      id: uid(1),
      kind: "receipt",
      reason: "Nhập đầu kỳ",
      lines: items(50, 5),
    });
    const order = { id: uid(2), method: "cash", received: 0, quote: true };
    await expect(
      webCheckout(f.db, f.a, { ...order, items: items(49) }),
    ).rejects.toThrow("tách thành hai hóa đơn");
    const sold = await json(
      await webCheckout(f.db, f.a, {
        id: uid(3),
        items: items(48),
        method: "cash",
        received: 4800000,
      }),
    );
    const lines = f.sqlite
      .prepare("SELECT id FROM invoice_lines WHERE document_id=?")
      .all(sold.document_id) as { id: string }[];
    await expect(
      webReturns(f.db, f.a, base, {
        id: uid(4),
        original_id: sold.document_id,
        reason: "Đổi size",
        quote: true,
        items: lines.slice(0, 29).map((l) => ({ line_id: l.id, quantity: 1 })),
        replacements: items(20),
      }),
    ).rejects.toThrow("Tách thành hai phiếu");
  } finally {
    f.sqlite.close();
  }
});
