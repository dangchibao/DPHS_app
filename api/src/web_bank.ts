import type { Actor } from "./auth";
import { auditStatement } from "./audit";
import { bankConfig } from "./bank_account";
import {
  ApiError,
  checkPermission,
  rolePermissions,
  text,
  type Permission,
} from "./security";
import type { SyncRecord } from "./sync";
import {
  counterActor,
  id,
  processed,
  requireWeb,
  submit,
  uuidv7,
} from "./web_ops";

/** Tài khoản và QR chuyển khoản của cửa hàng: thu ngân xem, chủ cấu hình. */
export async function webBank(
  db: D1Database,
  webActor: Actor,
  _url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) {
    checkPermission(actor.role, "configure", actor.issued_role);
    const requestId = id(body.id, "Mã giao dịch");
    if (await processed(db, actor, requestId))
      return Response.json({ ok: true, repeated: true });
    const reason = text(body.reason, "Lý do thay đổi", 200);
    const config = bankConfig({
      bank_name: String(body.bank_name ?? "").trim(),
      account_number: String(body.account_number ?? "").trim(),
      account_holder: String(body.account_holder ?? "").trim(),
      qr_png: String(body.qr_png ?? ""),
    });
    const existing = await db
      .prepare("SELECT updated_at FROM bank_accounts WHERE store_id=? AND id=?")
      .bind(actor.store_id, actor.store_id)
      .first<{ updated_at: string }>();
    const before = Date.parse(existing?.updated_at ?? "");
    const now = new Date(
      Math.max(Date.now(), Number.isFinite(before) ? before + 1 : 0),
    ).toISOString();
    const records: SyncRecord[] = [
      {
        table: "bank_accounts",
        row: {
          id: actor.store_id,
          store_id: actor.store_id,
          device_id: actor.device_id,
          user_id: actor.user_id,
          config_json: JSON.stringify(config),
          updated_at: now,
          lww_key: `${now}|${actor.device_id}|${uuidv7()}`,
        },
      },
    ];
    await submit(db, actor, requestId, records);
    await db.batch([
      await auditStatement(
        db,
        actor,
        "BANK_ACCOUNT_SAVE",
        actor.store_id,
        reason,
        {
          bank_name: config.bank_name,
          account_last_four: String(config.account_number).slice(-4),
          has_qr: String(config.qr_png).length > 0,
          via: "web",
        },
      ),
    ]);
    return Response.json({ ok: true }, { status: 201 });
  }
  const viewing: Permission[] = ["sell", "configure"];
  const allowed = viewing.some(
    (p) =>
      rolePermissions[actor.role].includes(p) &&
      rolePermissions[actor.issued_role ?? actor.role].includes(p),
  );
  if (!allowed) throw new ApiError(403, "Không có quyền xem tài khoản.");
  const row = await db
    .prepare(
      "SELECT config_json,updated_at FROM bank_accounts WHERE store_id=?",
    )
    .bind(actor.store_id)
    .first<{ config_json: string; updated_at: string }>();
  if (!row) return Response.json({ configured: false });
  return Response.json({
    configured: true,
    updated_at: row.updated_at,
    ...(JSON.parse(row.config_json) as Record<string, string>),
  });
}
