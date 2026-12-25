import type { Actor } from "./auth";
import { ApiError, checkPermission, money, sha256, text } from "./security";
import {
  entityColumns,
  push,
  type SyncRecord,
  type WebEditVersions,
} from "./sync";
import {
  foldName,
  id,
  nameContains,
  nameHint,
  processed,
  sizeOrder,
} from "./web_ops";
/** Số size tạo trong một lần lưu, mỗi size kèm một ngưỡng cảnh báo tồn. */
const maxNewSizes = 15;
/** Số size đổi giá trong một lần, vừa đủ một sản phẩm nhiều màu. */
const maxPrices = 100;

/**
 * Đổi giá nhiều size của một sản phẩm trong một lần lưu. Máy chủ chỉ nhận giá
 * và phiên bản lúc mở biểu mẫu, mọi trường khác giữ nguyên bản đang có. Một
 * size đã bị quầy khác sửa thì cả lần lưu bị từ chối.
 */
async function changePrices(
  db: D1Database,
  actor: Actor,
  body: Record<string, unknown>,
) {
  const requestId = id(body.id, "Mã giao dịch"),
    productId = text(body.product_id, "Sản phẩm", 100),
    reason = text(body.reason, "Lý do", 200);
  if (
    !Array.isArray(body.prices) ||
    body.prices.length < 1 ||
    body.prices.length > maxPrices
  )
    throw new ApiError(400, `Mỗi lần đổi giá từ 1 đến ${maxPrices} size.`);
  const prices = new Map<
    string,
    { price: number; cost: number; base_lww: string }
  >();
  for (const raw of body.prices as Record<string, unknown>[]) {
    const variant = text(raw?.id, "Size", 100);
    if (prices.has(variant))
      throw new ApiError(400, "Mỗi size chỉ nhập một giá.");
    if (typeof raw.base_lww !== "string")
      throw new ApiError(400, "Thiếu phiên bản dữ liệu khi mở biểu mẫu.");
    prices.set(variant, {
      price: money(raw.price),
      cost: money(raw.cost),
      base_lww: raw.base_lww,
    });
  }
  const suffix = `|${actor.device_id}|${await sha256(
    JSON.stringify([
      "web-prices",
      actor.store_id,
      actor.user_id,
      requestId,
      productId,
      reason,
      [...prices],
    ]),
  )}`;
  async function replay() {
    const saved = await db
      .prepare(
        "SELECT json_extract(payload,'$.lww_key') version FROM change_feed WHERE store_id='*' AND mutation_id=? AND entity_type='product_variants'",
      )
      .bind(requestId)
      .all<{ version: string }>();
    if (
      saved.results.length !== prices.size ||
      saved.results.some((r) => !String(r.version).endsWith(suffix))
    )
      throw new ApiError(
        409,
        "Mã lưu đã dùng cho nội dung khác. Tải lại danh sách để kiểm tra.",
        "IDEMPOTENCY_CONFLICT",
      );
    return Response.json({
      ok: true,
      id: requestId,
      count: prices.size,
      repeated: true,
    });
  }
  if (await processed(db, actor, requestId)) return replay();
  const stored = await db
    .prepare(
      `SELECT ${entityColumns.product_variants.join(",")} FROM product_variants
      WHERE product_id=? AND id IN (SELECT value FROM json_each(?))`,
    )
    .bind(productId, JSON.stringify([...prices.keys()]))
    .all<Record<string, unknown>>();
  if (stored.results.length !== prices.size)
    throw new ApiError(404, "Không tìm thấy size của sản phẩm này.");
  // Bản mới phải lớn hơn bản đang có của mọi size, kể cả khi giờ máy chủ lùi.
  const now = new Date(
    stored.results.reduce((latest, v) => {
      const before = Date.parse(String(v.lww_key ?? "").split("|")[0]);
      return Number.isFinite(before) && before >= latest ? before + 1 : latest;
    }, Date.now()),
  ).toISOString();
  const base: WebEditVersions = {};
  const records: SyncRecord[] = stored.results.map((v) => {
    const { price, cost, base_lww } = prices.get(String(v.id))!;
    base[`product_variants:${v.id}`] = base_lww;
    return {
      table: "product_variants",
      row: {
        ...v,
        price,
        cost,
        updated_at: now,
        version: Number(v.version) + 1,
        lww_key: now + suffix,
      },
    };
  });
  try {
    await push(
      db,
      actor,
      { mutations: [{ id: requestId, records }], catalog_reason: reason },
      base,
    );
  } catch (error) {
    if (await processed(db, actor, requestId)) return replay();
    throw error;
  }
  return Response.json(
    { ok: true, id: requestId, count: prices.size },
    { status: 201 },
  );
}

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
    if (body.prices != null) return changePrices(db, actor, body);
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
  const product = url.searchParams.get("product_id");
  if (product) {
    // Đủ mọi size của một sản phẩm, vì danh sách chính cắt theo trang.
    const sizes = await db
      .prepare(
        `SELECT v.id,v.product_id,v.sku,v.size,v.color,v.unit,v.cost,v.price,v.active,v.lww_key,p.name,
        COALESCE(b.quantity,0) quantity
        FROM product_variants v JOIN products p ON p.id=v.product_id
        LEFT JOIN stock_balances b ON b.store_id=?1 AND b.variant_id=v.id
        WHERE v.product_id=?2 ORDER BY v.active DESC,${sizeOrder},v.color,v.id LIMIT ?3`,
      )
      .bind(actor.store_id, text(product, "Sản phẩm", 100), maxPrices)
      .all();
    return Response.json({ rows: sizes.results });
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
