import type { Actor } from "./auth";
import {
  ApiError,
  checkPermission,
  rolePermissions,
  text,
  type Permission,
} from "./security";
import type { SyncRecord } from "./sync";
import { parseTailorConfig } from "./tailoring";
import { counterActor, id, catalogChange, requireWeb } from "./web_ops";

/** Thời điểm cập nhật luôn lớn hơn bản trước để LWW chọn đúng bản mới. */
function stamp(previous: unknown, current: unknown): string {
  const now = Date.now();
  const earlier = [previous, current]
    .map((v) => (typeof v === "string" ? Date.parse(v) : NaN))
    .filter(Number.isFinite);
  return new Date(Math.max(now, ...earlier.map((t) => t + 1))).toISOString();
}

/** Bảng phụ thu may: xem, tạo, sửa, ngừng dùng (quyền danh mục). */
export async function webTailoringRules(
  db: D1Database,
  webActor: Actor,
  _url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) {
    checkPermission(actor.role, "catalog", actor.issued_role);
    const ruleId = id(body.rule_id, "Bảng phụ thu");
    const change = await catalogChange(
      db,
      actor,
      webActor.device_id,
      "tailoring_rules",
      ruleId,
      body,
    );
    if (change.previous) return change.previous;
    const name = text(body.name, "Tên bảng phụ thu", 200),
      config = parseTailorConfig(body.config);
    const existing = await db
      .prepare(
        "SELECT updated_at,lww_key FROM tailoring_rules WHERE store_id=? AND id=?",
      )
      .bind(actor.store_id, ruleId)
      .first<{ updated_at: string; lww_key: string }>();
    if (body.update === true && !existing)
      throw new ApiError(404, "Không tìm thấy bảng phụ thu.");
    const now = stamp(existing?.updated_at, existing?.lww_key.split("|")[0]);
    const records: SyncRecord[] = [
      {
        table: "tailoring_rules",
        row: {
          id: ruleId,
          store_id: actor.store_id,
          name,
          config_json: JSON.stringify(config),
          active: body.active === false ? 0 : 1,
          updated_at: now,
          lww_key: change.version(now),
        },
      },
    ];
    return change.save(records);
  }
  const viewing: Permission[] = ["sell", "catalog"];
  const allowed = viewing.some(
    (p) =>
      rolePermissions[actor.role].includes(p) &&
      rolePermissions[actor.issued_role ?? actor.role].includes(p),
  );
  if (!allowed) throw new ApiError(403, "Không có quyền xem bảng phụ thu.");
  const rules = await db
    .prepare(
      "SELECT id,name,config_json,active,updated_at,lww_key FROM tailoring_rules WHERE store_id=? ORDER BY active DESC,name",
    )
    .bind(actor.store_id)
    .all<Record<string, unknown>>();
  return Response.json({
    rows: rules.results.map(({ config_json, ...r }) => ({
      ...r,
      config: JSON.parse(String(config_json)),
    })),
  });
}
