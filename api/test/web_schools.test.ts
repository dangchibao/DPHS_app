import { it, expect } from "vitest";
import { fixture, actor } from "./report_fixtures";
import { webDebts } from "../src/web_debts";
import { webCheckout, webStock } from "../src/web_ops";
import { webSchools } from "../src/web_schools";

const stamp = "2026-11-15T12:00:00.000Z";
const uid = (n: number) =>
  `019c4b00-0000-7000-8000-${String(n).padStart(12, "0")}`;
const base = new URL("https://fixture.test/web/x");
const json = async (r: Response) => (await r.json()) as Record<string, any>;

function setup() {
  const f = fixture();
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
  return { ...f, a };
}

it("Web quản lý trường/lớp/học sinh và bán theo học sinh hoặc cả trường", async () => {
  const f = setup();
  try {
    await webStock(f.db, f.a, base, {
      id: uid(1),
      kind: "receipt",
      reason: "Nhập",
      lines: [{ variant_id: "v1", quantity: 20 }],
    });
    const post = (body: Record<string, unknown>) =>
      webSchools(f.db, f.a, base, body).then(json);
    await post({
      id: uid(2),
      action: "save_school",
      school_id: "sc1",
      name: "Trường Hoa Mai",
      level: "Tiểu học",
      phone: "0900",
    });
    await expect(
      post({
        id: uid(3),
        action: "save_school",
        school_id: "sc2",
        name: "X",
        level: "Đại học",
      }),
    ).rejects.toMatchObject({ status: 400 });
    await post({
      id: uid(4),
      action: "save_class",
      class_id: "cl1",
      school_id: "sc1",
      name: "1A",
      year: "2026–2027",
    });
    await post({
      id: uid(5),
      action: "save_student",
      student_id: "st1",
      class_id: "cl1",
      code: "HS001",
      name: "Bé An",
      parent_name: "Mẹ An",
      phone: "0911",
    });
    // Gửi lại cùng mã giao dịch: không tạo thêm khách/học sinh.
    await expect(
      post({
        id: uid(5),
        action: "save_student",
        student_id: "st1",
        class_id: "cl1",
        code: "HS001",
        name: "Khác",
        parent_name: "Mẹ An",
        phone: "0911",
      }),
    ).rejects.toMatchObject({ status: 409, code: "IDEMPOTENCY_CONFLICT" });
    await post({
      id: uid(5),
      action: "save_student",
      student_id: "st1",
      class_id: "cl1",
      code: "HS001",
      name: "Bé An",
      parent_name: "Mẹ An",
      phone: "0911",
    });
    await expect(
      post({
        id: uid(6),
        action: "save_student",
        student_id: "st2",
        class_id: "cl1",
        code: "HS001",
        name: "Bé Bình",
        parent_name: "Bố Bình",
      }),
    ).rejects.toMatchObject({ status: 409, code: "STUDENT_CODE" });
    const dir = await json(await webSchools(f.db, f.a, base));
    for (const term of ["be an", "me an"]) {
      const filtered = await json(
        await webSchools(
          f.db,
          f.a,
          new URL(base + "?search=" + encodeURIComponent(term) + "&active=1"),
        ),
      );
      expect(filtered.students).toHaveLength(1);
      expect(filtered.has_more).toBe(false);
    }
    expect(
      (await json(await webSchools(f.db, f.a, new URL(base + "?page=2"))))
        .students,
    ).toHaveLength(0);
    const logs = f.sqlite
      .prepare(
        "SELECT action,entity_type,entity_id,changes_json FROM audit_logs WHERE store_id='s1' AND user_id='u1' AND action IN ('SCHOOL_SAVE','CLASS_SAVE','STUDENT_SAVE') ORDER BY rowid",
      )
      .all();
    expect(logs).toMatchObject([
      { action: "SCHOOL_SAVE", entity_type: "school", entity_id: "sc1" },
      { action: "CLASS_SAVE", entity_type: "class", entity_id: "cl1" },
      { action: "STUDENT_SAVE", entity_type: "student", entity_id: "st1" },
    ]);
    expect(JSON.stringify(logs)).not.toMatch(/Bé An|Mẹ An|0911|HS001/);
    expect(dir.schools[0]).toMatchObject({
      name: "Trường Hoa Mai",
      class_count: 1,
    });
    expect(dir.classes[0]).toMatchObject({ student_count: 1 });
    expect(dir.students).toHaveLength(1);
    expect(dir.students[0]).toMatchObject({
      parent_name: "Mẹ An",
      academic_year: "2026–2027",
    });
    // Sửa tên học sinh ngay sau khi tạo vẫn được áp dụng (LWW).
    const updateStudent = {
      id: uid(7),
      action: "save_student",
      base_lww: dir.students[0].lww_key,
      customer_lww: dir.students[0].customer_lww,
      update: true,
      student_id: "st1",
      class_id: "cl1",
      code: "HS001",
      name: "Bé An An",
      parent_name: "Mẹ An",
    };
    await post(updateStudent);
    await expect(
      post({ ...updateStudent, id: uid(72), name: "Ghi đè" }),
    ).rejects.toMatchObject({ code: "STALE_EDIT" });
    const found = await json(
      await webSchools(f.db, f.a, new URL(`${base}?search=An%20An`)),
    );
    expect(found.students[0].name).toBe("Bé An An");
    // Bán theo học sinh: khách là phụ huynh, ghi năm học của lớp.
    const sale = await json(
      await webCheckout(f.db, f.a, {
        id: uid(10),
        items: [{ variant_id: "v1", quantity: 2 }],
        student_id: "st1",
        received: 100000,
      }),
    );
    expect(sale).toMatchObject({ total: 200000, debt: 100000 });
    const doc = f.sqlite
      .prepare(
        "SELECT school_year,metadata_json,customer_id FROM documents WHERE id=?",
      )
      .get(uid(10)) as Record<string, string>;
    expect(doc.school_year).toBe("2026–2027");
    expect(JSON.parse(doc.metadata_json)).toMatchObject({
      student_id: "st1",
      school_id: "sc1",
      class_name: "1A",
    });
    const history = await json(
      await webSchools(f.db, f.a, new URL(`${base}?student_id=st1`)),
    );
    expect(history.rows).toHaveLength(1);
    // Bán tập thể cho trường: công nợ ghi vào khách của trường.
    const group = await json(
      await webCheckout(f.db, f.a, {
        id: uid(11),
        items: [{ variant_id: "v1", quantity: 3 }],
        school_id: "sc1",
        received: 0,
      }),
    );
    expect(group).toMatchObject({ total: 300000, debt: 300000 });
    const after = await json(await webSchools(f.db, f.a, base));
    expect(after.schools[0].debt).toBe(300000);
    // Trường ngừng hoạt động: không bán theo trường nữa.
    await post({
      id: uid(12),
      action: "save_school",
      update: true,
      school_id: "sc1",
      name: "Trường Hoa Mai",
      level: "Tiểu học",
      active: false,
    });
    await expect(
      webCheckout(f.db, f.a, {
        id: uid(13),
        items: [{ variant_id: "v1", quantity: 1 }],
        school_id: "sc1",
      }),
    ).rejects.toMatchObject({ status: 409 });
    // Thu nợ của trường qua công nợ Web.
    const debts = await json(await webDebts(f.db, f.a, base));
    expect(debts.rows.some((r: any) => r.name === "Trường Hoa Mai")).toBe(true);
  } finally {
    f.sqlite.close();
  }
});
