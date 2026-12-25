import { it, expect } from "vitest";
import { Miniflare, convertV4MiniflareOptions } from "miniflare";
import { testDatabase } from "../test/database";
import { actor } from "../test/report_fixtures";
import { webCustomers, webSellProducts, webStock } from "../src/web_ops";

// Chỉ dùng D1 cục bộ tạm, không đọc tệp cấu hình hay tài khoản cửa hàng.
it("Tìm kiếm D1 trên 20.000 khách và 20.000 biến thể", async () => {
  const mf = new Miniflare(
    convertV4MiniflareOptions({
      cf: false,
      modules: true,
      script: "export default {fetch(){return new Response()}}",
      d1Databases: ["DB"],
    }),
  );
  const { sqlite } = testDatabase();
  try {
    const db = (await mf.getD1Database("DB")) as unknown as D1Database;
    const schema = sqlite
      .prepare(
        `SELECT sql FROM sqlite_schema WHERE type IN ('table','index','view') AND name NOT LIKE 'sqlite_%' AND sql IS NOT NULL ORDER BY type DESC,rowid`,
      )
      .all();
    for (const row of schema) await db.prepare(String(row.sql)).run();
    const numbers = `WITH RECURSIVE items(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM items WHERE n<20000)`;
    await db
      .prepare("INSERT INTO stores VALUES('s1','NT-CN01','QA',1,'2026-12-25')")
      .run();
    await db
      .prepare(
        `${numbers} INSERT INTO products(id,name,category,gender,school_level,school_year,updated_at)
   SELECT 'p'||n,CASE WHEN n=20000 THEN 'Khăn quàng đỏ' ELSE 'Áo đồng phục học sinh nam '||n END,'Áo','Unisex','Tiểu học','2026-2027','2026-12-25' FROM items`,
      )
      .run();
    await db
      .prepare(
        `${numbers} INSERT INTO product_variants(id,product_id,sku,barcode,size,color,unit,cost,price,updated_at)
   SELECT 'v'||n,'p'||n,'SP-'||n,'978'||n,'M','Trắng','cái',10000,20000,'2026-12-25' FROM items`,
      )
      .run();
    await db
      .prepare(
        `${numbers} INSERT INTO customers(id,name,phone,store_id,updated_at)
   SELECT 'c'||n,CASE WHEN n=20000 THEN 'Đặng Thị Ánh' ELSE 'Nguyễn Thị Hương '||n END,'0900'||n,'s1','2026-12-25' FROM items`,
      )
      .run();
    const user = {
      ...actor,
      device_kind: "web" as const,
      session_kind: "interactive" as const,
    };
    for (const [fn, term, expected] of [
      [webSellProducts, "97820000", "v20000"],
      [webStock, "khan quang do", "v20000"],
      [webCustomers, "dang thi anh", "c20000"],
      [webCustomers, "090020000", "c20000"],
      [webSellProducts, "ao dong phuc", "v1"],
      [webCustomers, "ặ".repeat(100), null],
    ] as const) {
      const start = performance.now();
      const url = new URL("https://fixture.test/");
      url.searchParams.set("search", term);
      if (term === "97820000") url.searchParams.set("scan", "1");
      const result = await fn(db, user, url);
      const { rows, has_more } = (await result.json()) as {
        rows: { id: string }[];
        has_more: boolean;
      };
      console.log(
        fn.name,
        term.slice(0, 18),
        Math.round(performance.now() - start),
        "ms",
        rows.length,
        "rows",
      );
      expect(rows[0]?.id ?? null).toBe(expected);
      expect(has_more).toBe(term === "ao dong phuc");
      if (term === "ao dong phuc") {
        url.searchParams.set("page", "334");
        const end = (await (await fn(db, user, url)).json()) as {
          rows: { id: string }[];
          has_more: boolean;
        };
        const expectedIds = Array.from(
          { length: 19999 },
          (_, i) => `v${i + 1}`,
        ).sort();
        expect(end.rows.map((row) => row.id)).toEqual(
          expectedIds.slice(333 * 60),
        );
        expect(end.has_more).toBe(false);
      }
    }
  } finally {
    sqlite.close();
    await mf.dispose();
  }
});
