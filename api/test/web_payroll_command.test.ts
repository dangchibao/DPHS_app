import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webPayroll, webPayrollCommand } from "../src/web_payroll";
import { payrollPreview } from "../src/payroll";
import { uuidv7 } from "../src/web_ops";

const web = { ...actor, device_kind: "web" as const };
const config = {
  base_salary: 5200000,
  standard_days: 26,
  commission_bps: 100,
  bonus_tiers: [],
};

it("Web cấu hình, chốt, hủy chốt lương; quầy trình duyệt không chặn chốt kỳ", async () => {
  const { db, sqlite } = fixture();
  try {
    sqlite.exec(
      "INSERT INTO employee_store_assignments VALUES('a1','s1','u1','owner',1,'2026-10-01')",
    );
    sqlite.exec("DELETE FROM devices WHERE id='d1'");
    sqlite.exec(
      "INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('d1','s1','W1','Trình duyệt','approved','2026-10-01T00:00:00.000Z','web')",
    );
    // Quầy đã tồn tại từ trước kỳ lương: nó không bao giờ gửi điểm đối soát.
    sqlite.exec(
      `INSERT INTO devices(id,store_id,code,name,status,created_at,kind,installation_hash) VALUES('web-counter-s1','s1','WEB','Quầy trình duyệt','approved','2026-10-01T00:00:00.000Z','native','${"a".repeat(64)}')`,
    );
    await webPayrollCommand(db, web, {
      action: "rule",
      id: uuidv7(),
      employee_id: "u1",
      effective_month: "2026-11",
      previous_id: null,
      config,
    });
    const quote = await payrollPreview(db, actor, "u1", "2026-11");
    expect(quote.devices).toEqual([]);
    const issue = {
      action: "issue",
      id: uuidv7(),
      employee_id: "u1",
      month: "2026-11",
      quote_hash: quote.quote_hash,
      confirm_reconciled: true,
    };
    const first = await webPayrollCommand(db, web, issue);
    expect(await first.json()).toMatchObject({ ok: true, id: issue.id });
    const repeated = await webPayrollCommand(db, web, issue);
    expect(await repeated.json()).toMatchObject({ ok: true, id: issue.id });
    for (const extra of [
      { month: "2026-10" },
      { employee_id: "u2" },
      { action: "void" },
      { confirm_reconciled: false },
      { quote_hash: "changed" },
    ]) {
      await expect(
        webPayrollCommand(db, web, { ...issue, ...extra }),
      ).rejects.toMatchObject({ status: 409, code: "IDEMPOTENCY_CONFLICT" });
    }
    await expect(
      webPayrollCommand(db, { ...web, device_id: "web-two" }, issue),
    ).rejects.toMatchObject({ status: 409, code: "IDEMPOTENCY_CONFLICT" });
    const history = (await (
      await webPayroll(
        db,
        web,
        new URL("https://x.test/web/payroll?employee_id=u1&month=2026-11"),
      )
    ).json()) as { rows: { id: string }[]; rule: { previous_id: string } };
    expect(history.rows).toHaveLength(1);
    expect(history.rule.previous_id).toBeTruthy();
    await expect(
      webPayrollCommand(db, web, { ...issue, id: uuidv7() }),
    ).rejects.toThrow();
    const cancel = {
      action: "void",
      id: uuidv7(),
      run_id: history.rows[0].id,
      reason: "Chấm công sai",
    };
    await webPayrollCommand(db, web, cancel);
    await webPayrollCommand(db, web, cancel);
    await expect(
      webPayrollCommand(db, web, { ...cancel, reason: "Khác" }),
    ).rejects.toMatchObject({ status: 409, code: "IDEMPOTENCY_CONFLICT" });
    expect(
      sqlite.prepare("SELECT COUNT(*) n FROM payroll_voids").get()?.n,
    ).toBe(1);
    await expect(
      webPayrollCommand(
        db,
        { ...web, role: "manager" as const },
        { ...issue, id: uuidv7() },
      ),
    ).rejects.toThrow();
  } finally {
    sqlite.close();
  }
});
