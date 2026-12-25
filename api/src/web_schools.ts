import type { Actor } from "./auth";
import { ApiError, checkPermission, rolePermissions, text } from "./security";
import type { Permission } from "./security";
import type { SyncRecord } from "./sync";
import {
  counterActor,
  id,
  limitedSearch,
  foldName,
  nameContains,
  nameHint,
  pageOffset,
  catalogChange,
  requireWeb,
} from "./web_ops";

const levels = ["Mầm non", "Tiểu học", "THCS", "THPT"];
/** Mỗi học sinh ghi hai bản ghi (phụ huynh và học sinh), một lô tối đa 100. */
const maxImport = 50;

/** Mã khách ổn định từ mã trường/học sinh để gửi lại không tạo khách thứ hai. */
async function derivedId(seed: string): Promise<string> {
  const bytes = new Uint8Array(
    await crypto.subtle.digest("SHA-256", new TextEncoder().encode(seed)),
  );
  bytes[6] = (bytes[6] & 0x0f) | 0x80;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const h = [...bytes.slice(0, 16)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
}

/** Thời điểm cập nhật luôn lớn hơn bản trước để LWW chọn đúng bản mới. Trường
 * và học sinh lưu cùng hồ sơ khách, nên phải lớn hơn bản mới nhất của cả hai. */
function stamp(...previous: unknown[]): string {
  let next = Date.now();
  for (const version of previous) {
    const before = Date.parse(String(version ?? "").split("|")[0]);
    if (Number.isFinite(before) && before >= next) next = before + 1;
  }
  return new Date(next).toISOString();
}

function flag(value: unknown): 0 | 1 {
  return value === false || value === 0 ? 0 : 1;
}

/** Trường, lớp, học sinh: danh bạ, lịch sử mua và chỉnh sửa (quyền danh mục). */
export async function webSchools(
  db: D1Database,
  webActor: Actor,
  url: URL,
  body?: Record<string, unknown>,
): Promise<Response> {
  requireWeb(webActor);
  const actor = await counterActor(db, webActor);
  if (body) return save(db, actor, webActor.device_id, body);
  const viewing: Permission[] = ["catalog", "sell", "reports"];
  const allowed = viewing.some(
    (p) =>
      rolePermissions[actor.role].includes(p) &&
      rolePermissions[actor.issued_role ?? actor.role].includes(p),
  );
  if (!allowed)
    throw new ApiError(403, "Không có quyền xem danh mục học sinh.");
  const studentId = url.searchParams.get("student_id");
  if (studentId) {
    const rows = await db
      .prepare(
        `SELECT d.id,d.code,d.total,d.issued_at,d.kind,
        COALESCE((SELECT SUM(p.amount) FROM payments p WHERE p.document_id=d.id AND p.direction='receive'),0) paid
        FROM documents d WHERE d.store_id=? AND json_extract(d.metadata_json,'$.student_id')=? ORDER BY d.issued_at DESC LIMIT 100`,
      )
      .bind(actor.store_id, studentId)
      .all();
    return Response.json({ rows: rows.results });
  }
  const search = limitedSearch(url),
    classId = url.searchParams.get("class_id") ?? "",
    schoolId = url.searchParams.get("school_id") ?? "";
  const [schools, classes, students] = await db.batch<Record<string, unknown>>([
    db
      .prepare(
        `SELECT s.id,s.name,s.level,s.active,s.customer_id,c.phone,s.lww_key,c.lww_key customer_lww,
        COALESCE((SELECT SUM(r.amount) FROM receivable_ledger r WHERE r.store_id=s.store_id AND r.customer_id=s.customer_id),0) debt,
        (SELECT COUNT(*) FROM school_classes cl WHERE cl.store_id=s.store_id AND cl.school_id=s.id AND cl.active=1) class_count
        FROM schools s JOIN customers c ON c.id=s.customer_id AND c.store_id=s.store_id WHERE s.store_id=? ORDER BY s.active DESC,s.name`,
      )
      .bind(actor.store_id),
    db
      .prepare(
        `SELECT cl.id,cl.school_id,cl.name,cl.academic_year,cl.active,cl.lww_key,s.name school_name,
        (SELECT COUNT(*) FROM students st WHERE st.store_id=cl.store_id AND st.class_id=cl.id AND st.active=1) student_count
        FROM school_classes cl JOIN schools s ON s.id=cl.school_id AND s.store_id=cl.store_id
        WHERE cl.store_id=? ORDER BY cl.academic_year DESC,s.name,cl.name`,
      )
      .bind(actor.store_id),
    db
      .prepare(
        `SELECT st.id,st.class_id,st.student_code,st.name,st.active,st.customer_id,c.name parent_name,c.phone,st.lww_key,c.lww_key customer_lww,
        cl.name class_name,cl.academic_year,s.id school_id,s.name school_name
        FROM students st JOIN school_classes cl ON cl.id=st.class_id AND cl.store_id=st.store_id
        JOIN schools s ON s.id=cl.school_id AND s.store_id=cl.store_id
        JOIN customers c ON c.id=st.customer_id AND c.store_id=st.store_id
        WHERE st.store_id=?1 AND (?2='' OR st.class_id=?2) AND (?3='' OR s.id=?3)
        AND (?4='' OR instr(lower(st.student_code),lower(?4)) OR ${nameContains("st.name", 5, 8)} OR ${nameContains("c.name", 5, 8)} OR instr(lower(c.phone),lower(?4)))
        AND (?7=0 OR (st.active=1 AND cl.active=1 AND s.active=1))
        ORDER BY s.name,cl.name,st.name,st.id LIMIT 201 OFFSET ?6`,
      )
      .bind(
        actor.store_id,
        classId,
        schoolId,
        search,
        foldName(search),
        pageOffset(url, 200),
        url.searchParams.get("active") === "1" ? 1 : 0,
        nameHint(search),
      ),
  ]);
  return Response.json({
    schools: schools.results,
    classes: classes.results,
    students: students.results.slice(0, 200),
    has_more: students.results.length > 200,
  });
}

function firstStudent(body: Record<string, unknown>): Record<string, unknown> {
  const list = body.students;
  if (
    !Array.isArray(list) ||
    list.length < 1 ||
    list.length > maxImport ||
    list.some((s) => !s || typeof s !== "object")
  )
    throw new ApiError(400, `Mỗi lần nhập từ 1 đến ${maxImport} học sinh.`);
  return list[0];
}

/** Thêm nhiều học sinh vào một lớp trong một lần lưu: ghi đủ hoặc không ghi. */
async function importStudents(
  db: D1Database,
  actor: Actor,
  body: Record<string, unknown>,
  version: (now: string) => string,
): Promise<SyncRecord[]> {
  const classId = id(body.class_id, "Lớp"),
    codes = new Set<string>(),
    ids = new Set<string>();
  const students = (body.students as Record<string, unknown>[]).map((s) => {
    const student = {
      id: id(s.student_id, "Học sinh"),
      code: text(s.code, "Mã học sinh", 60),
      name: text(s.name, "Họ tên học sinh", 160),
      parent: text(s.parent_name, "Tên phụ huynh", 160),
      phone: String(s.phone ?? "")
        .trim()
        .slice(0, 40),
    };
    if (codes.has(student.code))
      throw new ApiError(
        409,
        `Mã học sinh ${student.code} bị lặp trong danh sách.`,
        "STUDENT_CODE",
      );
    codes.add(student.code);
    ids.add(student.id);
    return student;
  });
  if (ids.size !== students.length)
    throw new ApiError(400, "Mã giao dịch của học sinh bị lặp.");
  const [klass, taken] = await db.batch<Record<string, unknown>>([
    db
      .prepare(
        "SELECT cl.id FROM school_classes cl JOIN schools s ON s.id=cl.school_id AND s.store_id=cl.store_id WHERE cl.store_id=? AND cl.id=? AND cl.active=1 AND s.active=1",
      )
      .bind(actor.store_id, classId),
    db
      .prepare(
        "SELECT student_code FROM students WHERE store_id=?1 AND (student_code IN (SELECT value FROM json_each(?2)) OR id IN (SELECT value FROM json_each(?3))) ORDER BY student_code",
      )
      .bind(
        actor.store_id,
        JSON.stringify([...codes]),
        JSON.stringify([...ids]),
      ),
  ]);
  if (!klass.results[0])
    throw new ApiError(409, "Lớp không hoạt động hoặc thuộc cửa hàng khác.");
  if (taken.results.length)
    throw new ApiError(
      409,
      `Mã học sinh đã được dùng: ${taken.results
        .slice(0, 5)
        .map((r) => r.student_code)
        .join(", ")}${taken.results.length > 5 ? "…" : ""}.`,
      "STUDENT_CODE",
    );
  const now = stamp();
  const records: SyncRecord[] = [];
  for (const s of students) {
    const customerId = await derivedId(`student-customer:${s.id}`);
    records.push(
      {
        table: "customers",
        row: {
          id: customerId,
          store_id: actor.store_id,
          name: s.parent,
          phone: s.phone,
          kind: "parent",
          updated_at: now,
          lww_key: version(now),
        },
      },
      {
        table: "students",
        row: {
          id: s.id,
          store_id: actor.store_id,
          class_id: classId,
          student_code: s.code,
          name: s.name,
          customer_id: customerId,
          active: 1,
          updated_at: now,
          lww_key: version(now),
        },
      },
    );
  }
  return records;
}

async function save(
  db: D1Database,
  actor: Actor,
  browserId: string,
  body: Record<string, unknown>,
): Promise<Response> {
  checkPermission(actor.role, "catalog", actor.issued_role);
  const action = body.action;
  const change =
    action === "save_school"
      ? await catalogChange(
          db,
          actor,
          browserId,
          "schools",
          id(body.school_id, "Trường"),
          body,
        )
      : action === "save_class"
        ? await catalogChange(
            db,
            actor,
            browserId,
            "school_classes",
            id(body.class_id, "Lớp"),
            body,
          )
        : action === "save_student"
          ? await catalogChange(
              db,
              actor,
              browserId,
              "students",
              id(body.student_id, "Học sinh"),
              body,
            )
          : action === "import_students"
            ? await catalogChange(
                db,
                actor,
                browserId,
                "students",
                id(firstStudent(body).student_id, "Học sinh"),
                body,
              )
            : null;
  if (!change) throw new ApiError(400, "Thao tác danh bạ trường không hợp lệ.");
  if (change.previous) return change.previous;
  const records: SyncRecord[] = [];
  if (action === "save_school") {
    const schoolId = id(body.school_id, "Trường"),
      name = text(body.name, "Tên trường", 160),
      level = String(body.level);
    if (!levels.includes(level))
      throw new ApiError(400, "Cấp học không hợp lệ.");
    const phone = String(body.phone ?? "")
      .trim()
      .slice(0, 40);
    const existing = await db
      .prepare(
        "SELECT s.customer_id,s.lww_key,c.lww_key customer_lww FROM schools s LEFT JOIN customers c ON c.store_id=s.store_id AND c.id=s.customer_id WHERE s.store_id=? AND s.id=?",
      )
      .bind(actor.store_id, schoolId)
      .first<{ customer_id: string; lww_key: string; customer_lww: string }>();
    if (body.update === true && !existing)
      throw new ApiError(404, "Không tìm thấy trường.");
    const customerId =
      existing?.customer_id ?? (await derivedId(`school-customer:${schoolId}`));
    const now = stamp(existing?.lww_key, existing?.customer_lww);
    records.push(
      {
        table: "customers",
        row: {
          id: customerId,
          store_id: actor.store_id,
          name,
          phone,
          kind: "school",
          updated_at: now,
          lww_key: change.version(now),
        },
      },
      {
        table: "schools",
        row: {
          id: schoolId,
          store_id: actor.store_id,
          name,
          level,
          customer_id: customerId,
          active: flag(body.active),
          updated_at: now,
          lww_key: change.version(now),
        },
      },
    );
  } else if (action === "save_class") {
    const classId = id(body.class_id, "Lớp"),
      schoolId = id(body.school_id, "Trường"),
      name = text(body.name, "Tên lớp", 100),
      year = text(body.year, "Niên khóa", 40);
    const school = await db
      .prepare("SELECT id FROM schools WHERE store_id=? AND id=? AND active=1")
      .bind(actor.store_id, schoolId)
      .first();
    if (!school)
      throw new ApiError(
        409,
        "Trường không hoạt động hoặc thuộc cửa hàng khác.",
      );
    const existing = await db
      .prepare("SELECT lww_key FROM school_classes WHERE store_id=? AND id=?")
      .bind(actor.store_id, classId)
      .first<{ lww_key: string }>();
    if (body.update === true && !existing)
      throw new ApiError(404, "Không tìm thấy lớp.");
    const now = stamp(existing?.lww_key);
    records.push({
      table: "school_classes",
      row: {
        id: classId,
        store_id: actor.store_id,
        school_id: schoolId,
        name,
        academic_year: year,
        active: flag(body.active),
        updated_at: now,
        lww_key: change.version(now),
      },
    });
  } else if (action === "save_student") {
    const studentId = id(body.student_id, "Học sinh"),
      classId = id(body.class_id, "Lớp"),
      code = text(body.code, "Mã học sinh", 60),
      name = text(body.name, "Họ tên học sinh", 160),
      parent = text(body.parent_name, "Tên phụ huynh", 160),
      phone = String(body.phone ?? "")
        .trim()
        .slice(0, 40);
    const klass = await db
      .prepare(
        "SELECT cl.id FROM school_classes cl JOIN schools s ON s.id=cl.school_id AND s.store_id=cl.store_id WHERE cl.store_id=? AND cl.id=? AND cl.active=1 AND s.active=1",
      )
      .bind(actor.store_id, classId)
      .first();
    if (!klass)
      throw new ApiError(409, "Lớp không hoạt động hoặc thuộc cửa hàng khác.");
    const dup = await db
      .prepare("SELECT id FROM students WHERE store_id=? AND student_code=?")
      .bind(actor.store_id, code)
      .first<{ id: string }>();
    if (dup && dup.id !== studentId)
      throw new ApiError(409, "Mã học sinh đã được dùng.", "STUDENT_CODE");
    const existing = await db
      .prepare(
        "SELECT s.customer_id,s.lww_key,c.lww_key customer_lww FROM students s LEFT JOIN customers c ON c.store_id=s.store_id AND c.id=s.customer_id WHERE s.store_id=? AND s.id=?",
      )
      .bind(actor.store_id, studentId)
      .first<{ customer_id: string; lww_key: string; customer_lww: string }>();
    if (body.update === true && !existing)
      throw new ApiError(404, "Không tìm thấy học sinh.");
    const customerId =
      existing?.customer_id ??
      (await derivedId(`student-customer:${studentId}`));
    const now = stamp(existing?.lww_key, existing?.customer_lww);
    records.push(
      {
        table: "customers",
        row: {
          id: customerId,
          store_id: actor.store_id,
          name: parent,
          phone,
          kind: "parent",
          updated_at: now,
          lww_key: change.version(now),
        },
      },
      {
        table: "students",
        row: {
          id: studentId,
          store_id: actor.store_id,
          class_id: classId,
          student_code: code,
          name,
          customer_id: customerId,
          active: flag(body.active),
          updated_at: now,
          lww_key: change.version(now),
        },
      },
    );
  } else if (action === "import_students") {
    records.push(...(await importStudents(db, actor, body, change.version)));
  } else {
    throw new ApiError(400, "Thao tác danh bạ trường không hợp lệ.");
  }
  return change.save(records);
}
