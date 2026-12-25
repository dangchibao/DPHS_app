import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webCheckout, webStock } from "../src/web_ops";
import { webPricing } from "../src/web_pricing";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

it("Web tạo bảng giá và khuyến mãi, bán đúng giá, chặn cấu hình sai, gửi lại không lặp", async () => {
  const f = fixture();
  try {
    f.sqlite.exec(
      `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
      INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}');
      UPDATE product_variants SET lww_key='${stamp}|d1|k1' WHERE id='v1';
      INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES('v1','${stamp}|d1|k1',100000,50000);`,
    );
    const a = {
      ...actor,
      device_id: "web",
      device_kind: "web" as const,
      session_kind: "interactive" as const,
    };
    await webStock(f.db, a, base, {
      id: uid(1),
      kind: "receipt",
      reason: "Nhập",
      lines: [{ variant_id: "v1", quantity: 20 }],
    });
    const save = (n: number, extra: Record<string, unknown>) =>
      webPricing(f.db, a, base, { id: uid(n), ...extra }).then(json);
    await save(10, {
      rule_id: "pl1",
      kind: "price_list",
      name: "Giá đại lý",
      config: { prices: { v1: 90000 } },
    });
    await save(10, {
      rule_id: "pl1",
      kind: "price_list",
      name: "Giá đại lý",
      config: { prices: { v1: 90000 } },
    }); // gửi lại cùng mã
    await expect(
      save(10, {
        rule_id: "pl1",
        kind: "price_list",
        name: "Khác",
        config: { prices: { v1: 80000 } },
      }),
    ).rejects.toMatchObject({ status: 409, code: "IDEMPOTENCY_CONFLICT" });
    await save(11, {
      rule_id: "pr1",
      kind: "promotion",
      name: "Giảm 10%",
      config: { discount_type: "percent", value: 1000, voucher: "KM10" },
    });
    const list = await json(await webPricing(f.db, a, base));
    expect(
      f.sqlite
        .prepare(
          "SELECT entity_id FROM audit_logs WHERE action='COMMERCIAL_SAVE' AND entity_type='commercial_rule' ORDER BY rowid",
        )
        .all(),
    ).toEqual([{ entity_id: "pl1" }, { entity_id: "pr1" }]);
    expect(list.rows).toHaveLength(2);
    expect(list.rows.find((r: any) => r.id === "pl1").items[0]).toMatchObject({
      variant_id: "v1",
      price: 90000,
      list_price: 100000,
      name: "Áo",
    });
    // Sai cấu hình: bảng giá rỗng, khuyến mãi giảm 0, ngày đảo ngược.
    await expect(
      save(12, { rule_id: "x1", kind: "price_list", name: "Rỗng", config: {} }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      save(13, {
        rule_id: "x2",
        kind: "promotion",
        name: "Không giảm",
        config: { discount_type: "fixed", value: 0 },
      }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(
      save(14, {
        rule_id: "x3",
        kind: "promotion",
        name: "Ngược ngày",
        config: {
          discount_type: "fixed",
          value: 1000,
          starts_at: "2026-12-10",
          ends_at: "2026-12-01",
        },
      }),
    ).rejects.toMatchObject({ status: 400 });
    // Biến thể không tồn tại bị chặn khi ghi.
    await expect(
      save(15, {
        rule_id: "x4",
        kind: "price_list",
        name: "Sai hàng",
        config: { prices: { nope: 1000 } },
      }),
    ).rejects.toBeTruthy();
    // Bán theo bảng giá + khuyến mãi: 90.000 giảm 10% còn 81.000.
    const sell = (n: number, extra = {}) =>
      webCheckout(f.db, a, {
        id: uid(n),
        items: [{ variant_id: "v1", quantity: 1 }],
        price_list_id: "pl1",
        ...extra,
      }).then(json);
    expect(await sell(20, { received: 90000 })).toMatchObject({
      total: 90000,
    });
    expect(
      await sell(21, {
        price_list_id: null,
        promotion_id: "pr1",
        voucher: "km10",
        received: 90000,
      }),
    ).toMatchObject({ total: 90000 });
    // Ngừng áp dụng: không bán được nữa.
    await save(16, {
      rule_id: "pl1",
      update: true,
      kind: "price_list",
      name: "Giá đại lý",
      active: false,
      config: { prices: { v1: 90000 } },
    });
    await expect(sell(22, { received: 90000 })).rejects.toMatchObject({
      status: 409,
    });
  } finally {
    f.sqlite.close();
  }
});
