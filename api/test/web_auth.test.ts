import { readFileSync } from "node:fs";
import { expect, it } from "vitest";
import { testDatabase } from "./database";
import worker, { type Env } from "../src/index";
import { minimumSyncSchema } from "../src/config";
import { passwordHash } from "../src/security";
import { management, enrollDevice } from "../src/management";

async function fixture() {
  const { db, sqlite } = testDatabase(),
    proof = "a".repeat(64),
    salt = "b".repeat(64),
    now = new Date().toISOString();
  sqlite.exec(
    `INSERT INTO stores VALUES('s1','NT-CN01','CN01',1,'${now}'); INSERT INTO devices(id,store_id,code,name,status,created_at,kind) VALUES('d1','s1','A2','Máy','approved','${now}','native'),('w1','s1','W1','Web','approved','${now}','web');`,
  );
  sqlite
    .prepare("INSERT INTO users VALUES(?,?,?,?,?,?,?,?)")
    .run(
      "u1",
      "admin",
      "Chủ",
      await passwordHash(proof, salt),
      salt,
      1,
      0,
      now,
    );
  sqlite
    .prepare("INSERT INTO employee_store_assignments VALUES(?,?,?,?,?,?)")
    .run("a1", "s1", "u1", "owner", 1, now);
  const env = {
    DB: db,
    ENVIRONMENT: "production",
    ALLOWED_ORIGIN: "https://web.test",
    SESSION_SECRET: "fixture-only-secret-32-characters-min",
  } as Env;
  const send = (path: string, body?: unknown, token?: string) =>
    worker.fetch(
      new Request(`https://api.test${path}`, {
        method: body === undefined ? "GET" : "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Client-Schema": String(minimumSyncSchema),
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
        },
        ...(body === undefined ? {} : { body: JSON.stringify(body) }),
      }),
      env,
    );
  const login = {
    username: "admin",
    credential: proof,
    store_id: "s1",
    device_id: "w1",
    installation_id: "web-installation-fixture-123",
  };
  return { db, sqlite, send, login, env };
}
it("Web không nhận sync token, không giả máy native hoặc truy cập ledger; role/revoke áp dụng từ server", async () => {
  const { sqlite, send, login } = await fixture();
  try {
    expect((await send("/auth/login", login)).status).toBe(401);
    expect(
      (await send("/auth/web/login", { ...login, device_id: "d1" })).status,
    ).toBe(401);
    const response = await send("/auth/web/login", login);
    expect(response.status).toBe(200);
    const auth = (await response.json()) as {
      token: string;
      expires_at: string;
      sync_token?: string;
    };
    expect(auth.sync_token).toBeUndefined();
    expect(Date.parse(auth.expires_at) - Date.now()).toBeLessThanOrEqual(
      8 * 3600000,
    );
    expect(
      sqlite
        .prepare(
          "SELECT COUNT(*) AS n FROM sessions WHERE device_id='w1' AND kind='interactive'",
        )
        .get()?.n,
    ).toBe(1);
    expect((await send("/reports/options", undefined, auth.token)).status).toBe(
      200,
    );
    expect((await send("/staff", undefined, auth.token)).status).toBe(200);
    const exportBody = {
      id: "019a1234-0000-7000-8000-000000000099",
      name: "Doanh thu CN01",
      format: "XLSX",
    };
    expect((await send("/reports/export", exportBody, auth.token)).status).toBe(
      200,
    );
    expect((await send("/reports/export", exportBody, auth.token)).status).toBe(
      200,
    );
    expect(
      sqlite
        .prepare(
          "SELECT COUNT(*) AS n FROM audit_logs WHERE action='REPORT_EXPORT_REQUEST'",
        )
        .get()?.n,
    ).toBe(1);
    expect(
      (
        await send(
          "/reports/export",
          { ...exportBody, format: "PDF" },
          auth.token,
        )
      ).status,
    ).toBe(409);
    for (const [path, body] of [
      ["/sync/push", { mutations: [] }],
      ["/payroll/push", {}],
      ["/sync/pull", undefined],
      ["/directory", undefined],
      ["/sync/checkpoint", {}],
    ] as const)
      expect((await send(path, body, auth.token)).status).toBe(403);
    expect(
      (
        await send("/auth/web/login", {
          ...login,
          installation_id: "different-web-installation",
        })
      ).status,
    ).toBe(409);
    sqlite.exec(
      "UPDATE employee_store_assignments SET role='cashier' WHERE user_id='u1'",
    );
    expect((await send("/reports/options", undefined, auth.token)).status).toBe(
      403,
    );
    expect((await send("/reports/export", exportBody, auth.token)).status).toBe(
      403,
    );
    sqlite.exec("UPDATE devices SET status='revoked' WHERE id='w1'");
    expect((await send("/auth/me", undefined, auth.token)).status).toBe(401);
  } finally {
    sqlite.close();
  }
});
it("Mọi đường dẫn /web/ của máy chủ đều mở cho phiên Web", async () => {
  const { sqlite, send, login } = await fixture();
  try {
    const { token } = (await (await send("/auth/web/login", login)).json()) as {
      token: string;
    };
    // Lấy từ bảng định tuyến để trang mới không bị quên trong danh sách cho phép.
    const paths = new Set(
      readFileSync("src/index.ts", "utf8").match(/(?<==== ")\/web\/[^"]+/g),
    );
    expect(paths.size).toBeGreaterThan(15);
    expect(paths).toContain("/web/shift");
    const blocked = [];
    for (const path of paths) {
      const response = await send(path, undefined, token);
      if (response.status === 401) blocked.push(`${path} 401`);
      if (response.status === 403) blocked.push(`${path} 403`);
    }
    expect(blocked).toEqual([]);
  } finally {
    sqlite.close();
  }
});
it("Loại Web bất biến; ledger không cấp tồn cho Web; Web không là đích chuyển kho hoặc máy phải chốt lương", async () => {
  const { sqlite, db } = await fixture();
  try {
    expect(() =>
      sqlite.exec("UPDATE devices SET kind='native' WHERE id='w1'"),
    ).toThrow(/DEVICE_IDENTITY/);
    expect(() =>
      sqlite.exec(
        "INSERT INTO device_stock_allocations VALUES('s1','w1','v1',1)",
      ),
    ).toThrow(/WEB_STOCK_FORBIDDEN/);
    expect(() =>
      sqlite.exec(
        "INSERT INTO stock_movements VALUES('m1','s1','w1','v1',1,'receipt',NULL,'Nhập','u1','2026-11-17')",
      ),
    ).toThrow(/WEB_STOCK_FORBIDDEN/);
    const actor = {
      user_id: "u1",
      store_id: "s1",
      device_id: "d1",
      role: "owner" as const,
      name: "Chủ",
      session_id: "fixture",
    };
    const invite = await management(db, actor, {
      action: "invite_device",
      id: "019a1234-0000-7000-8000-000000000001",
      enrollment_id: "019a1234-0000-7000-8000-000000000002",
      store_id: "s1",
      code: "W2",
      name: "iPad",
      kind: "web",
      reason: "Đăng ký quản lý",
    });
    const data = (await invite.json()) as { token: string; device_id: string };
    await expect(
      enrollDevice(db, {
        token: data.token,
        installation_id: "wrong-native-fixture-installation",
      }),
    ).rejects.toThrow(/loại thiết bị/);
    expect(
      sqlite
        .prepare("SELECT installation_hash FROM devices WHERE id=?")
        .get(data.device_id)?.installation_hash,
    ).toBeNull();
    const enrolled = await enrollDevice(db, {
      token: data.token,
      kind: "web",
      installation_id: "browser-fixture-installation-2",
    });
    expect(
      ((await enrolled.json()) as { device: { kind: string; status: string } })
        .device,
    ).toMatchObject({ kind: "web", status: "pending" });
    await management(db, actor, {
      action: "set_device",
      store_id: "s1",
      id: data.device_id,
      status: "approved",
      reason: "Đã kiểm tra",
    });
    expect(
      sqlite
        .prepare("SELECT kind,status FROM devices WHERE id=?")
        .get(data.device_id),
    ).toMatchObject({ kind: "web", status: "approved" });
  } finally {
    sqlite.close();
  }
});

it("Web chỉ cần tài khoản + mật khẩu: tự nhận trình duyệt, hỏi cửa hàng khi làm nhiều nơi, chặn trình duyệt bị thu hồi", async () => {
  const { sqlite, send, login } = await fixture();
  const auto = {
    username: "ADMIN",
    credential: login.credential,
    installation_id: "auto-browser-installation-1",
  };
  try {
    // Một cửa hàng: vào thẳng, tạo trình duyệt mới đã duyệt.
    const first = await send("/auth/web/login", auto);
    expect(first.status).toBe(200);
    const one = (await first.json()) as {
      token: string;
      device_id: string;
      store_id: string;
      store: { code: string };
    };
    expect(one.store_id).toBe("s1");
    expect(one.store.code).toBe("NT-CN01");
    expect(one.device_id).toMatch(/^web-[a-f0-9]{22}$/);
    expect(
      sqlite
        .prepare("SELECT kind,status FROM devices WHERE id=?")
        .get(one.device_id),
    ).toMatchObject({ kind: "web", status: "approved" });
    expect((await send("/auth/me", undefined, one.token)).status).toBe(200);
    // Đăng nhập lại cùng trình duyệt dùng lại thiết bị cũ.
    const again = (await (await send("/auth/web/login", auto)).json()) as {
      device_id: string;
    };
    expect(again.device_id).toBe(one.device_id);
    expect(
      sqlite
        .prepare(
          "SELECT COUNT(*) AS n FROM audit_logs WHERE action='DEVICE_AUTO_ENROLL'",
        )
        .get()?.n,
    ).toBe(1);
    // Sai mật khẩu không tạo thiết bị.
    expect(
      (
        await send("/auth/web/login", {
          ...auto,
          credential: "c".repeat(64),
          installation_id: "auto-browser-installation-2",
        })
      ).status,
    ).toBe(401);
    expect(
      sqlite.prepare("SELECT COUNT(*) AS n FROM devices WHERE kind='web'").get()
        ?.n,
    ).toBe(2);
    // Nhiều cửa hàng: đúng mật khẩu thì trả danh sách, chọn rồi vào.
    const now = new Date().toISOString();
    sqlite.exec(
      `INSERT INTO stores VALUES('s2','NT-CN02','CN02',1,'${now}'); INSERT INTO employee_store_assignments VALUES('a2','s2','u1','manager',1,'${now}');`,
    );
    const choose = (await (await send("/auth/web/login", auto)).json()) as {
      choose_store: { id: string }[];
      token?: string;
    };
    expect(choose.token).toBeUndefined();
    expect(choose.choose_store.map((s) => s.id)).toEqual(["s1", "s2"]);
    const second = (await (
      await send("/auth/web/login", { ...auto, store_id: "s2" })
    ).json()) as {
      store_id: string;
      user: { role: string };
      device_id: string;
    };
    expect(second.store_id).toBe("s2");
    expect(second.user.role).toBe("manager");
    expect(second.device_id).not.toBe(one.device_id);
    // Chủ thu hồi trình duyệt: không tự tạo lại.
    sqlite.exec(
      `UPDATE devices SET status='revoked' WHERE id='${one.device_id}'`,
    );
    const blocked = await send("/auth/web/login", { ...auto, store_id: "s1" });
    expect(blocked.status).toBe(403);
    expect(((await blocked.json()) as { code: string }).code).toBe(
      "DEVICE_REVOKED",
    );
    // Tài khoản không có cửa hàng.
    sqlite.exec("UPDATE employee_store_assignments SET active=0");
    expect((await send("/auth/web/login", auto)).status).toBe(403);
  } finally {
    sqlite.close();
  }
});

it("Chủ đặt lại mật khẩu nhân viên: mật khẩu cũ hết hiệu lực, phiên cũ bị đăng xuất, quản lý không đặt cho chủ", async () => {
  const { sqlite, send, login } = await fixture();
  const now = new Date().toISOString();
  const staffProof = "d".repeat(64),
    staffSalt = "e".repeat(64);
  sqlite
    .prepare("INSERT INTO users VALUES(?,?,?,?,?,?,?,?)")
    .run(
      "u2",
      "thungan",
      "Thu ngân",
      await passwordHash(staffProof, staffSalt),
      staffSalt,
      1,
      0,
      now,
    );
  sqlite.exec(
    `INSERT INTO employee_store_assignments VALUES('a2','s1','u2','cashier',1,'${now}');`,
  );
  const cashier = {
    username: "thungan",
    credential: staffProof,
    installation_id: "cashier-browser-installation",
  };
  try {
    const old = (await (await send("/auth/web/login", cashier)).json()) as {
      token: string;
    };
    const owner = (await (await send("/auth/web/login", login)).json()) as {
      token: string;
    };
    const newSalt = "f".repeat(64),
      newProof = "1".repeat(64);
    const reset = { user_id: "u2", salt: newSalt, credential: newProof };
    // Cashier không có quyền nhân sự; không tự đặt lại cho chính mình.
    expect((await send("/staff/password", reset, old.token)).status).toBe(403);
    expect(
      (await send("/staff/password", { ...reset, user_id: "u1" }, owner.token))
        .status,
    ).toBe(400);
    expect((await send("/staff/password", reset, owner.token)).status).toBe(
      200,
    );
    expect((await send("/auth/me", undefined, old.token)).status).toBe(401);
    expect((await send("/auth/web/login", cashier)).status).toBe(401);
    const fresh = await send("/auth/web/login", {
      ...cashier,
      credential: newProof,
    });
    expect(fresh.status).toBe(200);
    expect(
      ((await fresh.json()) as { user: { must_change_password: boolean } }).user
        .must_change_password,
    ).toBe(true);
    expect(
      sqlite
        .prepare(
          "SELECT COUNT(*) AS n FROM audit_logs WHERE action='PASSWORD_RESET' AND entity_id='u2'",
        )
        .get()?.n,
    ).toBe(1);
    // Quản lý không đặt lại mật khẩu cho chủ.
    sqlite.exec(
      "UPDATE employee_store_assignments SET role='manager' WHERE user_id='u2'",
    );
    const manager = (await (
      await send("/auth/web/login", { ...cashier, credential: newProof })
    ).json()) as { token: string };
    expect(
      (
        await send(
          "/staff/password",
          { ...reset, user_id: "u1" },
          manager.token,
        )
      ).status,
    ).toBe(403);
    // Không có ở cửa hàng này.
    expect(
      (
        await send(
          "/staff/password",
          { ...reset, user_id: "ghost" },
          owner.token,
        )
      ).status,
    ).toBe(404);
  } finally {
    sqlite.close();
  }
});

it("Khóa giỏ chỉ ổn định trong đúng tài khoản, quyền, cửa hàng và thiết bị Web", async () => {
  const { sqlite, send, login, env } = await fixture();
  try {
    const key = async (body: typeof login) => {
      const response = await send("/auth/web/login", body);
      expect(response.status).toBe(200);
      return ((await response.json()) as { cart_storage_key?: string })
        .cart_storage_key;
    };
    const first = await key(login);
    expect(first).toBeTruthy();
    sqlite.exec(`INSERT INTO devices(id,store_id,code,name,status,created_at,kind)
      SELECT 'w2',store_id,'W2','Web 2',status,created_at,kind FROM devices WHERE id='w1'`);
    expect(
      await key({
        ...login,
        device_id: "w2",
        installation_id: "second-browser-installation",
      }),
    ).not.toBe(first);
    sqlite.exec(
      "UPDATE employee_store_assignments SET role='cashier' WHERE user_id='u1'",
    );
    expect(await key(login)).not.toBe(first);
    sqlite.exec(
      "UPDATE employee_store_assignments SET role='owner' WHERE user_id='u1'",
    );
    expect(await key(login)).toBe(first);
    env.ENVIRONMENT = "development";
    delete env.SESSION_SECRET;
    expect(await key(login)).toBeUndefined();
  } finally {
    sqlite.close();
  }
});

it("Phiên Web khôi phục sau F5 bằng cookie HttpOnly, có hạn tuyệt đối và bị thu hồi khi đăng xuất/đổi quyền", async () => {
  const { sqlite, send, login, env } = await fixture();
  const restore = (cookie?: string, origin?: string) =>
    worker.fetch(
      new Request("https://api.test/auth/web/restore", {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Client-Schema": String(minimumSyncSchema),
          ...(cookie ? { Cookie: cookie } : {}),
          ...(origin ? { Origin: origin } : {}),
        },
        body: "{}",
      }),
      env,
    );
  try {
    const first = await send("/auth/web/login", login);
    const setCookie = first.headers.get("Set-Cookie") ?? "";
    expect(setCookie).toMatch(
      /^__Host-dphs_restore=[a-f0-9]{64}; Path=\/; Max-Age=\d+; HttpOnly; Secure; SameSite=Strict$/,
    );
    const cookie = setCookie.split(";")[0];
    const auth = (await first.json()) as {
      token: string;
      expires_at: string;
      cart_key: string;
      cart_storage_key: string;
    };
    expect(auth.cart_storage_key).toMatch(/^[a-f0-9]{64}$/);
    expect(auth.cart_storage_key).not.toBe(auth.cart_key);
    expect(
      (await send("/auth/me", undefined, auth.cart_storage_key)).status,
    ).toBe(401);
    expect(auth.cart_key).toMatch(/^[a-f0-9]{64}$/);
    expect(auth.cart_key).not.toBe(auth.token);
    expect(cookie.includes(auth.cart_key)).toBe(false);
    expect(first.headers.get("Cache-Control")).toContain("no-store");
    expect((await send("/auth/me", undefined, auth.cart_key)).status).toBe(401);
    // Cookie không phải token API và không dùng được làm Bearer.
    expect(cookie.includes(auth.token)).toBe(false);
    expect(
      (await send("/auth/me", undefined, cookie.split("=")[1])).status,
    ).toBe(403);
    expect((await restore()).status).toBe(401);
    expect((await restore(cookie, "https://evil.test")).status).toBe(403);
    const restored = await restore(cookie, "https://web.test");
    expect(restored.status).toBe(200);
    expect(restored.headers.get("Cache-Control")).toContain("no-store");
    const next = (await restored.json()) as {
      cart_storage_key: string;
      cart_key: string;
      token: string;
      expires_at: string;
      user: { role: string };
    };
    expect(next.cart_storage_key).toBe(auth.cart_storage_key);
    expect(next.cart_key).toBe(auth.cart_key);
    expect(next.token).not.toBe(auth.token);
    expect(next.expires_at).toBe(auth.expires_at);
    expect((await send("/auth/me", undefined, next.token)).status).toBe(200);
    // Nhiều tab: cùng cookie vẫn khôi phục được.
    expect((await restore(cookie)).status).toBe(200);
    // Đăng xuất thu hồi cả phiên khôi phục và xóa cookie.
    const out = await send("/auth/logout", {}, next.token);
    expect(out.headers.get("Set-Cookie")).toMatch(/Max-Age=0/);
    expect((await restore(cookie)).status).toBe(401);
    // Đăng nhập lại; đổi quyền/khóa tài khoản thu hồi khôi phục.
    const again = await send("/auth/web/login", login);
    const cookie2 = (again.headers.get("Set-Cookie") ?? "").split(";")[0];
    const fresh = (await again.json()) as typeof auth;
    expect(fresh.cart_key).not.toBe(auth.cart_key);
    expect(fresh.cart_storage_key).toBe(auth.cart_storage_key);
    expect((await restore(cookie2)).status).toBe(200);
    sqlite.exec("UPDATE sessions SET revoked=1 WHERE user_id='u1'");
    expect((await restore(cookie2)).status).toBe(401);
    // Hết hạn tuyệt đối.
    const third = await send("/auth/web/login", login);
    const cookie3 = (third.headers.get("Set-Cookie") ?? "").split(";")[0];
    sqlite.exec("UPDATE sessions SET expires_at='2000-01-01T00:00:00.000Z'");
    expect((await restore(cookie3)).status).toBe(401);
    // Thiết bị bị thu hồi.
    sqlite.exec("UPDATE sessions SET expires_at='2999-01-01T00:00:00.000Z'");
    sqlite.exec(
      "UPDATE sessions SET revoked=0 WHERE kind='restore' AND token_hash<>''",
    );
    sqlite.exec("UPDATE devices SET status='revoked' WHERE id='w1'");
    expect((await restore(cookie3)).status).toBe(401);
  } finally {
    sqlite.close();
  }
});
