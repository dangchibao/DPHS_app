import type { Actor } from "./auth";
import type { SyncRecord } from "./sync";
import { ApiError, checkPermission, money, text } from "./security";

/** Một khoản thu gộp trừ tối đa ngần này hóa đơn (mỗi hóa đơn hai bản ghi). */
export const maxCollected = 48;

export async function validateCollections(
  db: D1Database,
  actor: Actor,
  records: SyncRecord[],
): Promise<Set<string>> {
  const documents = new Set(
    records.filter((r) => r.table === "documents").map((r) => r.row.id),
  );
  const payments = records.filter(
    (r) => r.table === "payments" && !documents.has(r.row.document_id),
  );
  const ids = new Set<string>();
  if (!payments.length) return ids;
  checkPermission(actor.role, "collect", actor.issued_role);
  // Máy bán hàng thu từng hóa đơn. Quầy trình duyệt chạy online nên một khoản
  // khách trả có thể trừ vào nhiều hóa đơn của chính khách đó.
  if (
    documents.size ||
    payments.length > (actor.online_proxy ? maxCollected : 1)
  )
    throw new ApiError(400, "Mỗi lần thu nợ cần một giao dịch riêng.");
  const debts = records.filter((r) => r.table === "receivable_entries");
  if (debts.length !== payments.length)
    throw new ApiError(400, "Thu nợ cần đúng một bút toán giảm nợ.");
  const found = await db
    .prepare(
      "SELECT id,device_id,customer_id FROM documents WHERE store_id=? AND id IN (SELECT value FROM json_each(?)) AND ((type='HD' AND kind='sale') OR (type='MR' AND kind='tailoring') OR (type='DT' AND kind IN ('return','exchange')))",
    )
    .bind(
      actor.store_id,
      JSON.stringify(payments.map((r) => r.row.document_id)),
    )
    .all<{ id: string; device_id: string; customer_id: string }>();
  const docs = new Map(found.results.map((d) => [d.id, d])),
    collected = new Set<unknown>();
  for (const { row: pay } of payments) {
    const amount = money(pay.amount);
    if (
      !amount ||
      pay.direction !== "receive" ||
      !["cash", "bank"].includes(String(pay.method)) ||
      collected.has(pay.document_id)
    )
      throw new ApiError(400, "Thu công nợ không hợp lệ.");
    collected.add(pay.document_id);
    const doc = docs.get(String(pay.document_id));
    // Quầy trình duyệt chạy online nên được thu nợ hóa đơn của máy khác trong cửa hàng.
    if (
      !doc ||
      (doc.device_id !== actor.device_id && !actor.online_proxy) ||
      !doc.customer_id
    )
      throw new ApiError(
        409,
        "Thu nợ offline cần dùng thiết bị đã lập hóa đơn.",
        "COLLECTION_DEVICE",
      );
    const entries = debts.filter((r) => r.row.payment_id === pay.id);
    if (entries.length !== 1)
      throw new ApiError(400, "Thu nợ cần đúng một bút toán giảm nợ.");
    const debt = entries[0].row;
    if (
      debt.document_id !== pay.document_id ||
      debt.customer_id !== doc.customer_id ||
      debt.customer_id !== debts[0].row.customer_id ||
      debt.amount !== -amount ||
      debt.due_date !== ""
    )
      throw new ApiError(400, "Bút toán công nợ không khớp tiền thu.");
    const received = Date.parse(text(pay.created_at, "Ngày thu"));
    if (
      !Number.isFinite(received) ||
      received > Date.now() + 5 * 60000 ||
      debt.created_at !== pay.created_at
    )
      throw new ApiError(400, "Ngày thu không hợp lệ.");
    ids.add(String(pay.id));
  }
  return ids;
}
