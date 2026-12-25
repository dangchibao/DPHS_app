import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webTailoringRules } from "../src/web_tailoring_rules";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

it("Web bảng phụ thu may: tạo, sửa lấy bản mới, chặn cấu hình sai, gửi lại không lặp", async () => {
  const f = fixture();
  try {
    f.sqlite.exec(
      `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
      INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}');`,
    );
    const a = {
      ...actor,
      device_id: "web",
      device_kind: "web" as const,
      session_kind: "interactive" as const,
    };
    const config = (fee: number) => ({
      base_fee: fee,
      rates: { chest: { threshold: 800, step: 10, amount: 5000 } },
      options: { gusset: { label: "Thêm đáp", amount: 20000 } },
    });
    const save = (n: number, extra: Record<string, unknown>) =>
      webTailoringRules(f.db, a, base, {
        id: uid(n),
        rule_id: "t1",
        name: "Phụ thu may chuẩn",
        config: config(50000),
        ...extra,
      }).then(json);
    await save(1, {});
    await save(1, {}); // gửi lại cùng mã
    await expect(save(1, { name: "Đổi nội dung" })).rejects.toMatchObject({
      status: 409,
      code: "IDEMPOTENCY_CONFLICT",
    });
    await save(2, { update: true, config: config(60000) });
    const list = await json(await webTailoringRules(f.db, a, base));
    expect(list.rows).toHaveLength(1);
    expect(list.rows[0].config.base_fee).toBe(60000);
    await expect(
      save(3, { config: { base_fee: 1, rates: {}, options: {}, extra: 1 } }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      save(4, {
        config: {
          base_fee: 1,
          rates: { neck: { threshold: 1, step: 1, amount: 1 } },
          options: {},
        },
      }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(save(5, { rule_id: "x", update: true })).rejects.toMatchObject(
      { status: 404 },
    );
    await expect(
      webTailoringRules(
        f.db,
        { ...a, role: "cashier", issued_role: "cashier" },
        base,
        { id: uid(6), rule_id: "t2", name: "Thu ngân", config: config(1) },
      ),
    ).rejects.toMatchObject({ status: 403 });
  } finally {
    f.sqlite.close();
  }
});
