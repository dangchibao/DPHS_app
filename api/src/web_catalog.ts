import type { Actor } from "./auth";
import { ApiError, checkPermission, text, money } from "./security";
import { push, type SyncRecord, type WebEditVersions } from "./sync";
import { foldName, nameContains, nameHint } from "./web_ops";
/** Mỗi size mới có tới năm tham số so phiên bản; D1 nhận tối đa 100 mỗi lệnh. */
const maxNewSizes = 15;

export async function webCatalog(
  db: D1Database,
  actor: Actor,
  url: URL,
  body?: Record<string, unknown>,
) {
  checkPermission(actor.role, "catalog", actor.issued_role);
  if (actor.device_kind !== "web")
    throw new ApiError(
      403,
      "Dùng đồng bộ native để lưu danh mục trên máy bán hàng.",
    );
  if (body) {
    const records = body.records as SyncRecord[];
    if (
      !Array.isArray(records) ||
      records.length < 2 ||
      records.length > 1 + 2 * maxNewSizes ||
      records.some(
        (r) =>
          !r ||
          typeof r !== "object" ||
          !r.row ||
          typeof r.row !== "object" ||
          !["products", "product_variants", "stock_threshold_rules"].includes(
            r.table,
          ),
      )
    )
      throw new ApiError(
        400,
        "Chỉ cập nhật danh mục, không nhận giao dịch kho.",
      );
    const products = records.filter((r) => r.table === "products"),
      variants = records.filter((r) => r.table === "product_variants"),
      thresholds = records.filter((r) => r.table === "stock_threshold_rules");
    if (
      products.length !== 1 ||
      variants.length < 1 ||
      variants.length > maxNewSizes ||
      thresholds.length > variants.length
    )
      throw new ApiError(
        400,
        `Mỗi lần lưu một sản phẩm và tối đa ${maxNewSizes} size.`,
      );
    const p = products[0].row,
      ids = new Set(variants.map((r) => r.row.id)),
      limited = new Set(thresholds.map((r) => r.row.variant_id));
    if (
      ids.size !== variants.length ||
      limited.size !== thresholds.length ||
      variants.some((r) => r.row.product_id !== p.id) ||
      [...limited].some((variant) => !ids.has(variant))
    )
      throw new ApiError(400, "Sai liên kết danh mục.");
    for (const key of [
      "name",
      "category",
      "gender",
      "school_level",
      "school_year",
    ])
      text(p[key], key, 160);
    for (const { row: v } of variants) {
      for (const key of ["sku", "size", "color", "unit"])
        text(v[key], key, 100);
      if (v.barcode !== null) text(v.barcode, "Mã vạch", 100);
      money(v.price);
      money(v.cost);
    }
    for (const r of [p, ...variants.map((r) => r.row)])
      if (
        ![0, 1].includes(Number(r.active)) ||
        !Number.isSafeInteger(r.version) ||
        Number(r.version) < 1
      )
        throw new ApiError(400, "Trạng thái/phiên bản không hợp lệ.");
    const stored = await db.batch<{ product_id: string }>(
      variants.map((r) =>
        db
          .prepare("SELECT product_id FROM product_variants WHERE id=?")
          .bind(r.row.id),
      ),
    );
    if (stored.some((r) => r.results[0] && r.results[0].product_id !== p.id))
      throw new ApiError(409, "Không được chuyển biến thể sang sản phẩm khác.");
    const reason = text(body.reason, "Lý do", 200);
    if (
      "base" in body &&
      (!body.base || typeof body.base !== "object" || Array.isArray(body.base))
    )
      throw new ApiError(400, "Phiên bản danh mục không hợp lệ.");
    return push(
      db,
      actor,
      {
        mutations: [{ id: body.id, records }],
        catalog_reason: reason,
      },
      body.base as WebEditVersions | undefined,
    );
  }
  const after = url.searchParams.get("cursor") ?? "",
    search = (url.searchParams.get("search") ?? "")
      .trim()
      .toLocaleLowerCase("vi");
  if (after.length > 200 || search.length > 100)
    throw new ApiError(400, "Bộ lọc không hợp lệ.");
  // Tìm trước khi phân trang để một kết quả ở cuối kho vẫn hiện ngay.
  // Chỉ ghép dữ liệu tìm kiếm khi có từ khóa và chỉ đọc tồn cho trang trả về.
  const matches = search ? `AND ${nameContains("catalog_text", 4, 5)}` : "";
  const query = db.prepare(
    `WITH candidates AS (
      SELECT v.id,p.name||' '||v.sku||' '||COALESCE(v.barcode,'')||' '||v.size||' '||v.color AS catalog_text
      FROM product_variants v JOIN products p ON p.id=v.product_id
      WHERE v.id>?2 AND (?3=1 OR (v.active=1 AND p.active=1))
    ), page AS (
      SELECT id FROM candidates WHERE 1=1 ${matches} ORDER BY id LIMIT 51
    )
    SELECT v.*,p.name,p.category,p.gender,p.school_level,p.school_year,p.image_path,
      p.active product_active,p.updated_at product_updated_at,p.version product_version,p.lww_key product_lww_key,
      (SELECT version_key FROM stock_threshold_rules WHERE store_id=?1 AND variant_id=v.id ORDER BY version_key DESC LIMIT 1) threshold_version,
      COALESCE(s.low_stock_threshold,5) low_stock_threshold,COALESCE(b.quantity,0) quantity
    FROM page JOIN product_variants v ON v.id=page.id JOIN products p ON p.id=v.product_id
      LEFT JOIN store_variant_settings s ON s.store_id=?1 AND s.variant_id=v.id
      LEFT JOIN stock_balances b ON b.store_id=?1 AND b.variant_id=v.id ORDER BY v.id`,
  );
  const result = await query
    .bind(
      actor.store_id,
      after,
      url.searchParams.get("inactive") === "1" ? 1 : 0,
      ...(search ? [foldName(search), nameHint(search)] : []),
    )
    .all<Record<string, unknown>>();
  const rows = result.results.slice(0, 50);
  return Response.json({
    rows,
    cursor: rows.at(-1)?.id ?? after,
    has_more: result.results.length > rows.length,
    store_id: actor.store_id,
  });
}
