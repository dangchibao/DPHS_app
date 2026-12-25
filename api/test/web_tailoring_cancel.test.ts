import { expect, it } from "vitest";
import type { Actor } from "../src/auth";
import { reportDetails } from "../src/reports";
import { shareCredit } from "../src/returns_pricing";
import type { Role } from "../src/security";
import { push, type SyncRecord } from "../src/sync";
import { webDebts } from "../src/web_debts";
import { counterActor, webInvoices, webStock } from "../src/web_ops";
import { webTailoring } from "../src/web_orders";
import { webReturns } from "../src/web_returns";
import { webShift } from "../src/web_shift";
import { actor, fixture } from "./report_fixtures";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;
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

async function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO stores VALUES('s2','NT-CN02','CN02',1,'${stamp}');
    INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web'),('web2','s2','W2','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}'),('a2','s1','u2','cashier',1,'${stamp}'),('a3','s2','u1','owner',1,'${stamp}');
    INSERT INTO product_variants(id,product_id,sku,size,color,unit,cost,price,updated_at) VALUES('v2','p1','SKU-L','L','Trắng','cái',70000,150000,'${stamp}');
    UPDATE product_variants SET lww_key='${stamp}|d1|'||id;
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) SELECT id,lww_key,price,cost FROM product_variants;
    INSERT INTO tailoring_rules(id,store_id,name,config_json,active,updated_at,lww_key) VALUES('r1','s1','Phụ thu chuẩn','{"base_fee":0,"rates":{},"options":{}}',1,'${stamp}','${stamp}|d1|r1');`,
  );
  const person = (user_id: string, role: Role, store_id = "s1"): Actor => ({
    ...actor,
    user_id,
    role,
    issued_role: role,
    store_id,
    device_id: store_id === "s1" ? "web" : "web2",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  });
  const owner = person("u1", "owner"),
    call = (body: Record<string, unknown>, who = owner) =>
      webTailoring(f.db, who, base, body).then(json),
    read = (query: string) =>
      webTailoring(f.db, owner, new URL(`${base}?${query}`)).then(json),
    one = (sql: string) =>
      f.sqlite.prepare(sql).get() as Record<string, any> | undefined;
  await webStock(f.db, owner, base, {
    id: uid(900),
    kind: "receipt",
    reason: "Nhập đầu kỳ",
    lines: [
      { variant_id: "v1", quantity: 10 },
      { variant_id: "v2", quantity: 10 },
    ],
  });
  /** Đơn 2 áo M và 1 áo L: 350.000 đ, giá vốn 170.000 đ. */
  const order = (n: number, received: number) =>
    call({
      id: uid(n),
      rule_id: "r1",
      items: [
        { variant_id: "v1", quantity: 2 },
        { variant_id: "v2", quantity: 1 },
      ],
      measurements,
      options: [],
      due_date: "2099-01-01",
      customer_name: "Chị Hà",
      phone: "0977000111",
      received,
    });
  const cancel = (
    n: number,
    extra: Record<string, unknown> = {},
    who = owner,
  ) =>
    call(
      {
        action: "cancel",
        id: uid(n + 500),
        document_id: uid(n),
        refund: 0,
        method: "cash",
        reason: "Khách đổi ý",
        expected_paid: 0,
        ...extra,
      },
      who,
    );
  const advance = (n: number, next_status: number) =>
    call({
      action: "advance",
      id: uid(n * 100 + next_status),
      document_id: uid(n),
      next_status,
      reason: `Bước ${next_status}`,
    });
  const stock = () => [
    one("SELECT quantity FROM stock_balances WHERE variant_id='v1'")!.quantity,
    one("SELECT quantity FROM stock_balances WHERE variant_id='v2'")!.quantity,
  ];
  return {
    ...f,
    owner,
    person,
    call,
    read,
    one,
    order,
    cancel,
    advance,
    stock,
  };
}

/** Cộng dồn các ngày của bảng tổng hợp báo cáo. */
function totals(f: Awaited<ReturnType<typeof setup>>) {
  const sum: Record<string, number> = {};
  for (const row of f.sqlite
    .prepare("SELECT metrics_json FROM daily_reports")
    .all() as { metrics_json: string }[])
    for (const [key, value] of Object.entries(
      JSON.parse(row.metrics_json) as Record<string, string>,
    ))
      if (!key.includes("|")) sum[key] = (sum[key] ?? 0) + Number(value);
  return sum;
}

it("Hủy đơn may: trả một phần cọc, giữ phần còn lại, xóa nợ, không đụng tồn kho", async () => {
  const f = await setup();
  try {
    const made = await f.order(1, 200000);
    expect(made).toMatchObject({ total: 350000, paid: 200000, debt: 150000 });
    // Nhận đơn may không trừ kho hàng có sẵn.
    expect(f.stock()).toEqual([10, 10]);
    await f.advance(1, 1);
    const before = f.one(`SELECT * FROM documents WHERE id='${uid(1)}'`);
    const request = { refund: 80000, expected_paid: 200000 };
    const done = await f.cancel(1, request);
    expect(done).toEqual({
      id: uid(501),
      document_id: uid(1),
      code: expect.stringMatching(/^DT-CN01-WEB-\d{8}-001$/),
      cancelled: true,
      refund: 80000,
      kept: 120000,
      debt_cleared: 150000,
    });
    // Chứng từ gốc giữ nguyên, chỉ thêm phiếu mới.
    expect(f.one(`SELECT * FROM documents WHERE id='${uid(1)}'`)).toEqual(
      before,
    );
    expect(f.stock()).toEqual([10, 10]);
    expect(
      f.one(
        `SELECT COUNT(*) n,SUM(quantity) quantity,SUM(credit) credit FROM return_lines WHERE document_id='${uid(501)}'`,
      ),
    ).toEqual({ n: 2, quantity: 3, credit: 230000 });
    expect(
      f.one(
        `SELECT COALESCE(SUM(amount),0) debt FROM receivable_ledger WHERE document_id='${uid(1)}'`,
      ),
    ).toEqual({ debt: 0 });
    // Doanh thu còn đúng phần cọc giữ lại, giá vốn về 0 vì không giao hàng.
    expect(totals(f)).toMatchObject({
      revenue: 120000,
      cost: 0,
      quantity: 0,
      payment_in: 200000,
      payment_out: 80000,
      invoices: 1,
      returns: 1,
      tailoring: 1,
    });
    expect(
      f.one("SELECT SUM(net_amount) net FROM payroll_sales_source"),
    ).toEqual({ net: 120000 });
    const shift = await json(
      await webShift(f.db, f.owner, new URL(`${base}?all=1`)),
    );
    expect(
      shift.groups.map((g: any) => [g.source, g.direction, g.amount]).sort(),
    ).toEqual([
      ["deposit", "receive", 200000],
      ["return", "refund", 80000],
    ]);

    // Gửi lại đúng nội dung thì trả kết quả cũ, khác nội dung thì từ chối.
    expect(await f.cancel(1, request)).toEqual({ ...done, repeated: true });
    await expect(
      f.cancel(1, { ...request, refund: 90000 }),
    ).rejects.toMatchObject({ status: 409, code: "TAILORING_CONFLICT" });
    await expect(
      f.cancel(1, { ...request, id: uid(777) }),
    ).rejects.toMatchObject({ status: 409, code: "STALE_EDIT" });

    // Đơn đã hủy không chuyển bước, không thu nợ, không trả từng món.
    await expect(f.advance(1, 2)).rejects.toMatchObject({
      status: 409,
      code: "STALE_EDIT",
    });
    await expect(
      webDebts(f.db, f.owner, base, {
        id: uid(300),
        document_id: uid(1),
        amount: 1000,
      }),
    ).rejects.toMatchObject({ status: 409 });
    await expect(
      webReturns(f.db, f.owner, new URL(`${base}?id=${uid(1)}`)),
    ).rejects.toMatchObject({ status: 404 });
    expect((await json(await webDebts(f.db, f.owner, base))).rows).toEqual([]);
  } finally {
    f.sqlite.close();
  }
});

it("Đơn may đã hủy hiện đúng ở danh sách, chi tiết, hóa đơn và báo cáo", async () => {
  const f = await setup();
  try {
    await f.order(1, 200000);
    await f.order(2, 0);
    await f.advance(1, 1);
    const { code } = await f.cancel(1, {
      refund: 200000,
      method: "bank",
      expected_paid: 200000,
    });
    // Cả hai đơn đều đã qua ngày hẹn.
    f.sqlite.exec(
      "DROP TRIGGER IF EXISTS documents_no_update; UPDATE documents SET metadata_json=json_set(metadata_json,'$.tailoring.due_date','2020-01-01') WHERE type='MR'",
    );
    const ids = async (query: string) =>
      (await f.read(query)).rows.map((r: any) => [r.id, r.status, r.cancelled]);
    expect((await ids("")).sort()).toEqual([
      [uid(1), 1, 1],
      [uid(2), 0, 0],
    ]);
    expect(await ids("status=cancelled")).toEqual([[uid(1), 1, 1]]);
    expect(await ids("status=1")).toEqual([]);
    expect(await ids("status=0")).toEqual([[uid(2), 0, 0]]);
    expect(await ids("late=1")).toEqual([[uid(2), 0, 0]]);
    await expect(f.read("status=4")).rejects.toMatchObject({ status: 400 });

    const detail = await f.read(`id=${uid(1)}`);
    expect(detail.order.debt).toBe(0);
    expect(detail.cancellation).toMatchObject({
      document_id: uid(501),
      code,
      reason: "Khách đổi ý",
      user_name: "Chủ",
      refund: 200000,
      kept: 0,
      debt_cleared: 150000,
      method: "bank",
    });
    expect((await f.read(`id=${uid(2)}`)).cancellation).toBeNull();

    const invoices = await json(await webInvoices(f.db, f.owner, base));
    expect(invoices.rows).toMatchObject([
      { id: uid(501), original_type: "MR", void_original: 1, refund: 200000 },
    ]);
    const slip = await json(
      await webInvoices(f.db, f.owner, new URL(`${base}?id=${uid(501)}`)),
    );
    expect(slip.returned_lines.map((l: any) => [l.name, l.quantity])).toEqual([
      ["Áo", 2],
      ["Áo", 1],
    ]);
    const history = await json(
      await webReturns(f.db, f.owner, new URL(`${base}?history=1`)),
    );
    expect(history.rows).toMatchObject([
      { original_type: "MR", void_original: 1, reason: "Khách đổi ý" },
    ]);
    // Phiếu hủy không có hàng để trả tiếp.
    expect((await json(await webReturns(f.db, f.owner, base))).rows).toEqual(
      [],
    );

    const day = new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10);
    const report = await json(
      await reportDetails(
        f.db,
        f.owner,
        new URL(`${base}?kind=tailoring&from=${day}&to=${day}`),
      ),
    );
    expect(
      report.rows
        .map((r: any) => [r.id, r.status, r.cancelled])
        .sort((a: any, b: any) => (a[0] < b[0] ? -1 : 1)),
    ).toEqual([
      [uid(1), 1, 1],
      [uid(2), 0, 0],
    ]);
  } finally {
    f.sqlite.close();
  }
});

it("Hủy đơn chưa trả tiền, trả hết cọc hoặc giữ hết cọc đều khớp sổ", async () => {
  const f = await setup();
  try {
    await f.order(1, 0);
    expect(await f.cancel(1)).toMatchObject({
      refund: 0,
      kept: 0,
      debt_cleared: 350000,
    });
    expect(f.one("SELECT COUNT(*) n FROM payments")).toEqual({ n: 0 });
    expect(totals(f)).toMatchObject({ revenue: 0, cost: 0, quantity: 0 });

    await f.order(2, 350000);
    expect(
      await f.cancel(2, { refund: 350000, expected_paid: 350000 }),
    ).toMatchObject({ refund: 350000, kept: 0, debt_cleared: 0 });
    expect(totals(f)).toMatchObject({ revenue: 0, cost: 0 });

    await f.order(3, 100000);
    // Khách trả thêm trước khi hủy: số được trả lại tính trên toàn bộ đã thu.
    await webDebts(f.db, f.owner, base, {
      id: uid(300),
      document_id: uid(3),
      amount: 50000,
    });
    await expect(
      f.cancel(3, { refund: 0, expected_paid: 100000 }),
    ).rejects.toMatchObject({ status: 409, code: "STALE_EDIT" });
    await expect(
      f.cancel(3, { refund: 150001, expected_paid: 150000 }),
    ).rejects.toMatchObject({ status: 400 });
    expect(
      await f.cancel(3, { refund: 0, expected_paid: 150000 }),
    ).toMatchObject({ refund: 0, kept: 150000, debt_cleared: 200000 });
    expect(totals(f)).toMatchObject({ revenue: 150000, cost: 0, quantity: 0 });

    // Khách đã trả đủ nhưng cửa hàng giữ hết: phiếu 0 đ, không có khoản chi.
    await f.order(4, 350000);
    expect(
      await f.cancel(4, { refund: 0, expected_paid: 350000 }),
    ).toMatchObject({ refund: 0, kept: 350000, debt_cleared: 0 });
    expect(totals(f)).toMatchObject({ revenue: 500000, cost: 0, quantity: 0 });
    expect(
      f.one("SELECT COALESCE(SUM(amount),0) debt FROM receivable_ledger"),
    ).toEqual({ debt: 0 });
    expect(
      f.one(
        "SELECT SUM(CASE direction WHEN 'receive' THEN amount ELSE -amount END) net FROM payments",
      ),
    ).toEqual({ net: 500000 });
    expect(f.stock()).toEqual([10, 10]);
  } finally {
    f.sqlite.close();
  }
});

it("Chỉ chủ hoặc quản lý hủy đơn chưa giao, đúng cửa hàng và đủ thông tin", async () => {
  const f = await setup();
  try {
    await f.order(1, 100000);
    const request = { refund: 0, expected_paid: 100000 };
    for (const role of ["cashier", "warehouse"] as const)
      await expect(
        f.cancel(1, request, f.person("u2", role)),
      ).rejects.toMatchObject({ status: 403 });
    await expect(
      f.cancel(1, request, f.person("u1", "owner", "s2")),
    ).rejects.toMatchObject({ status: 404 });
    for (const wrong of [
      { reason: "  " },
      { refund: undefined },
      { refund: -1 },
      { refund: 1.5 },
      { method: "card" },
      { expected_paid: undefined },
    ])
      await expect(f.cancel(1, { ...request, ...wrong })).rejects.toMatchObject(
        { status: 400 },
      );
    expect(f.one("SELECT COUNT(*) n FROM documents WHERE type='DT'")).toEqual({
      n: 0,
    });
    for (const step of [1, 2, 3]) await f.advance(1, step);
    await expect(f.cancel(1, request)).rejects.toMatchObject({
      status: 409,
      code: "STALE_EDIT",
    });

    await f.order(2, 100000);
    expect(await f.cancel(2, request, f.person("u1", "manager"))).toMatchObject(
      { cancelled: true },
    );
  } finally {
    f.sqlite.close();
  }
});

it("Máy chủ tự kiểm phiếu hủy đơn may, không tin số tiền trong bản ghi gửi lên", async () => {
  const f = await setup();
  try {
    const { code } = await f.order(1, 200000);
    const counter = await counterActor(f.db, f.owner),
      now = new Date().toISOString(),
      day = new Date(Date.now() + 7 * 3600000)
        .toISOString()
        .slice(0, 10)
        .replaceAll("-", ""),
      order = f.one(`SELECT * FROM documents WHERE id='${uid(1)}'`)!,
      lines = f.sqlite
        .prepare("SELECT * FROM invoice_lines WHERE document_id=? ORDER BY id")
        .all(uid(1)) as Record<string, any>[];
    let next = 600;
    const send = async (
      change: {
        refund?: number;
        offset?: number;
        kept?: number;
        void?: boolean;
        skip?: number;
        event?: boolean;
        restock?: boolean;
      } = {},
      who: Actor = counter,
    ) => {
      const refund = change.refund ?? 80000,
        offset = change.offset ?? 150000,
        isVoid = change.void ?? true,
        kept = lines.slice(0, lines.length - (change.skip ?? 0)),
        shares = shareCredit(
          kept.map((l) => ({ id: l.id, net: l.quantity * l.unit_price })),
          refund + offset,
        ),
        id = uid(++next),
        own = { store_id: "s1", document_id: id },
        records: SyncRecord[] = [
          {
            table: "documents",
            row: {
              id,
              store_id: "s1",
              device_id: counter.device_id,
              type: "DT",
              kind: "return",
              code: `DT-CN01-WEB-${day}-001`,
              issued_at: now,
              user_id: "u1",
              customer_id: order.customer_id,
              original_id: uid(1),
              subtotal: refund,
              discount: 0,
              total: refund,
              school_year: order.school_year,
              metadata_json: JSON.stringify({
                original_code: code,
                reason: "Hủy",
                void_original: isVoid,
                replacements: [],
                returned_value: refund + offset,
                replacement_value: 0,
                debt_offset: offset,
                cash_due: -refund,
                refund,
                received: 0,
                new_debt: 0,
                total: refund,
                deposit_kept: change.kept ?? 350000 - refund - offset,
              }),
            },
          },
          ...kept.map((l) => ({
            table: "return_lines",
            row: {
              id: uid(++next),
              ...own,
              original_line_id: l.id,
              quantity: l.quantity,
              credit: shares.get(l.id)!,
              base_returned: 0,
            },
          })),
          ...(change.restock ? kept : []).map((l) => ({
            table: "stock_movements",
            row: {
              id: uid(++next),
              ...own,
              device_id: counter.device_id,
              variant_id: l.variant_id,
              quantity: l.quantity,
              kind: "return",
              reason: "Nhận lại",
              user_id: "u1",
              created_at: now,
            },
          })),
          {
            table: "payments",
            row: {
              id: uid(++next),
              ...own,
              device_id: counter.device_id,
              user_id: "u1",
              amount: refund,
              method: "cash",
              direction: "refund",
              created_at: now,
              note: "Hủy",
            },
          },
          {
            table: "receivable_adjustments",
            row: {
              id: uid(++next),
              store_id: "s1",
              customer_id: order.customer_id,
              document_id: uid(1),
              credit_document_id: id,
              amount: -offset,
              created_at: now,
            },
          },
        ];
      if (change.event ?? isVoid)
        records.push({
          table: "document_events",
          row: {
            id: uid(++next),
            store_id: "s1",
            document_id: uid(1),
            type: "CANCELLED",
            related_id: id,
            reason: "Hủy",
            user_id: "u1",
            created_at: now,
          },
        });
      return push(f.db, who, { mutations: [{ id: uid(++next), records }] });
    };
    const refused = { status: 400 };
    // Khai cọc giữ lại khác số thật.
    await expect(send({ kept: 0 })).rejects.toMatchObject(refused);
    // Xóa một phần nợ rồi để khách còn nợ đơn đã hủy.
    await expect(send({ refund: 80000, offset: 100000 })).rejects.toMatchObject(
      refused,
    );
    // Trả lại nhiều hơn số khách đã đưa.
    await expect(send({ refund: 200001 })).rejects.toMatchObject(refused);
    // Trả từng món, bỏ sót một dòng hoặc thiếu sự kiện hủy.
    await expect(send({ void: false })).rejects.toMatchObject(refused);
    await expect(
      send({ skip: 1, refund: 50000, kept: 0 }),
    ).rejects.toMatchObject(refused);
    await expect(send({ event: false })).rejects.toMatchObject(refused);
    // Cộng kho cho đồ may chưa từng trừ kho sẽ làm thừa tồn.
    await expect(send({ restock: true })).rejects.toMatchObject(refused);
    await expect(
      send({}, { ...counter, role: "cashier", issued_role: "cashier" }),
    ).rejects.toMatchObject({ status: 403 });
    expect(f.one("SELECT COUNT(*) n FROM documents WHERE type='DT'")).toEqual({
      n: 0,
    });
    // Cùng bộ bản ghi với số đúng thì được nhận.
    expect((await json(await send())).acknowledged).toHaveLength(1);
    expect(f.stock()).toEqual([10, 10]);
  } finally {
    f.sqlite.close();
  }
});

it("Chia tiền trừ cho từng dòng luôn khớp tổng và không vượt giá trị dòng", () => {
  const nets = [100001, 1, 0, 249998, 33333];
  const total = nets.reduce((a, b) => a + b, 0);
  const lines = nets.map((net, i) => ({ id: `l${i}`, net }));
  for (const credit of [0, 1, 2, 99999, 191666, total - 1, total]) {
    const shares = shareCredit(lines, credit);
    expect([...shares.values()].reduce((a, b) => a + b, 0)).toBe(credit);
    for (const line of lines) {
      expect(shares.get(line.id)).toBeGreaterThanOrEqual(0);
      expect(shares.get(line.id)).toBeLessThanOrEqual(line.net);
    }
    // Thứ tự dòng đọc ra khác nhau vẫn chia giống nhau.
    expect(shareCredit([...lines].reverse(), credit)).toEqual(shares);
  }
  expect(shareCredit([{ id: "a", net: 0 }], 0).get("a")).toBe(0);
  expect(() => shareCredit(lines, total + 1)).toThrow("vượt giá trị");
});
