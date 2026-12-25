import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webDebts } from "../src/web_debts";
import { webCheckout, webStock } from "../src/web_ops";
import { webReturns } from "../src/web_returns";
import { webShift } from "../src/web_shift";
import type { Role } from "../src/security";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/shift");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}'),('a2','s1','u2','cashier',1,'${stamp}');
    UPDATE product_variants SET lww_key='${stamp}|d1|k1' WHERE id='v1';
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES('v1','${stamp}|d1|k1',100000,50000);`,
  );
  const person = (user_id: string, role: Role) => ({
    ...actor,
    user_id,
    role,
    issued_role: role,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  });
  return {
    ...f,
    owner: person("u1", "owner"),
    cashier: person("u2", "cashier"),
    person,
  };
}

it("Tiền trong ca tách tiền mặt, chuyển khoản, thu nợ, hoàn trả và theo người thu", async () => {
  const f = setup();
  try {
    await webStock(f.db, f.owner, base, {
      id: uid(1),
      kind: "receipt",
      reason: "Nhập",
      lines: [{ variant_id: "v1", quantity: 20 }],
    });
    const sell = (n: number, who: typeof f.owner, extra: object) =>
      webCheckout(f.db, who, {
        id: uid(n),
        items: [{ variant_id: "v1", quantity: 2 }],
        customer_name: "Cô Mai",
        phone: "0988111222",
        ...extra,
      }).then(json);
    await sell(2, f.cashier, { received: 200000, method: "cash" });
    await sell(3, f.owner, { received: 200000, method: "bank" });
    await sell(4, f.cashier, { received: 50000, method: "cash" });
    // Khoản thu sau thời điểm lập phiếu được tính là thu công nợ.
    await new Promise((resolve) => setTimeout(resolve, 5));
    await webDebts(f.db, f.cashier, base, {
      id: uid(5),
      document_id: uid(4),
      amount: 30000,
      method: "cash",
    });
    const detail = await json(
      await webReturns(f.db, f.owner, new URL(`${base}?id=${uid(3)}`)),
    );
    await webReturns(f.db, f.owner, base, {
      id: uid(6),
      original_id: uid(3),
      items: [{ line_id: detail.lines[0].id, quantity: 1 }],
      method: "cash",
      reason: "Khách trả",
    });

    const mine = await json(await webShift(f.db, f.cashier, base));
    expect(mine).toMatchObject({ all: false, can_view_all: false });
    const amount = (data: any, source: string, method: string) =>
      data.groups
        .filter((g: any) => g.source === source && g.method === method)
        .reduce(
          (total: number, g: any) =>
            total + (g.direction === "refund" ? -g.amount : g.amount),
          0,
        );
    expect(amount(mine, "sale", "cash")).toBe(250000);
    expect(amount(mine, "debt", "cash")).toBe(30000);
    expect(amount(mine, "sale", "bank")).toBe(0);
    expect(mine.sales).toEqual({ count: 2, total: 400000 });
    expect(mine.rows.every((r: any) => r.user_name === "Thu ngân")).toBe(true);
    await expect(
      webShift(f.db, f.cashier, new URL(`${base}?all=1`)),
    ).rejects.toMatchObject({ status: 403 });

    const all = await json(
      await webShift(f.db, f.owner, new URL(`${base}?all=1`)),
    );
    expect(all).toMatchObject({ all: true, can_view_all: true });
    expect(amount(all, "sale", "bank")).toBe(200000);
    expect(amount(all, "return", "cash")).toBe(-100000);
    expect(
      Object.fromEntries(
        all.staff.map((s: any) => [s.display_name, [s.cash, s.bank]]),
      ),
    ).toEqual({ Chủ: [-100000, 200000], "Thu ngân": [280000, 0] });
    expect(all.rows).toHaveLength(5);

    const before = await json(
      await webShift(f.db, f.owner, new URL(`${base}?all=1&day=2020-01-01`)),
    );
    expect(before).toMatchObject({
      groups: [],
      rows: [],
      sales: { count: 0, total: 0 },
    });
    for (const day of ["2026-02-30", "hôm nay", "2026-1-1"])
      await expect(
        webShift(
          f.db,
          f.owner,
          new URL(`${base}?day=${encodeURIComponent(day)}`),
        ),
      ).rejects.toMatchObject({ status: 400 });
    await expect(
      webShift(f.db, f.person("u1", "warehouse"), base),
    ).rejects.toMatchObject({ status: 403 });
  } finally {
    f.sqlite.close();
  }
});

it("Ngày trong ca tính theo giờ Việt Nam", async () => {
  const f = setup();
  try {
    const add = (id: string, at: string) =>
      f.sqlite.exec(
        `INSERT INTO documents(id,store_id,device_id,type,kind,code,issued_at,user_id,subtotal,discount,total,school_year,metadata_json) VALUES('${id}','s1','d1','HD','sale','HD-${id}','${at}','u1',1000,0,1000,'2026–2027','{}');
        INSERT INTO payments VALUES('p-${id}','s1','d1','${id}','u1',1000,'cash','receive','${at}','');`,
      );
    add("late", "2026-12-24T16:59:59.999Z");
    add("early", "2026-12-24T17:00:00.000Z");
    add("end", "2026-12-25T16:59:59.999Z");
    const day = async (value: string) =>
      (
        await json(
          await webShift(f.db, f.owner, new URL(`${base}?all=1&day=${value}`)),
        )
      ).rows.map((r: any) => r.document_id);
    expect(await day("2026-12-24")).toEqual(["late"]);
    expect(await day("2026-12-25")).toEqual(["end", "early"]);
  } finally {
    f.sqlite.close();
  }
});
