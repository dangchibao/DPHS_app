import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { push, type SyncRecord } from "../src/sync";
import { webStock } from "../src/web_ops";
import { webTransfers } from "../src/web_transfers";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

/** Quầy Web hai cửa hàng, cửa hàng hai có thêm một máy Windows đã duyệt. */
async function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO stores VALUES('s2','NT-CN02','CN02',1,'${stamp}');
    INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web'),('web2','s2','W2','Web','approved','2026-11-15','web'),('n2','s2','M2','Máy 2','approved','2026-11-15','native');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}'),('a2','s2','u1','owner',1,'${stamp}');
    INSERT INTO product_variants(id,product_id,sku,size,color,unit,cost,price,updated_at) VALUES('v2','p1','SKU2','L','Trắng','cái',50000,100000,'${stamp}');
    UPDATE product_variants SET lww_key='${stamp}|d1|'||id;
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) SELECT id,lww_key,price,cost FROM product_variants;`,
  );
  const web = {
    ...actor,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  };
  const a = web,
    b = { ...web, store_id: "s2", device_id: "web2" };
  await webStock(f.db, a, base, {
    id: uid(1),
    kind: "receipt",
    reason: "Nhập",
    lines: [
      { variant_id: "v1", quantity: 10 },
      { variant_id: "v2", quantity: 5 },
    ],
  });
  await webTransfers(f.db, b, base);
  const count = (sql: string, ...values: string[]) =>
    (f.sqlite.prepare(sql).get(...values) as { n: number }).n;
  const list = (who: typeof a, query = "") =>
    webTransfers(f.db, who, new URL(base + query)).then(json);
  return {
    ...f,
    a,
    b,
    count,
    list,
    stock: (store: string, variant = "v1") =>
      count(
        "SELECT COALESCE(SUM(quantity),0) n FROM device_stock_allocations WHERE store_id=? AND variant_id=?",
        store,
        variant,
      ),
    send: (id: string, quantity = 4, device = "web-counter-s2") =>
      webTransfers(f.db, a, base, {
        action: "send",
        id,
        target_store_id: "s2",
        target_device_id: device,
        reason: "Điều hàng",
        items: [
          { variant_id: "v1", quantity },
          { variant_id: "v2", quantity: 1 },
        ],
      }).then(json),
    receive: (id: string, offer: string, v1 = 4, v2 = 1) =>
      webTransfers(f.db, b, base, {
        action: "receive",
        id,
        offer_id: offer,
        reason: "Đếm lại",
        counts: { v1, v2 },
      }).then(json),
    cancel: (id: string, document: string, reason = "Gửi nhầm", who = a) =>
      webTransfers(f.db, who, base, {
        action: "cancel",
        id,
        document_id: document,
        reason,
      }).then(json),
  };
}
type Fixture = Awaited<ReturnType<typeof setup>>;

/** Giữ các yêu cầu ở lần ghi để chúng cùng đọc trạng thái phiếu cũ. */
function together(f: Fixture, parties: number) {
  const write = f.db.batch.bind(f.db);
  let waiting = 0;
  let release!: () => void;
  const gate = new Promise<void>((resolve) => (release = resolve));
  f.db.batch = (async (queries: D1PreparedStatement[]) => {
    const writes = queries.some((q) =>
      /^\s*INSERT/i.test((q as unknown as { sql: string }).sql ?? ""),
    );
    if (writes && waiting < parties) {
      if (++waiting === parties) release();
      await gate;
    }
    return write(queries);
  }) as typeof f.db.batch;
  return () => {
    f.db.batch = write;
    expect(waiting).toBe(parties);
  };
}

/** Phiếu đã lập nhưng mất mạng trước bước gửi: hàng đã trừ, chưa ai nhận được. */
async function stranded(f: Fixture, id: string, device: string) {
  const write = f.db.batch.bind(f.db);
  f.db.batch = (async (queries: D1PreparedStatement[]) => {
    if (
      queries.some((q) =>
        /INSERT INTO transfer_events/.test(
          (q as unknown as { sql: string }).sql ?? "",
        ),
      )
    )
      throw new Error("Network connection lost.");
    return write(queries);
  }) as typeof f.db.batch;
  await expect(f.send(id, 4, device)).rejects.toThrow("connection lost");
  f.db.batch = write;
}

it("Hủy phiếu đang chờ nhận: hàng về đúng quầy, bên kia không thấy và không nhận được nữa", async () => {
  const f = await setup();
  try {
    const sent = await f.send(uid(2));
    expect([f.stock("s1"), f.stock("s1", "v2")]).toEqual([6, 4]);
    expect((await f.list(f.a)).outgoing[0]).toMatchObject({
      dispatched: 1,
      cancelled: 0,
      can_cancel: 1,
    });
    expect((await f.list(f.b)).incoming).toHaveLength(1);
    await expect(f.cancel(uid(3), uid(2), "  ")).rejects.toMatchObject({
      status: 400,
    });

    const done = await f.cancel(uid(3), uid(2));
    expect(done).toEqual({
      id: uid(3),
      document_id: uid(2),
      code: sent.code,
      cancelled: true,
    });
    expect([f.stock("s1"), f.stock("s1", "v2"), f.stock("s2")]).toEqual([
      10, 5, 0,
    ]);
    // Mất phản hồi rồi bấm lại: không cộng kho lần hai.
    expect(await f.cancel(uid(3), uid(2))).toEqual(done);
    await expect(f.cancel(uid(3), uid(2), "Khác")).rejects.toMatchObject({
      status: 409,
      code: "TRANSFER_REQUEST_CONFLICT",
    });
    await expect(f.cancel(uid(4), uid(2))).rejects.toMatchObject({
      status: 409,
      code: "DOCUMENT_CHANGED",
      message: expect.stringContaining("đã được hủy"),
    });
    expect(f.stock("s1")).toBe(10);

    expect((await f.list(f.a)).outgoing[0]).toMatchObject({
      cancelled: 1,
      can_cancel: 0,
      receipt_reason: "Gửi nhầm",
      receiver_name: "Chủ",
    });
    for (const query of ["", "?waiting=1"])
      expect((await f.list(f.b, query)).incoming).toEqual([]);
    await expect(f.receive(uid(5), uid(2))).rejects.toMatchObject({
      status: 409,
      code: "DOCUMENT_CHANGED",
      message: expect.stringContaining("Bên gửi đã hủy"),
    });
    expect(f.stock("s2")).toBe(0);
    // Cửa sổ gửi hàng cũ bấm lại cùng phiếu: phải biết phiếu không còn hiệu lực.
    await expect(f.send(uid(2))).rejects.toMatchObject({
      status: 409,
      code: "DOCUMENT_CHANGED",
    });
    expect(f.stock("s1")).toBe(10);

    // Sổ kho giữ cả hai dòng, thẻ kho cộng lại đúng số cũ.
    const card = await json(
      await webStock(f.db, f.a, new URL(base + "?history=v1")),
    );
    expect(
      card.rows.map((r: any) => [
        r.kind,
        r.quantity,
        r.balance,
        r.document_code,
      ]),
    ).toEqual([
      ["reversal", 4, 10, sent.code],
      ["transfer_out", -4, 6, sent.code],
      ["receipt", 10, 10, null],
    ]);
    const log = f.sqlite
      .prepare("SELECT * FROM audit_logs WHERE action='TRANSFER_CANCEL'")
      .all() as Record<string, unknown>[];
    expect(log).toHaveLength(1);
    expect(log[0]).toMatchObject({
      store_id: "s1",
      entity_type: "document",
      entity_id: uid(2),
      document_code: sent.code,
      reason: "Gửi nhầm",
      changes_json: '{"quantity":5}',
    });
    expect(
      f.sqlite
        .prepare(
          "SELECT store_id,entity_type FROM change_feed WHERE mutation_id=? ORDER BY server_seq",
        )
        .all(uid(3)),
    ).toEqual(
      [
        "document_events",
        "stock_movements",
        "stock_movements",
        "transfer_deliveries",
      ].map((entity_type) => ({ store_id: "s1", entity_type })),
    );
  } finally {
    f.sqlite.close();
  }
});

it("Không hủy phiếu đã nhận, phiếu tới máy Windows, phiếu máy khác hoặc khi không có quyền kho", async () => {
  const f = await setup();
  try {
    const refused = (code: string | undefined, text: string, status = 409) => ({
      status,
      ...(code ? { code } : {}),
      message: expect.stringContaining(text),
    });
    // Nhận 0 cũng là đã đối chiếu xong.
    await f.send(uid(2));
    await f.receive(uid(3), uid(2), 0, 0);
    expect((await f.list(f.a)).outgoing[0]).toMatchObject({
      cancelled: 0,
      can_cancel: 0,
    });
    await expect(f.cancel(uid(4), uid(2))).rejects.toMatchObject(
      refused("DOCUMENT_CHANGED", "đã xác nhận"),
    );

    await f.send(uid(5), 2, "n2");
    expect((await f.list(f.a)).outgoing[0]).toMatchObject({
      id: uid(5),
      dispatched: 1,
      can_cancel: 0,
    });
    await expect(f.cancel(uid(6), uid(5))).rejects.toMatchObject(
      refused(undefined, "máy Windows/Android"),
    );

    // Phiếu của máy bán hàng: hàng thuộc phân bổ của máy đó, không phải quầy.
    f.sqlite.exec(
      `INSERT INTO documents VALUES('ck-native','s1','d1','CK','transfer_out','CK-CN01-A2-1','${stamp}','u1',NULL,NULL,0,0,0,'2026–2027','{"target_store_id":"s2","target_device_id":"web-counter-s2"}');`,
    );
    expect(
      (await f.list(f.a)).outgoing.find((d: any) => d.id === "ck-native"),
    ).toMatchObject({ can_cancel: 0 });
    await expect(f.cancel(uid(7), "ck-native")).rejects.toMatchObject(
      refused(undefined, "máy khác"),
    );

    await f.send(uid(8), 1);
    await expect(
      f.cancel(uid(9), uid(8), "Gửi nhầm", f.b),
    ).rejects.toMatchObject({ status: 404 });
    for (const role of ["cashier", "accountant"] as const)
      await expect(
        f.cancel(uid(9), uid(8), "Gửi nhầm", { ...f.a, role }),
      ).rejects.toMatchObject({ status: 403 });
    expect(f.stock("s1")).toBe(3);
    // Nhân viên kho gửi được hàng thì hủy được phiếu gửi nhầm.
    await f.cancel(uid(9), uid(8), "Gửi nhầm", {
      ...f.a,
      role: "warehouse",
      issued_role: "warehouse",
    });
    expect(f.stock("s1")).toBe(4);
  } finally {
    f.sqlite.close();
  }
});

it("Bộ kiểm tra đồng bộ chặn hủy từ máy bán hàng và hàng cộng lại sai phiếu", async () => {
  const f = await setup();
  try {
    await f.send(uid(2));
    const counter = {
      ...f.a,
      device_id: "web-counter-s1",
      device_kind: "native" as const,
      online_proxy: true,
    };
    const now = new Date().toISOString();
    const event: SyncRecord = {
      table: "document_events",
      row: {
        id: uid(3),
        store_id: "s1",
        document_id: uid(2),
        type: "TRANSFER_CANCELLED",
        related_id: null,
        reason: "Gửi nhầm",
        user_id: "u1",
        created_at: now,
      },
    };
    const back = (variant: string, quantity: number, extra = {}) => ({
      table: "stock_movements",
      row: {
        id: `${uid(4)}-${variant}`,
        store_id: "s1",
        device_id: "web-counter-s1",
        variant_id: variant,
        quantity,
        kind: "reversal",
        document_id: uid(2),
        reason: "Hủy chuyển",
        user_id: "u1",
        created_at: now,
        ...extra,
      },
    });
    const attempt = (records: SyncRecord[], who: any = counter) =>
      push(f.db, who, { mutations: [{ id: uid(3), records }] });
    const good = [event, back("v1", 4), back("v2", 1)];
    await expect(
      attempt(good, { ...counter, online_proxy: undefined }),
    ).rejects.toMatchObject({ status: 403 });
    for (const records of [
      [event],
      [event, back("v1", 4)],
      [event, back("v1", 5), back("v2", 1)],
      [event, back("v1", 4), back("v1", 4, { id: uid(5) })],
      [event, back("v1", 4), back("v2", 1, { kind: "receipt" })],
      [event, back("v1", 4), back("v2", 1, { document_id: null })],
      [...good, { ...event, row: { ...event.row, id: uid(6) } }],
      // Dòng cộng lại không đi cùng sự kiện hủy.
      good.slice(1),
    ])
      await expect(attempt(records)).rejects.toMatchObject({ status: 400 });
    await expect(
      attempt([event, back("v1", 4), back("v2", 1, { device_id: "d1" })]),
    ).rejects.toMatchObject({ status: 403 });
    expect([f.stock("s1"), f.stock("s1", "v2")]).toEqual([6, 4]);
    expect((await json(await attempt(good))).acknowledged).toEqual([uid(3)]);
    expect([f.stock("s1"), f.stock("s1", "v2")]).toEqual([10, 5]);
  } finally {
    f.sqlite.close();
  }
});

it("Phiếu lập xong chưa gửi được vẫn hủy được, kể cả khi nơi nhận là máy Windows", async () => {
  const f = await setup();
  try {
    await stranded(f, uid(2), "n2");
    expect(f.stock("s1")).toBe(6);
    expect((await f.list(f.a)).outgoing[0]).toMatchObject({
      dispatched: 0,
      can_cancel: 1,
    });
    await f.cancel(uid(3), uid(2));
    expect(f.stock("s1")).toBe(10);
    // Cửa sổ cũ gửi lại: không sinh hàng chờ nhận ở máy kia.
    await expect(f.send(uid(2), 4, "n2")).rejects.toMatchObject({
      status: 409,
      code: "DOCUMENT_CHANGED",
    });
    expect(f.count("SELECT COUNT(*) n FROM transfer_offers")).toBe(0);
    expect(f.stock("s1")).toBe(10);
  } finally {
    f.sqlite.close();
  }
});

it("Nhận và hủy cùng lúc: chỉ một bên thành công, tổng tồn hai cửa hàng không đổi", async () => {
  for (const cancelFirst of [true, false]) {
    const f = await setup();
    try {
      await f.send(uid(2));
      const open = together(f, 2);
      const actions = [
        () => f.cancel(uid(3), uid(2)),
        () => f.receive(uid(4), uid(2)),
      ];
      if (!cancelFirst) actions.reverse();
      const results = await Promise.allSettled(actions.map((run) => run()));
      open();
      const failed = results.filter((r) => r.status === "rejected");
      expect(failed).toHaveLength(1);
      // Bên đến sau đọc lại phiếu nên biết rõ chuyện gì đã xảy ra.
      expect(failed[0].reason).toMatchObject({
        status: 409,
        message: expect.stringMatching(/Bên gửi đã hủy|đã xác nhận/),
      });
      const cancelled = (await f.list(f.a)).outgoing[0].cancelled === 1;
      expect([f.stock("s1"), f.stock("s2")]).toEqual(
        cancelled ? [10, 0] : [6, 4],
      );
      expect(f.count("SELECT COUNT(*) n FROM transfer_deliveries")).toBe(1);
      expect(f.count("SELECT COUNT(*) n FROM transfer_receipts")).toBe(
        cancelled ? 0 : 1,
      );
    } finally {
      f.sqlite.close();
    }
  }
});

it("Hai người cùng hủy, hoặc hủy đúng lúc phiếu đang được gửi lại, chỉ cộng kho một lần", async () => {
  const f = await setup();
  try {
    await f.send(uid(2));
    let open = together(f, 2);
    const both = await Promise.allSettled([
      f.cancel(uid(3), uid(2)),
      f.cancel(uid(4), uid(2), "Nhầm nơi nhận"),
    ]);
    open();
    expect(both.map((r) => r.status).sort()).toEqual(["fulfilled", "rejected"]);
    expect(f.stock("s1")).toBe(10);
    // Cùng một yêu cầu gửi hai lần song song thì cả hai đều nhận xác nhận.
    await f.send(uid(5));
    open = together(f, 2);
    const same = await Promise.all([
      f.cancel(uid(6), uid(5)),
      f.cancel(uid(6), uid(5)),
    ]);
    open();
    expect(same[0]).toEqual(same[1]);
    expect(f.stock("s1")).toBe(10);

    await stranded(f, uid(7), "n2");
    open = together(f, 2);
    const [cancelled, sent] = await Promise.allSettled([
      f.cancel(uid(8), uid(7)),
      f.send(uid(7), 4, "n2"),
    ]);
    open();
    // Gửi được thì phiếu tới máy Windows không hủy nữa; hủy được thì không gửi.
    expect([cancelled.status, sent.status].sort()).toEqual([
      "fulfilled",
      "rejected",
    ]);
    const offers = f.count(
      "SELECT COUNT(*) n FROM transfer_offers WHERE id=?",
      uid(7),
    );
    expect([f.stock("s1"), offers]).toEqual(
      cancelled.status === "fulfilled" ? [10, 0] : [6, 1],
    );
  } finally {
    f.sqlite.close();
  }
});
