import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webStock } from "../src/web_ops";
import { webTransfers } from "../src/web_transfers";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

function setup() {
  const f = fixture();
  f.sqlite.exec(
    `INSERT INTO stores VALUES('s2','NT-CN02','CN02',1,'${stamp}');
    INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web'),('web2','s2','W2','Web','approved','2026-11-15','web');
    INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}'),('a2','s2','u1','owner',1,'${stamp}');
    UPDATE product_variants SET lww_key='${stamp}|d1|k1' WHERE id='v1';
    INSERT OR IGNORE INTO variant_price_history(variant_id,version,price,cost) VALUES('v1','${stamp}|d1|k1',100000,50000);`,
  );
  const web = {
    ...actor,
    device_id: "web",
    device_kind: "web" as const,
    session_kind: "interactive" as const,
  };
  return { ...f, a: web, b: { ...web, store_id: "s2", device_id: "web2" } };
}
const quantity = (f: ReturnType<typeof setup>, store: string) =>
  (
    f.sqlite
      .prepare(
        "SELECT COALESCE(SUM(quantity),0) n FROM device_stock_allocations WHERE store_id=? AND variant_id='v1'",
      )
      .get(store) as { n: number }
  ).n;

it("Web gửi hàng tới cửa hàng chưa từng dùng Web: quầy nhận được tạo sẵn, không cần máy native", async () => {
  const f = setup();
  try {
    f.sqlite.exec(
      `INSERT INTO stores VALUES('s3','NT-CN03','CN03',1,'${stamp}');`,
    );
    await webStock(f.db, f.a, base, {
      id: uid(1),
      kind: "receipt",
      reason: "Nhập",
      lines: [{ variant_id: "v1", quantity: 5 }],
    });
    const own = await json(await webTransfers(f.db, f.a, base));
    expect(
      own.targets.find((t: any) => t.device_id === "web-counter-s3"),
    ).toMatchObject({ store_id: "s3", device_name: "Quầy trình duyệt" });
    const sent = await json(
      await webTransfers(f.db, f.a, base, {
        action: "send",
        id: uid(2),
        target_store_id: "s3",
        target_device_id: "web-counter-s3",
        reason: "Chia hàng",
        items: [{ variant_id: "v1", quantity: 2 }],
      }),
    );
    expect(sent.dispatched).toBe(true);
    const inbox = await json(
      await webTransfers(f.db, { ...f.a, store_id: "s3" }, base),
    );
    expect(inbox.incoming).toHaveLength(1);
  } finally {
    f.sqlite.close();
  }
});

it("Web chuyển kho giữa hai cửa hàng: gửi, nhận thiếu, không nhận hai lần", async () => {
  const f = setup();
  try {
    await webStock(f.db, f.a, base, {
      id: uid(1),
      kind: "receipt",
      reason: "Nhập",
      lines: [{ variant_id: "v1", quantity: 10 }],
    });
    const start = await json(await webTransfers(f.db, f.b, base));
    const target = start.targets.find((t: any) => t.store_id === "s1");
    expect(target).toBeTruthy();
    const own = await json(await webTransfers(f.db, f.a, base));
    const to = own.targets.find((t: any) => t.device_id === "web-counter-s2");
    // Mã máy là duy nhất toàn hệ thống: quầy cửa hàng thứ hai có hậu tố.
    expect(to).toMatchObject({ store_id: "s2", device_code: "WEBCN02" });
    const send = (id: string, n: number) =>
      webTransfers(f.db, f.a, base, {
        action: "send",
        id,
        target_store_id: "s2",
        target_device_id: "web-counter-s2",
        reason: "Điều hàng",
        items: [{ variant_id: "v1", quantity: n }],
      }).then(json);
    // Không gửi quá tồn quầy.
    await expect(send(uid(2), 11)).rejects.toMatchObject({
      status: 409,
      code: "STOCK_CONFLICT",
    });
    const sent = await send(uid(3), 4);
    expect(sent).toMatchObject({ dispatched: true });
    expect(quantity(f, "s1")).toBe(6);
    // Gửi lại (mất mạng) không trừ kho hai lần.
    await send(uid(3), 4);
    await expect(send(uid(3), 3)).rejects.toMatchObject({
      status: 409,
      code: "TRANSFER_REQUEST_CONFLICT",
    });
    expect(quantity(f, "s1")).toBe(6);
    expect(
      (
        f.sqlite.prepare("SELECT COUNT(*) n FROM transfer_events").get() as {
          n: number;
        }
      ).n,
    ).toBe(1);
    const inbox = await json(await webTransfers(f.db, f.b, base));
    expect(inbox.incoming).toHaveLength(1);
    const offer = inbox.incoming[0];
    const pending = () =>
      webTransfers(f.db, f.b, new URL(base + "?waiting=1")).then(json);
    expect((await pending()).incoming).toMatchObject([{ id: offer.id }]);
    const receive = (id: string, counts: object, reason = "Thiếu 1 áo") =>
      webTransfers(f.db, f.b, base, {
        action: "receive",
        id,
        offer_id: offer.id,
        reason,
        counts,
      }).then(json);
    await expect(receive(uid(4), {})).rejects.toMatchObject({ status: 400 });
    await expect(receive(uid(4), { v1: 5 })).rejects.toMatchObject({
      status: 409,
      code: "TRANSFER_EXCESS",
    });
    await expect(receive(uid(4), { v1: 3 }, "Nhận đủ")).rejects.toMatchObject({
      status: 400,
      code: "TRANSFER_SHORT_REASON",
    });
    // Nhận thiếu 1 (3/4): kho quầy nhận chỉ tăng 3, ghi lý do chênh lệch.
    const got = await receive(uid(4), { v1: 3 });
    expect(got.code).toMatch(/^CK-CN02-WEBCN02-/);
    expect((await pending()).incoming).toHaveLength(0);
    expect(quantity(f, "s2")).toBe(3);
    // Gửi lại cùng mã không nhận thêm; mã khác cho phiếu đã nhận bị chặn.
    expect(await receive(uid(4), { v1: 3 })).toMatchObject({ repeated: true });
    await expect(receive(uid(4), { v1: 4 }, "Đủ")).rejects.toMatchObject({
      status: 409,
      code: "TRANSFER_REQUEST_CONFLICT",
    });
    await expect(receive(uid(5), { v1: 3 })).rejects.toMatchObject({
      status: 409,
      code: "DOCUMENT_CHANGED",
    });
    expect(quantity(f, "s2")).toBe(3);
    const after = await json(await webTransfers(f.db, f.a, base));
    expect(after.outgoing[0]).toMatchObject({
      dispatched: 1,
      receipt_reason: "Thiếu 1 áo",
      receiver_name: expect.any(String),
    });
    expect(JSON.parse(after.outgoing[0].received_counts)).toEqual([
      { variant_id: "v1", quantity: 3 },
    ]);
  } finally {
    f.sqlite.close();
  }
});
