import type { Actor } from "./auth";
import { ApiError, rolePermissions, type Permission } from "./security";
import { counterActor, pageOffset, requireWeb } from "./web_ops";

/**
 * Tiền đã thu và đã hoàn trong một ngày (giờ Việt Nam) để thu ngân đối chiếu
 * két khi hết ca. Chỉ đọc sổ thanh toán, không tạo chứng từ. Thu ngân xem phần
 * của mình; người có quyền báo cáo xem được cả cửa hàng, theo từng nhân viên.
 */
export async function webShift(
  db: D1Database,
  webActor: Actor,
  url: URL,
): Promise<Response> {
  requireWeb(webActor);
  const can = (permission: Permission) =>
    rolePermissions[webActor.role].includes(permission) &&
    rolePermissions[webActor.issued_role ?? webActor.role].includes(permission);
  if (!can("sell") && !can("collect"))
    throw new ApiError(403, "Không có quyền xem tiền thu trong ca.");
  const actor = await counterActor(db, webActor);
  const today = new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10);
  const day = url.searchParams.get("day") || today;
  const start = Date.parse(`${day}T00:00:00.000+07:00`);
  if (
    !/^\d{4}-\d{2}-\d{2}$/.test(day) ||
    !Number.isFinite(start) ||
    new Date(start + 7 * 3600000).toISOString().slice(0, 10) !== day
  )
    throw new ApiError(400, "Ngày xem không hợp lệ.");
  const all = url.searchParams.get("all") === "1";
  if (all && !can("reports"))
    throw new ApiError(403, "Chỉ xem được tiền do chính mình thu.");
  const from = new Date(start).toISOString(),
    to = new Date(start + 24 * 3600000).toISOString(),
    user = all ? "" : actor.user_id;
  // Khoản ghi cùng lúc lập phiếu là tiền của phiếu đó; thu sau là thu công nợ.
  const source = `CASE WHEN d.type='DT' THEN 'return' WHEN p.created_at<>d.issued_at THEN 'debt' WHEN d.type='MR' THEN 'deposit' ELSE 'sale' END`;
  const scope = `FROM payments p JOIN documents d ON d.store_id=p.store_id AND d.id=p.document_id
    WHERE p.store_id=?1 AND p.created_at>=?2 AND p.created_at<?3 AND (?4='' OR p.user_id=?4)`;
  const [groups, staff, list, sales] = await db.batch<Record<string, unknown>>([
    db
      .prepare(
        `SELECT ${source} source,p.method,p.direction,COUNT(*) count,SUM(p.amount) amount ${scope} GROUP BY 1,2,3`,
      )
      .bind(actor.store_id, from, to, user),
    db
      .prepare(
        `SELECT x.user_id,COALESCE(u.display_name,'') display_name,x.cash,x.bank FROM (
          SELECT p.user_id,
            SUM(CASE WHEN p.method='cash' THEN CASE p.direction WHEN 'refund' THEN -p.amount ELSE p.amount END ELSE 0 END) cash,
            SUM(CASE WHEN p.method='bank' THEN CASE p.direction WHEN 'refund' THEN -p.amount ELSE p.amount END ELSE 0 END) bank
          ${scope} GROUP BY p.user_id) x LEFT JOIN users u ON u.id=x.user_id ORDER BY display_name,x.user_id`,
      )
      .bind(actor.store_id, from, to, user),
    db
      .prepare(
        `SELECT p.id,p.created_at,p.amount,p.method,p.direction,p.note,d.id document_id,d.code,${source} source,
          (SELECT display_name FROM users u WHERE u.id=p.user_id) user_name,
          (SELECT name FROM customers c WHERE c.store_id=d.store_id AND c.id=d.customer_id) customer_name
        ${scope} ORDER BY p.created_at DESC,p.id DESC LIMIT 101 OFFSET ?5`,
      )
      .bind(actor.store_id, from, to, user, pageOffset(url, 100)),
    // Hàng bán ra trong ngày, kể cả đơn ghi nợ chưa có khoản thu nào.
    db
      .prepare(
        `SELECT COUNT(*) count,COALESCE(SUM(total),0) total FROM documents d
        WHERE d.store_id=?1 AND d.issued_at>=?2 AND d.issued_at<?3 AND (?4='' OR d.user_id=?4) AND d.type='HD' AND d.kind='sale'
        AND NOT EXISTS(SELECT 1 FROM document_events e WHERE e.store_id=d.store_id AND e.document_id=d.id AND e.type='CANCELLED')`,
      )
      .bind(actor.store_id, from, to, user),
  ]);
  return Response.json({
    day,
    all,
    can_view_all: can("reports"),
    groups: groups.results,
    staff: staff.results,
    sales: sales.results[0],
    rows: list.results.slice(0, 100),
    has_more: list.results.length > 100,
  });
}
