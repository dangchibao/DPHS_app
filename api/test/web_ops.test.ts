import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webDebts } from "../src/web_debts";
import {
  webCheckout,
  webCustomers,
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

it("Tìm số ngắn giữ cả hai quầy, lọc theo ngày Việt Nam và mã đầy đủ", async () => {
  const f = setup();
  try {
    const insert = f.sqlite.prepare(
      `INSERT INTO documents(id,store_id,device_id,type,kind,code,issued_at,user_id,subtotal,discount,total,school_year)
       VALUES(?,'s1',?,'HD','sale',?,?,'u1',100000,0,100000,'2026-2027')`,
    );
    insert.run(
      uid(1),
      "d1",
      "HD-CN01-A2-20261215-007",
      "2026-12-14T17:00:00.000Z",
    );
    insert.run(
      uid(2),
      "web",
      "HD-CN01-W1-20261215-007",
      "2026-12-15T09:00:00.000Z",
    );
    insert.run(
      uid(3),
      "d1",
      "HD-CN01-A2-20261214-007",
      "2026-12-14T16:59:59.000Z",
    );
    insert.run(
      uid(4),
      "d1",
      "HD-CN01-A2-20261215-1007",
      "2026-12-15T09:30:00.000Z",
    );
    const find = async (search: string, day = "") => {
      const url = new URL(base);
      url.searchParams.set("search", search);
      url.searchParams.set("day", day);
      const result = await json(await webInvoices(f.db, f.a, url));
      return result.rows.map((r: { id: string }) => r.id);
    };
    expect(await find("#007")).toEqual([uid(2), uid(1), uid(3)]);
    expect(await find("hd7", "2026-12-15")).toEqual([uid(2), uid(1)]);
    expect(await find("007", "2026-12-14")).toEqual([uid(3)]);
    expect(await find("HD-CN01-A2-20261215-007")).toEqual([uid(1)]);
    expect(await find("#1007")).toEqual([uid(4)]);
    expect(await find("DT007")).toEqual([]);
  } finally {
    f.sqlite.close();
  }
});

// Giữ cả hai yêu cầu ở lần ghi đầu tiên để chúng cùng đọc một số phiếu
// và một số tồn. Các lần thử sau dùng lại D1 bình thường.
function collide(db: D1Database, parties = 2) {
  const write = db.batch.bind(db);
  let waiting = 0;
  let release!: () => void;
  const gate = new Promise<void>((resolve) => {
    release = resolve;
  });
  db.batch = async (queries) => {
    if (queries.length >= 6 && waiting < parties) {
      if (++waiting === parties) release();
      await gate;
    }
    return write(queries);
  };
  return () => expect(waiting).toBe(parties);
}

for (const scenario of [
  "đủ hàng",
  "còn một",
  "gửi lặp",
  "đổi nội dung",
] as const) {
  it(`Hai quầy Web cùng ghi: ${scenario}`, async () => {
    const f = setup();
    try {
      const initial = scenario === "còn một" ? 1 : 2;
      await stock(f, initial);
      const checkGate = collide(f.db);
      const same = scenario === "gửi lặp" || scenario === "đổi nội dung";
      const second = same
        ? f.a
        : { ...f.a, device_id: "web2", session_id: "session2" };
      const order = {
        id: uid(51),
        items: [{ variant_id: "v1", quantity: 1 }],
        method: "cash",
        received: 100000,
      };
      const result = await Promise.allSettled([
        webCheckout(f.db, f.a, order).then(json),
        webCheckout(f.db, second, {
          ...order,
          id: same ? order.id : uid(52),
          received: scenario === "đổi nội dung" ? 110000 : 100000,
        }).then(json),
      ]);
      checkGate();
      const success = result.flatMap((r) =>
        r.status === "fulfilled" ? [r.value] : [],
      );
      const failures = result.flatMap((r) =>
        r.status === "rejected" ? [r.reason] : [],
      );
      const sales = scenario === "đủ hàng" ? 2 : 1;
      if (scenario === "còn một" || scenario === "đổi nội dung") {
        expect(failures).toMatchObject([
          {
            status: 409,
            code:
              scenario === "còn một" ? "STOCK_CONFLICT" : "CHECKOUT_CONFLICT",
          },
        ]);
      } else expect(failures).toEqual([]);
      expect(new Set(success.map((r) => r.code)).size).toBe(sales);
      expect(count(f, "SELECT COUNT(*) n FROM documents WHERE type='HD'")).toBe(
        sales,
      );
      expect(count(f, "SELECT COUNT(*) n FROM payments")).toBe(sales);
      expect(
        count(f, "SELECT COUNT(*) n FROM stock_movements WHERE kind='sale'"),
      ).toBe(sales);
      expect(
        count(
          f,
          "SELECT quantity n FROM stock_balances WHERE store_id='s1' AND variant_id='v1'",
        ),
      ).toBe(initial - sales);
      expect(
        count(
          f,
          "SELECT COUNT(*) n FROM audit_logs WHERE action='INVOICE_SYNC'",
        ),
      ).toBe(sales);
    } finally {
      f.sqlite.close();
    }
  });
}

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
    const history = new URL(base);
    history.searchParams.set("customer_id", customers.rows[0].id);
    expect(
      (await json(await webInvoices(f.db, f.a, history))).rows,
    ).toMatchObject([{ id: uid(12) }]);
    expect(
      (
        await json(
          await webInvoices(f.db, f.a, new URL(base + "?search=phu+huynh")),
        )
      ).rows,
    ).toMatchObject([{ id: uid(12) }]);
    history.searchParams.set("reorder_id", uid(12));
    const reorder = await json(await webInvoices(f.db, f.a, history));
    expect(reorder.rows).toMatchObject([
      { id: "v1", quantity: 2, price: 100000 },
    ]);
    expect(reorder.rows[0]).not.toHaveProperty("cost");
    f.sqlite.exec("UPDATE product_variants SET active=0 WHERE id='v1'");
    await expect(webInvoices(f.db, f.a, history)).rejects.toMatchObject({
      status: 409,
    });
    f.sqlite.exec("UPDATE product_variants SET active=1 WHERE id='v1'");
    f.sqlite
      .prepare(
        "INSERT INTO customers(id,store_id,name,updated_at) VALUES(?,'s1','Phụ huynh An',?)",
      )
      .run(uid(994), stamp);
    history.searchParams.set("customer_id", uid(994));
    await expect(webInvoices(f.db, f.a, history)).rejects.toMatchObject({
      status: 404,
    });
    history.searchParams.delete("reorder_id");
    expect((await json(await webInvoices(f.db, f.a, history))).rows).toEqual(
      [],
    );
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
    const receipt = {
      id: uid(14),
      document_id: uid(12),
      amount: 100000,
      method: "cash",
    };
    const retry = await json(await webDebts(f.db, f.a, base, receipt));
    expect(retry).toMatchObject({
      ...receipt,
      remaining: 50000,
      repeated: true,
    });
    for (const change of [
      { amount: 50000 },
      { method: "bank" },
      { document_id: uid(999) },
      { id: original.id },
    ]) {
      await expect(
        webDebts(f.db, f.a, base, { ...receipt, ...change }),
      ).rejects.toMatchObject({ status: 409, code: "COLLECTION_CONFLICT" });
    }
    await expect(
      webDebts(f.db, { ...f.a, user_id: "u2" }, base, receipt),
    ).rejects.toMatchObject({ status: 409, code: "COLLECTION_CONFLICT" });
    // Phiếu thu nợ sau đó không được làm thay đổi biên nhận ban đầu.
    const replay = await json(await webCheckout(f.db, f.a, original));
    expect(replay).toMatchObject({ ...sale, repeated: true });
    expect(count(f, "SELECT COUNT(*) n FROM payments")).toBe(2);
    expect(
      count(f, "SELECT COUNT(*) n FROM audit_logs WHERE action='PAYMENT_SYNC'"),
    ).toBe(1);
    const left = await json(await webDebts(f.db, f.a, base));
    expect(left.rows[0].debt).toBe(50000);
    await webDebts(f.db, f.a, base, { ...receipt, id: uid(15), amount: 50000 });
    const settled = await json(await webDebts(f.db, f.a, base, receipt));
    expect(settled.remaining).toBe(0);
    // Hạn của hóa đơn đã tất toán không được làm khách bị báo quá hạn.
    const newDoc = uid(16);
    const customer = customers.rows[0].id;
    f.sqlite
      .prepare(
        `INSERT INTO documents(id,store_id,device_id,type,kind,code,issued_at,user_id,customer_id,subtotal,discount,total,school_year)
       VALUES(?,'s1','d1','HD','sale','HD-CN01-A2-20261215-008',?,'u1',?,50000,0,50000,'2026-2027')`,
      )
      .run(newDoc, stamp, customer);
    f.sqlite
      .prepare(
        "INSERT INTO receivable_entries VALUES(?,'s1',?,?,NULL,50000,'2099-01-01',?)",
      )
      .run(uid(17), customer, newDoc, stamp);
    expect((await json(await webDebts(f.db, f.a, base))).rows).toMatchObject([
      { id: customer, debt: 50000, due_date: "2099-01-01" },
    ]);
    expect(count(f, "SELECT COUNT(*) n FROM payments")).toBe(3);
    expect(
      count(f, "SELECT COUNT(*) n FROM audit_logs WHERE action='PAYMENT_SYNC'"),
    ).toBe(2);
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

it("Kho Web lưu nhật ký một lần và từ chối đổi số lượng khi gửi lại", async () => {
  const f = setup();
  try {
    await stock(f, 5);
    const body = {
      id: uid(710),
      kind: "adjustment",
      reason: "Kiểm kê",
      lines: [{ variant_id: "v1", quantity: -2 }],
    };
    expect(await json(await webStock(f.db, f.a, base, body))).toMatchObject({
      ok: true,
      id: body.id,
    });
    expect(await json(await webStock(f.db, f.a, base, body))).toMatchObject({
      ok: true,
      id: body.id,
      repeated: true,
    });
    for (const changed of [
      { reason: "khác" },
      { lines: [{ variant_id: "v1", quantity: -1 }] },
    ])
      await expect(
        webStock(f.db, f.a, base, { ...body, ...changed }),
      ).rejects.toMatchObject({ code: "STOCK_REQUEST_CONFLICT" });
    expect(
      count(
        f,
        "SELECT SUM(quantity) n FROM stock_movements WHERE variant_id='v1'",
      ),
    ).toBe(3);
    for (const action of ["STOCK_RECEIPT", "STOCK_ADJUST"])
      expect(
        count(f, `SELECT COUNT(*) n FROM audit_logs WHERE action='${action}'`),
      ).toBe(1);
  } finally {
    f.sqlite.close();
  }
});

it("Bốn quầy cùng mua một size, số hóa đơn riêng và khớp sổ kho", async () => {
  const f = setup();
  try {
    await stock(f, 4);
    const check = collide(f.db, 4);
    const results = await Promise.all(
      [1, 2, 3, 4].map((n) =>
        webCheckout(
          f.db,
          { ...f.a, device_id: "browser" + n, session_id: "sess" + n },
          {
            id: uid(81 + n),
            items: [{ variant_id: "v1", quantity: 1 }],
            method: "cash",
            received: 100000,
          },
        ).then(json),
      ),
    );
    check();
    expect(new Set(results.map((r) => r.code)).size).toBe(4);
    expect(
      count(
        f,
        "SELECT SUM(quantity) n FROM stock_movements WHERE variant_id='v1'",
      ),
    ).toBe(0);
    expect(count(f, "SELECT SUM(amount) n FROM payments")).toBe(400000);
  } finally {
    f.sqlite.close();
  }
});

it("Tìm công nợ trước giới hạn 200 khách, không dấu, đúng cửa hàng và hạn nợ", async () => {
  const f = setup();
  try {
    const add = f.sqlite.prepare(
      "INSERT INTO customers(id, store_id, name, phone, updated_at) VALUES(?, 's1', ?, ?, ?)",
    );
    const owe = f.sqlite.prepare(
      "INSERT INTO receivable_report_balances VALUES(?, ?, ?, ?, ?)",
    );
    for (let i = 0; i < 200; i++) {
      add.run("large" + i, "Khách " + i, "", stamp);
      owe.run("s1", "doc" + i, "large" + i, 90000, "2099-01-01");
    }
    add.run("small", "Đặng Thị Ánh [QA]*", "0981234567", stamp);
    owe.run("s1", "due", "small", 5000, "2020-01-01");
    owe.run("s1", "later", "small", 2000, "2099-01-01");
    owe.run("s2", "foreign", "small", 15000, "2020-01-01");
    const find = async (search: string, late = false) => {
      const url = new URL(base);
      url.searchParams.set("search", search);
      if (late) url.searchParams.set("late", "1");
      return json(await webDebts(f.db, f.a, url));
    };
    const first = await find("");
    expect(first.rows).toHaveLength(200);
    expect(first.has_more).toBe(true);
    const tail = await json(
      await webDebts(f.db, f.a, new URL(base + "?page=2")),
    );
    expect(tail.rows).toMatchObject([{ id: "small", debt: 7000 }]);
    expect(tail.has_more).toBe(false);
    for (const q of ["dang thi anh", "ĐẶNG", "[QA]*", "0981234", "*"]) {
      const result = await find(q);
      expect(result.rows).toMatchObject([{ id: "small", debt: 7000 }]);
      expect(result.has_more).toBe(false);
    }
    expect((await find("", true)).rows).toMatchObject([
      { id: "small", debt: 7000 },
    ]);
    expect((await find("%")).rows).toEqual([]);
  } finally {
    f.sqlite.close();
  }
});

it("Quét lấy đúng mã vạch trước SKU và không thay bằng hàng khác nếu đã ngừng bán", async () => {
  const f = setup();
  try {
    f.sqlite.exec(`UPDATE product_variants SET barcode='QA-212' WHERE id='v1';
   INSERT INTO product_variants(id,product_id,sku,barcode,size,color,unit,cost,price,updated_at)
   VALUES('v2','p1','QA-212','QA-213','L','Trắng','cái',1,2,'2026-12-25'),
    ('v3','p1','QA-2123',null,'XL','Trắng','cái',1,2,'2026-12-25');`);
    for (const list of [webStock, webSellProducts]) {
      const scan = async (term: string) =>
        (
          await json(
            await list(
              f.db,
              f.a,
              new URL(base + "?scan=1&search=" + encodeURIComponent(term)),
            ),
          )
        ).rows;
      expect(await scan("QA-212")).toMatchObject([{ id: "v1" }]);
      expect(await scan("QA-2123")).toMatchObject([{ id: "v3" }]);
      expect(await scan("QA-21")).toHaveLength(2);
      expect(await scan("ao")).toHaveLength(3);
      f.sqlite.exec("UPDATE product_variants SET active=0 WHERE id='v1'");
      expect(await scan("QA-212")).toEqual([]);
      f.sqlite.exec("UPDATE product_variants SET active=1 WHERE id='v1'");
    }
  } finally {
    f.sqlite.close();
  }
});

it("Chọn khách phân trang theo nhóm năm người, ưu tiên trùng chính xác số điện thoại", async () => {
  const f = setup();
  try {
    for (let i = 1; i <= 7; i++) {
      f.sqlite
        .prepare(
          "INSERT INTO customers(id,store_id,name,phone,updated_at) VALUES(?,'s1',?,?,?)",
        )
        .run(
          "c" + i,
          i === 7 ? "Đặng Thị Xuân" : "Đặng An",
          i === 7 ? "0900" : "0900" + i,
          stamp,
        );
    }
    const pick = async (params: string) =>
      json(
        await webCustomers(f.db, f.a, new URL(base + "?picker=1&" + params)),
      );
    const first = await pick("search=dang");
    expect(first.rows).toHaveLength(5);
    expect(first.has_more).toBe(true);
    const next = await pick("search=dang&page=2");
    expect(next.rows).toHaveLength(2);
    expect(next.has_more).toBe(false);
    expect(new Set([...first.rows, ...next.rows].map((r) => r.id)).size).toBe(
      7,
    );
    expect((await pick("search=0900")).rows[0].id).toBe("c7");
  } finally {
    f.sqlite.close();
  }
});

it("Tìm tên dài, dấu tổ hợp và ký tự đặc biệt như văn bản trong kho và tại quầy", async () => {
  const f = setup();
  try {
    const label = "Khăn quàng đỏ ĐỒNG PHỤC 100%_[QA]*";
    const update = f.sqlite.prepare("UPDATE products SET name=? WHERE id='p1'");
    for (const name of [label, label.normalize("NFD")]) {
      update.run(name);
      for (const list of [webStock, webSellProducts]) {
        const read = async (term: string) => {
          const url = new URL(base);
          url.searchParams.set("search", term);
          return (await json(await list(f.db, f.a, url))).rows;
        };
        expect(await read("khan quang do")).toMatchObject([{ id: "v1" }]);
        expect(await read("KHĂN QUÀNG ĐỎ")).toMatchObject([{ id: "v1" }]);
        expect(await read("quang do")).toMatchObject([{ id: "v1" }]);
        expect(await read("khan quang da")).toHaveLength(0);
        expect(await read("khan quang to")).toHaveLength(0);
        expect(await read("khăn quàng đỏ đồng phục 100%_[QA]*")).toHaveLength(
          1,
        );
        expect(await read("100%_[QA]?")).toHaveLength(0);
        expect(await read("ặ".repeat(100))).toHaveLength(0);
      }
    }
  } finally {
    f.sqlite.close();
  }
});

it("Tìm kho trên toàn bộ size, ưu tiên mã quét, lọc sắp hết trước phân trang", async () => {
  const f = setup();
  try {
    await stock(f, 10);
    const add = f.sqlite.prepare(
      "INSERT INTO product_variants(id,product_id,sku,barcode,size,color,unit,cost,price,updated_at) VALUES(?,'p1',?,?,?,'Trắng','cái',10,100,?)",
    );
    const put = f.sqlite.prepare(
      "INSERT INTO stock_movements(id,store_id,device_id,variant_id,quantity,kind,reason,user_id,created_at) VALUES(?,'s1','d1',?,10,'receipt','QA','u1',?)",
    );
    for (let i = 1; i <= 105; i++) {
      add.run(
        "sv" + i,
        "X-0088-" + i,
        i === 105 ? "0088" : null,
        String(i + 100),
        stamp,
      );
      if (i < 105) put.run("mv" + i, "sv" + i, stamp);
    }
    const read = async (query: string) =>
      json(await webStock(f.db, f.a, new URL(base + "?" + query)));
    const first = await read("search=trang");
    expect(first.rows).toHaveLength(100);
    expect(first.has_more).toBe(true);
    const last = await read("search=trang&page=2");
    expect(last.rows).toHaveLength(6);
    expect(last.has_more).toBe(false);
    expect(
      new Set([...first.rows, ...last.rows].map((row) => row.id)).size,
    ).toBe(106);
    expect((await read("low=1&search=ao")).rows).toMatchObject([
      { id: "sv105", store_quantity: 0 },
    ]);
    expect((await read("search=0088")).rows[0].id).toBe("sv105");
    const picked = await json(
      await webSellProducts(f.db, f.a, new URL(base + "?search=0088")),
    );
    expect(picked.rows[0].id).toBe("sv105");
    expect(picked.has_more).toBe(true);
    await expect(read("page=-1")).rejects.toMatchObject({ status: 400 });
  } finally {
    f.sqlite.close();
  }
});

it("Hóa đơn trùng thời điểm, khách trùng tên và lọc ngày qua nhiều trang", async () => {
  const f = setup();
  try {
    const add = f.sqlite.prepare(
      "INSERT INTO customers(id,store_id,name,phone,updated_at) VALUES(?,'s1','Đặng Ánh',?,?)",
    );
    const invoice = f.sqlite.prepare(
      "INSERT INTO documents(id,store_id,device_id,type,kind,code,issued_at,user_id,subtotal,discount,total,school_year,customer_id) VALUES(?,'s1','d1','HD','sale',?,?,'u1',100000,0,100000,'2026-2027',?)",
    );
    for (let i = 1; i <= 101; i++) {
      add.run("c" + i, "090" + i, stamp);
      invoice.run(
        uid(i),
        "HD-CN01-A2-20261115-" + String(i).padStart(3, "0"),
        stamp,
        "c" + i,
      );
    }
    for (const list of [webCustomers, webInvoices]) {
      const read = async (page: number) =>
        json(
          await list(
            f.db,
            f.a,
            new URL(base + "?search=dang+anh&day=2026-11-15&page=" + page),
          ),
        );
      const first = await read(1);
      const tail = await read(2);
      expect(first.rows).toHaveLength(100);
      expect(first.has_more).toBe(true);
      expect(tail.rows).toHaveLength(1);
      expect(tail.has_more).toBe(false);
      expect(
        new Set([...first.rows, ...tail.rows].map((row) => row.id)).size,
      ).toBe(101);
    }
    await expect(
      webInvoices(f.db, f.a, new URL(base + "?day=2026-02-31")),
    ).rejects.toMatchObject({ status: 400 });
  } finally {
    f.sqlite.close();
  }
});

it("Gửi lại hồ sơ khách trả về đúng mã đã lưu, từ chối đổi người, nội dung hoặc loại thao tác", async () => {
  const f = setup();
  try {
    const req = { request_id: uid(221), name: "Phụ huynh Đào", phone: "0907" };
    const save = async (data: Record<string, unknown>, who = f.a) =>
      json(await webCustomers(f.db, who, base, data));
    const first = await save(req);
    expect(first.request_id).toBe(req.request_id);
    expect(await save(req)).toMatchObject({ id: first.id, repeated: true });
    const listed = await json(await webCustomers(f.db, f.a, base));
    const base_lww = listed.rows.find(
      (r: { id: string }) => r.id === first.id,
    ).lww_key;
    expect(base_lww).toBeTruthy();
    const edit = {
      ...req,
      request_id: uid(222),
      id: first.id,
      phone: "0908",
      base_lww,
    };
    await save(edit);
    await expect(
      save({ ...edit, request_id: uid(223), phone: "2222" }),
    ).rejects.toMatchObject({ code: "STALE_EDIT" });
    expect(await save(req)).toMatchObject({ id: first.id, repeated: true });
    expect(await save(edit)).toMatchObject({ id: first.id, repeated: true });
    expect(
      count(f, "SELECT COUNT(*) n FROM customers WHERE phone='0908'"),
    ).toBe(1);
    expect(
      count(f, "SELECT COUNT(*) n FROM customers WHERE phone='0907'"),
    ).toBe(0);
    for (const different of [
      { ...req, phone: "0909" },
      { ...req, id: first.id },
    ]) {
      await expect(save(different)).rejects.toMatchObject({
        status: 409,
        code: "IDEMPOTENCY_CONFLICT",
      });
    }
    await expect(save(req, { ...f.a, user_id: "u2" })).rejects.toMatchObject({
      status: 409,
    });
    await expect(
      save(req, { ...f.a, device_id: "another" }),
    ).rejects.toMatchObject({ status: 409 });
  } finally {
    f.sqlite.close();
  }
});
