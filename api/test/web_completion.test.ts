import { expect, it } from "vitest";
import type { Actor } from "../src/auth";
import type { Role } from "../src/security";
import { webCatalog } from "../src/web_catalog";
import { webDebts } from "../src/web_debts";
import {
  webCheckout,
  webCustomers,
  webInvoices,
  webStock,
} from "../src/web_ops";
import { webTailoring } from "../src/web_orders";
import { webPricing } from "../src/web_pricing";
import { webSchools } from "../src/web_schools";
import { webStore } from "../src/web_store";
import { actor, fixture } from "./report_fixtures";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const at = (query: string) => new URL(`${base}?${query}`);
const json = async (r: Response) => (await r.json()) as Record<string, any>;

function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}'),('a2','s1','u2','cashier',1,'${stamp}');
    UPDATE products SET lww_key='${stamp}|d1|p1' WHERE id='p1';
    UPDATE product_variants SET lww_key='${stamp}|d1|k1' WHERE id='v1';
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES('v1','${stamp}|d1|k1',100000,50000);`,
  );
  const person = (user_id: string, role: Role): Actor => ({
    ...actor,
    user_id,
    role,
    issued_role: role,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  });
  // Đếm lượt gọi D1 để phiếu dài không vượt gói miễn phí.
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
  return {
    ...f,
    db,
    owner: person("u1", "owner"),
    cashier: person("u2", "cashier"),
    one: (sql: string) =>
      f.sqlite.prepare(sql).get() as Record<string, any> | undefined,
    all: (sql: string) => f.sqlite.prepare(sql).all() as Record<string, any>[],
    async within<T>(run: () => Promise<T>) {
      calls = 0;
      const result = await run();
      expect(calls).toBeLessThanOrEqual(40);
      return result;
    },
  };
}
type Setup = ReturnType<typeof setup>;
const receive = (f: Setup, n: number, quantity: number) =>
  webStock(f.db, f.owner, base, {
    id: uid(n),
    kind: "receipt",
    reason: "Nhập đầu kỳ",
    lines: [{ variant_id: "v1", quantity }],
  });

it("Khách đại lý dùng được bảng giá đại lý, chỉ người quản lý danh mục đổi loại khách", async () => {
  const f = setup();
  try {
    await receive(f, 1, 20);
    const customer = (body: Record<string, unknown>, who = f.owner) =>
      webCustomers(f.db, who, base, body).then(json);
    await webPricing(f.db, f.owner, base, {
      id: uid(2),
      rule_id: "dl",
      kind: "price_list",
      name: "Giá đại lý",
      config: { customer_kind: "dealer", prices: { v1: 80000 } },
    });
    const parent = await customer({
      request_id: uid(3),
      name: "Cửa hàng Bình Minh",
      phone: "0900000001",
    });
    const quote = () =>
      webCheckout(f.db, f.owner, {
        id: uid(4),
        items: [{ variant_id: "v1", quantity: 2 }],
        customer_id: parent.id,
        price_list_id: "dl",
        received: 0,
        quote: true,
      }).then(json);
    await expect(quote()).rejects.toMatchObject({ code: "RULE_CONDITION" });
    const opened = f.one("SELECT lww_key FROM customers")!.lww_key;
    const dealer = {
      request_id: uid(5),
      id: parent.id,
      name: "Cửa hàng Bình Minh",
      phone: "0900000001",
      kind: "dealer",
      base_lww: opened,
    };
    await expect(customer(dealer, f.cashier)).rejects.toMatchObject({
      status: 403,
    });
    await customer(dealer);
    expect(await customer(dealer)).toMatchObject({ repeated: true });
    await expect(customer({ ...dealer, kind: "parent" })).rejects.toMatchObject(
      { code: "IDEMPOTENCY_CONFLICT" },
    );
    expect((await quote()).quote.total).toBe(160000);
    // Thu ngân sửa số điện thoại thì vẫn giữ loại khách.
    await customer(
      { request_id: uid(6), id: parent.id, name: "Bình Minh", phone: "0901" },
      f.cashier,
    );
    expect(f.one("SELECT name,kind FROM customers")).toMatchObject({
      name: "Bình Minh",
      kind: "dealer",
    });
    await expect(
      customer({ request_id: uid(7), name: "Mới", kind: "dealer" }, f.cashier),
    ).rejects.toMatchObject({ status: 403 });
    await customer({ request_id: uid(8), name: "Chị Hoa", phone: "0902" });
    const list = async (query: string) =>
      (await json(await webCustomers(f.db, f.owner, at(query)))).rows.map(
        (r: { name: string }) => r.name,
      );
    expect(await list("dealers=1")).toEqual(["Bình Minh"]);
    expect(await list("")).toHaveLength(2);
    // Trường học và phụ huynh của học sinh giữ nguyên loại khách.
    const school = (body: Record<string, unknown>) =>
      webSchools(f.db, f.owner, base, body);
    await school({
      id: uid(9),
      action: "save_school",
      school_id: "sc1",
      name: "Hoa Mai",
      level: "Tiểu học",
    });
    await school({
      id: uid(10),
      action: "save_class",
      class_id: "cl1",
      school_id: "sc1",
      name: "1A",
      year: "2026–2027",
    });
    await school({
      id: uid(11),
      action: "save_student",
      student_id: "st1",
      class_id: "cl1",
      code: "HS1",
      name: "Bé An",
      parent_name: "Mẹ An",
    });
    for (const [i, table] of ["schools", "students"].entries()) {
      await expect(
        customer({
          request_id: uid(12 + i),
          id: f.one(`SELECT customer_id FROM ${table}`)!.customer_id,
          name: "Đổi",
          kind: "dealer",
        }),
      ).rejects.toMatchObject({ code: "CUSTOMER_KIND" });
    }
  } finally {
    f.sqlite.close();
  }
});

it("Chuyển khoản không được vượt tổng hóa đơn, tiền mặt vẫn trả lại tiền thừa", async () => {
  const f = setup();
  try {
    await receive(f, 1, 5);
    const sell = (n: number, method: string) =>
      webCheckout(f.db, f.owner, {
        id: uid(n),
        items: [{ variant_id: "v1", quantity: 1 }],
        method,
        received: 150000,
      }).then(json);
    await expect(sell(2, "bank")).rejects.toMatchObject({
      status: 400,
      code: "BANK_OVERPAYMENT",
    });
    expect(await sell(3, "cash")).toMatchObject({
      paid: 100000,
      change: 50000,
    });
    expect(f.all("SELECT id FROM documents")).toHaveLength(1);
  } finally {
    f.sqlite.close();
  }
});

it("Thu gộp trừ hóa đơn cũ trước, có lịch sử từng lần và gửi lại không thu hai lần", async () => {
  const f = setup();
  try {
    await receive(f, 1, 200);
    const customer = await webCustomers(f.db, f.owner, base, {
      request_id: uid(2),
      name: "Trường Hoa Mai",
      phone: "0900000001",
    }).then(json);
    const sell = (n: number, quantity: number, received: number, to?: string) =>
      webCheckout(f.db, f.owner, {
        id: uid(n),
        items: [{ variant_id: "v1", quantity }],
        ...(to
          ? { customer_id: to }
          : { customer_name: "Người khác", phone: "0900000009" }),
        received,
      }).then(json);
    const first = await sell(10, 2, 50000, customer.id),
      second = await sell(11, 1, 0, customer.id),
      third = await sell(12, 3, 0, customer.id),
      other = await sell(13, 1, 0);
    const collect = (body: Record<string, unknown>, who = f.owner) =>
      f.within(() => webDebts(f.db, who, base, body).then(json));
    const unpaid = async () =>
      (
        await webDebts(f.db, f.owner, at(`customer_id=${customer.id}`)).then(
          json,
        )
      ).rows.map((r: Record<string, unknown>) => [r.id, r.outstanding]);
    expect(await unpaid()).toEqual([
      [first.document_id, 150000],
      [second.document_id, 100000],
      [third.document_id, 300000],
    ]);
    const body = {
      id: uid(20),
      customer_id: customer.id,
      amount: 300000,
      method: "bank",
      expected_debt: 550000,
    };
    await expect(
      collect({ ...body, expected_debt: 500000 }),
    ).rejects.toMatchObject({ code: "DEBT_CHANGED" });
    await expect(collect({ ...body, amount: 550001 })).rejects.toMatchObject({
      code: "BUSINESS_CONFLICT",
      message: "Số thu vượt số còn nợ (550.000 đ).",
    });
    // Đang xem số cũ thì báo công nợ đã đổi, dù số nhập đã vượt số còn nợ.
    await expect(
      collect({ ...body, amount: 600000, expected_debt: 600000 }),
    ).rejects.toMatchObject({ code: "DEBT_CHANGED" });
    const paid = await collect(body, f.cashier);
    expect(paid).toMatchObject({
      amount: 300000,
      remaining: 250000,
      repeated: false,
      customer_id: customer.id,
    });
    expect(
      paid.lines.map((l: Record<string, unknown>) => [
        l.document_id,
        l.code,
        l.amount,
        l.remaining,
      ]),
    ).toEqual([
      [first.document_id, first.code, 150000, 0],
      [second.document_id, second.code, 100000, 0],
      [third.document_id, third.code, 50000, 250000],
    ]);
    expect(await unpaid()).toEqual([[third.document_id, 250000]]);
    expect(await collect(body, f.cashier)).toMatchObject({
      repeated: true,
      amount: 300000,
    });
    for (const change of [
      { amount: 299999 },
      { method: "cash" },
      { customer_id: "khac" },
    ])
      await expect(
        collect({ ...body, ...change }, f.cashier),
      ).rejects.toMatchObject({ code: "COLLECTION_CONFLICT" });
    // Người khác không nhận nhầm khoản thu của thu ngân.
    await expect(collect(body)).rejects.toMatchObject({
      code: "COLLECTION_CONFLICT",
    });
    expect(
      f.one("SELECT COUNT(*) n,SUM(amount) total FROM payments"),
    ).toMatchObject({ n: 4, total: 350000 });
    const audit = f.all(
      "SELECT entity_type,entity_id,reason,changes_json FROM audit_logs WHERE action='PAYMENT_SYNC'",
    );
    expect(audit).toHaveLength(1);
    expect(audit[0]).toMatchObject({
      entity_type: "customer",
      entity_id: customer.id,
    });
    expect(JSON.parse(audit[0].changes_json).payments).toHaveLength(3);
    // Thu từng hóa đơn vẫn như cũ và trả về mã khoản thu để in phiếu.
    const one = {
      id: uid(21),
      document_id: third.document_id,
      amount: 100000,
      expected_debt: 250000,
    };
    await expect(
      collect({ ...one, expected_debt: 300000 }),
    ).rejects.toMatchObject({ code: "DEBT_CHANGED" });
    const single = await collect(one);
    expect(single).toMatchObject({ remaining: 150000, repeated: false });
    // Hóa đơn đã thu hết ở quầy khác cũng báo công nợ đã đổi.
    await expect(
      collect({
        id: uid(22),
        document_id: second.document_id,
        amount: 100000,
        expected_debt: 100000,
      }),
    ).rejects.toMatchObject({ code: "DEBT_CHANGED" });
    await expect(
      collect({
        id: uid(22),
        document_id: second.document_id,
        amount: 100000,
      }),
    ).rejects.toThrow("Hóa đơn này không còn nợ.");
    const history = await webDebts(
      f.db,
      f.owner,
      at(`document_id=${third.document_id}`),
    ).then(json);
    expect(history.document).toMatchObject({
      code: third.code,
      customer_name: "Trường Hoa Mai",
      outstanding: 150000,
      total: 300000,
    });
    expect(
      history.payments.map((p: Record<string, unknown>) => [
        p.amount,
        p.method,
        p.user_name,
        p.remaining,
      ]),
    ).toEqual([
      [50000, "bank", "Thu ngân", 250000],
      [100000, "cash", "Chủ", 150000],
    ]);
    expect(history.payments[1].id).toBe(single.lines[0].payment_id);
    const deposit = await webDebts(
      f.db,
      f.owner,
      at(`document_id=${first.document_id}`),
    ).then(json);
    expect(
      deposit.payments.map((p: Record<string, unknown>) => p.remaining),
    ).toEqual([150000, 0]);
    await expect(
      webDebts(f.db, f.owner, at("document_id=khong-co")),
    ).rejects.toMatchObject({ status: 404 });
    // Khoản nợ của khách khác không bị đụng tới.
    expect(
      f.one(
        `SELECT SUM(amount) n FROM receivable_ledger WHERE document_id='${other.document_id}'`,
      )!.n,
    ).toBe(100000);
    // Báo cáo ngày cộng đủ mọi khoản thu.
    const metrics = f
      .all("SELECT metrics_json FROM daily_reports")
      .map((r) => JSON.parse(r.metrics_json));
    expect(metrics.reduce((n, m) => n + Number(m.payment_in ?? 0), 0)).toBe(
      450000,
    );
  } finally {
    f.sqlite.close();
  }
});

it("Thu gộp dài nhất nằm trong một lô và báo rõ khi khoản thu trải quá nhiều hóa đơn", async () => {
  const f = setup();
  try {
    await receive(f, 1, 100);
    const customer = await webCustomers(f.db, f.owner, base, {
      request_id: uid(2),
      name: "Đại lý",
      phone: "0900000001",
    }).then(json);
    for (let i = 0; i < 50; i++)
      await webCheckout(f.db, f.owner, {
        id: uid(100 + i),
        items: [{ variant_id: "v1", quantity: 1 }],
        customer_id: customer.id,
        received: 0,
      });
    const collect = (n: number, amount: number) =>
      f.within(() =>
        webDebts(f.db, f.owner, base, {
          id: uid(n),
          customer_id: customer.id,
          amount,
        }).then(json),
      );
    await expect(collect(3, 5000000)).rejects.toMatchObject({
      code: "TOO_MANY_LINES",
    });
    const paid = await collect(4, 4800000);
    expect(paid.lines).toHaveLength(48);
    expect(paid.remaining).toBe(200000);
  } finally {
    f.sqlite.close();
  }
});

it("Đổi giá nhiều size một lần, một size đã đổi ở quầy khác thì không ghi gì", async () => {
  const f = setup();
  try {
    const variant = f.sqlite.prepare(
      "INSERT INTO product_variants(id,product_id,sku,size,color,unit,cost,price,updated_at,lww_key) VALUES(?,'p1',?,?,'Trắng','cái',50000,100000,?,?)",
    );
    for (let i = 0; i < 59; i++)
      variant.run(`x${i}`, `S${i}`, `${i + 1}`, stamp, `${stamp}|d1|x${i}`);
    const sizes = (
      await webCatalog(f.db, f.owner, at("product_id=p1")).then(json)
    ).rows as Record<string, any>[];
    expect(sizes).toHaveLength(60);
    expect(sizes.slice(0, 3).map((r) => r.size)).toEqual(["M", "1", "2"]);
    const save = (
      n: number,
      rows: Record<string, any>[],
      price: number,
      who = f.owner,
      reason = "Giá năm học mới",
    ) =>
      f.within(() =>
        webCatalog(f.db, who, base, {
          id: uid(n),
          reason,
          product_id: "p1",
          prices: rows.map((r) => ({
            id: r.id,
            price,
            cost: r.cost,
            base_lww: r.lww_key,
          })),
        }).then((r) => json(r as Response)),
      );
    await expect(
      save(1, sizes.slice(0, 2), 110000, f.cashier),
    ).rejects.toMatchObject({ status: 403 });
    expect(await save(2, sizes, 110000)).toMatchObject({ count: 60 });
    expect(await save(2, sizes, 110000)).toMatchObject({ repeated: true });
    await expect(save(2, sizes, 120000)).rejects.toMatchObject({
      code: "IDEMPOTENCY_CONFLICT",
    });
    expect(
      f.one(
        "SELECT COUNT(*) n,MIN(price) low,MAX(price) high,MIN(version) version,COUNT(DISTINCT cost) costs FROM product_variants",
      ),
    ).toMatchObject({ n: 60, low: 110000, high: 110000, version: 2, costs: 1 });
    expect(
      f.one(
        "SELECT COUNT(*) n FROM product_variants v JOIN variant_price_history h ON h.variant_id=v.id AND h.version=v.lww_key AND h.price=v.price",
      )!.n,
    ).toBe(60);
    // Biểu mẫu mở từ trước lần đổi giá: từ chối cả lô.
    await expect(save(3, sizes.slice(0, 5), 90000)).rejects.toMatchObject({
      code: "STALE_EDIT",
    });
    const fresh = (
      await webCatalog(f.db, f.owner, at("product_id=p1")).then(json)
    ).rows as Record<string, any>[];
    await expect(
      save(4, [fresh[0], { ...fresh[1], lww_key: sizes[1].lww_key }], 90000),
    ).rejects.toMatchObject({ code: "STALE_EDIT" });
    expect(f.one("SELECT MIN(price) low FROM product_variants")!.low).toBe(
      110000,
    );
    await save(5, fresh.slice(0, 1), 90000);
    expect(
      f.one("SELECT price FROM product_variants WHERE id='v1'")!.price,
    ).toBe(90000);
    expect(
      f.all("SELECT reason FROM audit_logs WHERE action='PRODUCT_WEB_SAVE'"),
    ).toHaveLength(2);
    await expect(
      webCatalog(f.db, f.owner, base, {
        id: uid(6),
        reason: "Sai",
        product_id: "p1",
        prices: [{ id: "khac", price: 1, cost: 1, base_lww: "x" }],
      }),
    ).rejects.toMatchObject({ status: 404 });
  } finally {
    f.sqlite.close();
  }
});

it("Nhập danh sách lớp trong một lần lưu, sai một dòng thì không ghi dòng nào", async () => {
  const f = setup();
  try {
    const post = (body: Record<string, unknown>, who = f.owner) =>
      f.within(() => webSchools(f.db, who, base, body).then(json));
    await post({
      id: uid(1),
      action: "save_school",
      school_id: "sc1",
      name: "Hoa Mai",
      level: "Tiểu học",
    });
    await post({
      id: uid(2),
      action: "save_class",
      class_id: "cl1",
      school_id: "sc1",
      name: "1A",
      year: "2026–2027",
    });
    const students = (from: number, n: number) =>
      Array.from({ length: n }, (_, i) => ({
        student_id: uid(1000 + from + i),
        code: `HS${from + i}`,
        name: `Học sinh ${from + i}`,
        parent_name: `Phụ huynh ${from + i}`,
        phone: "0900",
      }));
    const list = (n: number, rows: unknown[]) => ({
      id: uid(n),
      action: "import_students",
      class_id: "cl1",
      students: rows,
    });
    await expect(post(list(3, students(0, 51)))).rejects.toMatchObject({
      status: 400,
    });
    await expect(
      post(list(3, students(0, 2)), f.cashier),
    ).rejects.toMatchObject({ status: 403 });
    const body = list(4, students(0, 50));
    expect(await post(body)).toMatchObject({ ok: true, repeated: false });
    expect(await post(body)).toMatchObject({ repeated: true });
    expect(f.one("SELECT COUNT(*) n FROM students")!.n).toBe(50);
    // Lặp trong danh sách, trùng mã đã có, trùng học sinh đã có.
    const twice = students(60, 2);
    twice[1].code = twice[0].code;
    await expect(post(list(5, twice))).rejects.toThrow("bị lặp");
    await expect(
      post(
        list(6, [...students(70, 1), { ...students(80, 1)[0], code: "HS7" }]),
      ),
    ).rejects.toThrow("Mã học sinh đã được dùng: HS7.");
    await expect(
      post(list(7, [{ ...students(3, 1)[0], code: "MOI" }])),
    ).rejects.toMatchObject({ code: "STUDENT_CODE" });
    await expect(
      post({ ...list(8, students(90, 1)), class_id: "khac" }),
    ).rejects.toMatchObject({ status: 409 });
    expect(f.one("SELECT COUNT(*) n FROM students")!.n).toBe(50);
    const audit = f.all(
      "SELECT changes_json FROM audit_logs WHERE action='STUDENT_SAVE'",
    );
    expect(audit.map((r) => JSON.parse(r.changes_json).count)).toEqual([50]);
  } finally {
    f.sqlite.close();
  }
});

it("Thông tin in trên phiếu: chủ sửa, mọi người đọc, mức giảm của thu ngân có hiệu lực ngay", async () => {
  const f = setup();
  try {
    const read = (who = f.owner) => webStore(f.db, who, base).then(json);
    expect(await read(f.cashier)).toEqual({
      code: "NT-CN01",
      name: "CN01",
      address: "",
      phone: "",
      slip_note: "",
      cashier_discount_percent: 10,
      lww_key: null,
      can_edit: false,
    });
    const save = (body: Record<string, unknown>, who = f.owner) =>
      webStore(f.db, who, base, {
        id: uid(1),
        address: " 12 Trần Phú,\nQuận 5 ",
        phone: "0900 111 222",
        slip_note: "Đổi size trong 7 ngày.\n  Giữ phiếu khi đổi hàng.",
        cashier_discount_percent: 2.5,
        base_lww: null,
        ...body,
      }).then(json);
    await expect(save({}, f.cashier)).rejects.toMatchObject({ status: 403 });
    for (const percent of [-1, 101, 1.234, "5", null])
      await expect(
        save({ cashier_discount_percent: percent }),
      ).rejects.toMatchObject({ status: 400 });
    const saved = await save({});
    expect(saved).toMatchObject({
      address: "12 Trần Phú, Quận 5",
      slip_note: "Đổi size trong 7 ngày.\nGiữ phiếu khi đổi hàng.",
      cashier_discount_percent: 2.5,
      can_edit: true,
    });
    expect(await save({})).toMatchObject({ repeated: true });
    await expect(save({ phone: "1" })).rejects.toMatchObject({
      code: "IDEMPOTENCY_CONFLICT",
    });
    // Người thứ hai mở biểu mẫu trước lần lưu trên.
    await expect(save({ id: uid(2) })).rejects.toMatchObject({
      code: "STALE_EDIT",
    });
    await save({ id: uid(3), base_lww: saved.lww_key, phone: "0911" });
    expect((await read(f.cashier)).phone).toBe("0911");
    expect(
      f.all("SELECT id FROM audit_logs WHERE action='STORE_INFO_SAVE'"),
    ).toHaveLength(2);
    await receive(f, 4, 5);
    const sell = (manual_discount: number) =>
      webCheckout(f.db, f.cashier, {
        id: uid(5),
        items: [{ variant_id: "v1", quantity: 1 }],
        manual_discount,
        received: 0,
        quote: true,
      });
    await expect(sell(2501)).rejects.toThrow("tối đa 2,5%");
    await sell(2500);
  } finally {
    f.sqlite.close();
  }
});

it("Hồ sơ khách có cả đơn may, danh sách hóa đơn thì không", async () => {
  const f = setup();
  try {
    await receive(f, 1, 5);
    f.sqlite.exec(
      `INSERT INTO tailoring_rules(id,store_id,name,config_json,active,updated_at,lww_key) VALUES('r1','s1','Phụ thu chuẩn','{"base_fee":0,"rates":{},"options":{}}',1,'${stamp}','${stamp}|d1|r1');`,
    );
    const sold = await webCheckout(f.db, f.owner, {
      id: uid(2),
      items: [{ variant_id: "v1", quantity: 1 }],
      customer_name: "Chị Lan",
      phone: "0900000001",
      received: 100000,
    }).then(json);
    const customer = f.one("SELECT id FROM customers")!.id;
    await webTailoring(f.db, f.owner, base, {
      id: uid(3),
      rule_id: "r1",
      items: [{ variant_id: "v1", quantity: 1 }],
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
      customer_id: customer,
      received: 40000,
    });
    const types = async (query: string) =>
      (await webInvoices(f.db, f.owner, at(query)).then(json)).rows
        .map((r: Record<string, unknown>) => r.type)
        .sort();
    expect(await types(`customer_id=${customer}&all=1`)).toEqual(["HD", "MR"]);
    expect(await types(`customer_id=${customer}`)).toEqual(["HD"]);
    expect(await types("all=1")).toEqual(["HD"]);
    expect(sold.total).toBe(100000);
  } finally {
    f.sqlite.close();
  }
});
