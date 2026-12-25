import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webCatalog } from "../src/web_catalog";
import { webCheckout, webCustomers, webStock } from "../src/web_ops";
import { webReservations } from "../src/web_orders";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}'),('a2','s1','u2','cashier',1,'${stamp}');
    UPDATE products SET lww_key='${stamp}|d1|p1' WHERE id='p1';
    UPDATE product_variants SET lww_key='${stamp}|d1|k1' WHERE id='v1';
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES('v1','${stamp}|d1|k1',100000,50000);`,
  );
  const a = {
    ...actor,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  };
  return {
    ...f,
    a,
    cashier: {
      ...a,
      user_id: "u2",
      role: "cashier" as const,
      issued_role: "cashier" as const,
    },
  };
}
const receipt = (f: ReturnType<typeof setup>, n: number, quantity: number) =>
  webStock(f.db, f.a, base, {
    id: uid(n),
    kind: "receipt",
    reason: "Nhập đầu kỳ",
    lines: [{ variant_id: "v1", quantity }],
  });

it("Thẻ kho của một size ghi đủ nhập, bán, điều chỉnh và số tồn sau mỗi lần", async () => {
  const f = setup();
  try {
    await receipt(f, 1, 5);
    const sale = await json(
      await webCheckout(f.db, f.a, {
        id: uid(2),
        items: [{ variant_id: "v1", quantity: 2 }],
        received: 200000,
      }),
    );
    await webStock(f.db, f.a, base, {
      id: uid(3),
      kind: "adjustment",
      reason: "Kiểm kê 25/12",
      lines: [{ variant_id: "v1", quantity: -1 }],
    });
    const card = await json(
      await webStock(f.db, f.a, new URL(`${base}?history=v1`)),
    );
    expect(card.variant).toMatchObject({
      id: "v1",
      size: "M",
      store_quantity: 2,
      device_quantity: 2,
    });
    expect(card.rows.map((r: any) => [r.kind, r.quantity, r.balance])).toEqual([
      ["adjustment", -1, 2],
      ["sale", -2, 3],
      ["receipt", 5, 5],
    ]);
    expect(card.rows[1]).toMatchObject({
      document_code: sale.code,
      user_name: "Chủ",
      own: 1,
    });
    expect(card.has_more).toBe(false);
    await expect(
      webStock(f.db, f.a, new URL(`${base}?history=khong-co`)),
    ).rejects.toMatchObject({ status: 404 });
    await expect(
      webStock(f.db, f.cashier, new URL(`${base}?history=v1`)),
    ).rejects.toMatchObject({ status: 403 });
  } finally {
    f.sqlite.close();
  }
});

it("Kiểm kê chỉ ghi khi số trên sổ vẫn đúng như lúc đếm, gửi lại không ghi hai lần", async () => {
  const f = setup();
  try {
    await receipt(f, 1, 8);
    const count = (n: number, quantity: number, expected: unknown) =>
      webStock(f.db, f.a, base, {
        id: uid(n),
        kind: "adjustment",
        reason: "Kiểm kê 25/12",
        lines: [{ variant_id: "v1", quantity, expected }],
      });
    await webReservations(f.db, f.a, base, {
      id: uid(2),
      hours: 24,
      customer_name: "Khách giữ",
      items: [{ variant_id: "v1", quantity: 2 }],
    });
    // Quầy bán một cái trong lúc người khác đang đếm.
    await webCheckout(f.db, f.a, {
      id: uid(3),
      items: [{ variant_id: "v1", quantity: 1 }],
      received: 100000,
    });
    await expect(count(4, -2, 8)).rejects.toMatchObject({
      status: 409,
      code: "STOCK_CHANGED",
    });
    await expect(count(4, -2, "8")).rejects.toMatchObject({ status: 400 });
    const card = async () =>
      (await json(await webStock(f.db, f.a, new URL(`${base}?history=v1`))))
        .variant;
    expect(await card()).toMatchObject({
      device_quantity: 7,
      reserved_quantity: 2,
    });
    await count(4, -1, 7);
    expect(await json(await count(4, -1, 7))).toMatchObject({ repeated: true });
    expect(await card()).toMatchObject({
      store_quantity: 6,
      device_quantity: 6,
    });
  } finally {
    f.sqlite.close();
  }
});

it("Khách gõ lại đúng tên và số điện thoại dùng hồ sơ cũ, không tách công nợ", async () => {
  const f = setup();
  try {
    await receipt(f, 1, 9);
    const customer = {
      request_id: uid(2),
      name: "Cô Hạnh",
      phone: "0988 111 222",
    };
    await webCustomers(f.db, f.a, base, customer);
    await expect(
      webCustomers(f.db, f.a, base, {
        ...customer,
        request_id: uid(3),
        name: "co hanh",
        phone: "0988111222",
      }),
    ).rejects.toMatchObject({ status: 409, code: "CUSTOMER_EXISTS" });
    await webCheckout(f.db, f.a, {
      id: uid(4),
      items: [{ variant_id: "v1", quantity: 1 }],
      customer_name: "cô hạnh",
      phone: "0988.111.222",
      received: 0,
    });
    await webReservations(f.db, f.a, base, {
      id: uid(5),
      items: [{ variant_id: "v1", quantity: 1 }],
      customer_name: "Cô Hạnh",
      phone: "0988111222",
      hours: 24,
    });
    const names = () =>
      f.sqlite.prepare("SELECT name FROM customers ORDER BY name").all();
    expect(names()).toEqual([{ name: "Cô Hạnh" }]);
    // Cùng số nhưng khác tên là người khác trong nhà.
    await webCheckout(f.db, f.a, {
      id: uid(6),
      items: [{ variant_id: "v1", quantity: 1 }],
      customer_name: "Anh Bình",
      phone: "0988111222",
      received: 0,
    });
    // Không có số điện thoại thì không đoán.
    for (const n of [7, 8])
      await webCheckout(f.db, f.a, {
        id: uid(n),
        items: [{ variant_id: "v1", quantity: 1 }],
        customer_name: "Khách lạ",
        received: 0,
      });
    expect(names()).toHaveLength(4);
  } finally {
    f.sqlite.close();
  }
});

it("Mức giảm tối đa của thu ngân được báo ngay khi tính tiền, nhận cả mức lẻ", async () => {
  const f = setup();
  try {
    await receipt(f, 1, 9);
    f.sqlite.exec(
      "INSERT INTO store_settings(store_id,key,value) VALUES('s1','cashier_discount_percent','7.5')",
    );
    const order = (n: number, manual_discount: number, extra = {}) =>
      webCheckout(f.db, f.cashier, {
        id: uid(n),
        items: [{ variant_id: "v1", quantity: 2 }],
        manual_discount,
        received: 200000 - manual_discount,
        ...extra,
      });
    await expect(order(2, 15001, { quote: true })).rejects.toMatchObject({
      status: 403,
      code: "DISCOUNT_LIMIT",
    });
    expect((await json(await order(3, 15000))).total).toBe(185000);
    // Chủ cửa hàng không bị giới hạn này.
    const owner = await json(
      await webCheckout(f.db, f.a, {
        id: uid(4),
        items: [{ variant_id: "v1", quantity: 2 }],
        manual_discount: 50000,
        received: 150000,
      }),
    );
    expect(owner.total).toBe(150000);
  } finally {
    f.sqlite.close();
  }
});

it("Tạo một sản phẩm cùng nhiều size trong một lần lưu, trùng thì không ghi gì", async () => {
  const f = setup();
  try {
    const now = new Date().toISOString(),
      key = `${now}|web|${uid(100)}`;
    const product = {
      ...(f.sqlite
        .prepare("SELECT * FROM products WHERE id='p1'")
        .get() as Record<string, unknown>),
      id: uid(101),
      name: "Quần tây",
      updated_at: now,
      lww_key: key,
    };
    const template = f.sqlite
      .prepare("SELECT * FROM product_variants WHERE id='v1'")
      .get() as Record<string, unknown>;
    const save = (n: number, sizes: string[], skus = sizes) =>
      webCatalog(f.db, f.a, base, {
        id: uid(n),
        reason: "Thêm hàng mới",
        base: {
          products: null,
          product_variants: null,
          stock_threshold_rules: null,
        },
        records: [
          { table: "products", row: product },
          ...sizes.flatMap((size, i) => [
            {
              table: "product_variants",
              row: {
                ...template,
                id: uid(n * 100 + i),
                product_id: product.id,
                sku: `QT-${skus[i]}`,
                barcode: null,
                size,
                updated_at: now,
                lww_key: key,
              },
            },
            {
              table: "stock_threshold_rules",
              row: {
                id: uid(n * 100 + 50 + i),
                store_id: "s1",
                device_id: "web",
                user_id: "u1",
                variant_id: uid(n * 100 + i),
                threshold: 4,
                version_key: `${now}|web|${uid(n * 100 + 50 + i)}`,
                created_at: now,
              },
            },
          ]),
        ],
      });
    const count = () =>
      (
        f.sqlite
          .prepare(
            "SELECT COUNT(*) n FROM product_variants WHERE product_id<>'p1'",
          )
          .get() as { n: number }
      ).n;
    await expect(save(1, ["28", "29"], ["28", "28"])).rejects.toThrow(
      /product_variants\.sku/,
    );
    await expect(
      save(
        2,
        Array.from({ length: 16 }, (_, i) => String(i)),
      ),
    ).rejects.toMatchObject({ status: 400 });
    expect(count()).toBe(0);
    const sizes = Array.from({ length: 15 }, (_, i) => String(26 + i));
    expect((await save(3, sizes)).status).toBe(200);
    expect(count()).toBe(15);
    const list = await json(
      await webCatalog(f.db, f.a, new URL(`${base}?search=QT-`)),
    );
    expect(list.rows).toHaveLength(15);
    expect(list.rows[0]).toMatchObject({ low_stock_threshold: 4 });
    expect(
      f.sqlite
        .prepare(
          "SELECT COUNT(*) n FROM audit_logs WHERE action='PRODUCT_WEB_SAVE'",
        )
        .get(),
    ).toEqual({ n: 1 });
  } finally {
    f.sqlite.close();
  }
});
