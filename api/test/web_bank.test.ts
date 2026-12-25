import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webBank } from "../src/web_bank";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;
// PNG 1x1 hợp lệ (IHDR 1x1).
const png =
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYGD4DwABBAEAHjtwTQAAAABJRU5ErkJggg==";

it("Web cấu hình tài khoản và QR: chủ lưu, thu ngân xem, chặn dữ liệu sai, gửi lại không lặp", async () => {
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
    expect(await json(await webBank(f.db, a, base))).toEqual({
      configured: false,
    });
    const save = (n: number, extra: Record<string, unknown> = {}) =>
      webBank(f.db, a, base, {
        id: uid(n),
        bank_name: "Vietcombank",
        account_number: "0123456789",
        account_holder: "NGUYEN VAN A",
        qr_png: png,
        reason: "Đổi tài khoản nhận tiền",
        ...extra,
      }).then(json);
    expect(await save(1)).toMatchObject({ id: uid(1), ok: true });
    expect(await save(1)).toMatchObject({ id: uid(1), repeated: true });
    for (const change of [
      { account_number: "0987654321" },
      { qr_png: "" },
      { reason: "Thay đổi khác" },
    ]) {
      await expect(save(1, change)).rejects.toMatchObject({
        status: 409,
        code: "IDEMPOTENCY_CONFLICT",
      });
    }
    await save(2, { bank_name: "ACB", qr_png: "" });
    await expect(save(1)).rejects.toMatchObject({
      status: 409,
      code: "IDEMPOTENCY_CONFLICT",
    });
    const got = await json(await webBank(f.db, a, base));
    expect(got).toMatchObject({
      configured: true,
      bank_name: "ACB",
      account_number: "0123456789",
      qr_png: "",
    });
    const audits = f.sqlite
      .prepare(
        "SELECT COUNT(*) n FROM audit_logs WHERE action='BANK_ACCOUNT_SAVE'",
      )
      .get() as { n: number };
    expect(audits.n).toBe(2);
    await expect(save(3, { account_number: "12" })).rejects.toMatchObject({
      status: 400,
    });
    await expect(save(4, { qr_png: "AAAA" })).rejects.toMatchObject({
      status: 400,
    });
    await expect(save(5, { reason: "" })).rejects.toBeTruthy();
    // Thu ngân xem được để hiện QR nhưng không được sửa.
    const cashier = {
      ...a,
      role: "cashier" as const,
      issued_role: "cashier" as const,
    };
    expect((await json(await webBank(f.db, cashier, base))).bank_name).toBe(
      "ACB",
    );
    await expect(
      webBank(f.db, cashier, base, { id: uid(6), reason: "x" }),
    ).rejects.toMatchObject({ status: 403 });
  } finally {
    f.sqlite.close();
  }
});
