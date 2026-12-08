import type { Actor } from "./auth";
import { ApiError, checkPermission, text } from "./security";
import { payrollPeriod, payrollPush } from "./payroll";
import { counterActor, requireWeb } from "./web_ops";
import { auditStatement } from "./audit";
export async function webPayroll(db: D1Database, actor: Actor, url: URL) {
  checkPermission(actor.role, "payroll", actor.issued_role);
  if (actor.session_kind === "sync")
    throw new ApiError(403, "Phiên nền không được đọc lương.");
  const employee = url.searchParams.get("employee_id");
  if (!employee) {
    const cursor = url.searchParams.get("cursor") ?? "";
    if (cursor.length > 200) throw new ApiError(400, "Cursor không hợp lệ.");
    const result = await db
      .prepare(
        "SELECT u.id,u.display_name,a.active FROM employee_store_assignments a JOIN users u ON u.id=a.user_id WHERE a.store_id=? AND u.id>? ORDER BY u.id LIMIT 201",
      )
      .bind(actor.store_id, cursor)
      .all<Record<string, unknown>>();
    const rows = result.results.slice(0, 200);
    return Response.json({
      employees: rows,
      cursor: rows.at(-1)?.id ?? cursor,
      has_more: result.results.length > 200,
    });
  }
  text(employee, "Nhân viên", 200);
  const period = payrollPeriod(url.searchParams.get("month"));
  const membership = await db
    .prepare(
      "SELECT 1 FROM employee_store_assignments WHERE store_id=? AND user_id=?",
    )
    .bind(actor.store_id, employee)
    .first();
  if (!membership) throw new ApiError(403, "Nhân viên không thuộc cửa hàng.");
  const after = url.searchParams.get("cursor") ?? "";
  if (after.length > 200) throw new ApiError(400, "Cursor không hợp lệ.");
  const results = await db.batch<Record<string, unknown>>([
    db
      .prepare(
        "SELECT p.*,v.reason void_reason,EXISTS(SELECT 1 FROM payroll_reconciliations r WHERE r.store_id=p.store_id AND r.run_id=p.id) needs_reconcile FROM payroll_runs p LEFT JOIN payroll_voids v ON v.store_id=p.store_id AND v.run_id=p.id WHERE p.store_id=? AND p.employee_id=? AND p.period_start=? AND p.id>? ORDER BY p.id LIMIT 21",
      )
      .bind(actor.store_id, employee, period.start, after),
    await auditStatement(
      db,
      actor,
      "PAYROLL_HISTORY_VIEW",
      employee,
      "Xem lịch sử lương online",
      {
        employee_id: employee,
        period_start: period.start,
        period_end: period.end,
      },
    ),
    db
      .prepare(
        "SELECT id,effective_month,config_json FROM compensation_versions WHERE store_id=? AND employee_id=? AND effective_month<=? ORDER BY effective_month DESC,revision DESC LIMIT 1",
      )
      .bind(actor.store_id, employee, period.month),
  ]);
  const rows = results[0].results.slice(0, 20);
  const rule = results[2].results[0];
  return Response.json({
    rows,
    cursor: rows.at(-1)?.id ?? after,
    has_more: results[0].results.length > 20,
    store_id: actor.store_id,
    // Cấu hình đang áp dụng cho kỳ; previous_id chỉ có khi chính kỳ này đã có bản cấu hình.
    rule: rule
      ? {
          effective_month: rule.effective_month,
          config: JSON.parse(String(rule.config_json)),
          previous_id: rule.effective_month === period.month ? rule.id : null,
        }
      : null,
  });
}

/**
 * Cấu hình, chốt và hủy chốt lương trên Web. Dựng đúng yêu cầu lương như máy
 * native rồi đi qua `payrollPush` nên mọi kiểm tra, khóa kỳ và nhật ký giữ nguyên.
 */
export async function webPayrollCommand(
  db: D1Database,
  webActor: Actor,
  body: Record<string, unknown>,
) {
  checkPermission(webActor.role, "payroll", webActor.issued_role);
  if (webActor.session_kind === "sync")
    throw new ApiError(403, "Phiên nền không được ghi lương.");
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  const { action, id, ...payload } = body;
  if (action !== "rule" && action !== "issue" && action !== "void")
    throw new ApiError(400, "Yêu cầu lương không hợp lệ.");
  const commandId = text(id, "Mã yêu cầu", 64);
  let outcome = await db
    .prepare(
      "SELECT status,message FROM payroll_results WHERE id=? AND store_id=? AND user_id=?",
    )
    .bind(commandId, actor.store_id, actor.user_id)
    .first<{ status: string; message: string }>();
  if (!outcome) {
    const response = await payrollPush(db, actor, {
      mutations: [
        {
          id: commandId,
          records: [
            {
              table: "payroll_commands",
              row: {
                id: commandId,
                store_id: actor.store_id,
                device_id: actor.device_id,
                user_id: actor.user_id,
                kind: action,
                payload_json: JSON.stringify(payload),
                created_at: new Date().toISOString(),
              },
            },
          ],
        },
      ],
    });
    outcome = (
      (await response.json()) as {
        outcomes: { status: string; message: string }[];
      }
    ).outcomes[0];
  }
  if (outcome.status !== "accepted") throw new ApiError(409, outcome.message);
  return Response.json({ ok: true }, { status: 201 });
}
