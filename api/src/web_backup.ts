import type { Actor } from "./auth";
import { auditStatement } from "./audit";
import { ApiError, checkPermission, sha256 } from "./security";
import { id, requireWeb } from "./web_ops";

const datasets: Record<string, { title: string; sql: string; limit: number }> =
  {
    customers: {
      limit: 20000,
      title: "Khách hàng và công nợ",
      sql: `SELECT c.name,c.phone,c.kind,COALESCE((SELECT SUM(r.amount) FROM receivable_ledger r WHERE r.store_id=c.store_id AND r.customer_id=c.id),0) debt
      FROM customers c WHERE c.store_id=? ORDER BY c.name`,
    },
    products: {
      limit: 20000,
      title: "Sản phẩm, giá và tồn kho",
      sql: `SELECT p.name,p.category,p.school_year,v.sku,v.barcode,v.size,v.color,v.unit,v.cost,v.price,v.active,COALESCE(b.quantity,0) quantity
      FROM product_variants v JOIN products p ON p.id=v.product_id
      LEFT JOIN stock_balances b ON b.store_id=?1 AND b.variant_id=v.id ORDER BY p.name,v.size,v.color`,
    },
    invoices: {
      limit: 20000,
      title: "Hóa đơn và phiếu đổi trả",
      sql: `SELECT d.code,d.type,d.kind,d.issued_at,c.name customer,d.subtotal,d.discount,d.total,
      COALESCE((SELECT SUM(p.amount) FROM payments p WHERE p.document_id=d.id AND p.direction='receive'),0) paid,
      EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='CANCELLED') cancelled
      FROM documents d LEFT JOIN customers c ON c.id=d.customer_id
      WHERE d.store_id=? AND d.type IN ('HD','DT','MR') ORDER BY d.issued_at DESC`,
    },
    lines: {
      limit: 50000,
      title: "Dòng hàng của hóa đơn",
      sql: `SELECT d.code,d.issued_at,l.name,l.size,l.color,l.quantity,l.unit_price,l.discount
      FROM invoice_lines l JOIN documents d ON d.id=l.document_id
      WHERE d.store_id=? AND d.type IN ('HD','DT','MR') ORDER BY d.issued_at DESC,d.code`,
    },
    stock: {
      limit: 50000,
      title: "Sổ kho (nhập, xuất, điều chỉnh)",
      sql: `SELECT m.created_at,m.kind,p.name,v.size,v.color,m.quantity,m.reason,u.display_name
      FROM stock_movements m JOIN product_variants v ON v.id=m.variant_id JOIN products p ON p.id=v.product_id
      LEFT JOIN users u ON u.id=m.user_id WHERE m.store_id=? ORDER BY m.created_at DESC`,
    },
  };

/**
 * Sao lưu trên Web: Web không tự khôi phục dữ liệu (khôi phục phải do chủ làm
 * trên database mới, tách biệt). Ở đây chủ xem tình trạng dữ liệu và tải bản
 * xuất Excel để giữ riêng; mỗi lần tải được ghi vào nhật ký.
 */
export async function webBackup(
  db: D1Database,
  actor: Actor,
  _url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  checkPermission(actor.role, "configure", actor.issued_role);
  requireWeb(actor);
  if (body) {
    const requestId = id(body.id, "Mã yêu cầu"),
      name = String(body.dataset ?? "");
    const set = datasets[name];
    if (!Object.hasOwn(datasets, name))
      throw new ApiError(400, "Bộ dữ liệu không hợp lệ.");
    const hash = await sha256(
      JSON.stringify({ user: actor.user_id, device: actor.device_id, name }),
    );
    const done = await db
      .prepare(
        "SELECT payload_hash FROM processed_mutations WHERE store_id=? AND id=?",
      )
      .bind(actor.store_id, requestId)
      .first<{ payload_hash: string }>();
    if (done && done.payload_hash !== hash)
      throw new ApiError(409, "Mã yêu cầu đã dùng cho bộ dữ liệu khác.");
    if (!done)
      await db.batch([
        db
          .prepare("INSERT INTO processed_mutations VALUES(?,?,?,?,?)")
          .bind(
            actor.store_id,
            requestId,
            actor.device_id,
            hash,
            new Date().toISOString(),
          ),
        await auditStatement(
          db,
          actor,
          "DATA_EXPORT_REQUEST",
          requestId,
          "Tải bản xuất dữ liệu online",
          { dataset: name },
        ),
      ]);
    const rows = await db
      .prepare(`${set.sql} LIMIT ?2`)
      .bind(actor.store_id, set.limit + 1)
      .all();
    return Response.json({
      dataset: name,
      title: set.title,
      rows: rows.results.slice(0, set.limit),
      truncated: rows.results.length > set.limit,
    });
  }
  const count = (sql: string) => db.prepare(sql).bind(actor.store_id);
  const results = await db.batch<{ n: number | string | null }>([
    count("SELECT COUNT(*) n FROM documents WHERE store_id=?"),
    count("SELECT COUNT(*) n FROM customers WHERE store_id=?"),
    count("SELECT COUNT(*) n FROM payments WHERE store_id=?"),
    count("SELECT COUNT(*) n FROM stock_movements WHERE store_id=?"),
    count("SELECT COUNT(*) n FROM audit_logs WHERE store_id=?"),
    count("SELECT MAX(created_at) n FROM change_feed WHERE store_id=?"),
    db.prepare("SELECT MAX(version) n FROM schema_metadata"),
    count(
      "SELECT COUNT(*) n FROM devices WHERE store_id=? AND status='approved' AND kind='native' AND id<>'web-counter-'||store_id",
    ),
  ]);
  const [
    documents,
    customers,
    payments,
    stock,
    audit,
    changed,
    schema,
    devices,
  ] = results.map((r) => (r.results?.[0] as { n: number | string | null }).n);
  return Response.json({
    schema_version: schema,
    last_change: changed,
    counts: { documents, customers, payments, stock, audit, devices },
    datasets: Object.entries(datasets).map(([key, v]) => ({
      key,
      title: v.title,
    })),
  });
}
