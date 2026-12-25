import { validWorkDay } from "./attendance";
import type { Actor } from "./auth";
import { ApiError, checkPermission, text } from "./security";
import { counterActor, id, processed, requireWeb, submit } from "./web_ops";

/**
 * Chấm công trên Web. Mỗi lần chấm là một bản ghi chấm công mới (ngày công
 * 0 / 0,5 / 1, tính theo nửa ngày: 0, 1, 2); bản mới nhất của ngày là bản tính lương.
 */
export async function webAttendance(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  checkPermission(webActor.role, "attendance", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) {
    const entryId = id(body.id, "Mã chấm công");
    const employee = id(body.employee_id, "Nhân viên"),
      day = validWorkDay(body.day),
      units = body.units,
      reason = text(body.reason, "Lý do chấm công", 200);
    if (typeof units !== "number" || ![0, 1, 2].includes(units))
      throw new ApiError(400, "Công là 0 / 0,5 / 1 ngày.");
    // ID dùng chung giữa các nghiệp vụ. Chỉ xác nhận lần gửi lại đúng
    // nhân viên, người chấm, ngày công và lý do đã ghi tại quầy này.
    async function confirm(repeated: boolean) {
      const result = await db
        .prepare(
          `SELECT a.id FROM attendance_entries a
          WHERE a.store_id=? AND a.id=? AND a.device_id=? AND a.user_id=?
            AND a.employee_id=? AND a.work_day=? AND a.day_units=? AND a.reason=?
            AND NOT EXISTS (SELECT 1 FROM attendance_rejections r WHERE r.store_id=a.store_id AND r.id=a.id)`,
        )
        .bind(
          actor.store_id,
          entryId,
          actor.device_id,
          actor.user_id,
          employee,
          day,
          units,
          reason,
        )
        .first();
      if (!result)
        throw new ApiError(
          409,
          "Mã chấm công đã dùng hoặc bản chấm bị từ chối. Kiểm tra lại bảng công.",
          "IDEMPOTENCY_CONFLICT",
        );
      return Response.json(
        { ok: true, id: entryId, repeated },
        { status: repeated ? 200 : 201 },
      );
    }
    if (await processed(db, actor, entryId)) return confirm(true);
    const created = new Date().toISOString();
    if (day > new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10))
      throw new ApiError(400, "Không chấm công cho ngày tương lai.");
    const [member, locked] = await db.batch([
      db
        .prepare(
          "SELECT id FROM employee_store_assignments WHERE store_id=? AND user_id=?",
        )
        .bind(actor.store_id, employee),
      db
        .prepare(
          "SELECT p.id FROM payroll_locks p WHERE p.store_id=? AND p.employee_id=? AND p.period_start<=? AND p.period_end>? AND NOT EXISTS(SELECT 1 FROM payroll_lock_releases r WHERE r.store_id=p.store_id AND r.run_id=p.run_id) LIMIT 1",
        )
        .bind(actor.store_id, employee, day, day),
    ]);
    if (!member.results?.length)
      throw new ApiError(403, "Nhân viên không thuộc cửa hàng.");
    if (locked.results?.length)
      throw new ApiError(
        409,
        "Kỳ lương đã chốt; cần hủy chốt kỳ lương trước khi sửa công.",
        "PAYROLL_LOCKED",
      );
    const inserted = await submit(db, actor, entryId, [
      {
        table: "attendance_entries",
        row: {
          id: entryId,
          store_id: actor.store_id,
          device_id: actor.device_id,
          user_id: actor.user_id,
          employee_id: employee,
          work_day: day,
          day_units: units,
          reason,
          created_at: created,
          lww_key: `${created}|${actor.device_id}|${entryId}`,
        },
      },
    ]);
    return confirm(!inserted);
  }
  const from = validWorkDay(url.searchParams.get("from")),
    to = validWorkDay(url.searchParams.get("to"));
  if (from >= to || Date.parse(to) - Date.parse(from) > 62 * 86400000)
    throw new ApiError(
      400,
      "Khoảng ngày chấm công không hợp lệ (tối đa 2 tháng).",
    );
  const [entries, employees, rejections] = await db.batch([
    db
      .prepare(
        `WITH ranked AS (SELECT a.*,ROW_NUMBER() OVER(PARTITION BY a.employee_id,a.work_day ORDER BY a.lww_key DESC,a.id DESC) AS position
        FROM attendance_entries a WHERE a.store_id=? AND a.work_day>=? AND a.work_day<?
        AND NOT EXISTS(SELECT 1 FROM attendance_rejections r WHERE r.store_id=a.store_id AND r.id=a.id))
        SELECT a.id,a.employee_id,a.work_day,a.day_units,a.reason,a.created_at,u.display_name
        FROM ranked a JOIN users u ON u.id=a.employee_id WHERE a.position=1 ORDER BY a.work_day DESC,u.display_name`,
      )
      .bind(actor.store_id, from, to),
    db
      .prepare(
        "SELECT u.id,u.display_name,a.active FROM users u JOIN employee_store_assignments a ON a.user_id=u.id WHERE a.store_id=? ORDER BY u.display_name",
      )
      .bind(actor.store_id),
    db
      .prepare(
        "SELECT r.id,r.employee_id,r.work_day,r.reason,r.created_at,u.display_name FROM attendance_rejections r JOIN users u ON u.id=r.employee_id WHERE r.store_id=? AND r.work_day>=? AND r.work_day<? ORDER BY r.created_at DESC",
      )
      .bind(actor.store_id, from, to),
  ]);
  return Response.json({
    rows: entries.results,
    employees: employees.results,
    rejections: rejections.results,
  });
}
