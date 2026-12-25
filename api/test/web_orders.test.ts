import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webDebts } from "../src/web_debts";
import {
  webCheckout,
  webInvoices,
  webRules,
  webSellProducts,
  webStock,
} from "../src/web_ops";
import { webReturns } from "../src/web_returns";
import { webReservations, webTailoring } from "../src/web_orders";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;
const count = (f: ReturnType<typeof setup>, sql: string) =>
  (f.sqlite.prepare(sql).get() as { n: number }).n;
function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}');
    UPDATE product_variants SET lww_key='${stamp}|d1|k1' WHERE id='v1';
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES('v1','${stamp}|d1|k1',100000,50000);
    INSERT INTO tailoring_rules(id,store_id,name,config_json,active,updated_at,lww_key) VALUES('r1','s1','Phụ thu chuẩn','{"base_fee":20000,"rates":{},"options":{"vai":{"label":"Vai rộng","amount":5000}}}',1,'${stamp}','${stamp}|d1|r1');`,
  );
  const a = {
    ...actor,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  };
  return { ...f, a };
}
async function stocked(f: ReturnType<typeof setup>, quantity = 10) {
  await webStock(f.db, f.a, base, {
    id: uid(800 + quantity),
    kind: "receipt",
    reason: "Nhập đầu kỳ",
    lines: [{ variant_id: "v1", quantity }],
  });
}
const sell = (f: ReturnType<typeof setup>, n: number, extra = {}) =>
  webCheckout(f.db, f.a, {
    id: uid(n),
    items: [{ variant_id: "v1", quantity: 3 }],
    customer_name: "Cô Mai",
    phone: "0988",
    received: 300000,
    ...extra,
  }).then(json);
const detail = (f: ReturnType<typeof setup>, id: string) =>
  webReturns(f.db, f.a, new URL(`${base}?id=${id}`)).then(json);

it("Web bán với bảng giá, khuyến mãi và mã giảm giá", async () => {
  const f = setup();
  try {
    const config = (extra: object) =>
      JSON.stringify({
        school_id: null,
        customer_kind: null,
        starts_at: null,
        ends_at: null,
        min_total: 0,
        min_quantity: 1,
        allow_combo: true,
        allow_price_list: false,
        prices: {},
        discount_type: "none",
        value: 0,
        voucher: "",
        ...extra,
      });
    const rule = (id: string, kind: string, json: string) =>
      f.sqlite
        .prepare(
          "INSERT INTO commercial_rules(id,store_id,name,kind,config_json,active,updated_at,lww_key) VALUES(?,?,?,?,?,1,?,?)",
        )
        .run(id, "s1", id, kind, json, stamp, `${stamp}|d1|${id}`);
    rule("pl", "price_list", config({ prices: { v1: 80000 } }));
    rule(
      "km",
      "promotion",
      config({ discount_type: "percent", value: 1000, allow_price_list: true }),
    );
    rule(
      "vc",
      "promotion",
      config({ discount_type: "fixed", value: 5000, voucher: "TET5" }),
    );
    await stocked(f);
    const rules = await json(await webRules(f.db, f.a));
    expect(rules.rows.map((r: any) => r.id).sort()).toEqual(["km", "pl", "vc"]);
    const items = [{ variant_id: "v1", quantity: 2 }];
    const quote = await json(
      await webCheckout(f.db, f.a, {
        id: uid(40),
        items,
        price_list_id: "pl",
        promotion_id: "km",
        quote: true,
      }),
    );
    // 2 × 80.000 = 160.000, giảm 10% = 16.000.
    expect(quote.quote).toMatchObject({ subtotal: 160000, total: 144000 });
    expect(quote.quote.variants).toMatchObject([
      { id: "v1", price: 100000, reserved_quantity: 0 },
    ]);
    expect(quote.quote.variants[0].device_quantity).toBeGreaterThanOrEqual(2);
    expect(quote.quote.variants[0]).not.toHaveProperty("cost");
    const sale = await sell(f, 41, {
      items,
      price_list_id: "pl",
      promotion_id: "km",
      received: 144000,
    });
    expect(sale).toMatchObject({ total: 144000, debt: 0 });
    // Mã giảm giá sai bị chặn, đúng thì áp dụng.
    await expect(
      sell(f, 42, { items, promotion_id: "vc", voucher: "SAI" }),
    ).rejects.toMatchObject({ status: 409, code: "RULE_CONDITION" });
    const withVoucher = await sell(f, 43, {
      items,
      promotion_id: "vc",
      voucher: "tet5",
      received: 195000,
    });
    expect(withVoucher.total).toBe(195000);
    // Khuyến mãi không cộng với giảm tay.
    await expect(
      sell(f, 44, { items, promotion_id: "km", manual_discount: 1000 }),
    ).rejects.toMatchObject({ status: 409 });
  } finally {
    f.sqlite.close();
  }
});

it("Web đổi/trả: trả một phần hoàn tiền, nhập lại kho; vượt số mua bị chặn; gửi lại không lặp", async () => {
  const f = setup();
  try {
    await stocked(f);
    await sell(f, 1);
    const d = await detail(f, uid(1));
    const line = d.lines[0];
    expect(line).toMatchObject({ quantity: 3, returned: 0, remaining: 3 });
    await expect(
      webReturns(f.db, f.a, base, {
        id: uid(2),
        original_id: uid(1),
        items: [{ line_id: line.id, quantity: 4 }],
        reason: "Lỗi",
      }),
    ).rejects.toMatchObject({ status: 409, code: "RETURN_QUANTITY" });
    const quote = await json(
      await webReturns(f.db, f.a, base, {
        id: uid(2),
        original_id: uid(1),
        items: [{ line_id: line.id, quantity: 1 }],
        reason: "Khách đổi ý",
        quote: true,
      }),
    );
    expect(quote.quote).toMatchObject({ refund: 100000, total: 100000 });
    expect(count(f, "SELECT COUNT(*) n FROM documents WHERE type='DT'")).toBe(
      0,
    );
    const body = {
      id: uid(2),
      original_id: uid(1),
      items: [{ line_id: line.id, quantity: 1 }],
      reason: "Khách đổi ý",
      method: "cash",
    };
    await expect(
      webReturns(f.db, f.a, base, { ...body, id: uid(1) }),
    ).rejects.toMatchObject({ status: 409, code: "RETURN_CONFLICT" });
    const done = await json(await webReturns(f.db, f.a, base, body));
    await expect(
      webReturns(f.db, { ...f.a, device_id: "other" }, base, body),
    ).rejects.toMatchObject({ status: 409, code: "RETURN_CONFLICT" });
    expect(done.settlement).toMatchObject({ refund: 100000 });
    expect(done.code).toMatch(/^DT-CN01-WEB-\d{8}-001$/);
    expect((await json(await webReturns(f.db, f.a, base, body))).repeated).toBe(
      true,
    );
    await expect(
      webReturns(f.db, f.a, base, { ...body, reason: "Khác" }),
    ).rejects.toMatchObject({ status: 409, code: "RETURN_CONFLICT" });
    expect(
      count(
        f,
        "SELECT quantity n FROM device_stock_allocations WHERE device_id='web-counter-s1'",
      ),
    ).toBe(8);
    expect((await detail(f, uid(1))).lines[0]).toMatchObject({
      returned: 1,
      remaining: 2,
    });
  } finally {
    f.sqlite.close();
  }
});

it("Đổi từ hóa đơn khách lẻ gắn phần nợ mới cho khách có sẵn ở đúng cửa hàng", async () => {
  const f = setup();
  try {
    await stocked(f);
    await sell(f, 1);
    const known = (await detail(f, uid(1))).document.customer_id;
    await sell(f, 2, { customer_name: "", phone: "" });
    const original = await detail(f, uid(2));
    expect(original.document.customer_id).toBeNull();
    const body = {
      id: uid(3),
      original_id: uid(2),
      items: [{ line_id: original.lines[0].id, quantity: 1 }],
      replacements: [{ variant_id: "v1", quantity: 2 }],
      reason: "Khách lấy thêm một áo",
      received: 40000,
      customer_id: known,
    };
    await expect(
      webReturns(f.db, f.a, base, { ...body, customer_id: "unknown" }),
    ).rejects.toMatchObject({ status: 404 });
    const { settlement } = await json(await webReturns(f.db, f.a, base, body));
    expect(settlement).toMatchObject({
      cash_due: 100000,
      received: 40000,
      new_debt: 60000,
    });
    expect((await detail(f, uid(3))).document.customer_id).toBe(known);
    expect(
      count(f, "SELECT COUNT(*) n FROM customers WHERE store_id='s1'"),
    ).toBe(1);
    expect((await json(await webDebts(f.db, f.a, base))).rows[0].debt).toBe(
      60000,
    );
  } finally {
    f.sqlite.close();
  }
});

it("Web đổi size giữ giá đã giảm, cách ly hai cửa hàng và kiểm lại báo giá", async () => {
  const f = setup();
  try {
    await stocked(f);
    f.sqlite
      .exec(`INSERT INTO stores VALUES('s2','NT-CN02','CN02',1,'${stamp}');
      INSERT INTO product_variants(id,product_id,sku,size,color,unit,cost,price,updated_at,lww_key)
      VALUES('v2','p1','SKU-L','L','Trắng','cái',60000,150000,'${stamp}','${stamp}|d1|k2');`);
    await webStock(f.db, f.a, base, {
      id: uid(822),
      kind: "receipt",
      reason: "Nhập size L",
      lines: [{ variant_id: "v2", quantity: 4 }],
    });
    await sell(f, 1, { manual_discount: 30000, received: 270000 });
    const line = (await detail(f, uid(1))).lines[0];
    const body = {
      id: uid(2),
      original_id: uid(1),
      items: [{ line_id: line.id, quantity: 1 }],
      replacements: [
        { variant_id: "v2", quantity: 1, source_line_id: line.id },
      ],
      reason: "Đổi M lấy L",
      received: 0,
    };
    const other = { ...f.a, store_id: "s2" };
    await expect(
      webReturns(f.db, other, new URL(`${base}?id=${uid(1)}`)),
    ).rejects.toMatchObject({ status: 404 });
    await expect(webReturns(f.db, other, base, body)).rejects.toMatchObject({
      status: 404,
    });
    const { quote } = await json(
      await webReturns(f.db, f.a, base, { ...body, quote: true }),
    );
    expect(quote).toMatchObject({
      returned_value: 90000,
      replacement_value: 90000,
      cash_due: 0,
    });
    await expect(
      webReturns(f.db, f.a, base, {
        ...body,
        expected_settlement: { ...quote, debt_offset: 10000 },
      }),
    ).rejects.toMatchObject({ status: 409, code: "RETURN_CHANGED" });
    expect(count(f, "SELECT COUNT(*) n FROM documents WHERE type='DT'")).toBe(
      0,
    );
    const saved = { ...body, expected_settlement: quote };
    const { settlement } = await json(await webReturns(f.db, f.a, base, saved));
    expect(settlement).toEqual(quote);
    const lookup = async (search: string) => {
      const url = new URL(base);
      url.searchParams.set("search", search);
      const list = await json(await webInvoices(f.db, f.a, url));
      return list.rows.map((r: { id: string }) => r.id).sort();
    };
    expect(await lookup("#001")).toEqual([uid(1), uid(2)]);
    expect(await lookup("DT001")).toEqual([uid(2)]);
    expect(await lookup("HD001")).toEqual([uid(1)]);
    const byId = new URL(`${base}?id=${uid(2)}`);
    const view = await json(await webInvoices(f.db, f.a, byId));
    expect(view.returned_lines).toMatchObject([
      { size: "M", quantity: 1, credit: 90000 },
    ]);
    expect(view.lines).toMatchObject([{ size: "L", quantity: 1 }]);
    await expect(webInvoices(f.db, other, byId)).rejects.toMatchObject({
      status: 404,
    });
    expect(
      (await json(await webReturns(f.db, f.a, new URL(`${base}?search=DT001`))))
        .rows,
    ).toMatchObject([{ id: uid(2) }]);
    expect(
      (await json(await webReturns(f.db, f.a, base, saved))).repeated,
    ).toBe(true);
    expect(
      count(
        f,
        "SELECT quantity n FROM device_stock_allocations WHERE device_id='web-counter-s1' AND variant_id='v1'",
      ),
    ).toBe(8);
    expect(
      count(
        f,
        "SELECT quantity n FROM device_stock_allocations WHERE device_id='web-counter-s1' AND variant_id='v2'",
      ),
    ).toBe(3);
    expect(
      count(f, "SELECT COUNT(*) n FROM stock_movements WHERE store_id='s2'"),
    ).toBe(0);
    expect(
      (await json(await webReturns(f.db, other, new URL(`${base}?history=1`))))
        .rows,
    ).toEqual([]);
  } finally {
    f.sqlite.close();
  }
});

it("Web hủy hóa đơn nhận lại toàn bộ, cấn công nợ và chặn hủy lần hai", async () => {
  const f = setup();
  try {
    await stocked(f);
    // Bán nợ 200.000 rồi hủy: nợ về 0, kho về 10.
    await sell(f, 1, { received: 100000 });
    const cashier = {
      ...f.a,
      role: "cashier" as const,
      issued_role: "cashier" as const,
    };
    const line = (await detail(f, uid(1))).lines[0];
    const body = {
      id: uid(2),
      original_id: uid(1),
      items: [{ line_id: line.id, quantity: 3 }],
      reason: "Nhập nhầm",
      void_original: true,
    };
    await expect(webReturns(f.db, cashier, base, body)).rejects.toMatchObject({
      status: 403,
    });
    const done = await json(await webReturns(f.db, f.a, base, body));
    expect(done.settlement).toMatchObject({
      debt_offset: 200000,
      refund: 100000,
    });
    const debts = await json(await webDebts(f.db, f.a, base));
    expect(debts.rows).toHaveLength(0);
    expect(
      count(
        f,
        "SELECT quantity n FROM device_stock_allocations WHERE device_id='web-counter-s1'",
      ),
    ).toBe(10);
    expect(
      count(f, "SELECT COUNT(*) n FROM document_events WHERE type='CANCELLED'"),
    ).toBe(1);
    await expect(
      webReturns(f.db, f.a, base, { ...body, id: uid(3) }),
    ).rejects.toMatchObject({ status: 409 });
  } finally {
    f.sqlite.close();
  }
});

it("Web đổi hàng: trừ kho hàng thay thế và tính chênh lệch", async () => {
  const f = setup();
  try {
    await stocked(f);
    await sell(f, 1);
    const line = (await detail(f, uid(1))).lines[0];
    const done = await json(
      await webReturns(f.db, f.a, base, {
        id: uid(2),
        original_id: uid(1),
        items: [{ line_id: line.id, quantity: 1 }],
        replacements: [
          { variant_id: "v1", quantity: 1, source_line_id: line.id },
        ],
        reason: "Đổi size",
        received: 0,
      }),
    );
    expect(done.settlement).toMatchObject({
      cash_due: 0,
      refund: 0,
      new_debt: 0,
    });
    expect(
      count(
        f,
        "SELECT quantity n FROM device_stock_allocations WHERE device_id='web-counter-s1'",
      ),
    ).toBe(7);
  } finally {
    f.sqlite.close();
  }
});

it("Phiếu giữ chỉ xác nhận lại cho đúng người, trình duyệt và nội dung", async () => {
  const f = setup();
  try {
    await stocked(f, 2);
    const request = {
      id: uid(201),
      customer_name: "Khách QA",
      hours: 4,
      items: [{ variant_id: "v1", quantity: 2 }],
    };
    const send = (body = request, user = f.a) =>
      webReservations(f.db, user, base, body).then(json);
    const first = await send();
    expect(
      await send({ ...request, items: [{ quantity: 2, variant_id: "v1" }] }),
    ).toEqual({
      ...first,
      repeated: true,
    });
    for (const changed of [
      { hours: 5 },
      { items: [{ variant_id: "v1", quantity: 1 }] },
      { customer_name: "Khách khác" },
    ]) {
      await expect(send({ ...request, ...changed })).rejects.toMatchObject({
        status: 409,
        code: "RESERVATION_CONFLICT",
      });
    }
    for (const different of [{ user_id: "other" }, { device_id: "other" }]) {
      await expect(
        send(request, { ...f.a, ...different }),
      ).rejects.toMatchObject({
        code: "RESERVATION_CONFLICT",
      });
    }
    expect(count(f, "SELECT COUNT(*) n FROM reservation_lines")).toBe(1);
    expect(
      (await json(await webStock(f.db, f.a, base))).rows[0].reserved_quantity,
    ).toBe(2);
    f.sqlite
      .prepare(
        "INSERT INTO documents(id,store_id,device_id,type,kind,code,issued_at,user_id,subtotal,discount,total,school_year) SELECT ?,store_id,device_id,type,kind,'DH-OLD',issued_at,user_id,subtotal,discount,total,school_year FROM documents WHERE id=?",
      )
      .run(uid(202), request.id);
    await expect(send({ ...request, id: uid(202) })).rejects.toMatchObject({
      code: "RESERVATION_CONFLICT",
    });
  } finally {
    f.sqlite.close();
  }
});

it("Web giữ hàng: trừ tồn khả dụng, giao hàng thành hóa đơn, giải phóng", async () => {
  const f = setup();
  try {
    await stocked(f, 5);
    const hold = await json(
      await webReservations(f.db, f.a, base, {
        id: uid(20),
        customer_name: "Anh Nam",
        phone: "0933",
        hours: 48,
        items: [{ variant_id: "v1", quantity: 4 }],
      }),
    );
    expect(hold.code).toMatch(/^DH-CN01-WEB-/);
    expect((await json(await webStock(f.db, f.a, base))).rows[0]).toMatchObject(
      {
        device_quantity: 5,
        reserved_quantity: 4,
      },
    );
    const products = await json(await webSellProducts(f.db, f.a, base));
    expect(products.rows[0]).toMatchObject({
      device_quantity: 5,
      reserved_quantity: 4,
    });
    await expect(
      sell(f, 21, { items: [{ variant_id: "v1", quantity: 2 }] }),
    ).rejects.toMatchObject({
      status: 409,
      code: "STOCK_CONFLICT",
    });
    const list = await json(await webReservations(f.db, f.a, base));
    expect(list.rows[0]).toMatchObject({ state: "active", own: 1 });
    const openHolds = () =>
      webReservations(f.db, f.a, new URL(base + "?active=1")).then(json);
    expect((await openHolds()).rows).toHaveLength(1);
    const invoice = await json(
      await webCheckout(f.db, f.a, {
        id: uid(22),
        reservation_id: uid(20),
        items: [{ variant_id: "v1", quantity: 4 }],
        received: 400000,
      }),
    );
    expect(invoice).toMatchObject({ total: 400000, debt: 0 });
    expect((await json(await webStock(f.db, f.a, base))).rows[0]).toMatchObject(
      {
        device_quantity: 1,
        reserved_quantity: 0,
      },
    );
    expect(
      (await json(await webReservations(f.db, f.a, base))).rows[0].state,
    ).toBe("delivered");
    // Giữ lần hai rồi giải phóng, hàng khả dụng trở lại.
    await webReservations(f.db, f.a, base, {
      id: uid(23),
      customer_name: "Anh Nam",
      items: [{ variant_id: "v1", quantity: 1 }],
    });
    const release = {
      action: "release",
      id: uid(23),
      request_id: uid(24),
      reason: "Khách hủy",
    };
    const collision = { status: 409, code: "RESERVATION_CONFLICT" };
    await expect(
      webReservations(f.db, f.a, base, { ...release, request_id: uid(23) }),
    ).rejects.toMatchObject(collision);
    const receipt = { id: uid(23), request_id: uid(24), released: true };
    expect(await json(await webReservations(f.db, f.a, base, release))).toEqual(
      receipt,
    );
    expect(await json(await webReservations(f.db, f.a, base, release))).toEqual(
      { ...receipt, repeated: true },
    );
    for (const change of [{ reason: "Khác" }, { request_id: uid(25) }]) {
      await expect(
        webReservations(f.db, f.a, base, { ...release, ...change }),
      ).rejects.toMatchObject(collision);
    }
    for (const different of [{ user_id: "other" }, { device_id: "other" }]) {
      await expect(
        webReservations(f.db, { ...f.a, ...different }, base, release),
      ).rejects.toMatchObject(collision);
    }
    expect(
      count(
        f,
        "SELECT COUNT(*) n FROM reservation_events WHERE kind='release'",
      ),
    ).toBe(1);
    const after = await json(await webSellProducts(f.db, f.a, base));
    expect(after.rows[0]).toMatchObject({
      device_quantity: 1,
      reserved_quantity: 0,
    });
    await expect(
      webReservations(f.db, f.a, base, {
        action: "release",
        id: uid(23),
        reason: "lại",
      }),
    ).rejects.toMatchObject({ status: 409 });
  } finally {
    f.sqlite.close();
  }
});

it("Web nhận đặt may riêng với tiền cọc, thu nợ và đi qua các bước trạng thái", async () => {
  const f = setup();
  try {
    const measurements = {
      chest: 900,
      waist: 700,
      hips: 900,
      shirt_length: 600,
      trousers_length: 900,
      shoulder: 400,
      height: 1500,
      weight: 40000,
    };
    const payload = {
      id: uid(30),
      items: [{ variant_id: "v1", quantity: 2 }],
      rule_id: "r1",
      measurements,
      options: ["vai"],
      due_date: "2099-01-01",
      notes: "May gấp",
      customer_name: "Chị Hà",
      phone: "0977",
      received: 100000,
    };
    const create = (body: Record<string, unknown>) =>
      webTailoring(f.db, f.a, base, body);
    await expect(
      create({ ...payload, due_date: "2099-13-01" }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      create({ ...payload, received: 300000, method: "bank" }),
    ).rejects.toMatchObject({ status: 400 });
    const order = await json(await create(payload));
    expect(await json(await create({ ...payload }))).toMatchObject({
      repeated: true,
      change: 0,
    });
    await expect(
      create({ ...payload, received: 150000 }),
    ).rejects.toMatchObject({ status: 409 });
    // Giá 100.000 + phụ thu 25.000, hai bộ.
    expect(order).toMatchObject({ total: 250000, paid: 100000, debt: 150000 });
    expect(order.code).toMatch(/^MR-CN01-WEB-/);
    const detail = await json(
      await webTailoring(f.db, f.a, new URL(`${base}?id=${uid(30)}`)),
    );
    expect(detail.order.tailoring.per_unit_fee).toBe(25000);
    expect(detail.payments).toHaveLength(1);
    const debts = await json(await webDebts(f.db, f.a, base));
    expect(debts.rows[0]).toMatchObject({ debt: 150000 });
    await webDebts(f.db, f.a, base, {
      id: uid(31),
      document_id: uid(30),
      amount: 150000,
    });
    await expect(
      webTailoring(f.db, f.a, base, {
        action: "advance",
        document_id: uid(30),
        next_status: 2,
        reason: "Nhảy bước",
      }),
    ).rejects.toMatchObject({ status: 409 });
    for (const next of [1, 2, 3])
      await webTailoring(f.db, f.a, base, {
        action: "advance",
        id: uid(40 + next),
        document_id: uid(30),
        next_status: next,
        reason: `Bước ${next}`,
      });
    const list = await json(await webTailoring(f.db, f.a, base));
    expect(list.rows[0]).toMatchObject({ status: 3, debt: 0 });
    const filtered = (q: string) =>
      webTailoring(f.db, f.a, new URL(base + "?" + q)).then(json);
    expect((await filtered("status=3")).rows).toHaveLength(1);
    expect((await filtered("status=1")).rows).toHaveLength(0);
    expect((await filtered("late=1")).rows).toHaveLength(0);
    expect((await filtered("page=2")).rows).toHaveLength(0);
    const rules = await json(
      await webTailoring(f.db, f.a, new URL(`${base}?rules=1`)),
    );
    expect(rules.rows[0].name).toBe("Phụ thu chuẩn");
    const event = {
      action: "advance",
      id: uid(43),
      document_id: uid(30),
      next_status: 3,
      reason: "Bước 3",
    };
    expect(await json(await create(event))).toMatchObject({
      id: uid(43),
      document_id: uid(30),
      repeated: true,
      status: 3,
    });
    await expect(create({ ...event, reason: "Khác" })).rejects.toMatchObject({
      status: 409,
    });
    const cash = { ...payload, id: uid(32), received: 300000 };
    expect(await json(await create(cash))).toMatchObject({
      paid: 250000,
      change: 50000,
      debt: 0,
    });
    expect(await json(await create(cash))).toMatchObject({
      repeated: true,
      change: 50000,
    });
    const cashDetail = await json(
      await webTailoring(f.db, f.a, new URL(`${base}?id=${uid(32)}`)),
    );
    expect(cashDetail.payments).toHaveLength(1);
    expect(cashDetail.payments[0].amount).toBe(250000);
  } finally {
    f.sqlite.close();
  }
});
