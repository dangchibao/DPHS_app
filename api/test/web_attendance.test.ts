import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webAttendance } from "../src/web_attendance";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

it("Web chấm công: ghi, sửa lại lấy bản mới nhất, chặn ngày tương lai, gửi lại không lặp", async () => {
  const f = fixture();
  try {
    f.sqlite.exec(
      `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
      INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}'),('a2','s1','u2','cashier',1,'${stamp}');`,
    );
    const a = {
      ...actor,
      device_id: "web",
      device_kind: "web" as const,
      session_kind: "interactive" as const,
    };
    const today = new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10);
    const tomorrow = new Date(Date.now() + 31 * 3600000)
      .toISOString()
      .slice(0, 10);
    const mark = (n: number, extra: Record<string, unknown> = {}) =>
      webAttendance(f.db, a, base, {
        id: uid(n),
        employee_id: "u2",
        day: today,
        units: 2,
        reason: "Đi làm cả ngày",
        ...extra,
      }).then(json);
    expect(await mark(1)).toMatchObject({
      ok: true,
      id: uid(1),
      repeated: false,
    });
    expect(await mark(1)).toMatchObject({
      ok: true,
      id: uid(1),
      repeated: true,
    });
    for (const changed of [
      { units: 1 },
      { reason: "Sửa công" },
      { employee_id: "u1" },
      { day: "2020-02-29" },
    ]) {
      await expect(mark(1, changed)).rejects.toMatchObject({
        status: 409,
        code: "IDEMPOTENCY_CONFLICT",
      });
    }
    await expect(
      webAttendance(f.db, { ...a, user_id: "u2" }, base, {
        id: uid(1),
        employee_id: "u2",
        day: today,
        units: 2,
        reason: "Đi làm cả ngày",
      }),
    ).rejects.toMatchObject({ status: 409, code: "IDEMPOTENCY_CONFLICT" });
    expect(
      (
        f.sqlite.prepare("SELECT COUNT(*) n FROM attendance_entries").get() as {
          n: number;
        }
      ).n,
    ).toBe(1);
    await expect(mark(2, { units: 3 })).rejects.toMatchObject({ status: 400 });
    await expect(mark(3, { day: tomorrow })).rejects.toMatchObject({
      status: 400,
    });
    await expect(mark(4, { employee_id: "nobody" })).rejects.toMatchObject({
      status: 403,
    });
    await new Promise((r) => setTimeout(r, 5));
    await mark(5, { units: 1, reason: "Về sớm, nửa ngày" });
    expect(await mark(1)).toMatchObject({ repeated: true });
    const month = today.slice(0, 8);
    const list = await json(
      await webAttendance(
        f.db,
        a,
        new URL(
          `${base}?from=${month}01&to=${new Date(Date.parse(`${month}01`) + 40 * 86400000).toISOString().slice(0, 10)}`,
        ),
      ),
    );
    expect(list.rows).toHaveLength(1);
    expect(list.rows[0]).toMatchObject({
      day_units: 1,
      display_name: "Thu ngân",
    });
    expect(list.employees.map((e: any) => e.id).sort()).toEqual(["u1", "u2"]);
  } finally {
    f.sqlite.close();
  }
});
