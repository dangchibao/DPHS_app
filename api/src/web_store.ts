import { auditStatement } from "./audit";
import type { Actor } from "./auth";
import { ApiError, checkPermission, rolePermissions, sha256 } from "./security";
import {
  counterActor,
  id,
  processed,
  requireWeb,
  retryNumber,
} from "./web_ops";

/** Phần giảm tay tối đa của thu ngân khi chủ chưa cấu hình (xem sales.ts). */
const defaultDiscount = 10;

function line(value: unknown, field: string, max: number, breaks = false) {
  const clean = String(value ?? "")
    .replace(/\r\n?/g, "\n")
    .split("\n")
    .map((part) => part.trim())
    .join(breaks ? "\n" : " ")
    .trim();
  if (clean.length > max)
    throw new ApiError(400, `${field} dài quá ${max} ký tự.`);
  return clean;
}

/**
 * Địa chỉ, điện thoại và lời nhắn in trên phiếu, cùng mức giảm tay của thu
 * ngân. Ai đăng nhập Web cũng đọc được để in; chỉ chủ cửa hàng sửa.
 */
export async function webStore(
  db: D1Database,
  webActor: Actor,
  _url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  return body
    ? retryNumber(null, () => save(db, actor, webActor.device_id, body))
    : Response.json(await read(db, actor));
}

async function read(db: D1Database, actor: Actor) {
  const [store, settings] = await db.batch<Record<string, string>>([
    db.prepare("SELECT code,name FROM stores WHERE id=?").bind(actor.store_id),
    db
      .prepare("SELECT key,value FROM store_settings WHERE store_id=?")
      .bind(actor.store_id),
  ]);
  const saved = new Map(settings.results.map((r) => [r.key, r.value])),
    percent = Number(saved.get("cashier_discount_percent") ?? defaultDiscount);
  return {
    code: store.results[0]?.code ?? "",
    name: store.results[0]?.name ?? "",
    address: saved.get("store_address") ?? "",
    phone: saved.get("store_phone") ?? "",
    slip_note: saved.get("slip_note") ?? "",
    cashier_discount_percent: Number.isFinite(percent)
      ? percent
      : defaultDiscount,
    lww_key: saved.get("info_version") ?? null,
    can_edit:
      rolePermissions[actor.role].includes("configure") &&
      rolePermissions[actor.issued_role ?? actor.role].includes("configure"),
  };
}

async function save(
  db: D1Database,
  actor: Actor,
  browserId: string,
  body: Record<string, unknown>,
) {
  checkPermission(actor.role, "configure", actor.issued_role);
  const requestId = id(body.id, "Mã giao dịch"),
    percent = body.cashier_discount_percent,
    opened = body.base_lww ?? null;
  if (
    typeof percent !== "number" ||
    percent < 0 ||
    percent > 100 ||
    Math.abs(percent * 100 - Math.round(percent * 100)) > 1e-6
  )
    throw new ApiError(400, "Mức giảm của thu ngân từ 0 đến 100%.");
  if (opened !== null && typeof opened !== "string")
    throw new ApiError(400, "Thiếu phiên bản dữ liệu khi mở biểu mẫu.");
  const values: Record<string, string> = {
    store_address: line(body.address, "Địa chỉ", 200),
    store_phone: line(body.phone, "Số điện thoại", 60),
    slip_note: line(body.slip_note, "Lời nhắn cuối phiếu", 300, true),
    cashier_discount_percent: String(Math.round(percent * 100) / 100),
  };
  const suffix = `|${actor.device_id}|${await sha256(
    JSON.stringify([
      "web-store",
      actor.store_id,
      browserId,
      actor.user_id,
      requestId,
      values,
    ]),
  )}`;
  async function replay() {
    const current = await read(db, actor);
    if (!current.lww_key?.endsWith(suffix))
      throw new ApiError(
        409,
        "Mã lưu đã dùng hoặc thông tin đã đổi. Tải lại để kiểm tra.",
        "IDEMPOTENCY_CONFLICT",
      );
    return Response.json({ ...current, repeated: true });
  }
  if (await processed(db, actor, requestId)) return replay();
  const before = await read(db, actor),
    previous = Date.parse(String(before.lww_key ?? "").split("|")[0]),
    now = new Date(
      Math.max(Date.now(), Number.isNaN(previous) ? 0 : previous + 1),
    ).toISOString();
  values.info_version = now + suffix;
  try {
    // Cùng cách chặn sửa đè như danh mục: phiên bản lúc mở biểu mẫu đã cũ thì
    // payload_hash là NULL và D1 hủy trọn lô.
    await db.batch([
      db
        .prepare(
          `INSERT INTO processed_mutations (store_id,id,device_id,payload_hash,received_at)
          VALUES (?1,?2,?3,CASE WHEN (SELECT value FROM store_settings WHERE store_id=?1 AND key='info_version') IS ?4 THEN ?5 END,?6)`,
        )
        .bind(
          actor.store_id,
          requestId,
          actor.device_id,
          opened,
          suffix.slice(-64),
          now,
        ),
      ...Object.entries(values).map(([key, value]) =>
        db
          .prepare(
            "INSERT INTO store_settings(store_id,key,value) VALUES(?,?,?) ON CONFLICT(store_id,key) DO UPDATE SET value=excluded.value",
          )
          .bind(actor.store_id, key, value),
      ),
      await auditStatement(
        db,
        actor,
        "STORE_INFO_SAVE",
        actor.store_id,
        "Cập nhật thông tin cửa hàng trên Web",
        {
          address: values.store_address,
          phone: values.store_phone,
          slip_note: values.slip_note,
          cashier_discount_percent: values.cashier_discount_percent,
          previous_discount_percent: String(before.cashier_discount_percent),
        },
      ),
    ]);
  } catch (error) {
    if (await processed(db, actor, requestId)) return replay();
    if (
      /NOT NULL constraint failed: processed_mutations\.payload_hash/.test(
        String(error),
      )
    )
      throw new ApiError(
        409,
        "Thông tin cửa hàng vừa được sửa ở nơi khác. Đóng và mở lại trước khi sửa.",
        "STALE_EDIT",
      );
    throw error;
  }
  return Response.json(await read(db, actor), { status: 201 });
}
