import type { Actor } from "./auth";
import { ApiError, checkPermission, sha256, text } from "./security";
import type { SyncRecord } from "./sync";
import { transferCancelled } from "./transfers";
import {
  counterActor,
  pageOffset,
  id,
  nextCode,
  requireWeb,
  counterStock,
  retryNumber,
  submit,
  uuidv7,
} from "./web_ops";

type Row = Record<string, unknown>;

/**
 * Chuyển kho trên Web: quầy trình duyệt gửi hàng cho máy/quầy của cửa hàng khác
 * và nhận hàng được gửi tới quầy. Dùng đúng các bản ghi CK của native
 * (phiếu xuất → sự kiện gửi → phiếu nhận có biên nhận) nên validator chuyển kho,
 * sổ kho và đối soát chênh lệch giữ nguyên. Phiếu gửi nhầm được hủy khi bên nhận
 * chưa xác nhận, hàng cộng lại quầy gửi.
 */
export async function webTransfers(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  requireWeb(webActor);
  checkPermission(webActor.role, "stock", webActor.issued_role);
  const actor = await counterActor(db, webActor);
  if (body) {
    const run =
      body.action === "send"
        ? send
        : body.action === "receive"
          ? receive
          : body.action === "cancel"
            ? cancel
            : null;
    if (!run) throw new ApiError(400, "Thao tác chuyển kho không hợp lệ.");
    return retryNumber("TRANSFER_REQUEST_CONFLICT", () => run(db, actor, body));
  }
  // Cửa hàng chưa từng dùng Web vẫn nhận được hàng: tạo sẵn quầy trình duyệt
  // của các cửa hàng khác để chọn làm nơi nhận, không cần máy native.
  const others = await db
    .prepare(
      "SELECT s.id FROM stores s WHERE s.active=1 AND s.id<>? AND NOT EXISTS(SELECT 1 FROM devices d WHERE d.store_id=s.id AND d.id='web-counter-'||s.id)",
    )
    .bind(actor.store_id)
    .all<{ id: string }>();
  for (const s of others.results)
    await counterActor(db, { ...webActor, store_id: s.id });
  const [targets, outgoing, incoming] = await db.batch<Row>([
    db
      .prepare(
        "SELECT s.id store_id,s.code store_code,s.name store_name,d.id device_id,d.code device_code,d.name device_name FROM stores s JOIN devices d ON d.store_id=s.id WHERE s.active=1 AND d.status='approved' AND d.kind='native' AND s.id<>? ORDER BY s.code,d.code",
      )
      .bind(actor.store_id),
    db
      .prepare(
        `SELECT d.id,d.code,d.issued_at,d.metadata_json,
        EXISTS(SELECT 1 FROM transfer_events e WHERE e.store_id=d.store_id AND e.document_id=d.id) dispatched,
        x.receipt_code,x.counts_json received_counts,x.reason receipt_reason,x.receiver_name,x.created_at received_at,
        COALESCE(x.received_store_id=d.store_id,0) cancelled,
        (x.id IS NULL AND d.device_id=? AND (json_extract(d.metadata_json,'$.target_device_id')='web-counter-'||json_extract(d.metadata_json,'$.target_store_id')
          OR NOT EXISTS(SELECT 1 FROM transfer_events e WHERE e.store_id=d.store_id AND e.document_id=d.id))) can_cancel,
        (SELECT json_group_array(json_object('variant_id',l.variant_id,'name',l.name,'size',l.size,'color',l.color,'quantity',l.quantity)) FROM invoice_lines l WHERE l.store_id=d.store_id AND l.document_id=d.id) items_json
        FROM documents d LEFT JOIN transfer_deliveries x ON x.store_id=d.store_id AND x.document_id=d.id
        WHERE d.store_id=? AND d.type='CK' AND d.kind='transfer_out' ORDER BY d.issued_at DESC,d.id DESC LIMIT 101 OFFSET ?`,
      )
      .bind(actor.device_id, actor.store_id, pageOffset(url, 100, "sent_page")),
    db
      .prepare(
        `SELECT o.id,o.source_code,o.source_store_code,o.source_device_code,o.dispatched_at,o.items_json,o.notes,
        r.id receipt_id,r.counts_json received_counts,r.reason receipt_reason
        FROM transfer_offers o LEFT JOIN transfer_receipts r ON r.store_id=o.store_id AND r.offer_id=o.id
        WHERE o.store_id=? AND o.device_id=? AND (?=0 OR r.id IS NULL)
        AND NOT EXISTS(SELECT 1 FROM transfer_deliveries x WHERE x.store_id=o.source_store_id AND x.document_id=o.id AND x.received_store_id=o.source_store_id)
        ORDER BY o.dispatched_at DESC,o.id DESC LIMIT 101 OFFSET ?`,
      )
      .bind(
        actor.store_id,
        actor.device_id,
        url.searchParams.get("waiting") === "1" ? 1 : 0,
        pageOffset(url, 100, "inbox_page"),
      ),
  ]);
  return Response.json({
    counter_device_id: actor.device_id,
    targets: targets.results,
    outgoing: outgoing.results.slice(0, 100),
    incoming: incoming.results.slice(0, 100),
    more_outgoing: outgoing.results.length > 100,
    more_incoming: incoming.results.length > 100,
  });
}

function conflict() {
  return new ApiError(
    409,
    "Mã phiếu đã dùng. Kiểm tra phiếu chuyển trước khi thử lại.",
    "TRANSFER_REQUEST_CONFLICT",
  );
}

async function send(
  db: D1Database,
  actor: Actor,
  body: Record<string, unknown>,
): Promise<Response> {
  const docId = id(body.id, "Mã phiếu"),
    targetStore = id(body.target_store_id, "Cửa hàng nhận"),
    targetDevice = id(body.target_device_id, "Máy nhận"),
    notes = text(body.reason, "Lý do chuyển", 200);
  if (
    !Array.isArray(body.items) ||
    body.items.length < 1 ||
    body.items.length > 20
  )
    throw new ApiError(400, "Chuyển kho cần 1–20 sản phẩm.");
  const quantities = new Map<string, number>();
  for (const raw of body.items as Row[]) {
    const variant = id(raw?.variant_id, "Sản phẩm"),
      quantity = raw.quantity;
    if (
      typeof quantity !== "number" ||
      !Number.isSafeInteger(quantity) ||
      quantity < 1 ||
      quantity > 100000
    )
      throw new ApiError(400, "Số lượng chuyển không hợp lệ.");
    quantities.set(variant, (quantities.get(variant) ?? 0) + quantity);
  }
  const requestHash = await sha256(
    JSON.stringify([
      actor.user_id,
      actor.device_id,
      targetStore,
      targetDevice,
      notes,
      [...quantities].sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0)),
    ]),
  );
  let doc = await db
    .prepare(
      "SELECT id,code,metadata_json FROM documents WHERE store_id=? AND id=? AND type='CK' AND kind='transfer_out'",
    )
    .bind(actor.store_id, docId)
    .first<{ id: string; code: string; metadata_json?: string }>();
  if (
    doc &&
    JSON.parse(doc.metadata_json || "{}")?.request_hash !== requestHash
  )
    throw conflict();
  if (!doc) {
    if (targetStore === actor.store_id)
      throw new ApiError(400, "Cửa hàng nhận phải khác cửa hàng gửi.");
    // Gửi thẳng tới quầy trình duyệt của cửa hàng khác: tạo quầy nếu chưa có.
    if (targetDevice === `web-counter-${targetStore}`)
      await counterActor(db, { ...actor, store_id: targetStore });
    const target = await db
      .prepare(
        "SELECT d.code device_code,s.code store_code FROM devices d JOIN stores s ON s.id=d.store_id WHERE d.store_id=? AND d.id=? AND d.status='approved' AND d.kind='native' AND s.active=1",
      )
      .bind(targetStore, targetDevice)
      .first<{ device_code: string; store_code: string }>();
    if (!target)
      throw new ApiError(409, "Máy nhận chưa được duyệt hoặc đã bị thu hồi.");
    const nowIso = new Date().toISOString();
    const variants = await db.batch<Row>(
      [...quantities.keys()].map((variant) =>
        db
          .prepare(
            `SELECT v.id,v.size,v.color,v.unit,v.cost,v.lww_key,v.active,p.name,p.school_year,p.active product_active,
            (SELECT COUNT(*) FROM variant_price_history h WHERE h.variant_id=v.id AND h.version=v.lww_key) has_history
            FROM product_variants v JOIN products p ON p.id=v.product_id WHERE v.id=?`,
          )
          .bind(variant),
      ),
    );
    const stock = await counterStock(db, actor, quantities.keys(), nowIso);
    const lines: { v: Row; quantity: number }[] = [];
    let index = 0;
    for (const [variant, quantity] of quantities) {
      const v = variants[index++].results?.[0];
      if (!v || v.active !== 1 || v.product_active !== 1)
        throw new ApiError(409, "Sản phẩm đã ngừng bán hoặc không tồn tại.");
      if (!v.has_history)
        throw new ApiError(
          409,
          "Giá vốn chưa được ghi nhận. Mở Sản phẩm, lưu lại giá rồi chuyển.",
          "PRICE_VERSION",
        );
      const { reserved, available } = stock(variant);
      if (available < quantity)
        throw new ApiError(
          409,
          `${v.name} ${v.size}/${v.color}: quầy chỉ còn ${available} có thể chuyển${reserved ? ` (đang giữ cho khách ${reserved})` : ""}.`,
          "STOCK_CONFLICT",
        );
      lines.push({ v, quantity });
    }
    const code = await nextCode(db, actor, "CK", new Date(nowIso));
    const records: SyncRecord[] = [
      {
        table: "documents",
        row: {
          id: docId,
          store_id: actor.store_id,
          device_id: actor.device_id,
          type: "CK",
          kind: "transfer_out",
          code,
          issued_at: nowIso,
          user_id: actor.user_id,
          customer_id: null,
          original_id: null,
          subtotal: 0,
          discount: 0,
          total: 0,
          school_year: String(lines[0].v.school_year),
          metadata_json: JSON.stringify({
            target_store_id: targetStore,
            target_device_id: targetDevice,
            target_store_code: target.store_code,
            target_device_code: target.device_code,
            notes,
            source: "web",
            request_hash: requestHash,
          }),
        },
      },
    ];
    for (const { v, quantity } of lines)
      records.push({
        table: "invoice_lines",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          document_id: docId,
          variant_id: v.id,
          name: v.name,
          size: v.size,
          color: v.color,
          unit: v.unit,
          quantity,
          unit_price: 0,
          unit_cost: v.cost,
          discount: 0,
          price_version: v.lww_key,
        },
      });
    for (const { v, quantity } of lines)
      records.push({
        table: "stock_movements",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          device_id: actor.device_id,
          variant_id: v.id,
          quantity: -quantity,
          kind: "transfer_out",
          document_id: docId,
          reason: `Xuất chuyển ${code}`,
          user_id: actor.user_id,
          created_at: nowIso,
        },
      });
    if (!(await submit(db, actor, docId, records))) throw conflict();
    doc = { id: docId, code };
  }
  // Gửi đi: tách mutation riêng; gọi lại không tạo sự kiện thứ hai.
  const sent = await db
    .prepare(
      "SELECT id FROM transfer_events WHERE store_id=? AND document_id=?",
    )
    .bind(actor.store_id, docId)
    .first();
  if (!sent) {
    const eventId = uuidv7();
    try {
      await submit(db, actor, eventId, [
        {
          table: "transfer_events",
          row: {
            id: eventId,
            store_id: actor.store_id,
            device_id: actor.device_id,
            document_id: docId,
            user_id: actor.user_id,
            reason: notes,
            created_at: new Date().toISOString(),
          },
        },
      ]);
    } catch (error) {
      // Lần gửi lại song song đã chuyển phiếu đi: mỗi phiếu chỉ gửi một lần.
      if (
        !/UNIQUE constraint failed: transfer_events\./.test(String(error)) &&
        !(error instanceof ApiError && error.status === 409)
      )
        throw error;
      if (
        !(await db
          .prepare(
            "SELECT 1 n FROM transfer_events WHERE store_id=? AND document_id=?",
          )
          .bind(actor.store_id, docId)
          .first())
      )
        throw error;
    }
  }
  // Bấm gửi lại sau khi mất mạng, trong lúc màn hình khác đã hủy phiếu này.
  const cancelled = await db
    .prepare(
      "SELECT 1 n FROM transfer_deliveries WHERE store_id=?1 AND document_id=?2 AND received_store_id=?1",
    )
    .bind(actor.store_id, docId)
    .first();
  if (cancelled)
    throw new ApiError(
      409,
      "Phiếu này đã bị hủy ở màn hình khác, hàng đã cộng lại vào quầy. Lập phiếu mới nếu vẫn cần chuyển.",
      "DOCUMENT_CHANGED",
    );
  return Response.json(
    { id: doc.id, code: doc.code, dispatched: true },
    { status: sent ? 200 : 201 },
  );
}

async function cancel(
  db: D1Database,
  actor: Actor,
  body: Record<string, unknown>,
): Promise<Response> {
  const requestId = id(body.id, "Mã yêu cầu"),
    docId = id(body.document_id, "Phiếu chuyển"),
    reason = text(body.reason, "Lý do hủy", 200);
  const [priors, docs, lines] = await db.batch<Row>([
    db
      .prepare(
        "SELECT document_id,type,reason,user_id FROM document_events WHERE store_id=? AND id=?",
      )
      .bind(actor.store_id, requestId),
    db
      .prepare(
        "SELECT code FROM documents WHERE store_id=? AND id=? AND type='CK' AND kind='transfer_out'",
      )
      .bind(actor.store_id, docId),
    db
      .prepare(
        "SELECT variant_id,quantity FROM invoice_lines WHERE store_id=? AND document_id=?",
      )
      .bind(actor.store_id, docId),
  ]);
  const prior = priors.results[0],
    doc = docs.results[0];
  if (!doc) throw new ApiError(404, "Không tìm thấy phiếu chuyển kho.");
  if (
    prior &&
    (prior.type !== transferCancelled ||
      prior.document_id !== docId ||
      prior.user_id !== actor.user_id ||
      prior.reason !== reason)
  )
    throw conflict();
  if (!prior) {
    const nowIso = new Date().toISOString();
    const records: SyncRecord[] = [
      {
        table: "document_events",
        row: {
          id: requestId,
          store_id: actor.store_id,
          document_id: docId,
          type: transferCancelled,
          related_id: null,
          reason,
          user_id: actor.user_id,
          created_at: nowIso,
        },
      },
      ...lines.results.map((line) => ({
        table: "stock_movements",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          device_id: actor.device_id,
          variant_id: line.variant_id,
          quantity: line.quantity,
          kind: "reversal",
          document_id: docId,
          reason: `Hủy chuyển ${doc.code}`,
          user_id: actor.user_id,
          created_at: nowIso,
        },
      })),
    ];
    if (!(await submit(db, actor, requestId, records))) throw conflict();
  }
  return Response.json(
    { id: requestId, document_id: docId, code: doc.code, cancelled: true },
    { status: prior ? 200 : 201 },
  );
}

async function receive(
  db: D1Database,
  actor: Actor,
  body: Record<string, unknown>,
): Promise<Response> {
  const docId = id(body.id, "Mã phiếu nhận"),
    offerId = id(body.offer_id, "Phiếu chuyển"),
    reason = text(body.reason, "Lý do nhận/chênh lệch", 200);
  const counts = body.counts;
  if (!counts || typeof counts !== "object" || Array.isArray(counts))
    throw new ApiError(400, "Cần nhập số thực nhận từng món, kể cả 0.");
  const map = counts as Record<string, unknown>;
  const requestHash = await sha256(
    JSON.stringify([
      actor.user_id,
      actor.device_id,
      offerId,
      reason,
      Object.keys(map)
        .sort()
        .map((k) => [k, map[k]]),
    ]),
  );
  const prior = await db
    .prepare(
      "SELECT id,code,metadata_json FROM documents WHERE store_id=? AND id=? AND type='CK' AND kind='transfer_in'",
    )
    .bind(actor.store_id, docId)
    .first<{ id: string; code: string; metadata_json?: string }>();
  if (prior) {
    if (JSON.parse(prior.metadata_json || "{}")?.request_hash !== requestHash)
      throw conflict();
    return Response.json({ id: prior.id, code: prior.code, repeated: true });
  }
  const offer = await db
    .prepare(
      "SELECT * FROM transfer_offers WHERE store_id=? AND device_id=? AND id=?",
    )
    .bind(actor.store_id, actor.device_id, offerId)
    .first<Row>();
  if (!offer)
    throw new ApiError(
      404,
      "Phiếu chuyển không gửi tới quầy trình duyệt hoặc chưa đồng bộ.",
    );
  const received = await db
    .prepare("SELECT id FROM transfer_receipts WHERE store_id=? AND offer_id=?")
    .bind(actor.store_id, offerId)
    .first();
  if (received)
    throw new ApiError(
      409,
      "Phiếu chuyển này đã được nhận rồi. Đóng cửa sổ để xem danh sách mới.",
      "DOCUMENT_CHANGED",
    );
  const sent = JSON.parse(String(offer.items_json)) as Row[];
  if (Object.keys(map).length !== sent.length)
    throw new ApiError(400, "Cần nhập số thực nhận từng món, kể cả 0.");
  for (const item of sent) {
    const n = map[String(item.variant_id)];
    if (!Number.isSafeInteger(n) || (n as number) < 0 || (n as number) > 100000)
      throw new ApiError(400, "Số thực nhận không hợp lệ.");
    if ((n as number) > Number(item.quantity))
      throw new ApiError(
        409,
        `${item.name} ${item.size}/${item.color}: nhận nhiều hơn số đã gửi (${item.quantity}).`,
        "TRANSFER_EXCESS",
      );
  }
  const nowIso = new Date().toISOString();
  if (
    sent.some((i) => Number(map[String(i.variant_id)]) < Number(i.quantity)) &&
    /^(nhận\s+)?đủ[.!]?$/iu.test(reason.trim())
  )
    throw new ApiError(
      400,
      "Ghi rõ lý do nhận thiếu hàng.",
      "TRANSFER_SHORT_REASON",
    );
  if (String(offer.dispatched_at) > nowIso)
    throw new ApiError(409, "Ngày nhận trước ngày chuyển. Kiểm tra giờ máy.");
  const code = await nextCode(db, actor, "CK", new Date(nowIso));
  const records: SyncRecord[] = [
    {
      table: "documents",
      row: {
        id: docId,
        store_id: actor.store_id,
        device_id: actor.device_id,
        type: "CK",
        kind: "transfer_in",
        code,
        issued_at: nowIso,
        user_id: actor.user_id,
        customer_id: null,
        original_id: null,
        subtotal: 0,
        discount: 0,
        total: 0,
        school_year: offer.school_year,
        metadata_json: JSON.stringify({
          offer_id: offerId,
          source_code: offer.source_code,
          source_store_id: offer.source_store_id,
          source: "web",
          request_hash: requestHash,
        }),
      },
    },
  ];
  for (const item of sent) {
    const quantity = map[String(item.variant_id)] as number;
    if (quantity > 0)
      records.push({
        table: "invoice_lines",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          document_id: docId,
          variant_id: item.variant_id,
          name: item.name,
          size: item.size,
          color: item.color,
          unit: item.unit,
          quantity,
          unit_price: 0,
          unit_cost: item.unit_cost,
          discount: 0,
          price_version: item.price_version,
        },
      });
  }
  records.push({
    table: "transfer_receipts",
    row: {
      id: docId,
      store_id: actor.store_id,
      device_id: actor.device_id,
      offer_id: offerId,
      user_id: actor.user_id,
      counts_json: JSON.stringify(
        sent.map((i) => ({
          variant_id: i.variant_id,
          quantity: map[String(i.variant_id)],
        })),
      ),
      reason,
      created_at: nowIso,
    },
  });
  for (const item of sent) {
    const quantity = map[String(item.variant_id)] as number;
    if (quantity > 0)
      records.push({
        table: "stock_movements",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          device_id: actor.device_id,
          variant_id: item.variant_id,
          quantity,
          kind: "transfer_in",
          document_id: docId,
          reason: `Nhận chuyển ${code}`,
          user_id: actor.user_id,
          created_at: nowIso,
        },
      });
  }
  if (!(await submit(db, actor, docId, records))) throw conflict();
  return Response.json({ id: docId, code }, { status: 201 });
}
