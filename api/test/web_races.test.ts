import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webCatalog } from "../src/web_catalog";
import { webDebts } from "../src/web_debts";
import { webCheckout, webCustomers, webStock } from "../src/web_ops";
import { webReservations, webTailoring } from "../src/web_orders";
import { webReturns } from "../src/web_returns";
import { webTransfers } from "../src/web_transfers";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const measurements = {
  chest: 900,
  waist: 700,
  hips: 900,
  shirt_length: 600,
  trousers_length: 900,
  shoulder: 400,
  height: 1500,
  weight: 40000,
};
const json = async (r: Response) => (await r.json()) as Record<string, any>;

function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO stores VALUES('s2','NT-CN02','CN02',1,'${stamp}');
    INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web'),('web2','s2','W2','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}'),('a2','s2','u1','owner',1,'${stamp}');
    UPDATE products SET lww_key='${stamp}|d1|p1' WHERE id='p1';
    UPDATE product_variants SET lww_key='${stamp}|d1|k1' WHERE id='v1';
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES('v1','${stamp}|d1|k1',100000,50000);
    INSERT INTO tailoring_rules(id,store_id,name,config_json,active,updated_at,lww_key) VALUES('r1','s1','Phụ thu chuẩn','{"base_fee":20000,"rates":{},"options":{}}',1,'${stamp}','${stamp}|d1|r1');`,
  );
  const web = {
    ...actor,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  };
  return { ...f, a: web, b: { ...web, store_id: "s2", device_id: "web2" } };
}
type Fixture = ReturnType<typeof setup>;
const count = (f: Fixture, sql: string) =>
  (f.sqlite.prepare(sql).get() as { n: number }).n;

/** Giữ mọi yêu cầu ở lần ghi đầu tiên để chúng cùng đọc một số thứ tự. */
function together(db: D1Database, parties: number, statements = 3) {
  const write = db.batch.bind(db);
  let waiting = 0;
  let release!: () => void;
  const gate = new Promise<void>((resolve) => (release = resolve));
  db.batch = (async (queries: D1PreparedStatement[]) => {
    const writes = queries.some((q) =>
      /^\s*INSERT/i.test((q as unknown as { sql: string }).sql ?? ""),
    );
    if (writes && queries.length >= statements && waiting < parties) {
      if (++waiting === parties) release();
      await gate;
    }
    return write(queries);
  }) as typeof db.batch;
  return () => {
    db.batch = write;
    expect(waiting).toBe(parties);
  };
}
async function stocked(f: Fixture, quantity = 10) {
  await webStock(f.db, f.a, base, {
    id: uid(900),
    kind: "receipt",
    reason: "Nhập đầu kỳ",
    lines: [{ variant_id: "v1", quantity }],
  });
}
/** Chuỗi nhật ký của quầy Web phải liền nhau, không trùng và không đứt. */
function auditChain(f: Fixture, device = "web-counter-s1") {
  const rows = f.sqlite
    .prepare(
      "SELECT chain_index FROM audit_logs WHERE device_id=? ORDER BY chain_index DESC",
    )
    .all(device) as { chain_index: number }[];
  const first = rows[0].chain_index;
  expect(rows.map((r) => r.chain_index)).toEqual(rows.map((_, i) => first - i));
}

it("Hai quầy cùng thêm khách, cùng nhập kho: cả hai đều được ghi", async () => {
  const f = setup();
  try {
    let done = together(f.db, 2);
    await Promise.all(
      ["Cô Mai", "Anh Bình"].map((name, i) =>
        webCustomers(f.db, f.a, base, {
          request_id: uid(10 + i),
          name,
          phone: `098811122${i}`,
        }),
      ),
    );
    done();
    expect(count(f, "SELECT COUNT(*) n FROM customers")).toBe(2);
    done = together(f.db, 2);
    await Promise.all(
      [3, 4].map((quantity) =>
        webStock(f.db, f.a, base, {
          id: uid(20 + quantity),
          kind: "receipt",
          reason: "Nhập",
          lines: [{ variant_id: "v1", quantity }],
        }),
      ),
    );
    done();
    expect(
      count(f, "SELECT quantity n FROM stock_balances WHERE variant_id='v1'"),
    ).toBe(7);
    auditChain(f);
  } finally {
    f.sqlite.close();
  }
});

it("Hai quầy cùng lập đơn may, giữ hàng, đổi trả: số phiếu khác nhau, không mất phiếu", async () => {
  const f = setup();
  try {
    await stocked(f);
    for (const n of [1, 2])
      await webCheckout(f.db, f.a, {
        id: uid(n),
        items: [{ variant_id: "v1", quantity: 1 }],
        received: 100000,
      });
    const lines = await Promise.all(
      [1, 2].map(
        async (n) =>
          (
            await json(
              await webReturns(f.db, f.a, new URL(`${base}?id=${uid(n)}`)),
            )
          ).lines[0].id,
      ),
    );
    const runs: [string, () => Promise<Response>[]][] = [
      [
        "MR",
        () =>
          [31, 32].map((n) =>
            webTailoring(f.db, f.a, base, {
              id: uid(n),
              rule_id: "r1",
              items: [{ variant_id: "v1", quantity: 1 }],
              measurements,
              due_date: "2099-01-01",
              options: [],
              customer_name: "Cô Mai",
              phone: "0988111222",
              deposit: 0,
            }),
          ),
      ],
      [
        "DH",
        () =>
          [41, 42].map((n) =>
            webReservations(f.db, f.a, base, {
              id: uid(n),
              items: [{ variant_id: "v1", quantity: 1 }],
              customer_name: "Cô Mai",
              phone: "0988111222",
              hours: 24,
            }),
          ),
      ],
      [
        "DT",
        () =>
          [51, 52].map((n, i) =>
            webReturns(f.db, f.a, base, {
              id: uid(n),
              original_id: uid(1 + i),
              items: [{ line_id: lines[i], quantity: 1 }],
              reason: "Khách trả",
              method: "cash",
            }),
          ),
      ],
    ];
    for (const [type, run] of runs) {
      const done = together(f.db, 2);
      const saved = await Promise.all(run().map((r) => r.then(json)));
      done();
      expect(new Set(saved.map((r) => r.code)).size, type).toBe(2);
      expect(
        count(f, `SELECT COUNT(*) n FROM documents WHERE type='${type}'`),
      ).toBe(2);
    }
    auditChain(f);
  } finally {
    f.sqlite.close();
  }
});

it("Bấm gửi hai lần cùng phiếu: ghi một lần và cả hai đều nhận kết quả thành công", async () => {
  const f = setup();
  try {
    await stocked(f);
    await webCheckout(f.db, f.a, {
      id: uid(1),
      items: [{ variant_id: "v1", quantity: 2 }],
      customer_name: "Cô Mai",
      phone: "0988111222",
      received: 100000,
    });
    const line = (
      await json(await webReturns(f.db, f.a, new URL(`${base}?id=${uid(1)}`)))
    ).lines[0].id;
    const twice = async (run: () => Promise<Response>) => {
      const done = together(f.db, 2);
      const saved = await Promise.all([run(), run()]);
      done();
      const bodies = await Promise.all(saved.map(json));
      expect(bodies.filter((b) => b.repeated === true)).toHaveLength(1);
    };
    await twice(() =>
      webTailoring(f.db, f.a, base, {
        id: uid(61),
        rule_id: "r1",
        items: [{ variant_id: "v1", quantity: 1 }],
        measurements,
        due_date: "2099-01-01",
        options: [],
        customer_name: "Cô Mai",
        phone: "0988111222",
        deposit: 0,
      }),
    );
    await twice(() =>
      webReturns(f.db, f.a, base, {
        id: uid(62),
        original_id: uid(1),
        items: [{ line_id: line, quantity: 1 }],
        reason: "Khách trả",
        method: "cash",
      }),
    );
    await twice(() =>
      webDebts(f.db, f.a, base, {
        id: uid(63),
        document_id: uid(61),
        amount: 20000,
        method: "cash",
      }),
    );
    await twice(() =>
      webCustomers(f.db, f.a, base, {
        request_id: uid(64),
        name: "Anh Bình",
        phone: "0977000111",
      }),
    );
    expect(count(f, "SELECT COUNT(*) n FROM documents WHERE type='MR'")).toBe(
      1,
    );
    expect(count(f, "SELECT COUNT(*) n FROM documents WHERE type='DT'")).toBe(
      1,
    );
    expect(count(f, "SELECT COUNT(*) n FROM customers")).toBe(2);
    auditChain(f);
  } finally {
    f.sqlite.close();
  }
});

it("Bấm chuyển kho hai lần: một phiếu, một lần gửi, tồn chỉ trừ một lần", async () => {
  const f = setup();
  try {
    await stocked(f);
    await webTransfers(f.db, f.b, base);
    const send = () =>
      webTransfers(f.db, f.a, base, {
        action: "send",
        id: uid(71),
        target_store_id: "s2",
        target_device_id: "web-counter-s2",
        reason: "Chia hàng",
        items: [{ variant_id: "v1", quantity: 3 }],
      }).then(json);
    let done = together(f.db, 2);
    const sent = await Promise.all([send(), send()]);
    done();
    expect(sent.every((r) => r.dispatched === true)).toBe(true);
    expect(count(f, "SELECT COUNT(*) n FROM transfer_events")).toBe(1);
    expect(
      count(
        f,
        "SELECT quantity n FROM stock_balances WHERE store_id='s1' AND variant_id='v1'",
      ),
    ).toBe(7);
    const offer = (await json(await webTransfers(f.db, f.b, base))).incoming[0]
      .id;
    const receive = () =>
      webTransfers(f.db, f.b, base, {
        action: "receive",
        id: uid(72),
        offer_id: offer,
        reason: "Đủ hàng",
        counts: { v1: 3 },
      }).then(json);
    done = together(f.db, 2);
    const received = await Promise.allSettled([receive(), receive()]);
    done();
    expect(received.filter((r) => r.status === "rejected")).toEqual([]);
    expect(
      count(
        f,
        "SELECT quantity n FROM stock_balances WHERE store_id='s2' AND variant_id='v1'",
      ),
    ).toBe(3);
  } finally {
    f.sqlite.close();
  }
});

it("Lưu một biểu mẫu hai lần song song không bị báo là quầy khác sửa; quầy khác sửa thì bị chặn", async () => {
  const f = setup();
  try {
    await webCustomers(f.db, f.a, base, {
      request_id: uid(80),
      name: "Cô Mai",
      phone: "0988111222",
    });
    const row = (await json(await webCustomers(f.db, f.a, base))).rows[0];
    const edit = (n: number, name: string) =>
      webCustomers(f.db, f.a, base, {
        request_id: uid(n),
        id: row.id,
        name,
        phone: row.phone,
        base_lww: row.lww_key,
      });
    const done = together(f.db, 2);
    const same = await Promise.allSettled([
      edit(81, "Mai A"),
      edit(81, "Mai A"),
    ]);
    done();
    expect(same.filter((r) => r.status === "rejected")).toEqual([]);
    await expect(edit(82, "Mai B")).rejects.toMatchObject({
      status: 409,
      code: "STALE_EDIT",
    });
    expect(
      (f.sqlite.prepare("SELECT name FROM customers").get() as any).name,
    ).toBe("Mai A");
    auditChain(f);
  } finally {
    f.sqlite.close();
  }
});

it("Lưu danh mục hai lần song song bằng thiết bị Web chỉ ghi một lần", async () => {
  const f = setup();
  try {
    const row = (await json(await webCatalog(f.db, f.a, base))).rows[0];
    const next = new Date().toISOString(),
      key = `${next}|web|${uid(90)}`;
    const { lww_key: _, ...product } = f.sqlite
      .prepare("SELECT * FROM products WHERE id='p1'")
      .get() as Record<string, unknown>;
    const variant = f.sqlite
      .prepare("SELECT * FROM product_variants WHERE id='v1'")
      .get() as Record<string, unknown>;
    const save = () =>
      webCatalog(f.db, f.a, base, {
        id: uid(90),
        reason: "Đổi giá",
        base: {
          products: row.product_lww_key,
          product_variants: row.lww_key,
          stock_threshold_rules: row.threshold_version,
        },
        records: [
          {
            table: "products",
            row: { ...product, updated_at: next, lww_key: key },
          },
          {
            table: "product_variants",
            row: { ...variant, price: 120000, updated_at: next, lww_key: key },
          },
        ],
      });
    const done = together(f.db, 2);
    const saved = await Promise.allSettled([save(), save()]);
    done();
    expect(saved.filter((r) => r.status === "rejected")).toEqual([]);
    expect(
      count(
        f,
        "SELECT COUNT(*) n FROM audit_logs WHERE action='PRODUCT_WEB_SAVE'",
      ),
    ).toBe(1);
  } finally {
    f.sqlite.close();
  }
});

it("Hai quầy cùng xử lý một đơn may lúc hủy: chỉ một kết quả, sổ nợ và tiền vẫn khớp", async () => {
  const f = setup();
  try {
    let n = 100;
    /** Đơn 120.000 đ đã cọc 50.000 đ, trả lại 20.000 đ khi hủy. */
    const order = async () => {
      const id = uid(++n);
      await webTailoring(f.db, f.a, base, {
        id,
        rule_id: "r1",
        items: [{ variant_id: "v1", quantity: 1 }],
        measurements,
        due_date: "2099-01-01",
        options: [],
        customer_name: "Cô Mai",
        phone: "0988111222",
        received: 50000,
      });
      return id;
    };
    const cancel = (document_id: string, id = uid(++n)) =>
      webTailoring(f.db, f.a, base, {
        action: "cancel",
        id,
        document_id,
        refund: 20000,
        method: "cash",
        reason: "Khách đổi ý",
        expected_paid: 50000,
      });
    const advance = (document_id: string, next_status: number) =>
      webTailoring(f.db, f.a, base, {
        action: "advance",
        id: uid(++n),
        document_id,
        next_status,
        reason: "Chuyển bước",
      });
    const collect = (document_id: string) =>
      webDebts(f.db, f.a, base, {
        id: uid(++n),
        document_id,
        amount: 70000,
        method: "cash",
      });
    const race = async (runs: (() => Promise<Response>)[]) => {
      const done = together(f.db, 2);
      const settled = await Promise.allSettled(runs.map((run) => run()));
      done();
      for (const r of settled)
        if (r.status === "rejected")
          expect(r.reason).toMatchObject({ status: 409 });
      return settled.map((r) => r.status === "fulfilled");
    };
    const state = (id: string) => ({
      cancelled: count(
        f,
        `SELECT COUNT(*) n FROM document_events WHERE document_id='${id}' AND type='CANCELLED'`,
      ),
      slips: count(
        f,
        `SELECT COUNT(*) n FROM documents WHERE original_id='${id}'`,
      ),
      debt: count(
        f,
        `SELECT COALESCE(SUM(amount),0) n FROM receivable_ledger WHERE document_id='${id}'`,
      ),
      refund: count(
        f,
        `SELECT COALESCE(SUM(p.amount),0) n FROM payments p JOIN documents d ON d.id=p.document_id WHERE d.original_id='${id}'`,
      ),
    });
    const voided = { cancelled: 1, slips: 1, debt: 0, refund: 20000 };

    // Hai người cùng hủy bằng hai phiếu khác nhau.
    let id = await order();
    let won = await race([() => cancel(id), () => cancel(id)]);
    expect(won.filter(Boolean)).toHaveLength(1);
    expect(state(id)).toEqual(voided);

    // Một người bấm hai lần: cùng một phiếu, cả hai lần đều báo xong.
    id = await order();
    const same = uid(++n);
    won = await race([() => cancel(id, same), () => cancel(id, same)]);
    expect(won).toEqual([true, true]);
    expect(state(id)).toEqual(voided);

    for (const cancelFirst of [true, false]) {
      const both = (id: string, other: () => Promise<Response>) => {
        const runs = [() => cancel(id), other];
        return race(cancelFirst ? runs : runs.reverse()).then((ok) =>
          cancelFirst ? ok : ok.reverse(),
        );
      };
      // Quầy kia thu nốt tiền: hoặc thu, hoặc hủy, không bao giờ cả hai.
      id = await order();
      let [cancelled, other] = await both(id, () => collect(id));
      expect(cancelled).toBe(!other);
      expect(state(id)).toEqual(
        cancelled ? voided : { cancelled: 0, slips: 0, debt: 0, refund: 0 },
      );

      // Quầy kia giao đồ cho khách.
      id = await order();
      await advance(id, 1);
      await advance(id, 2);
      [cancelled, other] = await both(id, () => advance(id, 3));
      expect(cancelled).toBe(!other);
      expect(state(id)).toEqual(
        cancelled ? voided : { cancelled: 0, slips: 0, debt: 70000, refund: 0 },
      );

      // Quầy kia chuyển sang đang may: hủy luôn được, bước may ghi trước thì giữ.
      id = await order();
      [cancelled] = await both(id, () => advance(id, 1));
      expect(cancelled).toBe(true);
      expect(state(id)).toEqual(voided);
      await expect(advance(id, 2)).rejects.toMatchObject({ status: 409 });
    }

    // Đơn đổi ngay lúc máy chủ đang đối chiếu phiếu hủy: đọc lại và báo đúng lý
    // do, không báo lệch số liệu.
    const during = async (change: () => Promise<unknown>) => {
      const batch = f.db.batch.bind(f.db);
      f.db.batch = (async (queries: D1PreparedStatement[]) => {
        const sql = (queries[0] as unknown as { sql: string }).sql ?? "";
        if (sql.includes("v.product_id") && sql.includes("AS returned")) {
          f.db.batch = batch;
          await change();
        }
        return batch(queries);
      }) as typeof f.db.batch;
      const failure = await cancel(id).then(
        () => null,
        (error) => error,
      );
      f.db.batch = batch;
      expect(failure).toMatchObject({ status: 409, code: "STALE_EDIT" });
      return String(failure.message);
    };
    id = await order();
    expect(await during(() => collect(id))).toContain("Số tiền khách đã trả");
    id = await order();
    expect(await during(() => cancel(id))).toContain("đã hủy trước đó");
    expect(state(id)).toEqual(voided);
    id = await order();
    await advance(id, 1);
    await advance(id, 2);
    expect(await during(() => advance(id, 3))).toContain("đã giao khách");
    auditChain(f);
  } finally {
    f.sqlite.close();
  }
});
