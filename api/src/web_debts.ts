import type { Actor } from "./auth";
import { maxCollected } from "./collections";
import { ApiError, checkPermission, money } from "./security";
import type { SyncRecord } from "./sync";
import {
  counterActor,
  foldName,
  id,
  limitedSearch,
  nameContains,
  nameHint,
  pageOffset,
  processed,
  requireWeb,
  resultPage,
  submit,
  uuidv7,
} from "./web_ops";

interface Collected {
  payment_id: string;
  document_id: string;
  code: string;
  customer_id: string;
  customer_name: string;
  customer_phone: string;
  user_id: string;
  user_name: string;
  device_id: string;
  amount: number;
  method: string;
  created_at: string;
  remaining: number;
}

/** Công nợ của cửa hàng: danh sách khách nợ, lịch sử thu và thu tiền. */
export async function webDebts(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
) {
  checkPermission(webActor.role, "collect", webActor.issued_role);
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) return collect(db, actor, body);
  const documentId = url.searchParams.get("document_id");
  if (documentId) return history(db, actor, id(documentId, "Hóa đơn"));
  const customerId = url.searchParams.get("customer_id");
  if (customerId)
    return Response.json({ rows: await unpaid(db, actor, customerId) });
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

/** Hóa đơn còn nợ của một khách, cũ trước. Thu gộp trừ đúng theo thứ tự này. */
async function unpaid(db: D1Database, actor: Actor, customerId: string) {
  const rows = await db
    .prepare(
      `SELECT d.id,d.code,d.issued_at,d.total,SUM(r.amount) outstanding,MIN(CASE WHEN r.amount>0 THEN r.due_date END) due_date
      FROM receivable_ledger r JOIN documents d ON d.store_id=r.store_id AND d.id=r.document_id
      WHERE r.store_id=? AND r.customer_id=? GROUP BY d.id HAVING outstanding>0 ORDER BY d.issued_at,d.id`,
    )
    .bind(actor.store_id, customerId)
    .all<{ id: string; code: string; outstanding: number }>();
  return rows.results;
}

/** Mọi lần thu, hoàn và giảm nợ của một chứng từ để đối chiếu với khách. */
async function history(db: D1Database, actor: Actor, documentId: string) {
  const [doc, payments, credits] = await db.batch<Record<string, unknown>>([
    db
      .prepare(
        `SELECT d.id,d.code,d.type,d.issued_at,d.total,d.customer_id,c.name customer_name,c.phone customer_phone,
        (SELECT COALESCE(SUM(r.amount),0) FROM receivable_ledger r WHERE r.store_id=d.store_id AND r.document_id=d.id) outstanding,
        (SELECT MIN(NULLIF(r.due_date,'')) FROM receivable_ledger r WHERE r.store_id=d.store_id AND r.document_id=d.id AND r.amount>0) due_date
        FROM documents d LEFT JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id
        WHERE d.store_id=? AND d.id=? AND d.type IN ('HD','MR','DT')`,
      )
      .bind(actor.store_id, documentId),
    db
      .prepare(
        `SELECT p.id,p.amount,p.method,p.direction,p.created_at,p.note,u.display_name user_name,
        (SELECT COALESCE(SUM(r.amount),0) FROM receivable_ledger r
          WHERE r.store_id=p.store_id AND r.document_id=p.document_id AND r.created_at<=p.created_at) remaining
        FROM payments p LEFT JOIN users u ON u.id=p.user_id
        WHERE p.store_id=? AND p.document_id=? ORDER BY p.created_at,p.id`,
      )
      .bind(actor.store_id, documentId),
    db
      .prepare(
        `SELECT r.id,-r.amount amount,r.created_at,d.code FROM receivable_ledger r
        JOIN documents d ON d.store_id=r.store_id AND d.id=r.credit_document_id
        WHERE r.store_id=? AND r.document_id=? AND r.entry_kind='return_credit' ORDER BY r.created_at,r.id`,
      )
      .bind(actor.store_id, documentId),
  ]);
  if (!doc.results[0]) throw new ApiError(404, "Không tìm thấy hóa đơn.");
  return Response.json({
    document: doc.results[0],
    payments: payments.results,
    credits: credits.results,
  });
}

/**
 * Thu một hóa đơn (`document_id`) hoặc một khoản khách trả cho nhiều hóa đơn
 * (`customer_id`): trừ hóa đơn cũ trước, mỗi hóa đơn một khoản thu riêng.
 */
async function collect(
  db: D1Database,
  actor: Actor,
  body: Record<string, unknown>,
) {
  const requestId = id(body.id, "Mã giao dịch"),
    documentId =
      body.document_id == null ? null : id(body.document_id, "Hóa đơn"),
    customerId = documentId ? null : id(body.customer_id, "Khách hàng"),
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
        `SELECT p.id payment_id,p.document_id,d.code,d.customer_id,c.name customer_name,c.phone customer_phone,
        p.user_id,u.display_name user_name,p.device_id,p.amount,p.method,p.created_at,
        (SELECT SUM(r.amount) FROM receivable_ledger r WHERE r.store_id=p.store_id AND r.document_id=p.document_id) remaining
        FROM change_feed f JOIN payments p ON p.store_id=f.store_id AND p.id=f.entity_id AND p.direction='receive'
        JOIN documents d ON d.store_id=p.store_id AND d.id=p.document_id
        LEFT JOIN customers c ON c.store_id=d.store_id AND c.id=d.customer_id LEFT JOIN users u ON u.id=p.user_id
        WHERE f.store_id=?1 AND f.mutation_id=?2 AND f.entity_type='payments'
        AND NOT EXISTS (SELECT 1 FROM change_feed x WHERE x.store_id=?1 AND x.mutation_id=?2 AND x.entity_type='documents')
        ORDER BY d.issued_at,d.id`,
      )
      .bind(actor.store_id, requestId)
      .all<Collected>();
    const lines = saved.results;
    if (
      !lines.length ||
      lines.reduce((n, l) => n + l.amount, 0) !== amount ||
      (documentId && lines.length !== 1) ||
      lines.some(
        (l) =>
          l.user_id !== actor.user_id ||
          l.device_id !== actor.device_id ||
          l.method !== method ||
          (documentId
            ? l.document_id !== documentId
            : l.customer_id !== customerId) ||
          !Number.isSafeInteger(l.remaining),
      )
    )
      throw new ApiError(
        409,
        "Không khớp khoản thu đã ghi. Đối chiếu lịch sử trước khi thu tiếp.",
        "COLLECTION_CONFLICT",
      );
    const debt = documentId
      ? lines[0].remaining
      : (await unpaid(db, actor, customerId!)).reduce(
          (n, r) => n + r.outstanding,
          0,
        );
    return Response.json({
      ok: true,
      id: requestId,
      document_id: documentId,
      customer_id: lines[0].customer_id,
      customer_name: lines[0].customer_name,
      customer_phone: lines[0].customer_phone,
      user_name: lines[0].user_name,
      amount,
      method,
      created_at: lines[0].created_at,
      remaining: debt,
      lines: lines.map((l) => ({
        payment_id: l.payment_id,
        document_id: l.document_id,
        code: l.code,
        amount: l.amount,
        remaining: l.remaining,
      })),
      repeated,
    });
  }
  if (await processed(db, actor, requestId)) return receipt(true);
  let debts: { id: string; outstanding: number }[],
    customer = customerId;
  if (documentId) {
    const debt = await db
      .prepare(
        "SELECT r.customer_id,SUM(r.amount) outstanding FROM receivable_ledger r WHERE r.store_id=? AND r.document_id=? GROUP BY r.customer_id",
      )
      .bind(actor.store_id, documentId)
      .first<{ customer_id: string; outstanding: number }>();
    customer = debt?.customer_id ?? null;
    debts =
      debt && debt.outstanding > 0
        ? [{ id: documentId, outstanding: debt.outstanding }]
        : [];
  } else debts = await unpaid(db, actor, customerId!);
  const owed = debts.reduce((n, d) => n + d.outstanding, 0);
  // Người khác vừa thu hoặc khách vừa mua thêm: để người thu xem lại số mới
  // trước, kể cả khi số tiền đang nhập đã vượt số còn nợ.
  if (body.expected_debt != null && body.expected_debt !== owed)
    throw new ApiError(
      409,
      "Công nợ của khách vừa thay đổi. Tải lại rồi thu.",
      "DEBT_CHANGED",
    );
  if (!owed)
    throw new ApiError(
      409,
      documentId ? "Hóa đơn này không còn nợ." : "Khách này không còn nợ.",
    );
  if (amount > owed)
    throw new ApiError(
      409,
      `Số thu vượt số còn nợ (${new Intl.NumberFormat("vi-VN").format(owed)} đ).`,
      "BUSINESS_CONFLICT",
    );
  const nowIso = new Date().toISOString(),
    records: SyncRecord[] = [];
  let left = amount;
  for (const debt of debts) {
    const part = Math.min(left, debt.outstanding);
    if (part <= 0) break;
    if (records.length >= 2 * maxCollected)
      throw new ApiError(
        400,
        `Mỗi lần thu gộp trừ tối đa ${maxCollected} hóa đơn. Thu một phần trước, sau đó thu tiếp phần còn lại.`,
        "TOO_MANY_LINES",
      );
    const paymentId = uuidv7();
    records.push(
      {
        table: "payments",
        row: {
          id: paymentId,
          store_id: actor.store_id,
          device_id: actor.device_id,
          document_id: debt.id,
          user_id: actor.user_id,
          amount: part,
          method,
          direction: "receive",
          created_at: nowIso,
          note: documentId ? "Thu công nợ (Web)" : "Thu gộp công nợ (Web)",
        },
      },
      {
        table: "receivable_entries",
        row: {
          id: uuidv7(),
          store_id: actor.store_id,
          customer_id: customer,
          document_id: debt.id,
          payment_id: paymentId,
          amount: -part,
          due_date: "",
          created_at: nowIso,
        },
      },
    );
    left -= part;
  }
  return receipt(!(await submit(db, actor, requestId, records)));
}
