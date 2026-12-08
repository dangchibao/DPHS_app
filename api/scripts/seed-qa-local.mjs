// Môi trường chạy thử Web PWA TRÊN MÁY LOCAL với dữ liệu mẫu bịa, không dữ liệu thật.
// Hai bước (do scripts/qa-web.ps1 điều phối):
//   node scripts/seed-qa-local.mjs sql  <thư mục QA>   → tạo tài khoản + tệp SQL nền
//   node scripts/seed-qa-local.mjs http <thư mục QA>   → nạp hàng hóa/bán hàng mẫu qua API local
// Mật khẩu QA sinh ngẫu nhiên lúc chạy, chỉ ghi vào thư mục QA (đã gitignore).
import { randomBytes, pbkdf2Sync, createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { deflateSync, crc32 } from "node:zlib";

const [mode, dirArg] = process.argv.slice(2);
if (!["sql", "http"].includes(mode) || !dirArg)
  throw new Error("Cách dùng: seed-qa-local.mjs <sql|http> <thư mục QA>");
const dir = resolve(dirArg);
const accountsFile = join(dir, "accounts.json");
const API = process.env.QA_API_ORIGIN ?? "http://localhost:8787";
const WEB = process.env.QA_WEB_ORIGIN ?? "http://localhost:8080";

const STORES = [
  { id: "qa-store-1", code: "NT-QA01", name: "Ngọc Thanh · Cửa hàng QA 1" },
  { id: "qa-store-2", code: "NT-QA02", name: "Ngọc Thanh · Cửa hàng QA 2" },
];
// Mỗi cửa hàng: 1 trình duyệt nạp dữ liệu (không dùng cho người), 2 trình duyệt cho người thử.
const DEVICES = [
  ["qa-seed-1", "qa-store-1", "QASEED1", "Nạp dữ liệu mẫu CH1"],
  ["qa-seed-2", "qa-store-2", "QASEED2", "Nạp dữ liệu mẫu CH2"],
  ["qa-web-1a", "qa-store-1", "QAW1A", "Trình duyệt thử CH1 (A)"],
  ["qa-web-1b", "qa-store-1", "QAW1B", "Trình duyệt thử CH1 (B)"],
  ["qa-web-2a", "qa-store-2", "QAW2A", "Trình duyệt thử CH2 (A)"],
  ["qa-web-2b", "qa-store-2", "QAW2B", "Trình duyệt thử CH2 (B)"],
];
const USERS = [
  [
    "qa-owner",
    "Chủ QA",
    [
      ["qa-store-1", "owner"],
      ["qa-store-2", "owner"],
    ],
  ],
  ["qa-manager", "Quản lý QA", [["qa-store-1", "manager"]]],
  ["qa-cashier", "Thu ngân QA", [["qa-store-1", "cashier"]]],
  ["qa-kho", "Thủ kho QA", [["qa-store-1", "warehouse"]]],
  ["qa-ketoan", "Kế toán QA", [["qa-store-1", "accountant"]]],
  ["qa-cashier2", "Thu ngân QA 2", [["qa-store-2", "cashier"]]],
];

const sha256 = (s) => createHash("sha256").update(s).digest("hex");
const proofOf = (password, salt) =>
  pbkdf2Sync(password, salt, 600000, 32, "sha256").toString("hex");
const q = (s) => `'${String(s).replaceAll("'", "''")}'`;
function password() {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";
  let out = "";
  for (const b of randomBytes(16)) out += alphabet[b % alphabet.length];
  return out;
}
function uuid7() {
  const bytes = randomBytes(16);
  bytes.writeUIntBE(Date.now(), 0, 6);
  bytes[6] = (bytes[6] & 15) | 112;
  bytes[8] = (bytes[8] & 63) | 128;
  const h = bytes.toString("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
}

if (mode === "sql") {
  mkdirSync(dir, { recursive: true });
  const now = new Date().toISOString();
  const lines = [];
  for (const s of STORES)
    lines.push(
      `INSERT INTO stores VALUES(${q(s.id)},${q(s.code)},${q(s.name)},1,${q(now)});`,
    );
  for (const [id, store, code, name] of DEVICES)
    lines.push(
      `INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES(${q(id)},${q(store)},${q(code)},${q(name)},'approved',${q(now)},'web');`,
    );
  const accounts = [];
  for (const [username, display, stores] of USERS) {
    const pw = password(),
      salt = randomBytes(32).toString("hex"),
      hash = `client-v1:${sha256(`ngoc-thanh:credential:v1:${salt}:${proofOf(pw, salt)}`)}`;
    lines.push(
      `INSERT INTO users VALUES(${q(username)},${q(username)},${q(display)},${q(hash)},${q(salt)},1,0,${q(now)});`,
    );
    for (const [store, role] of stores)
      lines.push(
        `INSERT INTO employee_store_assignments VALUES(${q(`${username}:${store}`)},${q(store)},${q(username)},${q(role)},1,${q(now)});`,
      );
    accounts.push({ username, password: pw, name: display, stores });
  }
  writeFileSync(join(dir, "base.sql"), lines.join("\n") + "\n");
  writeFileSync(
    accountsFile,
    JSON.stringify(
      {
        api: API,
        web: WEB,
        stores: STORES,
        devices: DEVICES.map(([id, store, code, name]) => ({
          id,
          store,
          code,
          name,
        })),
        accounts,
      },
      null,
      2,
    ),
  );
  const text = [
    "TÀI KHOẢN QA — Web PWA chạy thử trên máy này (dữ liệu mẫu bịa, không phải dữ liệu thật)",
    "Không đưa tệp này lên Git, chat hay email. Chạy lại scripts/qa-web.ps1 -Reset để tạo mật khẩu mới.",
    "",
    `Địa chỉ Web: ${WEB}`,
    "",
    "Lần đầu mở trình duyệt: bấm 'Cài đặt kết nối' trên màn đăng nhập, điền Mã cửa hàng + Mã trình duyệt (bảng dưới), bấm Xong, rồi đăng nhập.",
    "Mỗi 'Mã trình duyệt' chỉ gắn với MỘT trình duyệt đầu tiên dùng nó (bảo mật). Cần thêm trình duyệt khác thì dùng mã còn lại (A/B).",
    "",
    "Cửa hàng 1: Mã cửa hàng = qa-store-1 | Mã trình duyệt = qa-web-1a hoặc qa-web-1b",
    "Cửa hàng 2: Mã cửa hàng = qa-store-2 | Mã trình duyệt = qa-web-2a hoặc qa-web-2b",
    "",
    ...accounts.map(
      (a) =>
        `${a.username.padEnd(12)} | mật khẩu: ${a.password} | ${a.name} | ${a.stores.map(([s, r]) => `${s}:${r}`).join(", ")}`,
    ),
    "",
  ].join("\n");
  writeFileSync(join(dir, "TAI-KHOAN-QA.txt"), text);
  console.log(
    `Đã tạo ${join(dir, "base.sql")} và tài khoản QA (mật khẩu chỉ nằm trong ${dir}).`,
  );
  process.exit(0);
}

// ----------------------------------------------------------------- http
for (const origin of [API]) {
  const host = new URL(origin).hostname;
  if (!["localhost", "127.0.0.1"].includes(host))
    throw new Error(
      "Chỉ nạp dữ liệu mẫu vào API local, không vào cloud/production.",
    );
}
const info = JSON.parse(readFileSync(accountsFile, "utf8"));
const owner = info.accounts.find((a) => a.username === "qa-owner");

async function call(method, path, body, token) {
  const r = await fetch(API + path, {
    method,
    headers: {
      "Content-Type": "application/json",
      "X-Client-Schema": "30",
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  const data = await r.json().catch(() => ({}));
  if (!r.ok)
    throw new Error(
      `${method} ${path} → ${r.status} ${data.code ?? ""} ${data.error ?? data.message ?? ""}`,
    );
  return data;
}
async function login(store, device) {
  const { salt } = await call("POST", "/auth/challenge", {
    username: owner.username,
  });
  const r = await call("POST", "/auth/web/login", {
    username: owner.username,
    credential: proofOf(owner.password, salt),
    store_id: store,
    device_id: device,
    installation_id: `qa-seed-installation-${device}`,
  });
  return r.token;
}
const t1 = await login("qa-store-1", "qa-seed-1");
const t2 = await login("qa-store-2", "qa-seed-2");
const get = (path, token = t1) => call("GET", path, undefined, token);
const post = (path, body, token = t1) => call("POST", path, body, token);

// --- danh mục: sản phẩm mẫu đồng phục học sinh
const stamp = new Date().toISOString();
const SIZES_TOP = ["S", "M", "L", "XL"];
const SIZES_KID = ["6", "8", "10", "12", "14"];
const PRODUCTS = [
  [
    "Áo sơ mi trắng học sinh nam",
    "Áo",
    "Nam",
    "THCS",
    SIZES_TOP,
    "Trắng",
    125000,
    72000,
    "AS-NAM",
  ],
  [
    "Áo sơ mi trắng học sinh nữ",
    "Áo",
    "Nữ",
    "THCS",
    SIZES_TOP,
    "Trắng",
    125000,
    72000,
    "AS-NU",
  ],
  [
    "Quần tây xanh học sinh nam",
    "Quần",
    "Nam",
    "THPT",
    SIZES_TOP,
    "Xanh đen",
    185000,
    110000,
    "QT-NAM",
  ],
  [
    "Váy xếp ly học sinh nữ",
    "Váy",
    "Nữ",
    "THCS",
    SIZES_TOP,
    "Xanh caro",
    165000,
    95000,
    "VAY-NU",
  ],
  [
    "Áo thun thể dục Tiểu học",
    "Áo",
    "Unisex",
    "Tiểu học",
    SIZES_KID,
    "Trắng viền xanh",
    85000,
    45000,
    "TD-TH",
  ],
  [
    "Khăn quàng đỏ",
    "Phụ kiện",
    "Unisex",
    "Tiểu học",
    ["FS"],
    "Đỏ",
    25000,
    12000,
    "KQ-DO",
  ],
];
const variants = [];
let barcode = 8930000000100;
for (const [
  name,
  category,
  gender,
  level,
  sizes,
  color,
  price,
  cost,
  prefix,
] of PRODUCTS) {
  const productId = `qa-p-${prefix.toLowerCase()}`;
  for (const size of sizes) {
    const variantId = `${productId}-${size.toLowerCase()}`;
    const key = (id) => `${stamp}|qa-seed-1|${id}`;
    await post("/web/catalog", {
      id: uuid7(),
      reason: "Nạp dữ liệu mẫu QA",
      records: [
        {
          table: "products",
          row: {
            id: productId,
            name,
            category,
            gender,
            school_level: level,
            school_year: "2026-2027",
            image_path: null,
            active: 1,
            updated_at: stamp,
            version: 1,
            lww_key: key(productId),
          },
        },
        {
          table: "product_variants",
          row: {
            id: variantId,
            product_id: productId,
            sku: `${prefix}-${size}`,
            size,
            color,
            unit: "cái",
            barcode: String(barcode++),
            cost,
            price,
            active: 1,
            updated_at: stamp,
            version: 1,
            lww_key: key(variantId),
          },
        },
      ],
    });
    variants.push({ id: variantId, name, size, price });
  }
}
console.log(
  `Danh mục: ${PRODUCTS.length} sản phẩm, ${variants.length} biến thể.`,
);

// --- nhập kho: CH1 nhiều, CH2 ít (để thử chuyển kho)
await post("/web/stock", {
  id: uuid7(),
  kind: "receipt",
  reason: "Nhập đầu kỳ mẫu QA",
  lines: variants.map((v) => ({ variant_id: v.id, quantity: 30 })),
});
await post(
  "/web/stock",
  {
    id: uuid7(),
    kind: "receipt",
    reason: "Nhập đầu kỳ mẫu QA",
    lines: variants.map((v) => ({ variant_id: v.id, quantity: 8 })),
  },
  t2,
);
// Một mặt hàng sắp hết để thử cảnh báo tồn thấp.
await post("/web/stock", {
  id: uuid7(),
  kind: "adjustment",
  reason: "Kiểm kê: hao hụt mẫu",
  lines: [{ variant_id: "qa-p-qt-nam-xl", quantity: -27 }],
});
console.log("Nhập kho mẫu xong.");

// --- khách hàng
const customers = [];
for (const [name, phone] of [
  ["Nguyễn Thị Hoa (phụ huynh)", "0900000001"],
  ["Trần Văn Nam (phụ huynh)", "0900000002"],
  ["Lê Thị Mai (phụ huynh)", "0900000003"],
])
  customers.push((await post("/web/customers", { name, phone })).id);

// --- bán hàng mẫu: tiền mặt, chuyển khoản, nợ một phần
const v = (id) => variants.find((x) => x.id === id).price;
const sale = (items, extra = {}) =>
  post("/web/sell/checkout", { id: uuid7(), items, ...extra });
const total = (items) =>
  items.reduce((n, i) => n + v(i.variant_id) * i.quantity, 0);
const s1 = [
  { variant_id: "qa-p-as-nam-m", quantity: 2 },
  { variant_id: "qa-p-qt-nam-m", quantity: 1 },
];
const sale1 = await sale(s1, {
  received: total(s1),
  method: "cash",
  customer_id: customers[0],
});
const s2 = [
  { variant_id: "qa-p-vay-nu-s", quantity: 1 },
  { variant_id: "qa-p-as-nu-s", quantity: 1 },
];
await sale(s2, {
  received: total(s2),
  method: "bank",
  customer_id: customers[1],
});
const s3 = [
  { variant_id: "qa-p-td-th-8", quantity: 3 },
  { variant_id: "qa-p-kq-do-fs", quantity: 3 },
];
await sale(s3, { received: 100000, method: "cash", customer_id: customers[2] });
console.log("Hóa đơn mẫu: tiền mặt, chuyển khoản, còn nợ.");

// --- đổi trả mẫu: khách trả 1 áo từ hóa đơn đầu
const detail = await get(
  `/web/returns?id=${encodeURIComponent(sale1.document_id)}`,
);
const line = detail.lines.find((l) => l.variant_id === "qa-p-as-nam-m");
await post("/web/returns", {
  id: uuid7(),
  original_id: sale1.document_id,
  items: [{ line_id: line.id, quantity: 1 }],
  reason: "Khách đổi ý (mẫu QA)",
  received: 0,
  method: "cash",
});
console.log("Đổi trả mẫu xong.");

// --- bảng size theo chiều cao (mm) / cân nặng (gram)
await post("/web/sizes", {
  id: uuid7(),
  rule_id: "qa-size-ao-nam",
  name: "Áo sơ mi nam THCS (mẫu)",
  product_id: "qa-p-as-nam",
  bands: [
    ["S", 1400, 1500, 35000, 42000],
    ["M", 1501, 1600, 42001, 50000],
    ["L", 1601, 1700, 50001, 60000],
    ["XL", 1701, 1800, 60001, 75000],
  ].map(([size, height_min, height_max, weight_min, weight_max]) => ({
    size,
    height_min,
    height_max,
    weight_min,
    weight_max,
  })),
});

// --- tài khoản ngân hàng + ảnh QR minh họa (KHÔNG phải mã thật, không quét được)
function qrPlaceholder() {
  const n = 29,
    scale = 8,
    size = n * scale;
  const cell = (x, y) => {
    const finder = (ox, oy) => {
      const dx = x - ox,
        dy = y - oy;
      if (dx < 0 || dy < 0 || dx > 6 || dy > 6) return null;
      return (
        dx === 0 ||
        dy === 0 ||
        dx === 6 ||
        dy === 6 ||
        (dx >= 2 && dx <= 4 && dy >= 2 && dy <= 4)
      );
    };
    for (const [ox, oy] of [
      [1, 1],
      [n - 8, 1],
      [1, n - 8],
    ]) {
      const f = finder(ox, oy);
      if (f !== null) return f;
    }
    return (x * 7 + y * 13 + x * y) % 5 < 2;
  };
  const rows = [];
  for (let py = 0; py < size; py++) {
    const row = Buffer.alloc(size + 1);
    for (let px = 0; px < size; px++)
      row[px + 1] = cell(Math.floor(px / scale), Math.floor(py / scale))
        ? 0
        : 255;
    rows.push(row);
  }
  const chunk = (type, data) => {
    const body = Buffer.concat([Buffer.from(type), data]);
    const len = Buffer.alloc(4);
    len.writeUInt32BE(data.length);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(body) >>> 0);
    return Buffer.concat([len, body, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0);
  ihdr.writeUInt32BE(size, 4);
  ihdr[8] = 8;
  ihdr[9] = 0;
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk("IHDR", ihdr),
    chunk("IDAT", deflateSync(Buffer.concat(rows))),
    chunk("IEND", Buffer.alloc(0)),
  ]).toString("base64");
}
await post("/web/bank", {
  id: uuid7(),
  bank_name: "Ngân hàng MẪU (QA)",
  account_number: "0123456789",
  account_holder: "CUA HANG QA - KHONG PHAI TAI KHOAN THAT",
  qr_png: qrPlaceholder(),
  reason: "Nạp dữ liệu mẫu QA",
});

// --- chuyển kho: một phiếu còn chờ nhận ở CH2; một phiếu đã nhận đủ
const targets = (await get("/web/transfers")).targets;
const to2 = targets.find((t) => t.store_id === "qa-store-2");
const sendTransfer = (items) =>
  post("/web/transfers", {
    action: "send",
    id: uuid7(),
    target_store_id: "qa-store-2",
    target_device_id: to2.device_id,
    reason: "Chia hàng mẫu QA",
    items,
  });
await sendTransfer([{ variant_id: "qa-p-as-nu-m", quantity: 5 }]);
await sendTransfer([{ variant_id: "qa-p-vay-nu-l", quantity: 4 }]);
const inbox = await get("/web/transfers", t2);
const first =
  inbox.incoming.find((o) => JSON.stringify(o).includes("qa-p-as-nu-m")) ??
  inbox.incoming[0];
if (first) {
  const counts = Object.fromEntries(
    JSON.parse(first.items_json).map((l) => [l.variant_id, l.quantity]),
  );
  await post(
    "/web/transfers",
    {
      action: "receive",
      id: uuid7(),
      offer_id: first.id,
      reason: "Nhận đủ (mẫu QA)",
      counts,
    },
    t2,
  );
}
console.log("Chuyển kho mẫu xong (1 phiếu đã nhận, 1 phiếu chờ nhận ở CH2).");

// --- trường, lớp, học sinh (tên bịa)
const schoolAction = (body) => post("/web/schools", { id: uuid7(), ...body });
await schoolAction({
  action: "save_school",
  school_id: "qa-school-thcs",
  name: "THCS Mẫu QA",
  level: "THCS",
  phone: "0900000010",
});
await schoolAction({
  action: "save_school",
  school_id: "qa-school-th",
  name: "Tiểu học Mẫu QA",
  level: "Tiểu học",
  phone: "0900000011",
});
for (const [classId, schoolId, name] of [
  ["qa-class-6a", "qa-school-thcs", "6A"],
  ["qa-class-7b", "qa-school-thcs", "7B"],
  ["qa-class-3c", "qa-school-th", "3C"],
])
  await schoolAction({
    action: "save_class",
    class_id: classId,
    school_id: schoolId,
    name,
    year: "2026-2027",
  });
for (const [studentId, classId, code, name, parent, phone] of [
  [
    "qa-stu-1",
    "qa-class-6a",
    "HS001",
    "Nguyễn Minh An",
    "Nguyễn Thị Hoa",
    "0900000001",
  ],
  [
    "qa-stu-2",
    "qa-class-6a",
    "HS002",
    "Trần Gia Bảo",
    "Trần Văn Nam",
    "0900000002",
  ],
  [
    "qa-stu-3",
    "qa-class-7b",
    "HS003",
    "Lê Khánh Chi",
    "Lê Thị Mai",
    "0900000003",
  ],
  [
    "qa-stu-4",
    "qa-class-3c",
    "HS004",
    "Phạm Đức Duy",
    "Phạm Văn Em",
    "0900000004",
  ],
])
  await schoolAction({
    action: "save_student",
    student_id: studentId,
    class_id: classId,
    code,
    name,
    parent_name: parent,
    phone,
  });
const s4 = [{ variant_id: "qa-p-td-th-10", quantity: 2 }];
await sale(s4, {
  received: total(s4),
  method: "cash",
  student_id: "qa-stu-4",
});
console.log("Trường/lớp/học sinh mẫu xong.");

// --- combo, bảng giá theo trường, khuyến mãi
await post("/web/combos", {
  id: uuid7(),
  combo_id: "qa-combo-nam",
  name: "Bộ đồng phục nam (áo + quần)",
  price: 290000,
  parts: [
    { product_id: "qa-p-as-nam", quantity: 1 },
    { product_id: "qa-p-qt-nam", quantity: 1 },
  ],
});
const ruleConfig = {
  school_id: null,
  customer_kind: null,
  starts_at: null,
  ends_at: null,
  min_total: 0,
  min_quantity: 1,
  allow_combo: false,
  allow_price_list: false,
  prices: {},
  discount_type: "none",
  value: 0,
  voucher: "",
};
await post("/web/pricing", {
  id: uuid7(),
  rule_id: "qa-price-thcs",
  kind: "price_list",
  name: "Giá học sinh THCS Mẫu QA",
  config: {
    ...ruleConfig,
    school_id: "qa-school-thcs",
    prices: Object.fromEntries(
      variants
        .filter((x) => /^qa-p-as-(nam|nu)-/.test(x.id))
        .map((x) => [x.id, 115000]),
    ),
  },
});
await post("/web/pricing", {
  id: uuid7(),
  rule_id: "qa-promo-5",
  kind: "promotion",
  name: "Giảm 5% hóa đơn từ 500.000 đ",
  config: {
    ...ruleConfig,
    min_total: 500000,
    allow_price_list: true,
    discount_type: "percent",
    value: 500,
  },
});
console.log("Combo, bảng giá, khuyến mãi mẫu xong.");

// --- may riêng: bảng phụ thu, một đơn đã đặt cọc đang may
await post("/web/tailoring-rules", {
  id: uuid7(),
  rule_id: "qa-tailor-basic",
  name: "Phụ thu may mẫu",
  config: {
    base_fee: 30000,
    rates: {
      chest: { threshold: 1000, step: 50, amount: 10000 },
      waist: { threshold: 850, step: 50, amount: 10000 },
    },
    options: {
      them_tui: { label: "Thêm túi", amount: 15000 },
      theu_ten: { label: "Thêu tên", amount: 25000 },
    },
  },
});
const vnDay = (offset) =>
  new Date(Date.now() + 7 * 3600000 + offset * 86400000)
    .toISOString()
    .slice(0, 10);
const tailoring = await post("/web/tailoring", {
  id: uuid7(),
  rule_id: "qa-tailor-basic",
  items: [{ variant_id: "qa-p-as-nam-xl", quantity: 2 }],
  measurements: {
    chest: 1040,
    waist: 880,
    hips: 960,
    shirt_length: 700,
    trousers_length: 980,
    shoulder: 430,
    height: 1720,
    weight: 68000,
  },
  options: ["theu_ten"],
  customer_id: customers[1],
  received: 150000,
  method: "cash",
  due_date: vnDay(10),
  notes: "Tay dài (mẫu QA)",
});
await post("/web/tailoring", {
  action: "advance",
  id: uuid7(),
  document_id: tailoring.document_id,
  next_status: 1,
  reason: "Đã cắt vải (mẫu QA)",
});

// --- giữ hàng 3 ngày
await post("/web/reservations", {
  id: uuid7(),
  items: [{ variant_id: "qa-p-vay-nu-m", quantity: 2 }],
  customer_id: customers[0],
  hours: 72,
  notes: "Phụ huynh hẹn lấy cuối tuần (mẫu QA)",
});
console.log("May riêng và giữ hàng mẫu xong.");

// --- chấm công tháng trước (đủ để dự tính/chốt lương) và tháng này
const thisMonth = vnDay(0).slice(0, 7);
const [year, month] = thisMonth.split("-").map(Number);
const lastMonth = new Date(Date.UTC(year, month - 2, 1))
  .toISOString()
  .slice(0, 7);
const workDays = (period) => {
  const days = [];
  for (let d = 1; d <= 31; d++) {
    const day = `${period}-${String(d).padStart(2, "0")}`;
    const date = new Date(`${day}T00:00:00.000Z`);
    if (date.toISOString().slice(0, 10) !== day || day > vnDay(0)) break;
    if (date.getUTCDay() !== 0) days.push(day);
  }
  return days;
};
for (const [employee, salary] of [
  ["qa-cashier", 5200000],
  ["qa-kho", 5600000],
]) {
  for (const day of [...workDays(lastMonth), ...workDays(thisMonth)])
    await post("/web/attendance", {
      id: uuid7(),
      employee_id: employee,
      day,
      units: day.endsWith("-12") ? 1 : 2,
      reason: "Chấm công mẫu QA",
    });
  await post("/web/payroll", {
    action: "rule",
    id: uuid7(),
    employee_id: employee,
    effective_month: lastMonth,
    previous_id: null,
    config: {
      base_salary: salary,
      standard_days: 26,
      commission_bps: 100,
      bonus_tiers: [{ threshold: 20000000, amount: 300000 }],
    },
  });
}
console.log("Chấm công và cấu hình lương mẫu xong.");
console.log("Hoàn tất nạp dữ liệu mẫu QA.");
