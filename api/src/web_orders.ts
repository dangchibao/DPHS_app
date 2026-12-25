import type { Actor } from "./auth";
import { ApiError, checkPermission, money, sha256, text } from "./security";
import type { SyncRecord } from "./sync";
import { parseTailorConfig, tailorFee, measurementFields } from "./tailoring";
import { settleReturn, shareCredit } from "./returns_pricing";
import { schoolDetails } from "./web_returns";
import {
  counterActor,
  id as safeId,
  documentSearch,
  knownCustomer,
  pageOffset,
  resultPage,
  foldName,
  nameContains,
  documentContains,
  nextCode,
  requireWeb,
  reservedQuantity,
  retryNumber,
  submit,
  uuidv7,
} from "./web_ops";

/**
 * Giữ hàng và đặt may riêng (có tiền cọc) trên Web. Dựng đúng phiếu DH/MR như
 * máy native rồi đi qua `push` để máy chủ kiểm lại giá, tồn và công nợ.
 */

const STATES = `CASE WHEN EXISTS(SELECT 1 FROM reservation_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.kind='consume') THEN 'delivered'
  WHEN EXISTS(SELECT 1 FROM reservation_events e WHERE e.store_id=d.store_id AND e.document_id=d.id) THEN 'released'
  WHEN json_extract(d.metadata_json,'$.expires_at')<=?2 THEN 'expired' ELSE 'active' END`;

// Cùng mã chỉ báo thành công khi đúng người, trình duyệt và nội dung gốc.
function orderRequestHash(webActor: Actor, body: Record<string, unknown>) {
  return sha256(
    JSON.stringify([webActor.user_id, webActor.device_id, body], (_, v) =>
      v && typeof v === "object" && !Array.isArray(v)
        ? Object.fromEntries(
            Object.keys(v)
              .sort()
              .map((k) => [k, v[k]]),
          )
        : v,
    ),
  );
}

function customerOf(
  db: D1Database,
  actor: Actor,
  customerId: string,
): Promise<{ name: string; phone: string } | null> {
  return db
    .prepare("SELECT name,phone FROM customers WHERE store_id=? AND id=?")
    .bind(actor.store_id, customerId)
    .first<{ name: string; phone: string }>();
}

function items(raw: unknown, max: number) {
  if (!Array.isArray(raw) || !raw.length || raw.length > max)
    throw new ApiError(400, `Chọn từ 1 đến ${max} mặt hàng.`);
  const merged = new Map<string, number>();
  for (const entry of raw) {
    const e = (entry ?? {}) as Record<string, unknown>;
    const variant = safeId(e.variant_id, "Mặt hàng");
    if (
      !Number.isSafeInteger(e.quantity) ||
      Number(e.quantity) < 1 ||
      Number(e.quantity) > 100000
    )
      throw new ApiError(400, "Số lượng phải là số nguyên dương.");
    merged.set(variant, (merged.get(variant) ?? 0) + Number(e.quantity));
  }
  return [...merged].map(([variant_id, quantity]) => ({
    variant_id,
    quantity,
  }));
}

async function variantRows(db: D1Database, ids: string[]) {
  const rows = await db.batch(
    ids.map((variantId) =>
      db
        .prepare(
          `SELECT v.id,v.size,v.color,v.unit,v.cost,v.price,v.lww_key,p.name,p.school_year,
          (SELECT COUNT(*) FROM variant_price_history h WHERE h.variant_id=v.id AND h.version=v.lww_key) has_history
          FROM product_variants v JOIN products p ON p.id=v.product_id WHERE v.id=? AND v.active=1 AND p.active=1`,
        )
        .bind(variantId),
    ),
  );
  return rows.map((r) => {
    const v = r.results?.[0] as Record<string, any> | undefined;
    if (!v)
      throw new ApiError(409, "Sản phẩm đã ngừng bán hoặc không tồn tại.");
    if (!v.has_history)
      throw new ApiError(
        409,
        "Giá sản phẩm chưa được ghi nhận. Lưu lại giá ở Sản phẩm.",
        "PRICE_VERSION",
      );
    return v;
  });
}

/** Khách có sẵn hoặc tạo mới theo tên (thêm bản ghi customers vào `records`). */
async function resolveCustomer(
  db: D1Database,
  actor: Actor,
  body: Record<string, unknown>,
  records: SyncRecord[],
  nowIso: string,
  required: boolean,
) {
  const customerId = body.customer_id == null ? null : String(body.customer_id);
  if (customerId) {
    const c = await customerOf(db, actor, safeId(customerId, "Khách hàng"));
    if (!c) throw new ApiError(404, "Không tìm thấy khách hàng.");
    return { id: customerId, name: c.name, phone: c.phone };
  }
  const name =
      typeof body.customer_name === "string" ? body.customer_name.trim() : "",
    phone = typeof body.phone === "string" ? body.phone.trim() : "";
  if (!name) {
    if (required) throw new ApiError(400, "Cần chọn hoặc nhập tên khách hàng.");
    return null;
  }
  if (phone.length > 40) throw new ApiError(400, "Số điện thoại quá dài.");
  const known = await knownCustomer(db, actor, name, phone);
  if (known) return known;
  const created = uuidv7();
  records.push({
    table: "customers",
    row: {
      id: created,
      store_id: actor.store_id,
      name: text(name, "Tên khách", 160),
      phone,
      kind: "parent",
      updated_at: nowIso,
      lww_key: `${nowIso}|${actor.device_id}|${created}`,
    },
  });
  return { id: created, name, phone };
}

// ------------------------------------------------------------ giữ hàng

export function webReservations(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  return retryNumber(null, () => reservations(db, webActor, url, body));
}

async function reservations(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  checkPermission(webActor.role, "reserve", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  const nowIso = new Date().toISOString();
  if (body) {
    if (body.action === "release") {
      const documentId = safeId(body.id, "Phiếu giữ"),
        requestId = safeId(body.request_id ?? uuidv7(), "Mã giải phóng"),
        reason = text(body.reason, "Lý do giải phóng", 200);
      const dh = await db
        .prepare(
          "SELECT d.id,d.issued_at FROM documents d WHERE d.store_id=? AND d.device_id=? AND d.id=? AND d.type='DH' AND d.kind='reservation'",
        )
        .bind(actor.store_id, actor.device_id, documentId)
        .first<{ id: string; issued_at: string }>();
      if (!dh)
        throw new ApiError(
          404,
          "Chỉ giải phóng được phiếu giữ lập trên Web. Phiếu của máy khác hãy giải phóng trên máy đó.",
        );
      // Tách mã yêu cầu khỏi mã phiếu. Quầy Web dùng chung cho nhiều trình duyệt.
      const releaseId = await orderRequestHash(webActor, {
        action: "release",
        requestId,
        documentId,
        reason,
      });
      const receipt = { id: documentId, request_id: requestId, released: true };
      const conflict = () =>
        new ApiError(
          409,
          "Phiếu đã giao, đã giải phóng hoặc mã yêu cầu đã dùng. Kiểm tra lại phiếu giữ.",
          "RESERVATION_CONFLICT",
        );
      const replay = async () => {
        const event = await db
          .prepare(
            "SELECT id,kind,device_id,user_id,reason FROM reservation_events WHERE store_id=? AND document_id=?",
          )
          .bind(actor.store_id, documentId)
          .first();
        if (!event) return null;
        if (
          event.id !== releaseId ||
          event.kind !== "release" ||
          event.device_id !== actor.device_id ||
          event.user_id !== actor.user_id ||
          event.reason !== reason
        )
          throw conflict();
        return Response.json({ ...receipt, repeated: true });
      };
      const prior = await replay();
      if (prior) return prior;
      let inserted: boolean;
      try {
        inserted = await submit(db, actor, requestId, [
          {
            table: "reservation_events",
            row: {
              id: releaseId,
              store_id: actor.store_id,
              device_id: actor.device_id,
              document_id: documentId,
              kind: "release",
              related_document_id: null,
              user_id: actor.user_id,
              reason,
              created_at: nowIso,
            },
          },
        ]);
      } catch (error) {
        const confirmed = await replay();
        if (confirmed) return confirmed;
        throw error;
      }
      if (!inserted) {
        const confirmed = await replay();
        if (!confirmed) throw conflict();
        return confirmed;
      }
      return Response.json(receipt);
    }
    checkPermission(webActor.role, "sell", webActor.issued_role);
    const mutationId = safeId(body.id ?? uuidv7(), "Mã giữ hàng"),
      duration = Number(body.hours ?? 24),
      notes = typeof body.notes === "string" ? body.notes.trim() : "";
    if (
      !Number.isFinite(duration) ||
      duration < 1 / 60 ||
      duration > 24 * 30 ||
      notes.length > 1000
    )
      throw new ApiError(400, "Thời hạn giữ từ 1 phút đến 30 ngày.");
    const requestHash = await orderRequestHash(webActor, body);
    const conflict = () =>
      new ApiError(
        409,
        "Mã giữ hàng đã dùng. Đối chiếu phiếu cũ trước khi giữ thêm.",
        "RESERVATION_CONFLICT",
      );
    async function replay() {
      const prior = await db
        .prepare(
          "SELECT id,code,metadata_json FROM documents WHERE store_id=? AND id=? AND device_id=? AND type='DH' AND kind='reservation'",
        )
        .bind(actor.store_id, mutationId, actor.device_id)
        .first<{ id: string; code: string; metadata_json: string }>();
      if (!prior) return null;
      const snapshot = JSON.parse(prior.metadata_json);
      if (snapshot.request_hash !== requestHash) throw conflict();
      return Response.json({
        document_id: prior.id,
        code: prior.code,
        expires_at: snapshot.expires_at,
        repeated: true,
      });
    }
    const prior = await replay();
    if (prior) return prior;
    const lines = items(body.items, 20),
      variants = await variantRows(
        db,
        lines.map((l) => l.variant_id),
      );
    const records: SyncRecord[] = [];
    const customer = await resolveCustomer(
      db,
      actor,
      body,
      records,
      nowIso,
      true,
    );
    const expiry = new Date(Date.now() + duration * 3600000).toISOString();
    let total = 0n;
    for (let i = 0; i < lines.length; i++) {
      const v = variants[i],
        allocation = await db
          .prepare(
            "SELECT quantity FROM device_stock_allocations WHERE store_id=? AND device_id=? AND variant_id=?",
          )
          .bind(actor.store_id, actor.device_id, v.id)
          .first<{ quantity: number }>();
      const available =
        (allocation?.quantity ?? 0) -
        (await reservedQuantity(db, actor, v.id, nowIso));
      if (available < lines[i].quantity)
        throw new ApiError(
          409,
          `${v.name} ${v.size}/${v.color}: quầy trình duyệt chỉ còn ${available} có thể giữ.`,
          "STOCK_CONFLICT",
        );
      total += BigInt(v.price) * BigInt(lines[i].quantity);
    }
    const code = await nextCode(db, actor, "DH", new Date(nowIso));
    records.push({
      table: "documents",
      row: {
        id: mutationId,
        store_id: actor.store_id,
        device_id: actor.device_id,
        type: "DH",
        kind: "reservation",
        code,
        issued_at: nowIso,
        user_id: actor.user_id,
        customer_id: customer!.id,
        original_id: null,
        subtotal: money(Number(total)),
        discount: 0,
        total: Number(total),
        school_year: variants[0].school_year,
        metadata_json: JSON.stringify({
          expires_at: expiry,
          request_hash: requestHash,
          notes,
          customer_name: customer!.name,
          phone: customer!.phone,
          source: "web",
        }),
      },
    });
    lines.forEach((line, i) => {
      const v = variants[i];
      records.push({
        table: "invoice_lines",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          document_id: mutationId,
          variant_id: v.id,
          name: v.name,
          size: v.size,
          color: v.color,
          unit: v.unit,
          quantity: line.quantity,
          unit_price: v.price,
          unit_cost: v.cost,
          discount: 0,
          price_version: v.lww_key,
        },
      });
      records.push({
        table: "reservation_lines",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          device_id: actor.device_id,
          document_id: mutationId,
          variant_id: v.id,
          quantity: line.quantity,
          expires_at: expiry,
          created_at: nowIso,
        },
      });
    });
    let created: boolean;
    try {
      created = await submit(db, actor, mutationId, records);
    } catch (error) {
      // Hai lượt cùng mã có thể cùng vượt qua lần đọc đầu.
      const saved = await replay();
      if (saved) return saved;
      throw error;
    }
    if (!created) {
      const saved = await replay();
      if (saved) return saved;
      throw conflict();
    }
    return Response.json(
      { document_id: mutationId, code, expires_at: expiry },
      { status: 201 },
    );
  }
  const documentId = url.searchParams.get("id");
  if (documentId) {
    const doc = await db
      .prepare(
        `SELECT d.id,d.code,d.issued_at,d.total,d.device_id,d.customer_id,c.name customer_name,c.phone customer_phone,
        json_extract(d.metadata_json,'$.expires_at') expires_at,json_extract(d.metadata_json,'$.notes') notes,${STATES} state
        FROM documents d LEFT JOIN customers c ON c.id=d.customer_id
        WHERE d.store_id=?1 AND d.id=?3 AND d.type='DH' AND d.kind='reservation'`,
      )
      .bind(actor.store_id, nowIso, documentId)
      .first<Record<string, unknown>>();
    if (!doc) throw new ApiError(404, "Không tìm thấy phiếu giữ hàng.");
    const lines = await db
      .prepare(
        "SELECT variant_id,name,size,color,unit,quantity,unit_price FROM invoice_lines WHERE document_id=? ORDER BY rowid",
      )
      .bind(documentId)
      .all();
    return Response.json({
      document: { ...doc, own: doc.device_id === actor.device_id },
      lines: lines.results,
    });
  }
  const search = documentSearch(url);
  const rows = await db
    .prepare(
      `SELECT d.id,d.code,d.issued_at,d.total,d.device_id=?4 own,c.name customer_name,c.phone customer_phone,
      json_extract(d.metadata_json,'$.expires_at') expires_at,${STATES} state
      FROM documents d LEFT JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id
      WHERE d.store_id=?1 AND d.type='DH' AND d.kind='reservation'
      AND (?3='' OR ${documentContains("d.code", 3, 5)} OR (?3 IS NOT NULL AND (${nameContains("c.name", 6)} OR instr(lower(c.phone),lower(?3)))))
      AND (?7=0 OR (${STATES})='active')
      ORDER BY d.issued_at DESC, d.id DESC LIMIT 201 OFFSET ?8`,
    )
    .bind(
      actor.store_id,
      nowIso,
      search.text,
      actor.device_id,
      search.pattern,
      foldName(search.text ?? ""),
      url.searchParams.get("active") === "1" ? 1 : 0,
      pageOffset(url, 200),
    )
    .all();
  return Response.json(resultPage(rows.results, 200));
}

// ------------------------------------------------------------- may riêng

const STEPS = ["TAILOR_SEWING", "TAILOR_READY", "TAILOR_DELIVERED"];

export async function webTailoring(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
) {
  checkPermission(webActor.role, "tailoring", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  const nowIso = new Date().toISOString();
  if (body?.action === "advance") {
    const documentId = safeId(body.document_id, "Đơn may"),
      next = Number(body.next_status),
      reason = text(body.reason, "Ghi chú", 200);
    if (!Number.isInteger(next) || next < 1 || next > 3)
      throw new ApiError(400, "Trạng thái tiếp theo không hợp lệ.");
    const eventId = safeId(body.id ?? uuidv7(), "Mã cập nhật");
    const prior = await db
      .prepare(
        "SELECT document_id,type,reason,user_id FROM document_events WHERE store_id=? AND id=?",
      )
      .bind(actor.store_id, eventId)
      .first<{
        document_id: string;
        type: string;
        reason: string;
        user_id: string;
      }>();
    if (prior) {
      if (
        prior.document_id !== documentId ||
        prior.type !== STEPS[next - 1] ||
        prior.reason !== reason ||
        prior.user_id !== actor.user_id
      )
        throw new ApiError(
          409,
          "Mã cập nhật đã dùng cho thao tác khác.",
          "TAILORING_CONFLICT",
        );
      return Response.json({
        id: eventId,
        document_id: documentId,
        status: next,
        repeated: true,
      });
    }
    const order = await db
      .prepare(
        "SELECT issued_at FROM documents WHERE store_id=? AND id=? AND type='MR' AND kind='tailoring'",
      )
      .bind(actor.store_id, documentId)
      .first<{ issued_at: string }>();
    if (!order) throw new ApiError(404, "Không tìm thấy đơn may.");
    const events = await db
      .prepare(
        "SELECT type FROM document_events WHERE store_id=? AND document_id=?",
      )
      .bind(actor.store_id, documentId)
      .all<{ type: string }>();
    if (events.results.some((event) => event.type === "CANCELLED"))
      throw new ApiError(
        409,
        "Đơn may đã hủy nên không chuyển bước được.",
        "STALE_EDIT",
      );
    let status = 0;
    for (const event of events.results)
      status = Math.max(status, STEPS.indexOf(event.type) + 1);
    if (status !== next - 1)
      throw new ApiError(
        409,
        "Trạng thái đơn may đã thay đổi. Đóng và mở lại đơn để xem bước hiện tại.",
        "STALE_EDIT",
      );
    if (
      !(await submit(db, actor, eventId, [
        {
          table: "document_events",
          row: {
            id: eventId,
            store_id: actor.store_id,
            document_id: documentId,
            type: STEPS[next - 1],
            related_id: null,
            reason,
            user_id: actor.user_id,
            created_at: nowIso,
          },
        },
      ]))
    )
      throw new ApiError(
        409,
        "Kiểm tra lại trạng thái đơn may.",
        "TAILORING_CONFLICT",
      );
    return Response.json({
      id: eventId,
      document_id: documentId,
      status: next,
    });
  }
  if (body?.action === "cancel")
    return retryNumber("TAILORING_CHANGED", () =>
      cancelTailoring(db, webActor, actor, body),
    );
  if (body)
    return retryNumber("TAILORING_CONFLICT", () =>
      createTailoring(db, webActor, actor, body),
    );
  const documentId = url.searchParams.get("id");
  if (documentId) {
    const order = await db
      .prepare(
        `SELECT d.id,d.code,d.issued_at,d.total,d.customer_id,c.name customer_name,c.phone,d.metadata_json,
        COALESCE((SELECT SUM(r.amount) FROM receivable_ledger r WHERE r.store_id=d.store_id AND r.document_id=d.id),0) debt
        FROM documents d JOIN customers c ON c.id=d.customer_id
        WHERE d.store_id=? AND d.id=? AND d.type='MR' AND d.kind='tailoring'`,
      )
      .bind(actor.store_id, documentId)
      .first<Record<string, any>>();
    if (!order) throw new ApiError(404, "Không tìm thấy đơn may.");
    const [lines, payments, events, cancelled] = await db.batch([
      db
        .prepare(
          "SELECT name,color,unit,quantity,unit_price FROM invoice_lines WHERE document_id=? ORDER BY rowid",
        )
        .bind(documentId),
      db
        .prepare(
          "SELECT amount,method,direction,created_at,note FROM payments WHERE document_id=? ORDER BY created_at",
        )
        .bind(documentId),
      db
        .prepare(
          "SELECT type,reason,created_at FROM document_events WHERE document_id=? ORDER BY created_at",
        )
        .bind(documentId),
      db
        .prepare(
          `SELECT t.id document_id,t.code,e.reason,e.created_at,u.display_name user_name,
          json_extract(t.metadata_json,'$.refund') refund,
          json_extract(t.metadata_json,'$.deposit_kept') kept,
          json_extract(t.metadata_json,'$.debt_offset') debt_cleared,
          (SELECT p.method FROM payments p WHERE p.store_id=t.store_id AND p.document_id=t.id) method
          FROM document_events e JOIN documents t ON t.store_id=e.store_id AND t.id=e.related_id
          LEFT JOIN users u ON u.id=e.user_id
          WHERE e.store_id=? AND e.document_id=? AND e.type='CANCELLED'`,
        )
        .bind(actor.store_id, documentId),
    ]);
    const metadata = JSON.parse(order.metadata_json);
    delete order.metadata_json;
    return Response.json({
      order: { ...order, tailoring: metadata.tailoring },
      lines: lines.results,
      payments: payments.results,
      events: events.results,
      cancellation: cancelled.results[0] ?? null,
    });
  }
  if (url.searchParams.get("rules")) {
    const rules = await db
      .prepare(
        "SELECT id,name,config_json,lww_key FROM tailoring_rules WHERE store_id=? AND active=1 ORDER BY name",
      )
      .bind(actor.store_id)
      .all<{
        id: string;
        name: string;
        config_json: string;
        lww_key: string;
      }>();
    return Response.json({
      rows: rules.results.map((r) => ({
        id: r.id,
        name: r.name,
        config: JSON.parse(r.config_json),
      })),
    });
  }
  const search = documentSearch(url);
  const progress = url.searchParams.get("status") ?? "";
  if (progress && !/^([0-3]|cancelled)$/.test(progress))
    throw new ApiError(400, "Trạng thái đơn may không hợp lệ.");
  const overdue = url.searchParams.get("late") === "1";
  const today = new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10);
  const rows = await db
    .prepare(
      `SELECT * FROM (SELECT d.id,d.code,d.issued_at,d.total,c.name customer_name,c.phone,json_extract(d.metadata_json,'$.tailoring.due_date') due_date,
      CASE WHEN EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='TAILOR_DELIVERED') THEN 3
        WHEN EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='TAILOR_READY') THEN 2
        WHEN EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='TAILOR_SEWING') THEN 1 ELSE 0 END status,
      EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='CANCELLED') cancelled,
      COALESCE((SELECT SUM(r.amount) FROM receivable_ledger r WHERE r.store_id=d.store_id AND r.document_id=d.id),0) debt
      FROM documents d JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id
      WHERE d.store_id=?1 AND d.type='MR' AND d.kind='tailoring'
      AND (?2='' OR ${documentContains("d.code", 2, 3)} OR (?2 IS NOT NULL AND (${nameContains("c.name", 4)} OR instr(lower(c.phone),lower(?2)))))
      ) WHERE (?5='' OR CASE cancelled WHEN 1 THEN 'cancelled' ELSE CAST(status AS TEXT) END=?5)
      AND (?6='' OR (cancelled=0 AND status<>3 AND due_date<>'' AND due_date<?6))
      ORDER BY issued_at DESC,id DESC LIMIT 301 OFFSET ?7`,
    )
    .bind(
      actor.store_id,
      search.text,
      search.pattern,
      foldName(search.text ?? ""),
      progress,
      overdue ? today : "",
      pageOffset(url, 300),
    )
    .all();
  return Response.json(resultPage(rows.results, 300));
}

/**
 * Hủy đơn may. Nhân viên nhập số tiền trả lại khách; phần đã thu còn lại cửa
 * hàng giữ và vẫn là doanh thu. Phần chưa thu được xóa khỏi công nợ. Tồn kho
 * không đổi vì lúc nhận đơn may cũng không trừ kho. Dùng cùng phiếu DT và sự
 * kiện CANCELLED với hủy hóa đơn nên báo cáo, lương và sổ tiền tính như mọi
 * phiếu nhận lại hàng.
 */
async function cancelTailoring(
  db: D1Database,
  webActor: Actor,
  actor: Actor,
  body: Record<string, unknown>,
) {
  checkPermission(webActor.role, "voidInvoice", webActor.issued_role);
  const cancelId = safeId(body.id, "Mã phiếu hủy"),
    documentId = safeId(body.document_id, "Đơn may"),
    reason = text(body.reason, "Lý do hủy"),
    refund = money(body.refund),
    seenPaid = money(body.expected_paid),
    method = body.method ?? "cash";
  if (method !== "cash" && method !== "bank")
    throw new ApiError(400, "Hình thức trả tiền không hợp lệ.");
  const requestHash = await orderRequestHash(webActor, body);
  const outcome = (code: string, m: Record<string, unknown>) => ({
    id: cancelId,
    document_id: documentId,
    code,
    cancelled: true,
    refund: m.refund,
    kept: m.deposit_kept,
    debt_cleared: m.debt_offset,
  });
  const prior = await db
    .prepare(
      "SELECT code,metadata_json FROM documents WHERE store_id=? AND id=?",
    )
    .bind(actor.store_id, cancelId)
    .first<{ code: string; metadata_json: string }>();
  if (prior) {
    const m = JSON.parse(prior.metadata_json);
    if (m.return_hash !== requestHash)
      throw new ApiError(
        409,
        "Mã phiếu hủy đã dùng. Mở lại đơn may để kiểm tra.",
        "TAILORING_CONFLICT",
      );
    return Response.json({ ...outcome(prior.code, m), repeated: true });
  }
  const order = await db
    .prepare(
      `SELECT d.code,d.issued_at,d.total,d.customer_id,d.school_year,d.metadata_json,c.name customer_name,c.phone,
      COALESCE((SELECT SUM(r.amount) FROM receivable_ledger r WHERE r.store_id=d.store_id AND r.document_id=d.id),0) debt,
      EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='CANCELLED') cancelled,
      EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='TAILOR_DELIVERED') delivered
      FROM documents d JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id
      WHERE d.store_id=? AND d.id=? AND d.type='MR' AND d.kind='tailoring'`,
    )
    .bind(actor.store_id, documentId)
    .first<{
      code: string;
      issued_at: string;
      total: number;
      customer_id: string;
      school_year: string;
      metadata_json: string;
      customer_name: string;
      phone: string;
      debt: number;
      cancelled: number;
      delivered: number;
    }>();
  if (!order) throw new ApiError(404, "Không tìm thấy đơn may.");
  if (order.cancelled)
    throw new ApiError(409, "Đơn may này đã hủy trước đó.", "STALE_EDIT");
  if (order.delivered)
    throw new ApiError(
      409,
      "Đơn may đã giao khách nên không hủy được.",
      "STALE_EDIT",
    );
  const paid = order.total - order.debt;
  if (seenPaid !== paid)
    throw new ApiError(
      409,
      "Số tiền khách đã trả vừa thay đổi. Đóng và mở lại đơn để xem số mới.",
      "STALE_EDIT",
    );
  if (refund > paid)
    throw new ApiError(400, "Tiền trả lại không được vượt số khách đã trả.");
  const nowIso = new Date().toISOString();
  if (Date.parse(nowIso) < Date.parse(order.issued_at))
    throw new ApiError(409, "Đồng hồ máy chủ trước ngày nhận đơn may.");
  const lines = await db
    .prepare(
      "SELECT id,quantity,unit_price*quantity-discount net FROM invoice_lines WHERE store_id=? AND document_id=? ORDER BY rowid",
    )
    .bind(actor.store_id, documentId)
    .all<{ id: string; quantity: number; net: number }>();
  // Trừ cho khách đúng phần nợ được xóa cộng tiền trả lại. Phần giữ lại không
  // nằm trong tổng này nên còn nguyên trong doanh thu của đơn.
  const credit = order.debt + refund,
    shares = shareCredit(lines.results, credit),
    settlement = settleReturn(order.debt, credit, 0, 0),
    code = await nextCode(db, actor, "DT", new Date(nowIso));
  const metadata = {
    ...schoolDetails(JSON.parse(order.metadata_json)),
    return_hash: requestHash,
    original_code: order.code,
    reason,
    void_original: true,
    replacements: [],
    returned_value: credit,
    replacement_value: 0,
    ...settlement,
    deposit_kept: paid - refund,
    customer_name: order.customer_name,
    phone: order.phone,
    new_customer: false,
    source: "web",
  };
  const records: SyncRecord[] = [
    {
      table: "documents",
      row: {
        id: cancelId,
        store_id: actor.store_id,
        device_id: actor.device_id,
        type: "DT",
        kind: "return",
        code,
        issued_at: nowIso,
        user_id: actor.user_id,
        customer_id: order.customer_id,
        original_id: documentId,
        subtotal: settlement.total,
        discount: 0,
        total: settlement.total,
        school_year: order.school_year,
        metadata_json: JSON.stringify(metadata),
      },
    },
  ];
  for (const line of lines.results)
    records.push({
      table: "return_lines",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        document_id: cancelId,
        original_line_id: line.id,
        quantity: line.quantity,
        credit: shares.get(line.id)!,
        base_returned: 0,
      },
    });
  if (refund > 0)
    records.push({
      table: "payments",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        device_id: actor.device_id,
        document_id: cancelId,
        user_id: actor.user_id,
        amount: refund,
        method,
        direction: "refund",
        created_at: nowIso,
        note: reason,
      },
    });
  if (order.debt > 0)
    records.push({
      table: "receivable_adjustments",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        customer_id: order.customer_id,
        document_id: documentId,
        credit_document_id: cancelId,
        amount: -order.debt,
        created_at: nowIso,
      },
    });
  records.push({
    table: "document_events",
    row: {
      id: uuidv7(),
      store_id: actor.store_id,
      document_id: documentId,
      type: "CANCELLED",
      related_id: cancelId,
      reason,
      user_id: actor.user_id,
      created_at: nowIso,
    },
  });
  let created: boolean;
  try {
    created = await submit(db, actor, cancelId, records);
  } catch (error) {
    // Quầy khác vừa hủy, giao hoặc thu nợ đúng đơn này giữa lúc đọc và lúc ghi.
    // D1 chưa ghi gì: chạy lại từ đầu để đọc đơn mới và báo đúng lý do.
    if (error instanceof ApiError && [400, 409].includes(error.status))
      throw new ApiError(409, error.message, "TAILORING_CHANGED");
    if (
      /RETURN_QUANTITY_CONFLICT|RECEIVABLE_OVERPAYMENT|TAILOR_HANDED_OVER|UNIQUE constraint failed: document_events\./.test(
        String(error),
      )
    )
      throw new ApiError(
        409,
        "Đơn may vừa được cập nhật ở quầy khác. Đóng và mở lại đơn để kiểm tra.",
        "TAILORING_CHANGED",
      );
    throw error;
  }
  if (!created)
    throw new ApiError(
      409,
      "Kiểm tra lại đơn may trước khi hủy lần nữa.",
      "TAILORING_CHANGED",
    );
  return Response.json(outcome(code, metadata), { status: 201 });
}

async function createTailoring(
  db: D1Database,
  webActor: Actor,
  actor: Actor,
  body: Record<string, unknown>,
) {
  const nowIso = new Date().toISOString();
  checkPermission(webActor.role, "sell", webActor.issued_role);
  const documentId = safeId(body.id, "Mã đơn may");
  const requestHash = await orderRequestHash(webActor, body);
  const prior = await db
    .prepare(
      "SELECT id,code,total,metadata_json FROM documents WHERE store_id=? AND id=? AND type='MR'",
    )
    .bind(actor.store_id, documentId)
    .first<{
      id: string;
      code: string;
      total: number;
      metadata_json: string;
    }>();
  if (prior) {
    const m = JSON.parse(prior.metadata_json);
    if (m.request_hash !== requestHash)
      throw new ApiError(
        409,
        "Mã đơn đã được sử dụng. Kiểm tra đơn may trước khi tạo lại.",
        "TAILORING_CONFLICT",
      );
    return Response.json({
      document_id: prior.id,
      code: prior.code,
      total: prior.total,
      paid: m.paid,
      change: m.change,
      debt: prior.total - m.paid,
      repeated: true,
    });
  }
  const method = body.method ?? "cash";
  if (method !== "cash" && method !== "bank")
    throw new ApiError(400, "Hình thức thanh toán không hợp lệ.");
  const received = money(body.received ?? 0),
    notes = typeof body.notes === "string" ? body.notes.trim() : "",
    dueDate = String(body.due_date ?? "");
  const today = new Date(Date.parse(nowIso) + 7 * 3600000)
    .toISOString()
    .slice(0, 10);
  if (
    notes.length > 4000 ||
    !/^\d{4}-\d{2}-\d{2}$/.test(dueDate) ||
    Number.isNaN(Date.parse(dueDate)) ||
    new Date(`${dueDate}T00:00:00.000Z`).toISOString().slice(0, 10) !==
      dueDate ||
    dueDate < today
  )
    throw new ApiError(400, "Ngày hẹn không được trước ngày nhận.");
  const lines = items(body.items, 20);
  const rule = await db
    .prepare(
      "SELECT id,name,config_json,lww_key FROM tailoring_rules WHERE store_id=? AND id=? AND active=1",
    )
    .bind(actor.store_id, safeId(body.rule_id, "Bảng phụ thu"))
    .first<{
      id: string;
      name: string;
      config_json: string;
      lww_key: string;
    }>();
  if (!rule) throw new ApiError(409, "Chọn bảng phụ thu đang áp dụng.");
  const config = parseTailorConfig(JSON.parse(rule.config_json));
  const options = Array.isArray(body.options) ? body.options : [];
  const measurements = (body.measurements ?? {}) as Record<string, unknown>;
  const fee = tailorFee(config, measurements, options);
  const variants = await variantRows(
    db,
    lines.map((l) => l.variant_id),
  );
  let total = 0n;
  lines.forEach((line, i) => {
    total += (BigInt(variants[i].price) + BigInt(fee)) * BigInt(line.quantity);
  });
  const sum = money(Number(total)),
    paid = Math.min(received, sum);
  if (method === "bank" && received > sum)
    throw new ApiError(
      400,
      "Tiền chuyển khoản vượt tổng đơn may.",
      "TAILORING_OVERPAYMENT",
    );
  if (body.expected_total != null && Number(body.expected_total) !== sum)
    throw new ApiError(409, "Giá/phụ thu đã thay đổi. Kiểm tra lại tổng tiền.");
  const records: SyncRecord[] = [];
  const customer = await resolveCustomer(
    db,
    actor,
    body,
    records,
    nowIso,
    true,
  );
  const code = await nextCode(db, actor, "MR", new Date(nowIso));
  records.push({
    table: "documents",
    row: {
      id: documentId,
      store_id: actor.store_id,
      device_id: actor.device_id,
      type: "MR",
      kind: "tailoring",
      code,
      issued_at: nowIso,
      user_id: actor.user_id,
      customer_id: customer!.id,
      original_id: null,
      subtotal: sum,
      discount: 0,
      total: sum,
      school_year: variants[0].school_year,
      metadata_json: JSON.stringify({
        request_hash: requestHash,
        customer_name: customer!.name,
        phone: customer!.phone,
        tailoring: {
          rule: { id: rule.id, version: rule.lww_key },
          rule_name: rule.name,
          measurements: Object.fromEntries(
            measurementFields.map((k) => [k, measurements[k]]),
          ),
          options,
          option_labels: (options as string[]).map(
            (k) => config.options[k].label,
          ),
          per_unit_fee: fee,
          due_date: dueDate,
          notes,
        },
        paid,
        change: received - paid,
        source: "web",
      }),
    },
  });
  lines.forEach((line, i) => {
    const v = variants[i];
    records.push({
      table: "invoice_lines",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        document_id: documentId,
        variant_id: v.id,
        name: v.name,
        size: "May riêng",
        color: v.color,
        unit: v.unit,
        quantity: line.quantity,
        unit_price: v.price + fee,
        unit_cost: v.cost,
        discount: 0,
        price_version: v.lww_key,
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
        method,
        direction: "receive",
        created_at: nowIso,
        note: "Đặt cọc / thanh toán may riêng",
      },
    });
  if (paid < sum)
    records.push({
      table: "receivable_entries",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        customer_id: customer!.id,
        document_id: documentId,
        payment_id: null,
        amount: sum - paid,
        due_date: dueDate,
        created_at: nowIso,
      },
    });
  if (!(await submit(db, actor, documentId, records)))
    throw new ApiError(
      409,
      "Kiểm tra đơn may đã lưu trước khi thử lại.",
      "TAILORING_CONFLICT",
    );
  return Response.json(
    {
      document_id: documentId,
      code,
      total: sum,
      paid,
      debt: sum - paid,
      change: received - paid,
    },
    { status: 201 },
  );
}
