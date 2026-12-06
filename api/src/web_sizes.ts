import type { Actor } from "./auth";
import {
  ApiError,
  checkPermission,
  rolePermissions,
  text,
  type Permission,
} from "./security";
import { sizeBands } from "./sizes";
import type { SyncRecord } from "./sync";
import {
  counterActor,
  id,
  processed,
  requireWeb,
  submit,
  uuidv7,
} from "./web_ops";

/** Thời điểm cập nhật luôn lớn hơn bản trước để LWW chọn đúng bản mới. */
function stamp(previous: unknown, current: unknown): string {
  const now = Date.now();
  const earlier = [previous, current]
    .map((v) => (typeof v === "string" ? Date.parse(v) : NaN))
    .filter(Number.isFinite);
  const latest = Math.max(now - 1, ...earlier);
  return new Date(Math.max(now, latest + 1)).toISOString();
}

/** Bảng size gợi ý theo chiều cao/cân nặng: xem, tạo, sửa, ngừng dùng (quyền danh mục). */
export async function webSizes(
  db: D1Database,
  webActor: Actor,
  _url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) {
    checkPermission(actor.role, "catalog", actor.issued_role);
    const requestId = id(body.id, "Mã giao dịch");
    if (await processed(db, actor, requestId))
      return Response.json({ ok: true, repeated: true });
    const ruleId = id(body.rule_id, "Bảng size"),
      name = text(body.name, "Tên bảng size", 200),
      productId = body.product_id ? id(body.product_id, "Sản phẩm") : null,
      bands = sizeBands(body.bands);
    if (
      productId &&
      !(await db
        .prepare("SELECT id FROM products WHERE id=?")
        .bind(productId)
        .first())
    )
      throw new ApiError(409, "Sản phẩm không tồn tại.");
    const existing = await db
      .prepare(
        "SELECT updated_at,lww_key FROM size_rules WHERE store_id=? AND id=?",
      )
      .bind(actor.store_id, ruleId)
      .first<{ updated_at: string; lww_key: string }>();
    if (body.update === true && !existing)
      throw new ApiError(404, "Không tìm thấy bảng size.");
    // Chống ghi đè âm thầm: người sửa phải đang xem đúng phiên bản hiện tại.
    // (Máy native sửa cùng bảng thì bản mới hơn thắng, nên Web kiểm trước khi ghi.)
    if (
      existing &&
      (body.update !== true || body.base_version !== existing.updated_at)
    )
      throw new ApiError(
        409,
        body.update === true
          ? "Bảng size vừa được người khác sửa. Tải lại trang rồi sửa lại."
          : "Mã bảng size đã tồn tại.",
        "STALE_VERSION",
      );
    const now = stamp(existing?.updated_at, existing?.lww_key.split("|")[0]);
    const records: SyncRecord[] = [
      {
        table: "size_rules",
        row: {
          id: ruleId,
          store_id: actor.store_id,
          product_id: productId,
          name,
          config_json: JSON.stringify(bands),
          active: body.active === false ? 0 : 1,
          updated_at: now,
          lww_key: `${now}|${actor.device_id}|${uuidv7()}`,
        },
      },
    ];
    await submit(db, actor, requestId, records);
    return Response.json({ ok: true, id: ruleId }, { status: 201 });
  }
  const viewing: Permission[] = ["sell", "catalog", "stock"];
  const allowed = viewing.some(
    (p) =>
      rolePermissions[actor.role].includes(p) &&
      rolePermissions[actor.issued_role ?? actor.role].includes(p),
  );
  if (!allowed) throw new ApiError(403, "Không có quyền xem bảng size.");
  const [rules, products] = await db.batch<Record<string, unknown>>([
    db
      .prepare(
        "SELECT r.id,r.name,r.product_id,p.name product_name,r.config_json,r.active,r.updated_at FROM size_rules r LEFT JOIN products p ON p.id=r.product_id WHERE r.store_id=? ORDER BY r.active DESC,r.name",
      )
      .bind(actor.store_id),
    db.prepare("SELECT id,name FROM products WHERE active=1 ORDER BY name"),
  ]);
  return Response.json({
    rows: rules.results.map(({ config_json, ...r }) => ({
      ...r,
      bands: JSON.parse(String(config_json)),
    })),
    products: products.results,
  });
}
