import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webSizes } from "../src/web_sizes";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

it("Web bảng size: tạo, sửa lấy bản mới, chặn số đo sai, gửi lại không lặp", async () => {
  const f = fixture();
  try {
    f.sqlite.exec(
      `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');
      INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'${stamp}');`,
    );
    const a = {
      ...actor,
      device_id: "web",
      device_kind: "web" as const,
      session_kind: "interactive" as const,
    };
    const bands = (max: number) => [
      {
        size: "S",
        height_min: 1000,
        height_max: 1200,
        weight_min: 20000,
        weight_max: max,
      },
      {
        size: "M",
        height_min: 1201,
        height_max: 1400,
        weight_min: 30001,
        weight_max: 45000,
      },
    ];
    const save = (n: number, extra: Record<string, unknown>) =>
      webSizes(f.db, a, base, {
        id: uid(n),
        rule_id: "sz1",
        name: "Đồng phục tiểu học",
        product_id: "p1",
        bands: bands(30000),
        ...extra,
      }).then(json);
    await save(1, {});
    await save(1, {}); // gửi lại cùng mã
    await expect(save(1, { name: "Đổi nội dung" })).rejects.toMatchObject({
      status: 409,
      code: "IDEMPOTENCY_CONFLICT",
    });
    const first = (await json(await webSizes(f.db, a, base))).rows[0];
    // Thiếu hoặc sai phiên bản đang xem thì bị chặn, không ghi đè âm thầm.
    await expect(
      save(7, { update: true, bands: bands(31000) }),
    ).rejects.toMatchObject({ status: 409, code: "STALE_VERSION" });
    await save(2, {
      update: true,
      base_version: first.updated_at,
      bands: bands(31000),
      name: "Bản sửa",
    });
    await expect(save(1, {})).rejects.toMatchObject({
      status: 409,
      code: "IDEMPOTENCY_CONFLICT",
    });
    const retry = await save(2, {
      update: true,
      base_version: first.updated_at,
      bands: bands(31000),
      name: "Bản sửa",
    });
    expect(retry).toMatchObject({
      ok: true,
      request_id: uid(2),
      id: "sz1",
      repeated: true,
    });
    // Người thứ hai còn giữ phiên bản cũ thì phải tải lại.
    await expect(
      save(8, { update: true, base_version: first.updated_at }),
    ).rejects.toMatchObject({ status: 409, code: "STALE_VERSION" });
    const list = await json(await webSizes(f.db, a, base));
    expect(list.rows).toHaveLength(1);
    expect(list.rows[0]).toMatchObject({
      id: "sz1",
      name: "Bản sửa",
      product_name: "Áo",
    });
    expect(list.rows[0].bands[0].weight_max).toBe(31000);
    await expect(
      save(3, { bands: [{ ...bands(30000)[0], height_min: 1500 }] }),
    ).rejects.toMatchObject({ status: 400 });
    await expect(save(4, { bands: [] })).rejects.toMatchObject({ status: 400 });
    await expect(
      save(5, { rule_id: "none", update: true }),
    ).rejects.toMatchObject({ status: 404 });
    await expect(save(6, { product_id: "nope" })).rejects.toMatchObject({
      status: 409,
    });
  } finally {
    f.sqlite.close();
  }
});
