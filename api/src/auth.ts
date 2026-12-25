import {
  ApiError,
  checkPermission,
  constantEqual,
  hex,
  passwordHash,
  randomToken,
  sha256,
  text,
  credential,
} from "./security";
import type { Permission, Role } from "./security";
import type { Env } from "./index";
import { auditStatement, clientAuditHead } from "./audit";
import { staffChangeGate, staffFreezeCondition } from "./staff_handoffs";

export interface Actor {
  user_id: string;
  store_id: string;
  device_id: string;
  role: Role;
  name: string;
  session_id: string;
  issued_role?: Role;
  session_kind?: string;
  device_kind?: string;
  frozen?: number;
  /** Quầy trình duyệt: thao tác Web được ghi dưới máy ảo của cửa hàng. */
  online_proxy?: boolean;
}

export async function authenticate(
  request: Request,
  env: Env,
  permission?: Permission,
  purpose: "interactive" | "sync" = "interactive",
): Promise<Actor> {
  const token = request.headers.get("Authorization")?.replace(/^Bearer /, "");
  if (!token || token.length !== 64)
    throw new ApiError(401, "Vui lòng đăng nhập.", "UNAUTHENTICATED");
  const actor = await env.DB.prepare(
    `SELECT s.id AS session_id,s.user_id,s.store_id,s.device_id,a.role,u.display_name AS name,s.kind AS session_kind,s.issued_role,d.kind AS device_kind,${staffFreezeCondition("s.user_id", "s.store_id")} AS frozen
    FROM sessions s JOIN users u ON u.id=s.user_id JOIN employee_store_assignments a ON a.user_id=s.user_id AND a.store_id=s.store_id
    JOIN devices d ON d.id=s.device_id AND d.store_id=s.store_id JOIN stores st ON st.id=s.store_id
    WHERE s.token_hash=? AND s.revoked=0 AND s.expires_at>? AND u.active=1 AND a.active=1 AND d.status='approved' AND st.active=1 AND s.installation_hash=d.installation_hash`,
  )
    .bind(await sha256(token), new Date().toISOString())
    .first<Actor>();
  if (!actor)
    throw new ApiError(
      401,
      "Phiên hết hạn hoặc quyền/thiết bị đã bị thu hồi.",
      "UNAUTHENTICATED",
    );
  if (purpose === "interactive" && actor.session_kind !== "interactive")
    throw new ApiError(
      403,
      "Phiên đồng bộ không được dùng để quản trị.",
      "TOKEN_SCOPE",
    );
  if (permission) checkPermission(actor.role, permission, actor.issued_role);
  if (actor.frozen) {
    const url = new URL(request.url),
      path = url.pathname;
    const drain =
      (purpose === "sync" &&
        ["/sync/push", "/payroll/push", "/staff/handoffs/ack"].includes(
          path,
        )) ||
      (actor.session_kind === "interactive" &&
        (path === "/directory" ||
          path === "/auth/logout" ||
          (path === "/sync/pull" &&
            ["global", "store"].includes(
              url.searchParams.get("scope") ?? "store",
            ))));
    if (!drain)
      throw new ApiError(
        401,
        "Tài khoản đang bàn giao; chỉ đồng bộ giao dịch cũ.",
        "STAFF_HANDOFF_PENDING",
      );
  }
  if (actor.device_kind === "web") {
    const path = new URL(request.url).pathname;
    const allowed = [
      "/auth/me",
      "/auth/logout",
      "/auth/password",
      "/management",
      "/staff",
      "/staff/password",
      "/staff/handoffs",
      "/payroll/pull",
      "/payroll/preview",
      "/web/payroll",
      "/web/catalog",
      "/web/sell/products",
      "/web/sell/checkout",
      "/web/rules",
      "/web/invoices",
      "/web/customers",
      "/web/stock",
      "/web/shift",
      "/web/debts",
      "/web/returns",
      "/web/reservations",
      "/web/tailoring",
      "/web/transfers",
      "/web/combos",
      "/web/schools",
      "/web/attendance",
      "/web/backup",
      "/web/pricing",
      "/web/sizes",
      "/web/bank",
      "/web/store",
      "/web/tailoring-rules",
      "/usage",
      "/audit/read",
      "/audit/options",
    ];
    if (
      purpose === "sync" ||
      (!allowed.includes(path) &&
        !path.startsWith("/reports/") &&
        !path.startsWith("/audit/archives"))
    )
      throw new ApiError(
        403,
        "Trình duyệt chỉ quản lý online; không được bán hoặc đồng bộ giao dịch offline.",
        "WEB_SCOPE",
      );
  }
  return actor;
}

export async function bootstrap(
  env: Env,
  body: Record<string, unknown>,
): Promise<Response> {
  // Bootstrap chỉ local; cloud phải provision bằng script riêng được kiểm soát.
  if (env.ENVIRONMENT !== "development" || !env.BOOTSTRAP_PASSWORD)
    throw new ApiError(403, "Chưa bật khởi tạo local.");
  if (
    !constantEqual(
      typeof body.password === "string" ? body.password : "",
      env.BOOTSTRAP_PASSWORD,
    )
  )
    throw new ApiError(403, "Không thể khởi tạo.");
  const existing = await env.DB.prepare("SELECT id FROM users LIMIT 1").first();
  if (existing) throw new ApiError(409, "Hệ thống đã được khởi tạo.");
  const salt = credential(body.salt),
    hash = await passwordHash(credential(body.credential), salt),
    now = new Date().toISOString();
  await env.DB.batch([
    env.DB.prepare("INSERT OR IGNORE INTO stores VALUES (?,?,?,?,?)").bind(
      "store-cn01",
      "NT-CN01",
      "Ngọc Thanh · Chi nhánh 01",
      1,
      now,
    ),
    env.DB.prepare(
      "INSERT OR IGNORE INTO devices(id,store_id,code,name,status,created_at) VALUES (?,?,?,?,?,?)",
    ).bind("device-a2", "store-cn01", "A2", "Máy bán hàng A2", "approved", now),
    env.DB.prepare("INSERT INTO users VALUES (?,?,?,?,?,?,?,?)").bind(
      "admin",
      "admin",
      "Chủ hệ thống",
      hash,
      salt,
      1,
      1,
      now,
    ),
    env.DB.prepare(
      "INSERT INTO employee_store_assignments VALUES (?,?,?,?,?,?)",
    ).bind(crypto.randomUUID(), "store-cn01", "admin", "owner", 1, now),
    await auditStatement(
      env.DB,
      {
        user_id: "admin",
        store_id: "store-cn01",
        device_id: "device-a2",
        role: "owner",
      },
      "SYSTEM_BOOTSTRAP",
      "admin",
      "Khởi tạo API local",
    ),
  ]);
  return Response.json({ ok: true }, { status: 201 });
}

export async function login(
  env: Env,
  body: Record<string, unknown>,
  request: Request,
  web = false,
): Promise<Response> {
  const username = text(body.username, "Tài khoản", 80),
    proof = credential(body.credential);
  // Web chỉ cần tài khoản + mật khẩu: máy chủ tự chọn cửa hàng và tự nhận
  // trình duyệt theo mã cài đặt. Vẫn nhận mã cửa hàng/thiết bị nếu gửi kèm.
  const automatic = web && body.device_id === undefined;
  let storeId =
      automatic && body.store_id === undefined
        ? ""
        : text(body.store_id, "Cửa hàng"),
    deviceId = automatic ? "" : text(body.device_id, "Thiết bị");
  const key = await sha256(
      `${username.toLowerCase()}|${request.headers.get("CF-Connecting-IP") ?? "local"}`,
    ),
    now = Date.now(),
    window = 15 * 60000;
  const attempts = await env.DB.prepare(
    "SELECT window_start,failures FROM auth_attempts WHERE key=?",
  )
    .bind(key)
    .first<{ window_start: number; failures: number }>();
  if (
    attempts &&
    now - attempts.window_start < window &&
    attempts.failures >= 10
  )
    throw new ApiError(
      429,
      "Đăng nhập sai nhiều lần. Thử lại sau 15 phút.",
      "LOGIN_THROTTLED",
    );
  type UserRow = {
    id: string;
    password_hash: string;
    salt: string;
    role: Role;
    display_name: string;
    must_change_password: number;
  };
  const user = automatic
    ? await env.DB.prepare(
        "SELECT * FROM users WHERE username=? COLLATE NOCASE AND active=1 ORDER BY username=? DESC LIMIT 1",
      )
        .bind(username, username)
        .first<UserRow>()
    : await env.DB.prepare(
        `SELECT u.*,a.role FROM users u JOIN employee_store_assignments a ON a.user_id=u.id
    JOIN devices d ON d.store_id=a.store_id WHERE u.username=? AND u.active=1 AND a.store_id=? AND a.active=1 AND d.id=? AND d.status='approved' AND d.kind=?`,
      )
        .bind(username, storeId, deviceId, web ? "web" : "native")
        .first<UserRow>();
  // Worker chỉ SHA-256, không chạy KDF nặng. Tài khoản không tồn tại
  // cũng đi cùng bước băm/so sánh và cùng thông báo lỗi.
  const hash = await passwordHash(
    proof,
    user?.salt ?? "invalid-account-fixed-salt",
  );
  const legacy = user && !user.password_hash.startsWith("client-v1:");
  const matches =
    user &&
    (legacy
      ? env.ENVIRONMENT === "development" &&
        constantEqual(proof, user.password_hash)
      : constantEqual(hash, user.password_hash));
  if (!matches || !user) {
    const attempt = env.DB.prepare(
      `INSERT INTO auth_attempts VALUES (?,?,1) ON CONFLICT(key) DO UPDATE SET
      failures=CASE WHEN ?-window_start>=? THEN 1 ELSE failures+1 END,
      window_start=CASE WHEN ?-window_start>=? THEN ? ELSE window_start END`,
    ).bind(key, now, now, window, now, window, now);
    const device = await env.DB.prepare(
      "SELECT id FROM devices WHERE store_id=? AND id=?",
    )
      .bind(storeId, deviceId)
      .first();
    await env.DB.batch(
      device
        ? [
            attempt,
            await auditStatement(
              env.DB,
              {
                user_id: "",
                store_id: storeId,
                device_id: deviceId,
                role: "cashier",
              },
              "LOGIN_FAILED",
              "unknown",
              "Sai thông tin đăng nhập",
            ),
          ]
        : [attempt],
    );
    throw new ApiError(
      401,
      "Tài khoản hoặc mật khẩu không đúng.",
      "INVALID_CREDENTIALS",
    );
  }
  const installation =
    typeof body.installation_id === "string"
      ? text(body.installation_id, "Mã cài đặt")
      : env.ENVIRONMENT === "development"
        ? "local-api-smoke-test"
        : text(undefined, "Mã cài đặt");
  const installationHash = await sha256(installation);
  if (automatic) {
    const place = await webPlace(env.DB, user, storeId, installationHash);
    // Đúng mật khẩu nhưng làm ở nhiều cửa hàng: trả danh sách để chọn.
    if ("stores" in place) return Response.json({ choose_store: place.stores });
    storeId = place.storeId;
    deviceId = place.deviceId;
    user.role = place.role;
  }
  if (
    await env.DB.prepare(
      `SELECT 1 FROM employee_store_assignments a WHERE a.user_id=? AND a.store_id=? AND ${staffFreezeCondition("a.user_id", "a.store_id")}`,
    )
      .bind(user.id, storeId)
      .first()
  )
    throw new ApiError(
      403,
      "Tài khoản đang bàn giao. Cần đồng bộ hàng đợi cũ trên các máy trước; quản lý có thể hủy bàn giao để xác thực lại.",
      "STAFF_HANDOFF_PENDING",
    );
  const token = randomToken(),
    syncToken = randomToken(),
    restoreSecret = randomToken(),
    expiresAt = new Date(
      now + (web ? 8 * 3600000 : 7 * 86400000),
    ).toISOString();
  await env.DB.batch([
    env.DB.prepare("UPDATE users SET password_hash=? WHERE id=?").bind(
      hash,
      user.id,
    ),
    env.DB.prepare(
      "UPDATE devices SET installation_hash=COALESCE(installation_hash,?) WHERE store_id=? AND id=?",
    ).bind(installationHash, storeId, deviceId),
    env.DB.prepare(
      "INSERT INTO sessions(id,store_id,user_id,device_id,token_hash,created_at,expires_at,revoked,installation_hash,kind,issued_role) VALUES (?,?,?,?,?,?,?,0,?,?,?)",
    ).bind(
      crypto.randomUUID(),
      storeId,
      user.id,
      deviceId,
      await sha256(token),
      new Date(now).toISOString(),
      expiresAt,
      installationHash,
      "interactive",
      user.role,
    ),
    ...(web
      ? [
          // Phiên khôi phục: chỉ đổi lấy token mới qua /auth/web/restore,
          // không dùng được cho API khác. Giá trị nằm trong cookie HttpOnly.
          env.DB.prepare(
            "INSERT INTO sessions(id,store_id,user_id,device_id,token_hash,created_at,expires_at,revoked,installation_hash,kind,issued_role) VALUES (?,?,?,?,?,?,?,0,?,?,?)",
          ).bind(
            crypto.randomUUID(),
            storeId,
            user.id,
            deviceId,
            await sha256(restoreSecret),
            new Date(now).toISOString(),
            expiresAt,
            installationHash,
            "restore",
            user.role,
          ),
        ]
      : []),
    ...(!web
      ? [
          env.DB.prepare(
            "INSERT INTO sessions(id,store_id,user_id,device_id,token_hash,created_at,expires_at,revoked,installation_hash,kind,issued_role) VALUES (?,?,?,?,?,?,?,0,?,?,?)",
          ).bind(
            crypto.randomUUID(),
            storeId,
            user.id,
            deviceId,
            await sha256(syncToken),
            new Date(now).toISOString(),
            expiresAt,
            installationHash,
            "sync",
            user.role,
          ),
        ]
      : []),
    env.DB.prepare("DELETE FROM auth_attempts WHERE key=?").bind(key),
    await auditStatement(
      env.DB,
      {
        user_id: user.id,
        store_id: storeId,
        device_id: deviceId,
        role: user.role,
      },
      "LOGIN_SUCCESS",
      user.id,
      "Đăng nhập API",
    ),
  ]);
  return Response.json(
    {
      token,
      ...(web
        ? {
            cart_key: await webCartKey(restoreSecret),
            cart_storage_key: await cartStorageKey(
              env,
              storeId,
              deviceId,
              user.id,
              user.role,
            ),
            store: await env.DB.prepare(
              "SELECT id,code,name FROM stores WHERE id=?",
            )
              .bind(storeId)
              .first(),
          }
        : {
            sync_token: syncToken,
            audit_head: await clientAuditHead(env.DB, storeId, deviceId),
          }),
      expires_at: expiresAt,
      user: {
        id: user.id,
        name: user.display_name,
        role: user.role,
        must_change_password: user.must_change_password === 1,
      },
      store_id: storeId,
      device_id: deviceId,
    },
    web
      ? { headers: { "Set-Cookie": restoreCookie(restoreSecret, expiresAt) } }
      : undefined,
  );
}

/**
 * Chọn cửa hàng và trình duyệt cho đăng nhập Web chỉ bằng mật khẩu.
 * Trình duyệt mới được tạo thành thiết bị Web đã duyệt, gắn với mã cài đặt;
 * chủ vẫn thu hồi được trong "Cửa hàng và máy" và khi đó trình duyệt bị chặn.
 */
async function webPlace(
  db: D1Database,
  user: { id: string; display_name: string },
  wanted: string,
  installationHash: string,
): Promise<
  | { stores: { id: string; code: string; name: string }[] }
  | { storeId: string; deviceId: string; role: Role }
> {
  const stores = (
    await db
      .prepare(
        "SELECT s.id,s.code,s.name,a.role FROM employee_store_assignments a JOIN stores s ON s.id=a.store_id WHERE a.user_id=? AND a.active=1 AND s.active=1 ORDER BY s.code",
      )
      .bind(user.id)
      .all<{ id: string; code: string; name: string; role: Role }>()
  ).results;
  if (!stores.length)
    throw new ApiError(
      403,
      "Tài khoản chưa được giao cửa hàng nào. Liên hệ chủ cửa hàng.",
      "NO_STORE",
    );
  const store =
    stores.find((s) => s.id === wanted) ??
    (stores.length === 1 ? stores[0] : undefined);
  if (!store)
    return { stores: stores.map(({ id, code, name }) => ({ id, code, name })) };
  const known = await db
    .prepare(
      "SELECT id,status FROM devices WHERE store_id=? AND kind='web' AND installation_hash=? AND status IN('approved','revoked') ORDER BY status='approved' DESC,created_at LIMIT 1",
    )
    .bind(store.id, installationHash)
    .first<{ id: string; status: string }>();
  if (known?.status === "revoked")
    throw new ApiError(
      403,
      "Trình duyệt này đã bị chủ cửa hàng chặn. Dùng trình duyệt khác hoặc liên hệ chủ cửa hàng.",
      "DEVICE_REVOKED",
    );
  if (known) return { storeId: store.id, deviceId: known.id, role: store.role };
  const tag = (await sha256(`${store.id}|${installationHash}`)).slice(0, 22),
    id = `web-${tag}`;
  await db.batch([
    db
      .prepare(
        "INSERT OR IGNORE INTO devices(id,store_id,code,name,status,created_at,kind,installation_hash) VALUES (?,?,?,?,'approved',?,'web',?)",
      )
      .bind(
        id,
        store.id,
        `W${tag.slice(0, 11).toUpperCase()}`,
        `Trình duyệt của ${user.display_name}`.slice(0, 120),
        new Date().toISOString(),
        installationHash,
      ),
    await auditStatement(
      db,
      {
        user_id: user.id,
        store_id: store.id,
        device_id: id,
        role: store.role,
      },
      "DEVICE_AUTO_ENROLL",
      id,
      "Trình duyệt tự đăng ký khi đăng nhập bằng mật khẩu",
      { kind: "web" },
    ),
  ]);
  return { storeId: store.id, deviceId: id, role: store.role };
}

// Chỉ cấp khóa giỏ cho phiên Web. Đổi bearer khi F5 vẫn đọc được giỏ,
// đăng nhập mới có cookie khác. Không lưu khóa vào D1 hay trình duyệt.
async function webCartKey(
  secret: string,
  purpose = "dphs:web-cart:v1",
): Promise<string> {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  return hex(await crypto.subtle.sign("HMAC", key, encoder.encode(purpose)));
}

// Chỉ gọi sau khi xác thực đầy đủ. Tách khóa theo người, quyền, cửa hàng
// và thiết bị đã duyệt. Đổi token hoặc đăng nhập lại không đổi khóa này.
async function cartStorageKey(
  env: Env,
  store: string,
  device: string,
  user: string,
  role: Role,
): Promise<string | undefined> {
  if (!env.SESSION_SECRET || env.SESSION_SECRET.length < 32) return undefined;
  return webCartKey(
    env.SESSION_SECRET,
    JSON.stringify(["dphs:web-cart:v2", store, device, user, role]),
  );
}

export const restoreCookieName = "__Host-dphs_restore";

/** Cookie HttpOnly/Secure/SameSite=Strict: script trong trang không đọc được. */
export function restoreCookie(value: string, expiresAt: string): string {
  const seconds = Math.max(
    0,
    Math.floor((Date.parse(expiresAt) - Date.now()) / 1000),
  );
  return `${restoreCookieName}=${value}; Path=/; Max-Age=${value ? seconds : 0}; HttpOnly; Secure; SameSite=Strict`;
}

export const clearRestoreCookie = (): string => restoreCookie("", "");

function cookieValue(request: Request, name: string): string | undefined {
  for (const part of (request.headers.get("Cookie") ?? "").split(";")) {
    const [key, ...rest] = part.trim().split("=");
    if (key === name) return rest.join("=");
  }
  return undefined;
}

/** Khôi phục phiên Web sau khi tải lại trang, trong hạn tuyệt đối của lần đăng nhập. */
export async function restoreWeb(
  env: Env,
  request: Request,
): Promise<Response> {
  const origin = request.headers.get("Origin");
  if (origin !== null && origin !== env.ALLOWED_ORIGIN)
    throw new ApiError(403, "Nguồn truy cập không hợp lệ.", "ORIGIN");
  const secret = cookieValue(request, restoreCookieName);
  const reject = () =>
    Response.json(
      { error: "Chưa có phiên để khôi phục.", code: "NO_RESTORE" },
      { status: 401, headers: { "Set-Cookie": clearRestoreCookie() } },
    );
  if (!secret || secret.length !== 64) return reject();
  const row = await env.DB.prepare(
    `SELECT s.user_id,s.store_id,s.device_id,s.installation_hash,s.issued_role,s.expires_at,a.role,u.display_name AS name,u.must_change_password,${staffFreezeCondition("s.user_id", "s.store_id")} AS frozen
    FROM sessions s JOIN users u ON u.id=s.user_id JOIN employee_store_assignments a ON a.user_id=s.user_id AND a.store_id=s.store_id
    JOIN devices d ON d.id=s.device_id AND d.store_id=s.store_id AND d.kind='web' JOIN stores st ON st.id=s.store_id
    WHERE s.token_hash=? AND s.kind='restore' AND s.revoked=0 AND s.expires_at>? AND u.active=1 AND a.active=1 AND d.status='approved' AND st.active=1 AND s.installation_hash=d.installation_hash`,
  )
    .bind(await sha256(secret), new Date().toISOString())
    .first<{
      user_id: string;
      store_id: string;
      device_id: string;
      installation_hash: string;
      issued_role: Role;
      expires_at: string;
      role: Role;
      name: string;
      must_change_password: number;
      frozen: number;
    }>();
  if (!row || row.frozen) return reject();
  const token = randomToken();
  await env.DB.prepare(
    "INSERT INTO sessions(id,store_id,user_id,device_id,token_hash,created_at,expires_at,revoked,installation_hash,kind,issued_role) VALUES (?,?,?,?,?,?,?,0,?,?,?)",
  )
    .bind(
      crypto.randomUUID(),
      row.store_id,
      row.user_id,
      row.device_id,
      await sha256(token),
      new Date().toISOString(),
      row.expires_at,
      row.installation_hash,
      "interactive",
      row.role,
    )
    .run();
  return Response.json({
    token,
    cart_key: await webCartKey(secret),
    cart_storage_key: await cartStorageKey(
      env,
      row.store_id,
      row.device_id,
      row.user_id,
      row.role,
    ),
    expires_at: row.expires_at,
    user: {
      id: row.user_id,
      name: row.name,
      role: row.role,
      must_change_password: row.must_change_password === 1,
    },
    store: await env.DB.prepare("SELECT id,code,name FROM stores WHERE id=?")
      .bind(row.store_id)
      .first(),
    store_id: row.store_id,
    device_id: row.device_id,
  });
}

export async function challenge(
  env: Env,
  body: Record<string, unknown>,
  request: Request,
): Promise<Response> {
  if (
    env.ENVIRONMENT !== "development" &&
    (!env.SESSION_SECRET || env.SESSION_SECRET.length < 32)
  )
    throw new ApiError(
      503,
      "Cloud chưa cấu hình khóa xác thực.",
      "AUTH_CONFIGURATION",
    );
  const username = text(body.username, "Tài khoản", 80);
  const key = await sha256(
    `${username.toLowerCase()}|${request.headers.get("CF-Connecting-IP") ?? "local"}`,
  );
  const attempts = await env.DB.prepare(
    "SELECT window_start,failures FROM auth_attempts WHERE key=?",
  )
    .bind(key)
    .first<{ window_start: number; failures: number }>();
  if (
    attempts &&
    Date.now() - attempts.window_start < 15 * 60000 &&
    attempts.failures >= 10
  )
    throw new ApiError(
      429,
      "Đăng nhập sai nhiều lần. Thử lại sau 15 phút.",
      "LOGIN_THROTTLED",
    );
  // Không phân biệt hoa thường để nhập email kiểu nào cũng đăng nhập được.
  const user = await env.DB.prepare(
    "SELECT salt FROM users WHERE username=? COLLATE NOCASE ORDER BY username=? DESC LIMIT 1",
  )
    .bind(username, username)
    .first<{ salt: string }>();
  return Response.json({
    salt:
      user?.salt ??
      (await sha256(
        `${env.SESSION_SECRET ?? "local-development"}|unknown|${username.toLowerCase()}`,
      )),
    algorithm: "PBKDF2-SHA256",
    iterations: 600000,
  });
}

/**
 * Chủ (hoặc quản lý với thu ngân/kho/kế toán) đặt mật khẩu mới cho nhân viên
 * quên mật khẩu. Mật khẩu vẫn băm PBKDF2 ở trình duyệt; máy chủ chỉ nhận
 * credential. Buộc đổi lại khi đăng nhập và đăng xuất mọi phiên cũ.
 */
export async function resetStaffPassword(
  env: Env,
  actor: Actor,
  body: Record<string, unknown>,
): Promise<Response> {
  checkPermission(actor.role, "staff", actor.issued_role);
  const owner =
    actor.role === "owner" && (actor.issued_role ?? actor.role) === "owner";
  const id = text(body.user_id, "Nhân viên", 100);
  if (id === actor.user_id)
    throw new ApiError(
      400,
      "Đổi mật khẩu của chính bạn trong mục Đổi mật khẩu.",
    );
  const target = await env.DB.prepare(
    `SELECT a.role,u.username,${staffFreezeCondition("a.user_id", "a.store_id")} AS frozen FROM employee_store_assignments a JOIN users u ON u.id=a.user_id WHERE a.store_id=? AND a.user_id=?`,
  )
    .bind(actor.store_id, id)
    .first<{ role: Role; username: string; frozen: number }>();
  if (!target)
    throw new ApiError(404, "Không tìm thấy nhân viên tại cửa hàng này.");
  if (!owner && (target.role === "owner" || target.role === "manager"))
    throw new ApiError(
      403,
      "Chỉ chủ được đặt lại mật khẩu của chủ hoặc quản lý.",
    );
  if (target.frozen)
    throw new ApiError(
      409,
      "Nhân viên đang bàn giao quyền. Hoàn tất hoặc hủy bàn giao trước.",
      "STAFF_HANDOFF_PENDING",
    );
  const salt = credential(body.salt),
    hash = await passwordHash(credential(body.credential), salt),
    now = new Date().toISOString();
  const reason =
    typeof body.reason === "string" && body.reason.trim()
      ? text(body.reason, "Ghi chú")
      : `Đặt lại mật khẩu cho ${target.username}`;
  await env.DB.batch([
    env.DB.prepare(
      "UPDATE users SET password_hash=?,salt=?,must_change_password=1,updated_at=? WHERE id=?",
    ).bind(hash, salt, now, id),
    env.DB.prepare("UPDATE sessions SET revoked=1 WHERE user_id=?").bind(id),
    await auditStatement(env.DB, actor, "PASSWORD_RESET", id, reason),
  ]);
  return Response.json({ ok: true });
}

export async function staff(
  env: Env,
  actor: Actor,
  body?: Record<string, unknown>,
): Promise<Response> {
  checkPermission(actor.role, "staff", actor.issued_role);
  const owner =
    actor.role === "owner" && (actor.issued_role ?? actor.role) === "owner";
  if (!body) {
    const users = await env.DB.prepare(
      `SELECT u.id,u.username,u.display_name,(u.active AND a.active) AS active,a.role,a.store_id FROM users u
      JOIN employee_store_assignments a ON a.user_id=u.id WHERE a.store_id=? ORDER BY u.display_name`,
    )
      .bind(actor.store_id)
      .all();
    return Response.json({ users: users.results });
  }
  // Quản lý không thể tạo/sửa chủ hoặc sửa quyền của chính mình.
  const role = text(body.role, "Vai trò") as Role;
  if (
    !["owner", "manager", "cashier", "warehouse", "accountant"].includes(role)
  )
    throw new ApiError(400, "Vai trò không hợp lệ.");
  const id = typeof body.id === "string" ? body.id : crypto.randomUUID();
  const target = await env.DB.prepare(
    "SELECT role,active FROM employee_store_assignments WHERE store_id=? AND user_id=?",
  )
    .bind(actor.store_id, id)
    .first<{ role: Role; active: number }>();
  if (
    !owner &&
    (role === "owner" ||
      role === "manager" ||
      target?.role === "owner" ||
      target?.role === "manager" ||
      id === actor.user_id)
  )
    throw new ApiError(403, "Chỉ chủ được thay đổi quyền quản lý.");
  if (id === actor.user_id)
    throw new ApiError(
      400,
      "Không tự thu hồi hoặc thay đổi quyền tài khoản đang dùng.",
    );
  const now = new Date().toISOString(),
    active = body.active === false ? 0 : 1,
    name = text(body.display_name, "Tên nhân viên"),
    username = text(body.username, "Tài khoản", 80);
  const existing = await env.DB.prepare(
    "SELECT id,active FROM users WHERE id=?",
  )
    .bind(id)
    .first<{ id: string; active: number }>();
  const statements: D1PreparedStatement[] = [];
  let requestId: string | undefined;
  if (existing) {
    const gate = await staffChangeGate(env, actor, {
      ...body,
      id,
      role,
      active: active === 1,
      username,
      display_name: name,
    });
    if (gate.response) return gate.response;
    statements.push(...(gate.statements ?? []));
    requestId = gate.requestId;
  }
  if (!existing) {
    if (
      await env.DB.prepare(
        "SELECT 1 FROM users WHERE username=? COLLATE NOCASE",
      )
        .bind(username)
        .first()
    )
      throw new ApiError(
        409,
        "Tài khoản này đã có người dùng. Chọn tên đăng nhập hoặc email khác.",
        "USERNAME_TAKEN",
      );
    const salt = credential(body.salt);
    statements.push(
      env.DB.prepare("INSERT INTO users VALUES (?,?,?,?,?,?,?,?)").bind(
        id,
        username,
        name,
        await passwordHash(credential(body.credential), salt),
        salt,
        active,
        1,
        now,
      ),
    );
  } else {
    if (!target && !owner)
      throw new ApiError(403, "Nhân viên thuộc cửa hàng khác.");
    statements.push(
      env.DB.prepare(
        "UPDATE users SET display_name=?,active=CASE WHEN ?='owner' THEN ? ELSE active END,updated_at=? WHERE id=?",
      ).bind(name, owner ? "owner" : "manager", active, now, id),
    );
  }
  statements.push(
    env.DB.prepare(
      `INSERT INTO employee_store_assignments VALUES (?,?,?,?,?,?) ON CONFLICT(store_id,user_id) DO UPDATE SET role=excluded.role,active=excluded.active,updated_at=excluded.updated_at`,
    ).bind(crypto.randomUUID(), actor.store_id, id, role, active, now),
  );
  statements.push(
    env.DB.prepare(
      "UPDATE sessions SET revoked=1 WHERE user_id=? AND ?=1 AND(?=1 OR store_id=?)",
    ).bind(
      id,
      !existing ||
        target?.role !== role ||
        target?.active !== active ||
        (owner && existing.active !== active)
        ? 1
        : 0,
      owner && existing?.active !== active ? 1 : 0,
      actor.store_id,
    ),
  );
  statements.push(
    await auditStatement(
      env.DB,
      actor,
      existing ? "STAFF_UPDATE" : "STAFF_CREATE",
      id,
      text(body.reason, "Lý do"),
      { role, active, display_name: name, request_id: requestId ?? null },
    ),
  );
  await env.DB.batch(statements);
  return Response.json({ ok: true, id });
}
