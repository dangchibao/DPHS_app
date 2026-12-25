import type { Actor } from "./auth";
import { ApiError, checkPermission, money, sha256, text } from "./security";
import type { SyncRecord } from "./sync";
import {
  priceReplacements,
  returnCredit,
  settleReturn,
  type ReplacementGroup,
  type ReturnedItem,
  type ReplacementVariant,
} from "./returns_pricing";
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
  counterStock,
  retryNumber,
  submit,
  uuidv7,
} from "./web_ops";

/**
 * Đổi/trả/hủy hóa đơn trên Web. Máy chủ dựng đúng phiếu DT mà máy native lập,
 * rồi cho đi qua `push` nên validateReturns kiểm lại toàn bộ số học và tồn kho.
 */

/** Thông tin trường, học sinh của chứng từ gốc đi theo phiếu nhận lại hàng. */
export function schoolDetails(original: Record<string, unknown>) {
  const kept: Record<string, unknown> = {};
  for (const key of [
    "school_id",
    "school_name",
    "student_id",
    "student_name",
    "class_name",
    "academic_year",
  ])
    if (key in original) kept[key] = original[key];
  return kept;
}

const NOT_CANCELLED =
  "NOT EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='CANCELLED')";

interface ReturnInput {
  id: string;
  original_id: string;
  items: { line_id: string; quantity: number }[];
  replacements: ReplacementGroup[];
  reason: string;
  received: number;
  method: "cash" | "bank";
  customer_name: string;
  customer_id: string | null;
  phone: string;
  void_original: boolean;
  expected_cash_due: number | null;
}

function parseReturn(body: Record<string, unknown>): ReturnInput {
  const rawItems = Array.isArray(body.items) ? body.items : [];
  if (!rawItems.length || rawItems.length > 48)
    throw new ApiError(400, "Chọn từ 1 đến 48 dòng nhận lại.");
  const seen = new Set<string>();
  const items = rawItems.map((raw) => {
    const r = (raw ?? {}) as Record<string, unknown>;
    const line_id = safeId(r.line_id, "Dòng hàng");
    if (seen.has(line_id)) throw new ApiError(400, "Không chọn trùng dòng.");
    seen.add(line_id);
    if (!Number.isSafeInteger(r.quantity) || Number(r.quantity) < 1)
      throw new ApiError(400, "Số lượng trả phải là số nguyên dương.");
    return { line_id, quantity: Number(r.quantity) };
  });
  const rawGroups = Array.isArray(body.replacements) ? body.replacements : [];
  if (rawGroups.length > 20)
    throw new ApiError(400, "Tối đa 20 lựa chọn thay thế.");
  const replacements = rawGroups.map((raw) => {
    const r = (raw ?? {}) as Record<string, unknown>;
    if (!Number.isSafeInteger(r.quantity) || Number(r.quantity) < 1)
      throw new ApiError(400, "Số lượng thay thế phải là số nguyên dương.");
    return {
      variant_id: safeId(r.variant_id, "Hàng thay thế"),
      quantity: Number(r.quantity),
      source_line_id:
        r.source_line_id == null ? null : safeId(r.source_line_id, "Dòng đổi"),
    };
  });
  // Mỗi dòng cần hai bản ghi, một lần lưu tối đa 100. Báo ngay lúc tính tiền.
  if (items.length + new Set(replacements.map((r) => r.variant_id)).size > 48)
    throw new ApiError(
      400,
      "Phiếu đổi trả có tối đa 48 dòng, tính cả hàng trả và hàng đổi. Tách thành hai phiếu.",
    );
  const method = body.method ?? "cash";
  if (method !== "cash" && method !== "bank")
    throw new ApiError(400, "Hình thức thanh toán không hợp lệ.");
  if (body.void_original === true && replacements.length)
    throw new ApiError(400, "Hủy hóa đơn không kèm hàng thay thế.");
  return {
    id: safeId(body.id ?? uuidv7(), "Mã giao dịch"),
    original_id: safeId(body.original_id, "Hóa đơn gốc"),
    items,
    replacements,
    reason: text(body.reason, "Lý do đổi/trả", 200),
    received: money(body.received ?? 0),
    customer_id:
      body.customer_id == null ? null : safeId(body.customer_id, "Khách hàng"),
    method,
    customer_name:
      typeof body.customer_name === "string" ? body.customer_name.trim() : "",
    phone: typeof body.phone === "string" ? body.phone.trim() : "",
    void_original: body.void_original === true,
    expected_cash_due:
      body.expected_cash_due == null ? null : Number(body.expected_cash_due),
  };
}

async function returnableLines(
  db: D1Database,
  storeId: string,
  documentId: string,
) {
  const rows = await db
    .prepare(
      `SELECT l.id,l.variant_id,l.name,l.size,l.color,l.unit,l.quantity,l.unit_price,l.discount,v.product_id,
      COALESCE((SELECT SUM(quantity) FROM return_lines r WHERE r.store_id=l.store_id AND r.original_line_id=l.id),0) returned
      FROM invoice_lines l JOIN product_variants v ON v.id=l.variant_id WHERE l.store_id=? AND l.document_id=? ORDER BY l.rowid`,
    )
    .bind(storeId, documentId)
    .all<Record<string, any>>();
  return rows.results;
}

export async function webReturns(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
) {
  checkPermission(webActor.role, "returns", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body)
    return retryNumber("RETURN_CONFLICT", () =>
      createReturn(db, webActor, actor, body),
    );
  const documentId = url.searchParams.get("id");
  if (documentId) {
    const doc = await db
      .prepare(
        `SELECT d.id,d.code,d.type,d.kind,d.issued_at,d.total,d.customer_id,c.name customer_name,c.phone customer_phone,
        (SELECT COALESCE(SUM(amount),0) FROM receivable_ledger r WHERE r.store_id=d.store_id AND r.document_id=d.id) balance,
        CASE WHEN ${NOT_CANCELLED} THEN 0 ELSE 1 END cancelled
        FROM documents d LEFT JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id
        WHERE d.store_id=? AND d.id=? AND ((d.type='HD' AND d.kind='sale') OR (d.type='DT' AND d.kind IN ('return','exchange')))`,
      )
      .bind(actor.store_id, documentId)
      .first<Record<string, unknown>>();
    if (!doc) throw new ApiError(404, "Không tìm thấy chứng từ để đổi/trả.");
    const lines = await returnableLines(db, actor.store_id, documentId);
    return Response.json({
      document: doc,
      lines: lines.map((l) => ({ ...l, remaining: l.quantity - l.returned })),
    });
  }
  const search = documentSearch(url);
  if (url.searchParams.get("history")) {
    const rows = await db
      .prepare(
        `SELECT d.id,d.code,d.kind,d.issued_at,d.total,o.code original_code,o.type original_type,c.name customer_name,
        json_extract(d.metadata_json,'$.reason') reason,json_extract(d.metadata_json,'$.void_original') void_original,
        json_extract(d.metadata_json,'$.refund') refund,json_extract(d.metadata_json,'$.received') received
        FROM documents d LEFT JOIN documents o ON o.store_id=d.store_id AND o.id=d.original_id LEFT JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id
        WHERE d.store_id=?1 AND d.type='DT'
        AND (?2='' OR ${documentContains("d.code", 2, 3)} OR ${documentContains("o.code", 2, 3)} OR
             (?2 IS NOT NULL AND (${nameContains("c.name", 4)} OR instr(lower(c.phone),lower(?2)))))
        ORDER BY d.issued_at DESC,d.id DESC LIMIT 201 OFFSET ?5`,
      )
      .bind(
        actor.store_id,
        search.text,
        search.pattern,
        foldName(search.text ?? ""),
        pageOffset(url, 200),
      )
      .all();
    return Response.json(resultPage(rows.results, 200));
  }
  const rows = await db
    .prepare(
      `SELECT d.id,d.code,d.type,d.kind,d.issued_at,d.total,COALESCE(c.name,json_extract(d.metadata_json,'$.customer_name'),'') customer_name
      FROM documents d LEFT JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id
      WHERE d.store_id=?1 AND ((d.type='HD' AND d.kind='sale') OR (d.type='DT' AND d.kind IN ('return','exchange')))
      AND ${NOT_CANCELLED}
      AND EXISTS(SELECT 1 FROM invoice_lines l WHERE l.store_id=d.store_id AND l.document_id=d.id AND l.quantity>COALESCE((SELECT SUM(quantity) FROM return_lines r WHERE r.store_id=l.store_id AND r.original_line_id=l.id),0))
      AND (?2='' OR ${documentContains("d.code", 2, 3)} OR (?2 IS NOT NULL AND (${nameContains("c.name", 4)} OR instr(lower(c.phone),lower(?2)))))
      ORDER BY d.issued_at DESC,d.id DESC LIMIT 101 OFFSET ?5`,
    )
    .bind(
      actor.store_id,
      search.text,
      search.pattern,
      foldName(search.text ?? ""),
      pageOffset(url, 100),
    )
    .all();
  return Response.json(resultPage(rows.results, 100));
}

async function createReturn(
  db: D1Database,
  webActor: Actor,
  actor: Actor,
  body: Record<string, unknown>,
) {
  const input = parseReturn(body);
  if (input.void_original)
    checkPermission(webActor.role, "voidInvoice", webActor.issued_role);
  const prior = await db
    .prepare(
      "SELECT id,code,metadata_json,user_id,device_id FROM documents WHERE store_id=? AND id=? AND type='DT'",
    )
    .bind(actor.store_id, input.id)
    .first<{
      id: string;
      code: string;
      metadata_json: string;
      user_id: string;
      device_id: string;
    }>();
  const expected = body.expected_settlement as
    Record<string, unknown> | undefined;
  const fields = [
    "returned_value",
    "replacement_value",
    "debt_offset",
    "cash_due",
    "refund",
    "received",
    "new_debt",
    "total",
  ] as const;
  if (
    expected !== undefined &&
    (!expected || fields.some((k) => !Number.isSafeInteger(expected[k])))
  )
    throw new ApiError(400, "Số tiền xác nhận chưa hợp lệ.");
  const fingerprint = () =>
    sha256(
      JSON.stringify([
        webActor.device_id,
        input,
        expected && fields.map((k) => expected[k]),
      ]),
    );
  if (prior) {
    const m = JSON.parse(prior.metadata_json) as Record<string, unknown>;
    if (
      body.quote === true ||
      prior.user_id !== actor.user_id ||
      prior.device_id !== actor.device_id ||
      m.return_hash !== (await fingerprint())
    )
      throw new ApiError(
        409,
        "Mã phiếu đã dùng. Đối chiếu lịch sử đổi trả.",
        "RETURN_CONFLICT",
      );
    return Response.json({
      document_id: prior.id,
      code: prior.code,
      settlement: settlementOf(m),
      repeated: true,
    });
  }
  const original = await db
    .prepare(
      "SELECT * FROM documents WHERE store_id=? AND id=? AND ((type='HD' AND kind='sale') OR (type='DT' AND kind IN ('return','exchange')))",
    )
    .bind(actor.store_id, input.original_id)
    .first<Record<string, any>>();
  if (!original) throw new ApiError(404, "Không tìm thấy chứng từ gốc.");
  if (
    original.customer_id &&
    input.customer_id &&
    original.customer_id !== input.customer_id
  )
    throw new ApiError(400, "Khách đổi trả không khớp hóa đơn gốc.");
  if (
    await db
      .prepare(
        "SELECT id FROM document_events WHERE store_id=? AND document_id=? AND type='CANCELLED'",
      )
      .bind(actor.store_id, input.original_id)
      .first()
  )
    throw new ApiError(409, "Chứng từ đã hủy.");
  if (input.void_original && original.type !== "HD")
    throw new ApiError(400, "Chỉ hủy được hóa đơn bán hàng.");
  const now = new Date(),
    nowIso = now.toISOString();
  if (now.getTime() < Date.parse(String(original.issued_at)))
    throw new ApiError(409, "Đồng hồ máy chủ trước ngày chứng từ gốc.");
  const allLines = await returnableLines(db, actor.store_id, input.original_id);
  const sources = new Map<string, ReturnedItem>(),
    returned: (Record<string, any> & {
      return_quantity: number;
      credit: number;
    })[] = [],
    inStock = new Map<string, number>();
  let creditTotal = 0n;
  for (const item of input.items) {
    const line = allLines.find((l) => l.id === item.line_id);
    if (!line) throw new ApiError(400, "Dòng hàng không thuộc chứng từ gốc.");
    const net = Number(
      BigInt(line.unit_price) * BigInt(line.quantity) - BigInt(line.discount),
    );
    const credit = returnCredit(
      net,
      line.quantity,
      line.returned,
      item.quantity,
    );
    returned.push({ ...line, return_quantity: item.quantity, credit });
    creditTotal += BigInt(credit);
    sources.set(item.line_id, {
      product_id: String(line.product_id),
      quantity: item.quantity,
      credit,
    });
    inStock.set(
      String(line.variant_id),
      (inStock.get(String(line.variant_id)) ?? 0) + item.quantity,
    );
  }
  if (input.void_original) {
    const remaining = allLines.filter((l) => l.quantity > l.returned);
    if (
      remaining.length !== input.items.length ||
      remaining.some(
        (l) => sources.get(l.id)?.quantity !== l.quantity - l.returned,
      )
    )
      throw new ApiError(400, "Hủy cần nhận lại toàn bộ số món còn lại.");
  }
  const wanted = [...new Set(input.replacements.map((g) => g.variant_id))],
    variants = new Map<string, Record<string, any>>();
  const offered = wanted.length
    ? await db
        .prepare(
          `SELECT v.id,v.size,v.color,v.unit,v.cost,v.price,v.lww_key,p.id product_id,p.name,
          (SELECT COUNT(*) FROM variant_price_history h WHERE h.variant_id=v.id AND h.version=v.lww_key) has_history
          FROM json_each(?) i JOIN product_variants v ON v.id=i.value JOIN products p ON p.id=v.product_id
          WHERE v.active=1 AND p.active=1`,
        )
        .bind(JSON.stringify(wanted))
        .all<Record<string, any>>()
    : { results: [] };
  for (const variant of wanted) {
    const row = offered.results.find((v) => v.id === variant);
    if (!row) throw new ApiError(409, "Hàng thay thế đã ngừng bán.");
    if (!row.has_history)
      throw new ApiError(
        409,
        "Giá hàng thay thế chưa được ghi nhận. Lưu lại giá ở Sản phẩm.",
        "PRICE_VERSION",
      );
    variants.set(variant, row);
  }
  const plan = priceReplacements(
    input.replacements,
    sources,
    new Map<string, ReplacementVariant>(
      [...variants].map(([k, v]) => [
        k,
        { product_id: String(v.product_id), price: Number(v.price) },
      ]),
    ),
  );
  const stock = await counterStock(db, actor, plan.keys(), nowIso);
  for (const [variantId, p] of plan) {
    const available =
      stock(variantId).available + (inStock.get(variantId) ?? 0);
    if (available < p.quantity) {
      const v = variants.get(variantId)!;
      throw new ApiError(
        409,
        `${v.name} ${v.size}/${v.color}: quầy trình duyệt chỉ còn ${available}. Nhập hàng hoặc chuyển kho về quầy trước.`,
        "STOCK_CONFLICT",
      );
    }
  }
  const returnedValue = Number(creditTotal),
    replacementValue = Number(
      [...plan.values()].reduce((n, p) => n + BigInt(p.amount), 0n),
    );
  const balance = await db
    .prepare(
      "SELECT COALESCE(SUM(amount),0) balance FROM receivable_ledger WHERE store_id=? AND document_id=?",
    )
    .bind(actor.store_id, input.original_id)
    .first<{ balance: number }>();
  const s = settleReturn(
    balance?.balance ?? 0,
    returnedValue,
    replacementValue,
    input.received,
  );
  const quote = {
    returned_value: returnedValue,
    replacement_value: replacementValue,
    ...s,
  };
  if (body.quote === true) return Response.json({ quote });
  if (
    (expected && fields.some((k) => expected[k] !== quote[k])) ||
    (input.expected_cash_due != null && s.cash_due !== input.expected_cash_due)
  )
    throw new ApiError(
      409,
      "Giá trị đổi/trả hoặc công nợ đã thay đổi. Kiểm tra lại.",
      "RETURN_CHANGED",
    );
  const oldMeta = JSON.parse(String(original.metadata_json)) as Record<
    string,
    unknown
  >;
  const records: SyncRecord[] = [];
  let customer: string | null = original.customer_id ?? input.customer_id;
  let name = input.customer_name,
    contact = input.phone,
    newCustomer = false;
  if (customer) {
    const c = await db
      .prepare("SELECT name,phone FROM customers WHERE store_id=? AND id=?")
      .bind(actor.store_id, customer)
      .first<{ name: string; phone: string }>();
    if (!c)
      throw new ApiError(404, "Không tìm thấy khách hàng tại cửa hàng này.");
    name = c?.name ?? "";
    contact = c?.phone ?? "";
  }
  if (s.new_debt > 0 && !name)
    throw new ApiError(400, "Đổi hàng còn nợ cần tên khách hàng.");
  const known =
    !customer && name ? await knownCustomer(db, actor, name, contact) : null;
  if (known) {
    customer = known.id;
    name = known.name;
    contact = known.phone;
  }
  if (!customer && name) {
    customer = uuidv7();
    newCustomer = true;
    records.push({
      table: "customers",
      row: {
        id: customer,
        store_id: actor.store_id,
        name: text(name, "Tên khách", 160),
        phone: contact.slice(0, 40),
        kind: "parent",
        updated_at: nowIso,
        lww_key: `${nowIso}|${actor.device_id}|${customer}`,
      },
    });
  }
  const code = await nextCode(db, actor, "DT", now);
  const metadata = {
    ...schoolDetails(oldMeta),
    return_hash: await fingerprint(),
    original_code: original.code,
    reason: input.reason,
    void_original: input.void_original,
    replacements: input.replacements,
    returned_value: returnedValue,
    replacement_value: replacementValue,
    debt_offset: s.debt_offset,
    cash_due: s.cash_due,
    refund: s.refund,
    received: s.received,
    new_debt: s.new_debt,
    total: s.total,
    customer_name: name,
    phone: contact,
    new_customer: newCustomer,
    source: "web",
  };
  records.push({
    table: "documents",
    row: {
      id: input.id,
      store_id: actor.store_id,
      device_id: actor.device_id,
      type: "DT",
      kind: input.replacements.length ? "exchange" : "return",
      code,
      issued_at: nowIso,
      user_id: actor.user_id,
      customer_id: customer,
      original_id: input.original_id,
      subtotal: s.total,
      discount: 0,
      total: s.total,
      school_year: original.school_year,
      metadata_json: JSON.stringify(metadata),
    },
  });
  for (const line of returned)
    records.push({
      table: "return_lines",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        document_id: input.id,
        original_line_id: line.id,
        quantity: line.return_quantity,
        credit: line.credit,
        base_returned: line.returned,
      },
    });
  for (const [variantId, p] of plan) {
    const v = variants.get(variantId)!;
    records.push({
      table: "invoice_lines",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        document_id: input.id,
        variant_id: variantId,
        name: v.name,
        size: v.size,
        color: v.color,
        unit: v.unit,
        quantity: p.quantity,
        unit_price: p.unit_price,
        unit_cost: v.cost,
        discount: p.discount,
        price_version: v.lww_key,
      },
    });
  }
  const movement = (
    variant: string,
    quantity: number,
    kind: string,
    reason: string,
  ) =>
    records.push({
      table: "stock_movements",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        device_id: actor.device_id,
        variant_id: variant,
        quantity,
        kind,
        document_id: input.id,
        reason,
        user_id: actor.user_id,
        created_at: nowIso,
      },
    });
  for (const [variant, quantity] of inStock)
    movement(variant, quantity, "return", `Nhận lại ${code}`);
  for (const [variant, p] of plan)
    movement(variant, -p.quantity, "sale", `Thay thế ${code}`);
  const cash = s.refund || s.received;
  if (cash > 0)
    records.push({
      table: "payments",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        device_id: actor.device_id,
        document_id: input.id,
        user_id: actor.user_id,
        amount: cash,
        method: input.method,
        direction: s.refund ? "refund" : "receive",
        created_at: nowIso,
        note: input.reason,
      },
    });
  if (s.debt_offset > 0)
    records.push({
      table: "receivable_adjustments",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        customer_id: customer,
        document_id: input.original_id,
        credit_document_id: input.id,
        amount: -s.debt_offset,
        created_at: nowIso,
      },
    });
  if (s.new_debt > 0)
    records.push({
      table: "receivable_entries",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        customer_id: customer,
        document_id: input.id,
        payment_id: null,
        amount: s.new_debt,
        due_date: new Date(now.getTime() + (30 * 24 + 7) * 3600000)
          .toISOString()
          .slice(0, 10),
        created_at: nowIso,
      },
    });
  if (input.void_original)
    records.push({
      table: "document_events",
      row: {
        id: uuidv7(),
        store_id: actor.store_id,
        document_id: input.original_id,
        type: "CANCELLED",
        related_id: input.id,
        reason: input.reason,
        user_id: actor.user_id,
        created_at: nowIso,
      },
    });
  if (!(await submit(db, actor, input.id, records)))
    throw new ApiError(
      409,
      "Mã phiếu đã dùng. Đối chiếu lịch sử đổi trả.",
      "RETURN_CONFLICT",
    );
  return Response.json(
    { document_id: input.id, code, settlement: quote },
    { status: 201 },
  );
}

function settlementOf(m: Record<string, unknown>) {
  return {
    returned_value: m.returned_value,
    replacement_value: m.replacement_value,
    debt_offset: m.debt_offset,
    cash_due: m.cash_due,
    refund: m.refund,
    received: m.received,
    new_debt: m.new_debt,
    total: m.total,
  };
}
