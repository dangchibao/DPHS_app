import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webBackup } from "../src/web_backup";

const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/backup");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

it("Web sao lưu: xem tình trạng, tải Excel có ghi nhật ký, gửi lại không ghi trùng, chặn vai trò thấp", async () => {
  const f = fixture();
  try {
    f.sqlite.exec(
      `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('web','s1','W1','Web','approved','2026-11-15','web');`,
    );
    const owner = {
      ...actor,
      device_id: "web",
      device_kind: "web" as const,
      session_kind: "interactive" as const,
    };
    const health = await json(await webBackup(f.db, owner, base));
    expect(health.counts).toHaveProperty("documents");
    expect(health.datasets.map((d: any) => d.key)).toContain("invoices");

    const pull = (n: number, dataset: string) =>
      webBackup(f.db, owner, base, { id: uid(n), dataset }).then(json);
    const first = await pull(1, "customers");
    expect(first.dataset).toBe("customers");
    expect(Array.isArray(first.rows)).toBe(true);
    for (const [i, key] of ["products", "invoices", "lines", "stock"].entries())
      expect((await pull(10 + i, key)).dataset).toBe(key);
    await pull(1, "customers"); // gửi lại cùng mã
    const audits = f.sqlite
      .prepare(
        "SELECT COUNT(*) n FROM audit_logs WHERE action='DATA_EXPORT_REQUEST' AND entity_id=?",
      )
      .get(uid(1)) as { n: number };
    expect(audits.n).toBe(1);
    await expect(pull(1, "products")).rejects.toMatchObject({ status: 409 });
    await expect(pull(2, "secrets")).rejects.toMatchObject({ status: 400 });
    await expect(pull(3, "constructor")).rejects.toMatchObject({ status: 400 });
    const count = Number(
      f.sqlite
        .prepare("SELECT COUNT(*) n FROM customers WHERE store_id='s1'")
        .get()?.n,
    );
    f.sqlite
      .prepare(
        `WITH RECURSIVE q(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM q WHERE n<?)
        INSERT INTO customers(id,name,phone,store_id,updated_at) SELECT 'qa'||n,'Khách '||n,'090'||n,'s1','2026-12-25' FROM q`,
      )
      .run(20000 - count);
    const full = await pull(4, "customers");
    expect(full.rows).toHaveLength(20000);
    expect(full.truncated).toBe(false);
    f.sqlite.exec(
      "INSERT INTO customers(id,name,phone,store_id,updated_at) VALUES('qa-last','Cuối','099999','s1','2026-12-25')",
    );
    const extra = await pull(5, "customers");
    expect(extra.rows).toHaveLength(20000);
    expect(extra.truncated).toBe(true);
    await expect(
      webBackup(
        f.db,
        { ...owner, role: "cashier", issued_role: "cashier" },
        base,
      ),
    ).rejects.toMatchObject({ status: 403 });
  } finally {
    f.sqlite.close();
  }
});
