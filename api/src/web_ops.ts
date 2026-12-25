import type { Actor } from "./auth";
import {
  eligible,
  parseRule,
  priceListItems,
  promotionDiscount,
  type Rule,
} from "./commercial";
import { loadComboSelections } from "./combos";
import { priceCart, splitMoney } from "./pricing";
import { checkCashierDiscount } from "./sales";
import { ApiError, checkPermission, money, sha256, text } from "./security";
import { push, type SyncRecord, type WebEditVersions } from "./sync";

/**
 * Nghiệp vụ bán hàng trực tiếp trên Web (online). Máy chủ tự dựng bản ghi từ
 * dữ liệu đã xác thực (giá, tồn, công nợ) rồi đi qua đúng luồng `push` mà máy
 * native dùng, nên mọi kiểm tra bất biến/audit/báo cáo đều áp dụng như nhau.
 */

/** Xếp size như người bán đọc: XS, S, M, L, XL…; size số theo giá trị (6, 8, 10). */
export const sizeOrder =
  "CASE UPPER(v.size) WHEN 'XXS' THEN 1 WHEN 'XS' THEN 2 WHEN 'S' THEN 3 WHEN 'M' THEN 4 WHEN 'L' THEN 5 WHEN 'XL' THEN 6 WHEN 'XXL' THEN 7 WHEN 'XXXL' THEN 8 ELSE 9 END,CAST(v.size AS INTEGER),v.size";

export function uuidv7(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(16)),
    time = BigInt(Date.now());
  for (let i = 0; i < 6; i++)
    bytes[i] = Number((time >> BigInt(8 * (5 - i))) & 0xffn);
  bytes[6] = (bytes[6] & 0x0f) | 0x70;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const h = [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
}

export function requireWeb(actor: Actor): void {
  if (actor.device_kind !== "web")
    throw new ApiError(
      403,
      "Dùng đồng bộ native để lưu dữ liệu trên máy bán hàng.",
    );
}

/**
 * Máy trình duyệt không được ghi kho (trigger WEB_STOCK_FORBIDDEN). Mọi thao tác
 * bán/kho của Web được ghi dưới "quầy trình duyệt": một máy ảo kiểu native của
 * cửa hàng, không có bản cài đặt thật (installation_hash ngẫu nhiên, không ai
 * đăng nhập vào được). Kho của quầy này đi qua đúng sổ kho/phân bổ như máy
 * thường, và có thể nhận hàng từ các máy khác bằng chuyển kho.
 */
export async function counterActor(
  db: D1Database,
  actor: Actor,
): Promise<Actor> {
  const counterId = `web-counter-${actor.store_id}`;
  let found = await db
    .prepare("SELECT id,status FROM devices WHERE store_id=? AND id=?")
    .bind(actor.store_id, counterId)
    .first<{ id: string; status: string }>();
  if (!found) {
    const store = await db
      .prepare("SELECT code FROM stores WHERE id=?")
      .bind(actor.store_id)
      .first<{ code: string }>();
    if (!store) throw new ApiError(409, "Không tìm thấy cửa hàng.");
    // Mã máy là duy nhất toàn hệ thống: cửa hàng đầu dùng "WEB", các cửa hàng
    // sau thêm mã cửa hàng (không dùng dấu "-" vì mã chứng từ tách theo "-").
    const suffix = store.code
      .replace(/^NT-/, "")
      .replace(/[^A-Za-z0-9]/g, "")
      .toUpperCase();
    for (const code of ["WEB", `WEB${suffix}`]) {
      const secret = crypto.getRandomValues(new Uint8Array(32));
      const result = await db
        .prepare(
          "INSERT OR IGNORE INTO devices(id,store_id,code,name,status,created_at,kind,installation_hash) VALUES (?,?,?,?,'approved',?,'native',?)",
        )
        .bind(
          counterId,
          actor.store_id,
          code,
          "Quầy trình duyệt",
          new Date().toISOString(),
          [...secret].map((b) => b.toString(16).padStart(2, "0")).join(""),
        )
        .run();
      if (result.meta.changes > 0) break;
    }
    found = await db
      .prepare("SELECT id,status FROM devices WHERE store_id=? AND id=?")
      .bind(actor.store_id, counterId)
      .first<{ id: string; status: string }>();
    if (!found) throw new ApiError(409, "Không tạo được quầy trình duyệt.");
  }
  if (found.status !== "approved")
    throw new ApiError(409, "Quầy trình duyệt đang bị khóa.");
  return {
    ...actor,
    device_id: counterId,
    device_kind: "native",
    online_proxy: true,
  };
}

export function id(value: unknown, field: string): string {
  const v = text(value, field, 64);
  if (!/^[A-Za-z0-9_.:-]{1,64}$/.test(v))
    throw new ApiError(400, `${field} không hợp lệ.`);
  return v;
}

export function like(search: string): string {
  return `%${search.replace(/[\\%_]/g, (c) => `\\${c}`)}%`;
}

export function limitedSearch(url: URL): string {
  const search = (url.searchParams.get("search") ?? "").trim();
  if (search.length > 100) throw new ApiError(400, "Từ khóa quá dài.");
  return search;
}

// D1 giới hạn kích thước mẫu LIKE/GLOB. Chỉ ánh xạ các chữ tiếng Việt
// bằng hằng số, từ khóa của người dùng luôn đi qua tham số bind.
const viLetters: Record<string, string> = {
  a: "aàáảãạăằắẳẵặâầấẩẫậ",
  e: "eèéẻẽẹêềếểễệ",
  i: "iìíỉĩị",
  o: "oòóỏõọôồốổỗộơờớởỡợ",
  u: "uùúủũụưừứửữự",
  y: "yỳýỷỹỵ",
  d: "dđ",
};
// Mỗi danh sách lấy dư một dòng để biết còn trang kế tiếp, không phải đếm lại.
export function pageOffset(url: URL, size: number, key = "page") {
  const page = url.searchParams.get(key) ?? "1";
  if (!/^[1-9]\d{0,5}$/.test(page))
    throw new ApiError(400, "Số trang không hợp lệ.");
  return (Number(page) - 1) * size;
}

export function resultPage<T>(records: T[], size: number) {
  return { rows: records.slice(0, size), has_more: records.length > size };
}

export function foldName(term: string) {
  return term
    .toLowerCase()
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .replaceAll("đ", "d");
}

// Đoạn dài nhất không đổi khi bỏ dấu giúp loại hàng không liên quan
// trước bước tách từng chữ. Tên dùng dấu tổ hợp vẫn đi qua bước chuẩn hóa.
export function nameHint(term: string) {
  return foldName(term)
    .split(/[aeiouyd]/)
    .reduce((a, b) => (a.length >= b.length ? a : b), "");
}

const foldedLetter = Object.entries(viLetters)
  .map(
    ([base, group]) =>
      `WHEN instr('${group + group.toUpperCase()}', letter) THEN '${base}'`,
  )
  .join(" ");

// Tên hàng thường bắt đầu bằng cụm đang gõ. Đối chiếu nhanh tiền tố
// ngắn có dấu dựng sẵn, không tách từng ký tự của cả tên với hàng nghìn
// kết quả. SQL chỉ dùng nhóm chữ cố định, vị trí và tham số đã bind.
function productPrefix(term: string, param: number) {
  const folded = foldName(term);
  if (!/^[a-z0-9 ]{1,24}$/.test(folded) || !/[aeiouyd]/.test(folded)) return "";
  const checks = [];
  for (const { 0: part, index } of folded.matchAll(/[aeiouyd]|[^aeiouyd]+/g)) {
    const start = index + 1;
    const group = viLetters[part];
    checks.push(
      group
        ? `instr('${group + group.toUpperCase()}',substr(p.name,${start},1))`
        : `lower(substr(p.name,${start},${part.length}))=substr(?${param},${start},${part.length})`,
    );
  }
  return `WHEN ${checks.join(" AND ")} THEN 1`;
}

// Tìm trực tiếp nếu được. Với tên có dấu, chuyển từng ký tự trong D1
// trước khi phân trang, không lấy toàn bộ dữ liệu về Worker để lọc.
export function nameContains(
  column: "c.name" | "p.name" | "v.color" | "st.name" | "catalog_text",
  param: number,
  hint?: number,
  productSearch?: string,
) {
  const missing = hint
    ? `WHEN instr(lower(${column}),?${hint})=0 AND ${column} NOT GLOB '*[\u0300-\u036f]*' THEN 0`
    : "";
  return `(CASE
    WHEN instr(lower(${column}), ?${param}) THEN 1
    WHEN ${column} IS NULL OR length(${column})<length(?${param}) OR ${column} NOT GLOB '*[À-ỹ]*' THEN 0
    ${missing}
    ${column === "p.name" && productSearch ? productPrefix(productSearch, param) : ""}
    ELSE (WITH RECURSIVE chars(n,letter) AS (
      SELECT 1,substr(${column},1,1)
      UNION ALL SELECT n+1,substr(${column},n+1,1) FROM chars WHERE n<length(${column})
    ) SELECT instr(group_concat(CASE WHEN unicode(letter) BETWEEN 768 AND 879 THEN '' ${foldedLetter} ELSE lower(letter) END, '' ORDER BY n), ?${param}) FROM chars)
  END)`;
}

// Mẫu LIKE chỉ dành cho số chứng từ rút gọn do máy chủ tạo.
export function documentContains(
  column: "d.code" | "o.code",
  text: number,
  pattern: number,
) {
  return `(CASE WHEN ?${text} IS NULL THEN ${column} LIKE ?${pattern}
    ELSE instr(lower(${column}),lower(?${text})) END)`;
}

// Số ngắn chỉ để tra cứu. Giữ mọi kết quả trùng số ở các quầy và ngày khác nhau.
export function documentSearch(url: URL) {
  const term = limitedSearch(url);
  const m = /^(?:(HD|DT|MR|DH|CK)\s*-?\s*)?#?\s*(\d{1,9})$/i.exec(term);
  if (m && (m[1] || term.startsWith("#") || term.length <= 3)) {
    const prefix = m[1] ? `${m[1].toUpperCase()}-` : "";
    const serial = m[2].replace(/^0+(?=\d)/, "").padStart(3, "0");
    return { text: null, pattern: `${prefix}%-${serial}` };
  }
  return { text: term, pattern: "" };
}

/**
 * Khách đã có cùng số điện thoại và cùng tên, không kể dấu. Người bán gõ lại
 * thay vì bấm Chọn thì dùng hồ sơ cũ để công nợ không bị tách làm hai.
 */
export async function knownCustomer(
  db: D1Database,
  actor: Actor,
  name: string,
  phone: string,
) {
  const number = phone.replace(/[\s.-]/g, "");
  if (number.length < 8) return null;
  const rows = await db
    .prepare(
      `SELECT id,name,phone FROM customers WHERE store_id=? AND kind='parent'
      AND REPLACE(REPLACE(REPLACE(phone,' ',''),'.',''),'-','')=? ORDER BY updated_at DESC,id LIMIT 20`,
    )
    .bind(actor.store_id, number)
    .all<{ id: string; name: string; phone: string }>();
  const same = (value: string) => foldName(value).trim().replace(/\s+/g, " ");
  return rows.results.find((c) => same(c.name) === same(name)) ?? null;
}

/** Giao dịch này đã được máy chủ ghi nhận (gửi lại sau khi mất mạng). */
export async function processed(
  db: D1Database,
  actor: Actor,
  mutationId: string,
): Promise<boolean> {
  return (
    (await db
      .prepare("SELECT 1 n FROM processed_mutations WHERE store_id=? AND id=?")
      .bind(actor.store_id, mutationId)
      .first()) !== null
  );
}

export async function submit(
  db: D1Database,
  actor: Actor,
  mutationId: string,
  records: SyncRecord[],
  base?: WebEditVersions,
  reason?: string,
): Promise<boolean> {
  // Gửi lại cùng mã sau khi mất mạng: không ghi lần hai, cũng không báo xung
  // đột vì nội dung (giờ, id dòng) được dựng lại khác lần đầu.
  if (await processed(db, actor, mutationId)) return false;
  if (records.length > 100)
    throw new ApiError(
      400,
      "Phiếu có quá nhiều dòng để lưu một lần. Tách thành hai phiếu nhỏ hơn.",
      "TOO_MANY_LINES",
    );
  let response: Response;
  try {
    response = await push(
      db,
      actor,
      { mutations: [{ id: mutationId, records }], web_reason: reason },
      base,
    );
  } catch (error) {
    // Yêu cầu cùng mã gửi song song vừa ghi xong, hoặc lô đã ghi nhưng mất phản
    // hồi từ D1. Nơi gọi đọc lại và đối chiếu nội dung.
    if (await processed(db, actor, mutationId)) return false;
    throw error;
  }
  const result = (await response.json()) as { acknowledged: string[] };
  if (!result.acknowledged.includes(mutationId))
    throw new ApiError(409, "Máy chủ chưa xác nhận thay đổi. Thử lại.");
  return true;
}

/**
 * Các trình duyệt cùng chi nhánh dùng chung số quầy nên hai phiếu lập cùng lúc
 * có thể lấy trùng một số. D1 hủy toàn bộ lô của bên đến sau. Lập lại phiếu từ
 * tồn, giá và số mới, tối đa bốn lần. Không thử lại lỗi mạng hoặc nghiệp vụ.
 * Mỗi bên chờ một khoảng ngẫu nhiên, dài dần, để không đụng nhau lần nữa.
 * `repeated` là mã lỗi khi yêu cầu song song cùng mã đã ghi trước: lần chạy sau
 * đọc phiếu đó và đối chiếu nội dung. Không khớp thì trả lại đúng lỗi này.
 */
export async function retryNumber(
  repeated: string | null,
  run: () => Promise<Response>,
): Promise<Response> {
  for (let attempt = 1; ; attempt++) {
    try {
      return await run();
    } catch (error) {
      const known = error instanceof ApiError;
      const collision = known
        ? error.code === repeated
        : /UNIQUE constraint failed: (documents\.store_id, documents\.code|documents\.id|audit_logs\.store_id, audit_logs\.device_id, audit_logs\.chain_index|processed_mutations\.store_id, processed_mutations\.id)/.test(
            String(error),
          );
      if (!collision || (known && attempt >= 4)) throw error;
      if (attempt >= 4)
        throw new ApiError(
          429,
          "Quầy đang ghi phiếu khác. Thử lại cùng phiếu.",
          "BUSY",
        );
      const wait = Math.random() * 100 * attempt;
      await new Promise((resolve) => setTimeout(resolve, wait));
    }
  }
}

// Mã giao dịch dùng chung giữa nhiều màn hình. Chỉ xác nhận bản ghi đúng
// người, trình duyệt, nội dung và phiên bản còn hiệu lực sau khi mất phản hồi.
type SettingTable =
  | "combo_rules"
  | "size_rules"
  | "commercial_rules"
  | "tailoring_rules"
  | "schools"
  | "school_classes"
  | "students";
export async function catalogChange(
  db: D1Database,
  actor: Actor,
  browserId: string,
  table: SettingTable,
  entity: string,
  body: Record<string, unknown>,
) {
  const request = id(body.id, "Mã giao dịch");
  const fingerprint = await sha256(
    JSON.stringify([
      "web-catalog",
      actor.store_id,
      browserId,
      actor.user_id,
      table,
      entity,
      body,
    ]),
  );
  const suffix = `|${actor.device_id}|${fingerprint}`;
  async function confirm(repeated: boolean) {
    const saved = await db
      .prepare(`SELECT lww_key FROM ${table} WHERE store_id=? AND id=?`)
      .bind(actor.store_id, entity)
      .first<{ lww_key: string }>();
    if (!saved?.lww_key.endsWith(suffix))
      throw new ApiError(
        409,
        "Mã lưu đã dùng hoặc dữ liệu đã đổi. Tải lại danh sách để kiểm tra.",
        "IDEMPOTENCY_CONFLICT",
      );
    return Response.json(
      { ok: true, id: entity, request_id: request, repeated },
      { status: repeated ? 200 : 201 },
    );
  }
  return {
    previous: (await processed(db, actor, request))
      ? await confirm(true)
      : null,
    version: (now: string) => now + suffix,
    save: async (records: SyncRecord[]) =>
      confirm(
        !(await submit(
          db,
          actor,
          request,
          records,
          "base_lww" in body
            ? { [table]: body.base_lww, customers: body.customer_lww }
            : undefined,
        )),
      ),
  };
}

// ---------------------------------------------------------------- sản phẩm

/**
 * Tồn quầy và số đang giữ cho khách tại thời điểm `at`, đọc mọi size trong một
 * lượt. Gói miễn phí chỉ cho 50 lượt gọi D1 mỗi yêu cầu nên không hỏi từng dòng.
 */
export async function counterStock(
  db: D1Database,
  actor: Actor,
  variants: Iterable<string>,
  at: string,
  exclude: string | null = null,
) {
  const rows = await db
    .prepare(
      `SELECT i.value id,COALESCE(a.quantity,0) quantity,
      COALESCE((SELECT SUM(r.quantity) FROM reservation_lines r
        WHERE r.store_id=?1 AND r.device_id=?2 AND r.variant_id=i.value AND r.created_at<=?4 AND r.expires_at>?4
        AND (?5 IS NULL OR r.document_id<>?5)
        AND NOT EXISTS(SELECT 1 FROM reservation_events e WHERE e.store_id=r.store_id AND e.document_id=r.document_id AND e.created_at<=?4)),0) reserved
      FROM json_each(?3) i
      LEFT JOIN device_stock_allocations a ON a.store_id=?1 AND a.device_id=?2 AND a.variant_id=i.value`,
    )
    .bind(
      actor.store_id,
      actor.device_id,
      JSON.stringify([...variants]),
      at,
      exclude,
    )
    .all<{ id: string; quantity: number; reserved: number }>();
  const found = new Map(rows.results.map((r) => [r.id, r]));
  return (variant: string) => {
    const { quantity = 0, reserved = 0 } = found.get(variant) ?? {};
    return { reserved, available: quantity - reserved };
  };
}

// Chỉ Enter/quét mới chọn mã khớp hoàn toàn. Khi đang gõ, giữ mọi
// kết quả tìm kiếm. Tra mã vạch trước SKU, kể cả mã đã ngừng bán.
async function scannedVariant(db: D1Database, url: URL, search: string) {
  if (!search || url.searchParams.get("scan") !== "1") return null;
  const match = await db
    .prepare(
      `SELECT COALESCE(
    (SELECT id FROM product_variants WHERE barcode=?1),
    (SELECT id FROM product_variants WHERE sku=?1)
  ) AS id`,
    )
    .bind(search)
    .first<{ id: string | null }>();
  return match?.id ?? null;
}

export async function webSellProducts(
  db: D1Database,
  webActor: Actor,
  url: URL,
) {
  checkPermission(webActor.role, "sell", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  const search = limitedSearch(url);
  const scanned = await scannedVariant(db, url, search);
  const rows = await db
    .prepare(
      `SELECT v.id,v.sku,v.barcode,v.size,v.color,v.unit,v.price,v.lww_key,p.id product_id,p.name,p.category,
      COALESCE(b.quantity,0) store_quantity,COALESCE(a.quantity,0) device_quantity,
      (SELECT COALESCE(SUM(r.quantity),0) FROM reservation_lines r WHERE r.store_id=?3 AND r.device_id=?4 AND r.variant_id=v.id AND r.expires_at>?5
        AND NOT EXISTS(SELECT 1 FROM reservation_events e WHERE e.store_id=r.store_id AND e.document_id=r.document_id)) reserved_quantity
      FROM product_variants v JOIN products p ON p.id=v.product_id
      LEFT JOIN stock_balances b ON b.store_id=?3 AND b.variant_id=v.id
      LEFT JOIN device_stock_allocations a ON a.store_id=?3 AND a.device_id=?4 AND a.variant_id=v.id
      WHERE v.active=1 AND p.active=1 AND (?6='' OR p.id=?6)
      AND ${
        scanned
          ? "v.id=?8 AND (v.barcode=?2 OR v.sku=?2)"
          : `(?2='' OR v.barcode=?2 OR ${nameContains("p.name", 1, 8, search)} OR instr(lower(v.sku),lower(?2))
        OR instr(lower(v.size),lower(?2)) OR ${nameContains("v.color", 1, 8)})`
      }
      ORDER BY (v.barcode=?2 AND ?2!='') DESC,p.name,${sizeOrder},v.color,v.id LIMIT 61 OFFSET ?7`,
    )
    .bind(
      foldName(search),
      search,
      actor.store_id,
      actor.device_id,
      new Date().toISOString(),
      url.searchParams.get("product_id") ?? "",
      pageOffset(url, 60),
      scanned ?? nameHint(search),
    )
    .all<Record<string, unknown>>();
  return Response.json(resultPage(rows.results, 60));
}

// ------------------------------------------------------------- bán hàng

interface Checkout {
  school_id: string | null;
  student_id: string | null;
  combos: { rule_id: string; picks: string[]; quantity: number }[];
  price_list_id: string | null;
  promotion_id: string | null;
  voucher: string;
  reservation_id: string | null;
  id: string;
  items: { variant_id: string; quantity: number }[];
  customer_id: string | null;
  customer_name: string;
  phone: string;
  manual_discount: number;
  received: number;
  method: "cash" | "bank";
}

/** Một lần ghi nhận tối đa 100 bản ghi. Mỗi dòng bán cần hai, còn lại dành cho
 * hóa đơn, khách mới, khoản thu và công nợ. */
const maxSaleLines = 48;
function parseCheckout(body: Record<string, unknown>): Checkout {
  if (
    !Array.isArray(body.items) ||
    body.items.length < 1 ||
    body.items.length > maxSaleLines
  )
    throw new ApiError(
      400,
      `Mỗi hóa đơn có từ 1 đến ${maxSaleLines} dòng hàng. Đơn dài hơn thì tách thành hai hóa đơn.`,
    );
  const merged = new Map<string, number>();
  for (const raw of body.items) {
    if (!raw || typeof raw !== "object")
      throw new ApiError(400, "Dòng hàng không hợp lệ.");
    const item = raw as Record<string, unknown>,
      variant = id(item.variant_id, "Sản phẩm"),
      quantity = item.quantity;
    if (
      typeof quantity !== "number" ||
      !Number.isSafeInteger(quantity) ||
      quantity < 1 ||
      quantity > 100000
    )
      throw new ApiError(400, "Số lượng không hợp lệ.");
    merged.set(variant, (merged.get(variant) ?? 0) + quantity);
  }
  const method = body.method ?? "cash";
  if (method !== "cash" && method !== "bank")
    throw new ApiError(400, "Hình thức thanh toán không hợp lệ.");
  const rawCombos = body.combos ?? [];
  if (!Array.isArray(rawCombos) || rawCombos.length > 20)
    throw new ApiError(400, "Danh sách combo không hợp lệ.");
  const combos = rawCombos.map((raw) => {
    const c = (raw ?? {}) as Record<string, unknown>;
    if (
      !Array.isArray(c.picks) ||
      c.picks.length < 1 ||
      c.picks.length > 20 ||
      typeof c.quantity !== "number" ||
      !Number.isSafeInteger(c.quantity) ||
      c.quantity < 1 ||
      c.quantity > 100000
    )
      throw new ApiError(400, "Số lượng hoặc lựa chọn combo không hợp lệ.");
    return {
      rule_id: id(c.rule_id, "Combo"),
      picks: c.picks.map((p) => id(p, "Món trong combo")),
      quantity: c.quantity,
    };
  });
  return {
    id: id(body.id, "Mã giao dịch"),
    combos,
    school_id: body.school_id == null ? null : id(body.school_id, "Trường"),
    student_id:
      body.student_id == null ? null : id(body.student_id, "Học sinh"),
    items: [...merged].map(([variant_id, quantity]) => ({
      variant_id,
      quantity,
    })),
    price_list_id:
      body.price_list_id == null ? null : id(body.price_list_id, "Bảng giá"),
    promotion_id:
      body.promotion_id == null ? null : id(body.promotion_id, "Khuyến mãi"),
    voucher:
      typeof body.voucher === "string" ? body.voucher.trim().toUpperCase() : "",
    reservation_id:
      body.reservation_id == null
        ? null
        : id(body.reservation_id, "Phiếu giữ hàng"),
    customer_id:
      body.customer_id == null ? null : id(body.customer_id, "Khách hàng"),
    customer_name:
      typeof body.customer_name === "string" ? body.customer_name.trim() : "",
    phone: typeof body.phone === "string" ? body.phone.trim() : "",
    manual_discount: money(body.manual_discount ?? 0),
    received: money(body.received ?? 0),
    method,
  };
}

export async function nextCode(
  db: D1Database,
  actor: Actor,
  type: string,
  issuedAt: Date,
): Promise<string> {
  const store = await db
      .prepare("SELECT code FROM stores WHERE id=?")
      .bind(actor.store_id)
      .first<{ code: string }>(),
    device = await db
      .prepare("SELECT code FROM devices WHERE store_id=? AND id=?")
      .bind(actor.store_id, actor.device_id)
      .first<{ code: string }>();
  if (!store || !device) throw new ApiError(409, "Thiếu cửa hàng hoặc máy.");
  const day = new Date(issuedAt.getTime() + 7 * 3600000)
      .toISOString()
      .slice(0, 10)
      .replaceAll("-", ""),
    prefix = `${type}-${store.code.replace(/^NT-/, "")}-${device.code}-${day}-`;
  const last = await db
    .prepare(
      "SELECT MAX(CAST(substr(code,?) AS INTEGER)) n FROM documents WHERE store_id=? AND code LIKE ? ESCAPE '\\'",
    )
    .bind(prefix.length + 1, actor.store_id, `${like(prefix).slice(1, -1)}%`)
    .first<{ n: number | null }>();
  return `${prefix}${String((last?.n ?? 0) + 1).padStart(3, "0")}`;
}

export interface SchoolSale {
  customer_id: string;
  school_id: string;
  academic_year: string | null;
  context: Record<string, unknown>;
}

/**
 * Bán theo học sinh (phụ huynh trả) hoặc bán tập thể cho trường (công nợ của
 * trường). Giống ngữ cảnh native để báo cáo và đối soát trường dùng chung.
 */
export async function schoolSaleContext(
  db: D1Database,
  actor: Actor,
  schoolId: string | null,
  studentId: string | null,
): Promise<SchoolSale | null> {
  if (studentId) {
    const st = await db
      .prepare(
        `SELECT st.id,st.name,st.customer_id,cl.name class_name,cl.academic_year,s.id school_id,s.name school_name
        FROM students st JOIN school_classes cl ON cl.id=st.class_id AND cl.store_id=st.store_id
        JOIN schools s ON s.id=cl.school_id AND s.store_id=cl.store_id
        WHERE st.store_id=? AND st.id=? AND st.active=1 AND cl.active=1 AND s.active=1`,
      )
      .bind(actor.store_id, studentId)
      .first<Record<string, string>>();
    if (!st)
      throw new ApiError(409, "Học sinh, lớp hoặc trường đã ngừng hoạt động.");
    if (schoolId && schoolId !== st.school_id)
      throw new ApiError(400, "Học sinh không thuộc trường đã chọn.");
    return {
      customer_id: st.customer_id,
      school_id: st.school_id,
      academic_year: st.academic_year,
      context: {
        student_id: studentId,
        student_name: st.name,
        class_name: st.class_name,
        academic_year: st.academic_year,
        school_id: st.school_id,
        school_name: st.school_name,
      },
    };
  }
  if (schoolId) {
    const school = await db
      .prepare(
        "SELECT name,customer_id FROM schools WHERE store_id=? AND id=? AND active=1",
      )
      .bind(actor.store_id, schoolId)
      .first<Record<string, string>>();
    if (!school) throw new ApiError(409, "Trường đã ngừng hoạt động.");
    return {
      customer_id: school.customer_id,
      school_id: schoolId,
      academic_year: null,
      context: {
        school_id: schoolId,
        school_name: school.name,
        group_order: true,
      },
    };
  }
  return null;
}

/** Quy tắc giá đang áp dụng của cửa hàng (bảng giá hoặc khuyến mãi). */
async function loadRule(
  db: D1Database,
  actor: Actor,
  ruleId: string | null,
  kind: "price_list" | "promotion",
): Promise<Rule | null> {
  if (!ruleId) return null;
  const row = await db
    .prepare(
      "SELECT * FROM commercial_rules WHERE store_id=? AND id=? AND kind=? AND active=1",
    )
    .bind(actor.store_id, ruleId, kind)
    .first<Record<string, unknown>>();
  if (!row)
    throw new ApiError(
      409,
      kind === "price_list"
        ? "Bảng giá không còn áp dụng."
        : "Khuyến mãi không còn áp dụng.",
      "COMMERCIAL_VERSION",
    );
  return parseRule(row);
}

export async function webRules(db: D1Database, webActor: Actor) {
  checkPermission(webActor.role, "sell", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  const rows = await db
    .prepare(
      "SELECT id,name,kind,config_json,lww_key FROM commercial_rules WHERE store_id=? AND active=1 ORDER BY kind,name",
    )
    .bind(actor.store_id)
    .all<Record<string, unknown>>();
  const now = new Date().toISOString();
  return Response.json({
    rows: rows.results.flatMap((row) => {
      try {
        const rule = parseRule(row),
          c = rule.config;
        if (
          (c.starts_at && now < c.starts_at) ||
          (c.ends_at && now >= c.ends_at)
        )
          return [];
        return [
          {
            id: rule.id,
            name: rule.name,
            kind: rule.kind,
            needs_voucher: c.voucher !== "",
            min_total: c.min_total,
            min_quantity: c.min_quantity,
            discount_type: c.discount_type,
            value: c.value,
            customer_kind: c.customer_kind,
            school_only: c.school_id !== null,
            school_id: c.school_id,
          },
        ];
      } catch {
        return [];
      }
    }),
  });
}

// Bốn quầy có thể cùng đọc một số. Mỗi lần thử lại phải kiểm tra lại tồn.
export function webCheckout(
  db: D1Database,
  webActor: Actor,
  body: Record<string, unknown>,
): Promise<Response> {
  return retryNumber("IDEMPOTENCY_CONFLICT", () =>
    checkoutOnce(db, webActor, body),
  );
}

async function checkoutOnce(
  db: D1Database,
  webActor: Actor,
  body: Record<string, unknown>,
) {
  checkPermission(webActor.role, "sell", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  const input = parseCheckout(body);
  const expected =
    body.expected_total == null ? null : money(body.expected_total);
  const existing = await db
    .prepare(
      "SELECT id,code,total,metadata_json,device_id,user_id FROM documents WHERE store_id=? AND id=? AND type='HD' AND kind='sale'",
    )
    .bind(actor.store_id, input.id)
    .first<{
      device_id: string;
      user_id: string;
      id: string;
      code: string;
      total: number;
      metadata_json: string;
    }>();
  const fingerprint = () => sha256(JSON.stringify([input, expected]));
  if (existing) {
    // Thu nợ về sau không thay đổi số đã nhận và tiền thừa tại lúc bán.
    const snapshot = JSON.parse(existing.metadata_json);
    if (
      existing.user_id !== actor.user_id ||
      existing.device_id !== actor.device_id ||
      body.quote === true ||
      snapshot.checkout_hash !== (await fingerprint())
    )
      throw new ApiError(
        409,
        "Mã hóa đơn đã dùng cho nội dung khác. Kiểm tra lại hóa đơn.",
        "CHECKOUT_CONFLICT",
      );
    return Response.json({
      document_id: existing.id,
      code: existing.code,
      total: existing.total,
      paid: snapshot.paid,
      debt: existing.total - snapshot.paid,
      change: snapshot.change,
      repeated: true,
    });
  }
  const variants = await db.batch(
    input.items.map((item) =>
      db
        .prepare(
          `SELECT v.id,v.sku,v.size,v.color,v.unit,v.cost,v.price,v.lww_key,v.active,p.id product_id,p.name,p.school_year,p.active product_active,
          COALESCE(a.quantity,0) device_quantity,(SELECT COUNT(*) FROM variant_price_history h WHERE h.variant_id=v.id AND h.version=v.lww_key) has_history
          FROM product_variants v JOIN products p ON p.id=v.product_id
          LEFT JOIN device_stock_allocations a ON a.store_id=? AND a.device_id=? AND a.variant_id=v.id WHERE v.id=?`,
        )
        .bind(actor.store_id, actor.device_id, item.variant_id),
    ),
  );
  const reservedAt = new Date().toISOString();
  let held: {
    id: string;
    customer_id: string;
    quantities: Map<string, number>;
  } | null = null;
  if (input.reservation_id) {
    const dh = await db
      .prepare(
        `SELECT d.id,d.customer_id,json_extract(d.metadata_json,'$.expires_at') expires_at FROM documents d
        WHERE d.store_id=? AND d.device_id=? AND d.id=? AND d.type='DH' AND d.kind='reservation'
        AND NOT EXISTS(SELECT 1 FROM reservation_events e WHERE e.store_id=d.store_id AND e.document_id=d.id)`,
      )
      .bind(actor.store_id, actor.device_id, input.reservation_id)
      .first<{ id: string; customer_id: string; expires_at: string }>();
    if (!dh || dh.expires_at <= reservedAt)
      throw new ApiError(
        409,
        "Phiếu giữ hàng không còn hiệu lực hoặc do máy khác lập. Giao hàng trên máy đó hoặc bán lại từ đầu.",
        "RESERVATION_INACTIVE",
      );
    const holds = await db
      .prepare(
        "SELECT variant_id,quantity FROM reservation_lines WHERE store_id=? AND document_id=?",
      )
      .bind(actor.store_id, dh.id)
      .all<{ variant_id: string; quantity: number }>();
    held = {
      id: dh.id,
      customer_id: dh.customer_id,
      quantities: new Map(holds.results.map((h) => [h.variant_id, h.quantity])),
    };
    for (const [variant, quantity] of held.quantities)
      if (
        (input.items.find((i) => i.variant_id === variant)?.quantity ?? 0) <
        quantity
      )
        throw new ApiError(400, "Hóa đơn phải giao đủ số hàng đã giữ.");
    input.customer_id = held.customer_id;
  }
  const school = await schoolSaleContext(
    db,
    actor,
    input.school_id,
    input.student_id,
  );
  if (school) {
    if (input.reservation_id)
      throw new ApiError(400, "Không giao hàng giữ kèm đơn theo trường.");
    input.customer_id = school.customer_id;
  }
  const stock = await counterStock(
    db,
    actor,
    input.items.map((item) => item.variant_id),
    reservedAt,
    input.reservation_id,
  );
  const reservedNow = input.items.map((i) => stock(i.variant_id).reserved);
  const lines = input.items.map((item, i) => {
    const v = variants[i]?.results?.[0] as Record<string, unknown> | undefined;
    if (!v || v.active !== 1 || v.product_active !== 1)
      throw new ApiError(409, "Sản phẩm đã ngừng bán hoặc không tồn tại.");
    if (!v.has_history)
      throw new ApiError(
        409,
        "Giá sản phẩm chưa được ghi nhận. Mở Sản phẩm, lưu lại giá rồi bán.",
        "PRICE_VERSION",
      );
    const available = (v.device_quantity as number) - reservedNow[i];
    if (available < item.quantity)
      throw new ApiError(
        409,
        `${v.name} ${v.size}/${v.color}: quầy chỉ còn ${available} có thể bán${reservedNow[i] ? ` (đang giữ cho khách ${reservedNow[i]})` : ""}. Nhập hàng hoặc chuyển kho về quầy trước.`,
        "STOCK_CONFLICT",
      );
    return { v, quantity: item.quantity };
  });
  const now = new Date(),
    nowIso = now.toISOString();
  const [priceList, promotion] = await Promise.all([
    loadRule(db, actor, input.price_list_id, "price_list"),
    loadRule(db, actor, input.promotion_id, "promotion"),
  ]);
  const customerRow = input.customer_id
    ? await db
        .prepare("SELECT kind FROM customers WHERE store_id=? AND id=?")
        .bind(actor.store_id, input.customer_id)
        .first<{ kind: string }>()
    : null;
  const pricingItems = lines.map(({ v, quantity }) => ({
    id: String(v.id),
    productId: String(v.product_id),
    price: v.price as number,
    quantity,
  }));
  const conditions = {
    school: school?.school_id ?? null,
    customerKind: customerRow?.kind ?? "parent",
    issuedAt: nowIso,
    quantity: pricingItems.reduce((n, i) => n + i.quantity, 0),
    amount: priceCart(pricingItems, []).amount,
    combos: input.combos.length > 0,
  };
  if (priceList) eligible(priceList, conditions);
  // Combo: chứng minh phiên bản hiện hành của bộ, máy chủ kiểm lại như native.
  // D1 thật từ chối batch rỗng ("No SQL statements detected"); sqlite kiểm thử thì không.
  const comboRows =
    input.combos.length === 0
      ? []
      : await db.batch(
          input.combos.map((c) =>
            db
              .prepare(
                "SELECT lww_key FROM combo_rules WHERE store_id=? AND id=? AND active=1",
              )
              .bind(actor.store_id, c.rule_id),
          ),
        );
  const comboProofs = input.combos.map((c, i) => {
    const row = comboRows[i]?.results?.[0] as { lww_key: string } | undefined;
    if (!row)
      throw new ApiError(
        409,
        "Combo đã ngừng bán hoặc không tồn tại. Chọn lại combo.",
        "COMBO_VERSION",
      );
    return { ...c, version: row.lww_key };
  });
  const comboSelections = await loadComboSelections(
    db,
    actor,
    comboProofs,
    nowIso,
  );
  const pricing = priceCart(
    priceListItems(priceList, pricingItems),
    comboSelections,
  );
  if (promotion)
    eligible(
      promotion,
      { ...conditions, amount: pricing.amount },
      input.voucher,
    );
  const promoDiscount = promotionDiscount(
    promotion,
    pricing.amount,
    input.manual_discount,
    priceList !== null,
  );
  const extraDiscount = input.manual_discount + promoDiscount;
  if (extraDiscount > pricing.amount)
    throw new ApiError(400, "Giảm giá lớn hơn tiền hàng.");
  // Báo ngay lúc tính tiền, không đợi đến khi khách đã trả.
  await checkCashierDiscount(
    db,
    actor,
    BigInt(input.manual_discount),
    pricing.amount,
  );
  const total = pricing.amount - extraDiscount,
    paid = Math.min(input.received, total),
    debt = total - paid;
  if (body.quote === true)
    return Response.json({
      quote: {
        // Xuất đúng dữ liệu công khai của biến thể, không trả giá vốn.
        variants: lines.map(({ v }, i) => ({
          id: v.id,
          name: v.name,
          size: v.size,
          color: v.color,
          price: v.price,
          device_quantity: v.device_quantity,
          reserved_quantity: reservedNow[i],
        })),
        regular: pricing.regularSubtotal,
        subtotal: pricing.amount,
        promotion_discount: promoDiscount,
        manual_discount: input.manual_discount,
        total,
      },
    });
  if (expected !== null && expected !== total)
    throw new ApiError(
      409,
      "Giá đã thay đổi. Kiểm tra lại số phải thu.",
      "PRICE_CHANGED",
    );
  // Khách: dùng khách có sẵn hoặc tạo mới theo tên. Nợ bắt buộc có khách.
  let customerId = input.customer_id;
  let customerName = input.customer_name,
    phone = input.phone;
  const records: SyncRecord[] = [];
  if (customerId) {
    const customer = await db
      .prepare("SELECT name,phone FROM customers WHERE store_id=? AND id=?")
      .bind(actor.store_id, customerId)
      .first<{ name: string; phone: string }>();
    if (!customer) throw new ApiError(404, "Không tìm thấy khách hàng.");
    customerName = customer.name;
    phone = customer.phone;
  } else if (customerName) {
    const known = await knownCustomer(db, actor, customerName, phone);
    customerId = known?.id ?? uuidv7();
    if (known) {
      customerName = known.name;
      phone = known.phone;
    } else
      records.push({
        table: "customers",
        row: {
          id: customerId,
          store_id: actor.store_id,
          name: text(customerName, "Tên khách", 160),
          phone: phone.slice(0, 40),
          kind: "parent",
          updated_at: nowIso,
          lww_key: `${nowIso}|${actor.device_id}|${customerId}`,
        },
      });
  }
  if (debt > 0 && !customerId)
    throw new ApiError(400, "Đơn còn nợ cần chọn hoặc nhập khách hàng.");
  const code = await nextCode(db, actor, "HD", now),
    documentId = input.id;
  const grossAmounts = lines.map(
      ({ v, quantity }) =>
        pricing.lines.get(String(v.id))!.unitPrice * quantity,
    ),
    allocations = extraDiscount
      ? splitMoney(extraDiscount, grossAmounts)
      : grossAmounts.map(() => 0);
  records.push({
    table: "documents",
    row: {
      id: documentId,
      store_id: actor.store_id,
      device_id: actor.device_id,
      type: "HD",
      kind: "sale",
      code,
      issued_at: nowIso,
      user_id: actor.user_id,
      customer_id: customerId,
      original_id: null,
      subtotal: pricing.subtotal,
      discount: extraDiscount + pricing.roundingDiscount,
      total,
      school_year: school?.academic_year ?? String(lines[0].v.school_year),
      metadata_json: JSON.stringify({
        ...school?.context,
        customer_name: customerName,
        phone,
        held_cart_id: null,
        reservation_id: input.reservation_id,
        manual_discount: input.manual_discount,
        price_list: priceList
          ? { id: priceList.id, version: priceList.version }
          : null,
        promotion: promotion
          ? { id: promotion.id, version: promotion.version }
          : null,
        promotion_discount: promoDiscount,
        voucher: input.voucher,
        price_list_name: priceList?.name ?? null,
        promotion_name: promotion?.name ?? null,
        regular_subtotal: pricing.regularSubtotal,
        checkout_hash: await fingerprint(),
        combo_groups: comboProofs.map((c) => ({
          rule_id: c.rule_id,
          version: c.version,
          picks: c.picks,
          quantity: c.quantity,
        })),
        combo_snapshots: comboSelections.map((g) => ({
          name: g.rule.name,
          price: g.rule.price,
          quantity: g.quantity,
        })),
        paid,
        change: input.received - paid,
        source: "web",
      }),
    },
  });
  lines.forEach(({ v, quantity }, i) => {
    records.push({
      table: "invoice_lines",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        document_id: documentId,
        variant_id: v.id,
        name: v.name,
        size: v.size,
        color: v.color,
        unit: v.unit,
        quantity,
        unit_price: pricing.lines.get(String(v.id))!.unitPrice,
        unit_cost: v.cost,
        discount:
          allocations[i] + pricing.lines.get(String(v.id))!.roundingDiscount,
        price_version: v.lww_key,
      },
    });
  });
  // Giao hàng giữ: đủ dòng hóa đơn rồi mới ghi sự kiện, và phải đứng trước
  // dòng xuất kho để nhả phần đang giữ (trigger của sổ kho kiểm theo thứ tự).
  if (held)
    records.push({
      table: "reservation_events",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        device_id: actor.device_id,
        document_id: held.id,
        kind: "consume",
        related_document_id: documentId,
        user_id: actor.user_id,
        reason: `Giao hàng qua ${code}`,
        created_at: nowIso,
      },
    });
  lines.forEach(({ v, quantity }) => {
    records.push({
      table: "stock_movements",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        device_id: actor.device_id,
        variant_id: v.id,
        quantity: -quantity,
        kind: "sale",
        document_id: documentId,
        reason: `Bán hàng ${code}`,
        user_id: actor.user_id,
        created_at: nowIso,
      },
    });
  });
  if (paid > 0)
    records.push({
      table: "payments",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        device_id: actor.device_id,
        document_id: documentId,
        user_id: actor.user_id,
        amount: paid,
        method: input.method,
        direction: "receive",
        created_at: nowIso,
        note: "Thanh toán khi bán (Web)",
      },
    });
  if (debt > 0) {
    const due = new Date(now.getTime() + (30 * 24 + 7) * 3600000)
      .toISOString()
      .slice(0, 10);
    records.push({
      table: "receivable_entries",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        customer_id: customerId,
        document_id: documentId,
        payment_id: null,
        amount: debt,
        due_date: due,
        created_at: nowIso,
      },
    });
  }
  if (!(await submit(db, actor, input.id, records)))
    throw new ApiError(
      409,
      "Cần đối chiếu lại hóa đơn.",
      "IDEMPOTENCY_CONFLICT",
    );
  return Response.json(
    {
      document_id: documentId,
      code,
      total,
      paid,
      debt,
      change: input.received - paid,
    },
    { status: 201 },
  );
}

// ------------------------------------------------------------- hóa đơn

export async function webInvoices(db: D1Database, webActor: Actor, url: URL) {
  checkPermission(webActor.role, "sell", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  const customer = url.searchParams.get("customer_id");
  const reorder = url.searchParams.get("reorder_id");
  if (reorder) {
    if (!customer) throw new ApiError(400, "Chọn khách hàng trước.");
    // Chỉ sao chép số lượng. Giá và số còn bán lấy ở quầy hiện tại.
    const lines = await db
      .prepare(
        `
      SELECT v.id,v.sku,v.size,v.color,v.price,v.active,p.name,p.active product_active,
        SUM(l.quantity) quantity,COALESCE(a.quantity,0) device_quantity,
        (SELECT COALESCE(SUM(r.quantity),0) FROM reservation_lines r
          WHERE r.store_id=?1 AND r.device_id=?2 AND r.variant_id=v.id AND r.expires_at>?3
          AND NOT EXISTS(SELECT 1 FROM reservation_events e WHERE e.store_id=r.store_id AND e.document_id=r.document_id)) reserved_quantity
      FROM documents d JOIN invoice_lines l ON l.store_id=d.store_id AND l.document_id=d.id
      JOIN product_variants v ON v.id=l.variant_id JOIN products p ON p.id=v.product_id
      LEFT JOIN device_stock_allocations a ON a.store_id=?1 AND a.device_id=?2 AND a.variant_id=v.id
      WHERE d.store_id=?1 AND d.customer_id=?4 AND d.id=?5 AND d.type='HD'
        AND NOT EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='CANCELLED')
      GROUP BY v.id ORDER BY MIN(l.rowid) LIMIT 51`,
      )
      .bind(
        actor.store_id,
        actor.device_id,
        new Date().toISOString(),
        customer,
        reorder,
      )
      .all<{ active: number; product_active: number; quantity: number }>();
    if (!lines.results.length)
      throw new ApiError(404, "Không tìm thấy hóa đơn còn hiệu lực của khách.");
    if (
      lines.results.length > maxSaleLines ||
      lines.results.some(
        (l) => l.quantity > 100000 || !l.active || !l.product_active,
      )
    )
      throw new ApiError(
        409,
        "Đơn có hàng ngừng bán hoặc vượt giới hạn giỏ. Vui lòng chọn lại từng size.",
      );
    return Response.json({ rows: lines.results });
  }
  const documentId = url.searchParams.get("id");
  if (documentId) {
    const doc = await db
      .prepare(
        `SELECT d.*,c.name customer_name,c.phone customer_phone,u.display_name user_name FROM documents d
        LEFT JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id LEFT JOIN users u ON u.id=d.user_id WHERE d.store_id=? AND d.id=?`,
      )
      .bind(actor.store_id, documentId)
      .first<Record<string, unknown>>();
    if (!doc) throw new ApiError(404, "Không tìm thấy hóa đơn.");
    const [lines, payments, events, debts, returned] = await db.batch([
      db
        .prepare(
          "SELECT id,name,size,color,unit,quantity,unit_price,discount FROM invoice_lines WHERE store_id=? AND document_id=? ORDER BY rowid",
        )
        .bind(actor.store_id, documentId),
      db
        .prepare(
          "SELECT id,amount,method,direction,created_at,note FROM payments WHERE store_id=? AND document_id=? ORDER BY created_at",
        )
        .bind(actor.store_id, documentId),
      db
        .prepare(
          "SELECT id,type,reason,created_at FROM document_events WHERE store_id=? AND document_id=? ORDER BY created_at",
        )
        .bind(actor.store_id, documentId),
      db
        .prepare(
          "SELECT COALESCE(SUM(amount),0) outstanding FROM receivable_ledger WHERE store_id=? AND document_id=?",
        )
        .bind(actor.store_id, documentId),
      ...(doc.type === "DT"
        ? [
            db
              .prepare(
                `SELECT l.name,l.size,l.color,l.unit,r.quantity,r.credit
                 FROM return_lines r JOIN invoice_lines l
                 ON l.store_id=r.store_id AND l.id=r.original_line_id
                 WHERE r.store_id=? AND r.document_id=? AND l.document_id=?
                 ORDER BY r.rowid`,
              )
              .bind(actor.store_id, documentId, doc.original_id),
          ]
        : []),
    ]);
    return Response.json({
      document: doc,
      returned_lines: returned?.results ?? [],
      lines: lines.results,
      payments: payments.results,
      events: events.results,
      outstanding: (debts.results[0] as { outstanding: number }).outstanding,
    });
  }
  const search = documentSearch(url),
    day = url.searchParams.get("day") ?? "";
  if (
    day &&
    (!/^\d{4}-\d{2}-\d{2}$/.test(day) ||
      !Number.isFinite(Date.parse(day)) ||
      new Date(day).toISOString().slice(0, 10) !== day)
  )
    throw new ApiError(400, "Ngày không hợp lệ.");
  const from = day
    ? new Date(Date.parse(`${day}T00:00:00.000Z`) - 7 * 3600000)
    : null;
  const rows = await db
    .prepare(
      `SELECT d.id,d.code,d.type,d.kind,d.issued_at,d.total,d.customer_id,c.name customer_name,
      COALESCE((SELECT SUM(p.amount) FROM payments p WHERE p.store_id=d.store_id AND p.document_id=d.id AND p.direction='receive'),0) paid,
      COALESCE((SELECT SUM(r.amount) FROM receivable_ledger r WHERE r.store_id=d.store_id AND r.document_id=d.id),0) outstanding,
      CASE WHEN d.type='DT' THEN json_extract(d.metadata_json,'$.refund') END refund,
      CASE WHEN d.type='DT' THEN json_extract(d.metadata_json,'$.void_original') END void_original,
      (SELECT o.type FROM documents o WHERE o.store_id=d.store_id AND o.id=d.original_id) original_type,
      EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='CANCELLED') cancelled
      FROM documents d LEFT JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id
      WHERE d.store_id=?1 AND d.type IN ('HD','DT') AND (?7='' OR d.customer_id=?7)
      AND (?2='' OR ${documentContains("d.code", 2, 3)} OR (?2 IS NOT NULL AND (${nameContains("c.name", 6)} OR instr(lower(c.phone),lower(?2)))))
      ${from ? "AND d.issued_at>=?4 AND d.issued_at<?5" : "AND ?4=?4 AND ?5=?5"}
      ORDER BY d.issued_at DESC,d.id DESC LIMIT 101 OFFSET ?8`,
    )
    .bind(
      actor.store_id,
      search.text,
      search.pattern,
      from?.toISOString() ?? "",
      from ? new Date(from.getTime() + 86400000).toISOString() : "",
      foldName(search.text ?? ""),
      customer ?? "",
      pageOffset(url, 100),
    )
    .all();
  return Response.json(resultPage(rows.results, 100));
}

// ------------------------------------------------------------ khách hàng

export async function webCustomers(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
) {
  checkPermission(webActor.role, "sell", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) {
    const name = text(body.name, "Tên khách", 160),
      phone = typeof body.phone === "string" ? body.phone.trim() : "";
    if (phone.length > 40) throw new ApiError(400, "Số điện thoại quá dài.");
    const requestId = id(body.request_id ?? uuidv7(), "Mã yêu cầu");
    const editing = body.id == null ? null : id(body.id, "Khách hàng");
    const fingerprint = await sha256(
      JSON.stringify([
        "web-customer",
        webActor.user_id,
        webActor.device_id,
        actor.store_id,
        requestId,
        editing,
        name,
        phone,
        ...("base_lww" in body ? [body.base_lww] : []),
      ]),
    );
    // Đối chiếu bản ghi tại thời điểm ghi nhận, kể cả khi khách đã được sửa sau đó.
    async function replay() {
      const saved = await db
        .prepare(
          `SELECT entity_id, json_extract(payload,'$.lww_key') version
          FROM change_feed WHERE store_id=? AND mutation_id=? AND entity_type='customers'`,
        )
        .bind(actor.store_id, requestId)
        .first<{ entity_id: string; version: string }>();
      if (!saved?.version?.endsWith(`|${actor.device_id}|${fingerprint}`)) {
        throw new ApiError(
          409,
          "Mã lưu khách hàng đã dùng cho nội dung khác.",
          "IDEMPOTENCY_CONFLICT",
        );
      }
      return Response.json({
        id: saved.entity_id,
        request_id: requestId,
        repeated: true,
      });
    }
    if (await processed(db, actor, requestId)) return replay();
    const customerId = editing ?? uuidv7();
    const existing = await db
      .prepare("SELECT kind,lww_key FROM customers WHERE store_id=? AND id=?")
      .bind(actor.store_id, customerId)
      .first<{ kind: string; lww_key: string }>();
    if (body.id != null && !existing)
      throw new ApiError(404, "Không tìm thấy khách hàng.");
    const known = editing ? null : await knownCustomer(db, actor, name, phone);
    if (known)
      throw new ApiError(
        409,
        `Đã có khách ${known.name} · ${known.phone}. Tìm khách này trong danh sách để tránh tạo trùng.`,
        "CUSTOMER_EXISTS",
      );
    // Bản sửa phải mới hơn bản đang có (LWW), kể cả khi sửa trong cùng mili giây.
    const previous = Date.parse(String(existing?.lww_key ?? "").split("|")[0]);
    const nowIso = new Date(
      Math.max(Date.now(), Number.isNaN(previous) ? 0 : previous + 1),
    ).toISOString();
    const created = await submit(
      db,
      actor,
      requestId,
      [
        {
          table: "customers",
          row: {
            id: customerId,
            store_id: actor.store_id,
            name,
            phone,
            kind: existing?.kind ?? "parent",
            updated_at: nowIso,
            lww_key: `${nowIso}|${actor.device_id}|${fingerprint}`,
          },
        },
      ],
      "base_lww" in body ? { customers: body.base_lww } : undefined,
    );
    if (!created) return replay();
    return Response.json(
      { id: customerId, request_id: requestId },
      { status: existing ? 200 : 201 },
    );
  }
  const search = limitedSearch(url);
  const size = url.searchParams.get("picker") === "1" ? 5 : 100;
  const rows = await db
    .prepare(
      `SELECT c.id,c.name,c.phone,c.kind,c.lww_key,
      COALESCE((SELECT SUM(r.amount) FROM receivable_ledger r WHERE r.store_id=c.store_id AND r.customer_id=c.id),0) debt
      FROM customers c WHERE c.store_id=?1 AND (?2='' OR instr(lower(c.phone),lower(?2)) OR ${nameContains("c.name", 3, 5)})
      ORDER BY (c.phone=?2 AND ?2!='') DESC,c.name,c.id LIMIT ?6 OFFSET ?4`,
    )
    .bind(
      actor.store_id,
      search,
      foldName(search),
      pageOffset(url, size),
      nameHint(search),
      size + 1,
    )
    .all();
  return Response.json(resultPage(rows.results, size));
}

// ------------------------------------------------------------------ kho

export async function webStock(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
) {
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) {
    checkPermission(actor.role, "stock", actor.issued_role);
    const kind = body.kind;
    if (kind !== "receipt" && kind !== "adjustment")
      throw new ApiError(400, "Loại nhập/điều chỉnh kho không hợp lệ.");
    if (
      !Array.isArray(body.lines) ||
      body.lines.length < 1 ||
      body.lines.length > 50
    )
      throw new ApiError(400, "Cần từ 1 đến 50 dòng.");
    const reason = text(body.reason, "Lý do", 200),
      mutationId = id(body.id, "Mã giao dịch"),
      nowIso = new Date().toISOString(),
      seen = new Set<string>(),
      records: SyncRecord[] = [];
    const checks = [],
      expected: (number | null)[] = [];
    for (const raw of body.lines as Record<string, unknown>[]) {
      const variant = id(raw.variant_id, "Sản phẩm"),
        quantity = raw.quantity;
      if (seen.has(variant))
        throw new ApiError(400, "Mỗi sản phẩm chỉ nhập một dòng.");
      seen.add(variant);
      if (
        typeof quantity !== "number" ||
        !Number.isSafeInteger(quantity) ||
        quantity === 0 ||
        Math.abs(quantity) > 1000000 ||
        (kind === "receipt" && quantity < 0)
      )
        throw new ApiError(400, "Số lượng không hợp lệ.");
      // Kiểm kê gửi kèm số tồn đang thấy lúc đếm để không cộng dồn nhầm.
      if (raw.expected != null && !Number.isSafeInteger(raw.expected))
        throw new ApiError(400, "Số tồn lúc kiểm kê không hợp lệ.");
      expected.push((raw.expected as number | undefined) ?? null);
      checks.push(
        db
          .prepare(
            "SELECT v.id,COALESCE(a.quantity,0) device_quantity FROM product_variants v LEFT JOIN device_stock_allocations a ON a.store_id=? AND a.device_id=? AND a.variant_id=v.id WHERE v.id=?",
          )
          .bind(actor.store_id, actor.device_id, variant),
      );
      records.push({
        table: "stock_movements",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          device_id: actor.device_id,
          variant_id: variant,
          quantity,
          kind,
          document_id: null,
          reason,
          user_id: actor.user_id,
          created_at: nowIso,
        },
      });
    }
    async function replay() {
      const stored = await db
        .prepare(
          `SELECT m.variant_id,m.quantity,m.reason,m.kind,m.user_id,m.device_id
        FROM change_feed f JOIN stock_movements m ON m.store_id=f.store_id AND m.id=f.entity_id
        WHERE f.store_id=? AND f.mutation_id=? AND f.entity_type='stock_movements' AND m.document_id IS NULL`,
        )
        .bind(actor.store_id, mutationId)
        .all();
      const prior = new Map(stored.results.map((r) => [r.variant_id, r]));
      if (
        stored.results.length !== records.length ||
        records.some(({ row }) => {
          const m = prior.get(row.variant_id);
          return (
            !m ||
            m.quantity !== row.quantity ||
            m.reason !== reason ||
            m.kind !== kind ||
            m.user_id !== actor.user_id ||
            m.device_id !== actor.device_id
          );
        })
      )
        throw new ApiError(
          409,
          "Mã giao dịch đã dùng cho nội dung khác. Kiểm tra lại tồn kho.",
          "STOCK_REQUEST_CONFLICT",
        );
      return Response.json({ ok: true, id: mutationId, repeated: true });
    }
    if (await processed(db, actor, mutationId)) return replay();
    const found = await db.batch(checks);
    found.forEach((r, i) => {
      const row = r.results?.[0] as { device_quantity: number } | undefined;
      if (!row) throw new ApiError(404, "Không tìm thấy sản phẩm.");
      if (expected[i] !== null && expected[i] !== row.device_quantity)
        throw new ApiError(
          409,
          "Tồn kho vừa thay đổi trong lúc kiểm kê. Xem lại số trên sổ rồi lưu lại.",
          "STOCK_CHANGED",
        );
      const q = records[i].row.quantity as number;
      if (q < 0 && row.device_quantity + q < 0)
        throw new ApiError(
          409,
          "Không thể giảm quá số lượng đang có trên máy này.",
          "STOCK_CONFLICT",
        );
    });
    if (!(await submit(db, actor, mutationId, records))) return replay();
    return Response.json({ ok: true, id: mutationId }, { status: 201 });
  }
  checkPermission(actor.role, "stock", actor.issued_role);
  const history = url.searchParams.get("history");
  if (history) return stockHistory(db, actor, url, id(history, "Sản phẩm"));
  const search = limitedSearch(url);
  const scanned = await scannedVariant(db, url, search);
  const rows = await db
    .prepare(
      `SELECT v.id,v.sku,v.barcode,v.price,v.size,v.color,v.unit,p.id product_id,p.name,COALESCE(b.quantity,0) store_quantity,COALESCE(a.quantity,0) device_quantity,
      COALESCE(s.low_stock_threshold,5) low_stock_threshold,
      (SELECT COALESCE(SUM(r.quantity),0) FROM reservation_lines r
        WHERE r.store_id=?1 AND r.device_id=?3 AND r.variant_id=v.id AND r.created_at<=?4 AND r.expires_at>?4
        AND NOT EXISTS(SELECT 1 FROM reservation_events e WHERE e.store_id=r.store_id AND e.document_id=r.document_id AND e.created_at<=?4)) reserved_quantity
      FROM product_variants v JOIN products p ON p.id=v.product_id
      LEFT JOIN stock_balances b ON b.store_id=?1 AND b.variant_id=v.id
      LEFT JOIN device_stock_allocations a ON a.store_id=?1 AND a.device_id=?3 AND a.variant_id=v.id
      LEFT JOIN store_variant_settings s ON s.store_id=?1 AND s.variant_id=v.id
      WHERE v.active=1 AND p.active=1
        AND ${
          scanned
            ? "v.id=?8 AND (v.barcode=?5 OR v.sku=?5)"
            : `(?5='' OR v.barcode=?5 OR ${nameContains("p.name", 2, 8, search)} OR instr(lower(v.sku),lower(?5))
          OR instr(lower(v.size),lower(?5)) OR ${nameContains("v.color", 2, 8)})`
        }
        AND (?6=0 OR COALESCE(b.quantity,0)<=COALESCE(s.low_stock_threshold,5))
      ORDER BY (v.barcode=?5 AND ?5!='') DESC,p.name,${sizeOrder},v.color,v.id LIMIT 101 OFFSET ?7`,
    )
    .bind(
      actor.store_id,
      foldName(search),
      actor.device_id,
      new Date().toISOString(),
      search,
      url.searchParams.get("low") === "1" ? 1 : 0,
      pageOffset(url, 100),
      scanned ?? nameHint(search),
    )
    .all();
  return Response.json(resultPage(rows.results, 100));
}

/** Thẻ kho của một size: mọi lần nhập, bán, trả, chuyển và số tồn sau đó. */
async function stockHistory(
  db: D1Database,
  actor: Actor,
  url: URL,
  variantId: string,
) {
  const [variant, rows] = await db.batch<Record<string, unknown>>([
    db
      .prepare(
        `SELECT v.id,v.sku,v.barcode,v.size,v.color,v.unit,p.name,
        COALESCE((SELECT quantity FROM stock_balances WHERE store_id=?1 AND variant_id=v.id),0) store_quantity,
        COALESCE((SELECT quantity FROM device_stock_allocations WHERE store_id=?1 AND device_id=?3 AND variant_id=v.id),0) device_quantity,
        (SELECT COALESCE(SUM(r.quantity),0) FROM reservation_lines r
          WHERE r.store_id=?1 AND r.device_id=?3 AND r.variant_id=v.id AND r.expires_at>?4
          AND NOT EXISTS(SELECT 1 FROM reservation_events e WHERE e.store_id=r.store_id AND e.document_id=r.document_id)) reserved_quantity
        FROM product_variants v JOIN products p ON p.id=v.product_id WHERE v.id=?2`,
      )
      .bind(
        actor.store_id,
        variantId,
        actor.device_id,
        new Date().toISOString(),
      ),
    db
      .prepare(
        `SELECT m.id,m.created_at,m.kind,m.quantity,m.balance,m.reason,m.device_id=?3 own,
        (SELECT code FROM documents d WHERE d.store_id=?1 AND d.id=m.document_id) document_code,
        (SELECT name FROM devices v WHERE v.store_id=?1 AND v.id=m.device_id) device_name,
        (SELECT display_name FROM users u WHERE u.id=m.user_id) user_name
        FROM (SELECT *,rowid position,SUM(quantity) OVER (ORDER BY created_at,rowid) balance
          FROM stock_movements WHERE store_id=?1 AND variant_id=?2) m
        ORDER BY m.created_at DESC,m.position DESC LIMIT 51 OFFSET ?4`,
      )
      .bind(actor.store_id, variantId, actor.device_id, pageOffset(url, 50)),
  ]);
  if (!variant.results[0]) throw new ApiError(404, "Không tìm thấy sản phẩm.");
  return Response.json({
    variant: variant.results[0],
    ...resultPage(rows.results, 50),
  });
}

// -------------------------------------------------------------- công nợ

export async function webDebts(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
) {
  checkPermission(webActor.role, "collect", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) {
    const requestId = id(body.id, "Mã giao dịch"),
      documentId = id(body.document_id, "Hóa đơn"),
      amount = money(body.amount),
      method = body.method ?? "cash";
    if (!amount) throw new ApiError(400, "Số tiền thu phải lớn hơn 0.");
    if (method !== "cash" && method !== "bank")
      throw new ApiError(400, "Hình thức thanh toán không hợp lệ.");
    // Liên kết mã gửi lại với khoản thu thực tế, kể cả các lần thu trước
    // khi Web hỗ trợ thử lại. Không nhận nhầm thanh toán lúc bán/đổi hàng.
    async function receipt(repeated: boolean) {
      const saved = await db
        .prepare(
          `SELECT p.document_id,p.user_id,p.device_id,p.amount,p.method,
         (SELECT SUM(r.amount) FROM receivable_ledger r WHERE r.store_id=m.store_id AND r.document_id=p.document_id) remaining
         FROM processed_mutations m
         LEFT JOIN change_feed f ON f.store_id=m.store_id AND f.mutation_id=m.id AND f.entity_type='payments'
         LEFT JOIN payments p ON p.store_id=m.store_id AND p.id=f.entity_id
           AND p.device_id=m.device_id AND p.direction='receive'
           AND NOT EXISTS (SELECT 1 FROM change_feed d WHERE d.store_id=m.store_id AND d.mutation_id=m.id AND d.entity_type='documents')
         WHERE m.store_id=? AND m.id=?`,
        )
        .bind(actor.store_id, requestId)
        .first<Record<string, unknown>>();
      if (!saved) return null;
      if (
        saved.user_id !== actor.user_id ||
        saved.device_id !== actor.device_id ||
        saved.document_id !== documentId ||
        saved.amount !== amount ||
        saved.method !== method ||
        !Number.isSafeInteger(saved.remaining)
      ) {
        throw new ApiError(
          409,
          "Không khớp khoản thu đã ghi. Đối chiếu lịch sử trước khi thu tiếp.",
          "COLLECTION_CONFLICT",
        );
      }
      return Response.json({
        ok: true,
        id: requestId,
        document_id: documentId,
        amount,
        method,
        remaining: saved.remaining,
        repeated,
      });
    }
    const prior = await receipt(true);
    if (prior) return prior;
    const debt = await db
      .prepare(
        "SELECT r.customer_id,SUM(r.amount) outstanding FROM receivable_ledger r WHERE r.store_id=? AND r.document_id=? GROUP BY r.customer_id",
      )
      .bind(actor.store_id, documentId)
      .first<{ customer_id: string; outstanding: number }>();
    if (!debt || debt.outstanding <= 0)
      throw new ApiError(409, "Hóa đơn này không còn nợ.");
    if (amount > debt.outstanding)
      throw new ApiError(
        409,
        `Số thu vượt số còn nợ (${debt.outstanding}).`,
        "BUSINESS_CONFLICT",
      );
    const nowIso = new Date().toISOString(),
      paymentId = uuidv7();
    const inserted = await submit(db, actor, requestId, [
      {
        table: "payments",
        row: {
          id: paymentId,
          store_id: actor.store_id,
          device_id: actor.device_id,
          document_id: documentId,
          user_id: actor.user_id,
          amount,
          method,
          direction: "receive",
          created_at: nowIso,
          note: "Thu công nợ (Web)",
        },
      },
      {
        table: "receivable_entries",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          customer_id: debt.customer_id,
          document_id: documentId,
          payment_id: paymentId,
          amount: -amount,
          due_date: "",
          created_at: nowIso,
        },
      },
    ]);
    const confirmed = await receipt(!inserted);
    if (!confirmed) throw new ApiError(503, "Chưa xác nhận được khoản thu.");
    return confirmed;
  }
  const customerId = url.searchParams.get("customer_id");
  if (customerId) {
    const rows = await db
      .prepare(
        `SELECT d.id,d.code,d.issued_at,d.total,SUM(r.amount) outstanding,MIN(CASE WHEN r.amount>0 THEN r.due_date END) due_date
        FROM receivable_ledger r JOIN documents d ON d.store_id=r.store_id AND d.id=r.document_id
        WHERE r.store_id=? AND r.customer_id=? GROUP BY d.id HAVING outstanding>0 ORDER BY d.issued_at`,
      )
      .bind(actor.store_id, customerId)
      .all();
    return Response.json({ rows: rows.results });
  }
  const search = limitedSearch(url);
  const late = url.searchParams.get("late") === "1";
  const today = new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10);
  const rows = await db
    .prepare(
      `SELECT c.id,c.name,c.phone,SUM(r.amount) debt,MIN(NULLIF(r.due_date,'')) due_date
      FROM receivable_report_balances r JOIN customers c ON c.store_id=r.store_id AND c.id=r.customer_id
      WHERE r.store_id=?1 AND r.amount>0 AND (?2='' OR instr(lower(c.phone),lower(?2)) OR ${nameContains("c.name", 3, 6)})
      GROUP BY c.id HAVING (?4='' OR MIN(NULLIF(r.due_date,'')) < ?4)
      ORDER BY debt DESC,c.id LIMIT 201 OFFSET ?5`,
    )
    .bind(
      actor.store_id,
      search,
      foldName(search),
      late ? today : "",
      pageOffset(url, 200),
      nameHint(search),
    )
    .all();
  return Response.json(resultPage(rows.results, 200));
}
