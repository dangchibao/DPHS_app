import type { Actor } from "./auth";
import {
  ApiError,
  checkPermission,
  money,
  rolePermissions,
  text,
  type Permission,
} from "./security";
import type { SyncRecord } from "./sync";
import {
  counterActor,
  id,
  processed,
  requireWeb,
  submit,
  uuidv7,
} from "./web_ops";

/** Combo đồng phục trên Web: xem để bán, tạo/sửa/ngừng bán (quyền danh mục). */
export async function webCombos(
  db: D1Database,
  webActor: Actor,
  _url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) {
    checkPermission(actor.role, "catalog", actor.issued_role);
    if (await processed(db, actor, id(body.id, "Mã giao dịch")))
      return Response.json({ ok: true, repeated: true });
    const comboId = id(body.combo_id, "Combo"),
      name = text(body.name, "Tên combo", 160),
      price = money(body.price),
      active = body.active === false ? 0 : 1;
    if (
      !Array.isArray(body.parts) ||
      body.parts.length < 1 ||
      body.parts.length > 20
    )
      throw new ApiError(400, "Combo cần từ 1 đến 20 món thành phần.");
    const parts = (body.parts as Record<string, unknown>[]).map((p) => {
      const quantity = p?.quantity;
      if (
        typeof quantity !== "number" ||
        !Number.isSafeInteger(quantity) ||
        quantity < 1 ||
        quantity > 100000
      )
        throw new ApiError(400, "Số lượng món trong combo không hợp lệ.");
      return { product_id: id(p.product_id, "Sản phẩm"), quantity };
    });
    const found = await db.batch<{ id: string; active: number }>(
      parts.map((p) =>
        db
          .prepare("SELECT id,active FROM products WHERE id=?")
          .bind(p.product_id),
      ),
    );
    found.forEach((r) => {
      const row = r.results?.[0];
      if (!row || (active && row.active !== 1))
        throw new ApiError(
          409,
          "Món thành phần không tồn tại hoặc đã ngừng bán.",
        );
    });
    const existing = await db
      .prepare("SELECT id FROM combo_rules WHERE store_id=? AND id=?")
      .bind(actor.store_id, comboId)
      .first();
    if (body.update === true && !existing)
      throw new ApiError(404, "Không tìm thấy combo.");
    const now = new Date().toISOString();
    const records: SyncRecord[] = [
      {
        table: "combo_rules",
        row: {
          id: comboId,
          store_id: actor.store_id,
          name,
          price,
          items_json: JSON.stringify(parts),
          active,
          updated_at: now,
          lww_key: `${now}|${actor.device_id}|${uuidv7()}`,
        },
      },
    ];
    await submit(db, actor, id(body.id, "Mã giao dịch"), records);
    return Response.json({ ok: true, id: comboId }, { status: 201 });
  }
  const viewing: Permission[] = ["sell", "catalog", "stock", "reports"];
  const allowed = viewing.some(
    (p) =>
      rolePermissions[actor.role].includes(p) &&
      rolePermissions[actor.issued_role ?? actor.role].includes(p),
  );
  if (!allowed) throw new ApiError(403, "Không có quyền xem combo.");
  const [rules, products] = await db.batch<Record<string, unknown>>([
    db
      .prepare(
        "SELECT id,name,price,items_json,active,updated_at,lww_key FROM combo_rules WHERE store_id=? ORDER BY active DESC,name",
      )
      .bind(actor.store_id),
    db.prepare("SELECT id,name,active FROM products ORDER BY name"),
  ]);
  const names = new Map(
    products.results.map((p) => [String(p.id), String(p.name)]),
  );
  return Response.json({
    rows: rules.results.map((r) => ({
      ...r,
      parts: (
        JSON.parse(String(r.items_json)) as {
          product_id: string;
          quantity: number;
        }[]
      ).map((p) => ({
        ...p,
        name: names.get(p.product_id) ?? "Sản phẩm đã xóa",
      })),
    })),
    products: products.results.filter((p) => p.active === 1),
  });
}
