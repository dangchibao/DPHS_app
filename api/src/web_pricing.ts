import type { Actor } from "./auth";
import { parseRule, type Config } from "./commercial";
import {
  ApiError,
  checkPermission,
  rolePermissions,
  text,
  type Permission,
} from "./security";
import type { SyncRecord } from "./sync";
import { counterActor, id, catalogChange, requireWeb } from "./web_ops";

function date(value: unknown, label: string): string | null {
  if (value === null || value === undefined || value === "") return null;
  const t = Date.parse(String(value));
  if (!Number.isFinite(t))
    throw new ApiError(400, `${label} không phải ngày hợp lệ.`);
  return new Date(t).toISOString();
}

/** Bảng giá và khuyến mãi trên Web: xem, tạo, sửa, ngừng áp dụng (quyền danh mục). */
export async function webPricing(
  db: D1Database,
  webActor: Actor,
  _url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) {
    checkPermission(actor.role, "catalog", actor.issued_role);
    const ruleId = id(body.rule_id, "Quy tắc");
    const change = await catalogChange(
      db,
      actor,
      webActor.device_id,
      "commercial_rules",
      ruleId,
      body,
    );
    if (change.previous) return change.previous;
    const kind = String(body.kind ?? ""),
      name = text(body.name, "Tên", 200),
      active = body.active === false ? 0 : 1;
    if (!["price_list", "promotion"].includes(kind))
      throw new ApiError(400, "Loại quy tắc không hợp lệ.");
    const raw = (body.config ?? {}) as Record<string, unknown>;
    const prices: Record<string, number> = {};
    for (const [variant, price] of Object.entries(
      (raw.prices ?? {}) as Record<string, unknown>,
    ))
      prices[variant] = Number(price);
    const config: Config = {
      school_id: raw.school_id ? String(raw.school_id) : null,
      customer_kind: raw.customer_kind ? String(raw.customer_kind) : null,
      starts_at: date(raw.starts_at, "Ngày bắt đầu"),
      ends_at: date(raw.ends_at, "Ngày kết thúc"),
      min_total: Number(raw.min_total ?? 0),
      min_quantity: Number(raw.min_quantity ?? 1),
      allow_combo: raw.allow_combo === true,
      allow_price_list: kind === "promotion" && raw.allow_price_list === true,
      prices,
      discount_type: kind === "price_list" ? "none" : String(raw.discount_type),
      value: kind === "price_list" ? 0 : Number(raw.value ?? 0),
      voucher: kind === "price_list" ? "" : String(raw.voucher ?? "").trim(),
    };
    const existing = await db
      .prepare(
        "SELECT id,updated_at FROM commercial_rules WHERE store_id=? AND id=?",
      )
      .bind(actor.store_id, ruleId)
      .first();
    if (body.update === true && !existing)
      throw new ApiError(404, "Không tìm thấy bảng giá/khuyến mãi.");
    const before = Date.parse(String(existing?.updated_at ?? ""));
    const now = new Date(
      Math.max(Date.now(), Number.isFinite(before) ? before + 1 : 0),
    ).toISOString();
    const row = {
      id: ruleId,
      store_id: actor.store_id,
      name,
      kind,
      config_json: JSON.stringify(config),
      active,
      updated_at: now,
      lww_key: change.version(now),
    };
    parseRule(row); // báo lỗi dễ hiểu ngay thay vì bị từ chối khi ghi
    const records: SyncRecord[] = [{ table: "commercial_rules", row }];
    return change.save(records);
  }
  const viewing: Permission[] = ["sell", "catalog", "reports"];
  const allowed = viewing.some(
    (p) =>
      rolePermissions[actor.role].includes(p) &&
      rolePermissions[actor.issued_role ?? actor.role].includes(p),
  );
  if (!allowed) throw new ApiError(403, "Không có quyền xem bảng giá.");
  const [rules, schools] = await db.batch<Record<string, unknown>>([
    db
      .prepare(
        "SELECT id,name,kind,config_json,active,updated_at,lww_key FROM commercial_rules WHERE store_id=? ORDER BY active DESC,kind,name",
      )
      .bind(actor.store_id),
    db
      .prepare(
        "SELECT c.id,c.name FROM schools c WHERE c.store_id=? ORDER BY c.name",
      )
      .bind(actor.store_id),
  ]);
  const parsed = rules.results.map(({ config_json, ...r }) => ({
    ...r,
    config: JSON.parse(String(config_json)) as Config,
  }));
  // Tên hàng cho các biến thể có trong bảng giá, để hiển thị được cho người đọc.
  const variants = [
    ...new Set(parsed.flatMap((r) => Object.keys(r.config.prices))),
  ];
  const labels = new Map<string, Record<string, unknown>>();
  for (let i = 0; i < variants.length; i += 50) {
    const part = variants.slice(i, i + 50);
    const found = await db
      .prepare(
        `SELECT v.id,p.name,v.size,v.color,v.price FROM product_variants v JOIN products p ON p.id=v.product_id WHERE v.id IN (${part.map(() => "?").join(",")})`,
      )
      .bind(...part)
      .all<Record<string, unknown>>();
    for (const v of found.results) labels.set(String(v.id), v);
  }
  return Response.json({
    rows: parsed.map((r) => ({
      ...r,
      items: Object.entries(r.config.prices).map(([variant, price]) => {
        const v = labels.get(variant);
        return {
          variant_id: variant,
          price,
          name: v?.name ?? "Hàng đã xóa",
          size: v?.size ?? "",
          color: v?.color ?? "",
          list_price: v?.price ?? null,
        };
      }),
    })),
    schools: schools.results,
  });
}
