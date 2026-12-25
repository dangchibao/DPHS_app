// Dữ liệu QA trên máy này (không phải cloud): xem bản dữ liệu hoặc lưu một bản
// trước khi nâng cấp. Chỉ đọc nguồn nên dùng được trong lúc API QA đang chạy.
//   node scripts/qa-local-db.mjs version <thư mục dữ liệu>
//   node scripts/qa-local-db.mjs backup <thư mục dữ liệu> <thư mục mới>
import { existsSync, mkdirSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { DatabaseSync, backup } from "node:sqlite";

const [action, persist, target] = process.argv.slice(2);
const folder = join(persist ?? "", "v3", "d1", "miniflare-D1DatabaseObject");
const files = existsSync(folder)
  ? readdirSync(folder).filter(
      (name) => name.endsWith(".sqlite") && name !== "metadata.sqlite",
    )
  : [];
if (files.length !== 1)
  throw new Error("Không tìm thấy đúng một database QA trong thư mục.");

const schema = (db) =>
  db.prepare("SELECT MAX(version) AS version FROM schema_metadata").get()
    .version;
const source = new DatabaseSync(join(folder, files[0]), { readOnly: true });
try {
  if (action === "version") {
    console.log(schema(source));
  } else if (action === "backup" && target) {
    if (existsSync(target)) throw new Error("Thư mục lưu đã tồn tại.");
    mkdirSync(target, { recursive: true });
    const file = join(target, files[0]);
    await backup(source, file);
    const saved = new DatabaseSync(file, { readOnly: true });
    try {
      const check = saved.prepare("PRAGMA integrity_check").get();
      if (
        check.integrity_check !== "ok" ||
        saved.prepare("PRAGMA foreign_key_check").get() ||
        schema(saved) !== schema(source)
      )
        throw new Error("Bản lưu không đạt kiểm tra.");
    } finally {
      saved.close();
    }
    console.log(file);
  } else {
    throw new Error("Dùng: version <thư mục> hoặc backup <thư mục> <nơi lưu>.");
  }
} finally {
  source.close();
}
