import { auditArchives, archiveObject } from "./audit_archives";
import { webPayroll, webPayrollCommand } from "./web_payroll";
import { webCatalog } from "./web_catalog";
import {
  webSellProducts,
  webRules,
  webCheckout,
  webInvoices,
  webCustomers,
  webStock,
} from "./web_ops";
import { webDebts } from "./web_debts";
import { webReturns } from "./web_returns";
import { webReservations, webTailoring } from "./web_orders";
import { webCombos } from "./web_commerce";
import { webAttendance } from "./web_attendance";
import { webShift } from "./web_shift";
import { webBackup } from "./web_backup";
import { webPricing } from "./web_pricing";
import { webSizes } from "./web_sizes";
import { webBank } from "./web_bank";
import { webStore } from "./web_store";
import { webTailoringRules } from "./web_tailoring_rules";
import { webSchools } from "./web_schools";
import { webTransfers } from "./web_transfers";
import { auditRead } from "./audit_reader";
import {
  authenticate,
  bootstrap,
  login,
  staff,
  resetStaffPassword,
  challenge,
  restoreWeb,
  clearRestoreCookie,
} from "./auth";
import { ApiError } from "./security";
import { push, pull } from "./sync";
import { directory } from "./directory";
import { auditStatement } from "./audit";
import { readJsonBody } from "./request";
import { management, enrollDevice } from "./management";
import { minimumSyncSchema, minimumWebSchema } from "./config";
import { refreshReports } from "./report_refresh";
import { reportExport } from "./report_export";
import { media } from "./media";
import { usage } from "./usage";
import { handoffRequests, handoffAck } from "./staff_handoffs";
import {
  reportOptions,
  reportDaily,
  reportDetails,
  rebuildReports,
} from "./reports";
import {
  payrollViewPreview,
  payrollPull,
  payrollPush,
  syncCheckpoint,
} from "./payroll";
import { passwordHash, constantEqual, credential } from "./security";
export interface Env {
  DB: D1Database;
  ENVIRONMENT: string;
  ALLOWED_ORIGIN: string;
  SESSION_SECRET?: string;
  BOOTSTRAP_PASSWORD?: string;
  AUDIT_ARCHIVES?: R2Bucket;
  IMAGES?: R2Bucket;
  CLOUDFLARE_ACCOUNT_ID?: string;
  CF_ANALYTICS_TOKEN?: string;
  CLOUD_BUDGET_JSON?: string;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const origin = request.headers.get("Origin");
    const headers: Record<string, string> = {
      Vary: "Origin",
      "X-Content-Type-Options": "nosniff",
      "Cache-Control": "no-store",
    };
    if (origin === env.ALLOWED_ORIGIN) {
      headers["Access-Control-Allow-Origin"] = origin;
      headers["Access-Control-Allow-Headers"] =
        "Authorization, Content-Type, X-Client-Schema, X-Mutation-ID";
      headers["Access-Control-Allow-Methods"] = "GET, POST, PUT, OPTIONS";
    }
    if (request.method === "OPTIONS")
      return new Response(null, { status: 204, headers });
    try {
      const response = await route(request, env);
      for (const [key, value] of Object.entries(headers))
        response.headers.set(key, value);
      return response;
    } catch (error) {
      if (/audit_archive_valid|ARCHIVE_IMMUTABLE/.test(String(error)))
        return Response.json(
          {
            error:
              "Lô lưu trữ đã đổi. Tải lại trước khi tiếp tục; log chưa bị giảm nếu transaction thất bại.",
            code: "AUDIT_ARCHIVE_CHANGED",
          },
          { status: 409, headers },
        );
      if (/staff_handoff_valid|STAFF_HANDOFF_IMMUTABLE/.test(String(error)))
        return Response.json(
          {
            error:
              "Dữ liệu bàn giao đã đổi hoặc còn máy chưa xác nhận. Tải lại trước khi tiếp tục.",
            code: "STAFF_HANDOFF_CHANGED",
          },
          { status: 409, headers },
        );
      if (error instanceof ApiError)
        return Response.json(
          { error: error.message, code: error.code },
          { status: error.status, headers },
        );
      const message = String(error);
      // Chỉ khi chạy local: giúp lập trình viên thấy nguyên nhân lỗi 500/409.
      if (env.ENVIRONMENT === "development") console.error(message);
      if (/STORE_ID_CONFLICT|STORE_REFERENCE_CONFLICT/.test(message))
        return Response.json(
          {
            error: "Dữ liệu hoặc tham chiếu thuộc cửa hàng khác.",
            code: "STORE_CONFLICT",
          },
          { status: 409, headers },
        );
      if (/DEVICE_IDENTITY/.test(message))
        return Response.json(
          {
            error:
              "Thiết bị đã gắn với một máy cài đặt khác. Cần đăng ký thiết bị mới.",
            code: "DEVICE_IDENTITY",
          },
          { status: 409, headers },
        );
      if (
        /exceeded.*(?:row read|row write|daily)|SQLITE_FULL|quota|Error 1027/i.test(
          message,
        )
      )
        return Response.json(
          {
            error: "Cloud đạt giới hạn. Dữ liệu vẫn được giữ trên thiết bị.",
            code: "CLOUD_LIMIT",
          },
          { status: 503, headers },
        );
      if (
        /INSUFFICIENT_STOCK|INSUFFICIENT_DEVICE_ALLOCATION|INSUFFICIENT_AVAILABLE_STOCK/.test(
          message,
        )
      )
        return Response.json(
          {
            error: "Không đủ tồn hoặc phân bổ bán của thiết bị.",
            code: "STOCK_CONFLICT",
          },
          { status: 409, headers },
        );
      if (
        /RECEIVABLE_OVERPAYMENT|PRICE_VERSION_CONFLICT|COMBO_VERSION_CONFLICT|COMMERCIAL_VERSION_CONFLICT|TAILORING_VERSION_CONFLICT|ATTENDANCE_PERIOD_LOCKED/.test(
          message,
        )
      )
        return Response.json(
          {
            error:
              "Công nợ, giá hoặc kỳ công vừa thay đổi ở nơi khác. Tải lại và đối chiếu trước khi thử lại.",
            code: "BUSINESS_CONFLICT",
          },
          { status: 409, headers },
        );
      // Hai quầy cùng xử lý một phiếu: trigger đã hủy trọn lô của bên đến sau.
      const changed = [
        [
          /UNIQUE constraint failed: product_variants\.sku/,
          "DATA_CONFLICT",
          "Mã hàng (SKU) này đã dùng cho mặt hàng khác.",
        ],
        [
          /UNIQUE constraint failed: product_variants\.barcode/,
          "DATA_CONFLICT",
          "Mã vạch này đã dùng cho mặt hàng khác.",
        ],
        [
          /UNIQUE constraint failed: product_variants\.product_id/,
          "DATA_CONFLICT",
          "Sản phẩm này đã có đúng size, màu và đơn vị đó.",
        ],
        [
          /RETURN_QUANTITY_CONFLICT|RETURN_REFERENCE_CONFLICT|RETURN_CREDIT_REFERENCE/,
          "RETURN_CHANGED",
          "Hóa đơn này vừa được đổi/trả hoặc thu nợ ở quầy khác. Mở lại hóa đơn để xem số hàng còn trả được.",
        ],
        [
          /TAILOR_STEP_ORDER|TAILOR_DOCUMENT_REQUIRED|TAILOR_CANCELLED|TAILOR_HANDED_OVER|UNIQUE constraint failed: document_events\./,
          "DOCUMENT_CHANGED",
          "Trạng thái phiếu vừa được cập nhật ở quầy khác. Mở lại phiếu để kiểm tra.",
        ],
        [
          /RESERVATION_(?:REFERENCE|RELEASE_REFERENCE|CONSUME_REFERENCE|INCOMPLETE)|UNIQUE constraint failed: reservation_events\./,
          "DOCUMENT_CHANGED",
          "Phiếu giữ hàng vừa được giao hoặc giải phóng ở quầy khác. Mở lại phiếu để kiểm tra.",
        ],
        [
          /TRANSFER_REFERENCE|TRANSFER_STOCK|UNIQUE constraint failed: transfer_(?:receipts|deliveries|events)\./,
          "DOCUMENT_CHANGED",
          "Phiếu chuyển kho vừa thay đổi. Tải lại danh sách để kiểm tra.",
        ],
      ] as const;
      for (const [pattern, code, error] of changed)
        if (pattern.test(message))
          return Response.json({ error, code }, { status: 409, headers });
      if (/VARIANT_PRODUCT_CONFLICT/.test(message))
        return Response.json(
          {
            error:
              "Không đổi sản phẩm gốc của biến thể đã có. Hãy tạo biến thể mới.",
            code: "VARIANT_IDENTITY",
          },
          { status: 409, headers },
        );
      if (
        /UNIQUE constraint failed|FOREIGN KEY constraint failed/.test(message)
      )
        return Response.json(
          {
            error:
              "Dữ liệu bị trùng mã hoặc vừa được ghi ở nơi khác. Tải lại và đối chiếu trước khi thử lại.",
            code: "DATA_CONFLICT",
          },
          { status: 409, headers },
        );
      return Response.json(
        {
          error: "Không thể xử lý yêu cầu. Dữ liệu chưa được xác nhận.",
          code: "SERVER_ERROR",
        },
        { status: 500, headers },
      );
    }
  },
} satisfies ExportedHandler<Env>;

async function route(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  if (url.pathname === "/health" && request.method === "GET") {
    // Đọc từ chính D1 để thấy ngay khi máy chủ chưa chạy migration mới.
    const applied = await env.DB.prepare(
      "SELECT MAX(version) AS version FROM schema_metadata",
    ).first<{ version: number }>();
    return Response.json({
      ok: true,
      service: "Đồng phục Ngọc Thanh",
      schemaVersion: applied?.version ?? 0,
    });
  }
  const readBody = () => readJsonBody(request);
  if (
    url.pathname.startsWith("/staff/handoffs") &&
    (!Number.isSafeInteger(Number(request.headers.get("X-Client-Schema"))) ||
      Number(request.headers.get("X-Client-Schema")) < 30)
  )
    throw new ApiError(
      401,
      "Cần cập nhật ứng dụng để bàn giao quyền.",
      "CLIENT_UPGRADE_REQUIRED",
    );
  if (
    [
      "/auth/login",
      "/auth/web/login",
      "/auth/web/restore",
      "/directory",
      "/sync/push",
      "/sync/pull",
      "/sync/checkpoint",
      "/payroll/push",
      "/payroll/pull",
      "/payroll/preview",
    ].includes(url.pathname) ||
    url.pathname.startsWith("/reports/") ||
    url.pathname.startsWith("/web/") ||
    url.pathname.startsWith("/audit/") ||
    url.pathname.startsWith("/media/")
  ) {
    const schema = Number(request.headers.get("X-Client-Schema") ?? "0");
    const minimum = url.pathname.startsWith("/sync/")
      ? minimumSyncSchema
      : minimumWebSchema;
    if (!Number.isSafeInteger(schema) || schema < minimum) {
      throw new ApiError(
        401,
        "Cần cập nhật ứng dụng trước khi đồng bộ dữ liệu mới. Dữ liệu đang chờ vẫn được giữ trên máy.",
        "CLIENT_UPGRADE_REQUIRED",
      );
    }
  }
  if (url.pathname === "/devices/enroll" && request.method === "POST")
    return enrollDevice(env.DB, await readBody());
  if (
    url.pathname.startsWith("/media/") &&
    ["GET", "PUT"].includes(request.method)
  )
    return media(
      env,
      await authenticate(
        request,
        env,
        request.method === "PUT" ? "catalog" : undefined,
        request.method === "PUT" ? "sync" : "interactive",
      ),
      request,
      url.pathname.slice(7),
    );
  if (
    url.pathname === "/management" &&
    ["GET", "POST"].includes(request.method)
  )
    return management(
      env.DB,
      await authenticate(request, env, "configure"),
      request.method === "POST" ? await readBody() : undefined,
    );
  if (url.pathname === "/auth/bootstrap" && request.method === "POST")
    return bootstrap(env, await readBody());
  if (url.pathname === "/auth/login" && request.method === "POST")
    return login(env, await readBody(), request);
  if (url.pathname === "/auth/web/login" && request.method === "POST")
    return login(env, await readBody(), request, true);
  if (url.pathname === "/auth/web/restore" && request.method === "POST")
    return restoreWeb(env, request);
  if (url.pathname === "/auth/challenge" && request.method === "POST")
    return challenge(env, await readBody(), request);
  if (url.pathname === "/auth/me" && request.method === "GET")
    return Response.json(await authenticate(request, env));
  if (
    ["/audit/read", "/audit/options"].includes(url.pathname) &&
    request.method === "GET"
  )
    return auditRead(env.DB, await authenticate(request, env, "audit"), url);
  if (
    url.pathname === "/web/catalog" &&
    ["GET", "POST"].includes(request.method)
  )
    return webCatalog(
      env.DB,
      await authenticate(request, env, "catalog"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (url.pathname === "/web/sell/products" && request.method === "GET")
    return webSellProducts(
      env.DB,
      await authenticate(request, env, "sell"),
      url,
    );
  if (url.pathname === "/web/sell/checkout" && request.method === "POST")
    return webCheckout(
      env.DB,
      await authenticate(request, env, "sell"),
      await readBody(),
    );
  if (url.pathname === "/web/rules" && request.method === "GET")
    return webRules(env.DB, await authenticate(request, env, "sell"));
  if (url.pathname === "/web/invoices" && request.method === "GET")
    return webInvoices(env.DB, await authenticate(request, env, "sell"), url);
  if (
    url.pathname === "/web/customers" &&
    ["GET", "POST"].includes(request.method)
  )
    return webCustomers(
      env.DB,
      await authenticate(request, env, "sell"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (url.pathname === "/web/stock" && ["GET", "POST"].includes(request.method))
    return webStock(
      env.DB,
      await authenticate(request, env, "stock"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (url.pathname === "/web/shift" && request.method === "GET")
    return webShift(env.DB, await authenticate(request, env), url);
  if (url.pathname === "/web/debts" && ["GET", "POST"].includes(request.method))
    return webDebts(
      env.DB,
      await authenticate(request, env, "collect"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/returns" &&
    ["GET", "POST"].includes(request.method)
  )
    return webReturns(
      env.DB,
      await authenticate(request, env, "returns"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/reservations" &&
    ["GET", "POST"].includes(request.method)
  )
    return webReservations(
      env.DB,
      await authenticate(request, env, "reserve"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/tailoring" &&
    ["GET", "POST"].includes(request.method)
  )
    return webTailoring(
      env.DB,
      await authenticate(request, env, "tailoring"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/tailoring-rules" &&
    ["GET", "POST"].includes(request.method)
  )
    return webTailoringRules(
      env.DB,
      await authenticate(request, env),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (url.pathname === "/web/bank" && ["GET", "POST"].includes(request.method))
    return webBank(
      env.DB,
      await authenticate(request, env),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (url.pathname === "/web/store" && ["GET", "POST"].includes(request.method))
    return webStore(
      env.DB,
      await authenticate(request, env),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (url.pathname === "/web/sizes" && ["GET", "POST"].includes(request.method))
    return webSizes(
      env.DB,
      await authenticate(request, env),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/pricing" &&
    ["GET", "POST"].includes(request.method)
  )
    return webPricing(
      env.DB,
      await authenticate(request, env),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/backup" &&
    ["GET", "POST"].includes(request.method)
  )
    return webBackup(
      env.DB,
      await authenticate(request, env, "configure"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/attendance" &&
    ["GET", "POST"].includes(request.method)
  )
    return webAttendance(
      env.DB,
      await authenticate(request, env, "attendance"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/schools" &&
    ["GET", "POST"].includes(request.method)
  )
    return webSchools(
      env.DB,
      await authenticate(request, env),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/combos" &&
    ["GET", "POST"].includes(request.method)
  )
    return webCombos(
      env.DB,
      await authenticate(request, env),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname === "/web/transfers" &&
    ["GET", "POST"].includes(request.method)
  )
    return webTransfers(
      env.DB,
      await authenticate(request, env, "stock"),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (url.pathname === "/web/payroll" && request.method === "GET")
    return webPayroll(env.DB, await authenticate(request, env, "payroll"), url);
  if (url.pathname === "/web/payroll" && request.method === "POST")
    return webPayrollCommand(
      env.DB,
      await authenticate(request, env, "payroll"),
      await readBody(),
    );
  if (
    url.pathname === "/audit/archives" &&
    ["GET", "POST"].includes(request.method)
  )
    return auditArchives(
      env,
      await authenticate(
        request,
        env,
        request.method === "POST" ? "configure" : "audit",
      ),
      url,
      request.method === "POST" ? await readBody() : undefined,
    );
  if (
    url.pathname.startsWith("/audit/archives/") &&
    ["GET", "PUT"].includes(request.method)
  )
    return archiveObject(
      env,
      await authenticate(
        request,
        env,
        request.method === "PUT" ? "configure" : "audit",
      ),
      url.pathname.slice(16),
      request,
    );
  if (url.pathname === "/usage" && request.method === "GET")
    return usage(env, await authenticate(request, env, "configure"));
  if (
    url.pathname === "/staff/handoffs" &&
    ["GET", "POST"].includes(request.method)
  ) {
    const actor = await authenticate(request, env, "staff");
    return handoffRequests(
      env.DB,
      actor,
      request.method === "POST" ? await readBody() : undefined,
      (body) => staff(env, actor, body),
    );
  }
  if (url.pathname === "/staff/handoffs/ack" && request.method === "POST")
    return handoffAck(
      env.DB,
      await authenticate(request, env, undefined, "sync"),
      await readBody(),
    );
  if (url.pathname === "/directory" && request.method === "GET")
    return directory(
      env.DB,
      await authenticate(request, env),
      env.IMAGES !== undefined,
    );
  if (url.pathname === "/reports/options" && request.method === "GET")
    return reportOptions(env.DB, await authenticate(request, env, "reports"));
  if (url.pathname === "/reports/export" && request.method === "POST")
    return reportExport(
      env.DB,
      await authenticate(request, env, "reports"),
      await readBody(),
    );
  if (url.pathname === "/reports/daily" && request.method === "GET")
    return reportDaily(
      env.DB,
      await authenticate(request, env, "reports"),
      url,
    );
  if (url.pathname === "/reports/refresh" && request.method === "GET")
    return refreshReports(
      env.DB,
      await authenticate(request, env, "reports"),
      url,
    );
  if (url.pathname === "/reports/details" && request.method === "GET")
    return reportDetails(
      env.DB,
      await authenticate(request, env, "reports"),
      url,
    );
  if (url.pathname === "/reports/rebuild" && request.method === "POST")
    return rebuildReports(
      env.DB,
      await authenticate(request, env, "configure"),
      await readBody(),
    );
  if (url.pathname === "/sync/checkpoint" && request.method === "POST")
    return syncCheckpoint(
      env.DB,
      await authenticate(request, env),
      await readBody(),
    );
  if (url.pathname === "/payroll/push" && request.method === "POST")
    return payrollPush(
      env.DB,
      await authenticate(request, env, "payroll", "sync"),
      await readBody(),
    );
  if (url.pathname === "/payroll/pull" && request.method === "GET")
    return payrollPull(
      env.DB,
      await authenticate(request, env, "payroll"),
      url,
    );
  if (url.pathname === "/payroll/preview" && request.method === "GET")
    return Response.json(
      await payrollViewPreview(
        env.DB,
        await authenticate(request, env, "payroll"),
        url.searchParams.get("employee_id"),
        url.searchParams.get("month"),
      ),
    );
  if (url.pathname === "/auth/logout" && request.method === "POST") {
    const actor = await authenticate(request, env);
    await env.DB.batch([
      env.DB.prepare("UPDATE sessions SET revoked=1 WHERE id=?").bind(
        actor.session_id,
      ),
      // Đăng xuất Web cũng thu hồi phiên khôi phục của đúng trình duyệt này.
      env.DB.prepare(
        "UPDATE sessions SET revoked=1 WHERE user_id=? AND store_id=? AND device_id=? AND kind='restore'",
      ).bind(actor.user_id, actor.store_id, actor.device_id),
      await auditStatement(env.DB, actor, "LOGOUT", actor.user_id, "Đăng xuất"),
    ]);
    return Response.json(
      { ok: true },
      actor.device_kind === "web"
        ? { headers: { "Set-Cookie": clearRestoreCookie() } }
        : undefined,
    );
  }
  if (url.pathname === "/auth/password" && request.method === "POST") {
    const actor = await authenticate(request, env),
      body = await readBody();
    const user = await env.DB.prepare(
      "SELECT password_hash,salt FROM users WHERE id=?",
    )
      .bind(actor.user_id)
      .first<{ password_hash: string; salt: string }>();
    if (
      !user ||
      !constantEqual(
        await passwordHash(credential(body.old_credential), user.salt),
        user.password_hash,
      )
    )
      throw new ApiError(400, "Mật khẩu cũ không đúng.");
    const salt = credential(body.salt),
      hash = await passwordHash(credential(body.credential), salt);
    await env.DB.batch([
      env.DB.prepare(
        "UPDATE users SET password_hash=?,salt=?,must_change_password=0,updated_at=? WHERE id=?",
      ).bind(hash, salt, new Date().toISOString(), actor.user_id),
      env.DB.prepare(
        "UPDATE sessions SET revoked=1 WHERE user_id=? AND id<>?",
      ).bind(actor.user_id, actor.session_id),
      await auditStatement(
        env.DB,
        actor,
        "PASSWORD_CHANGE",
        actor.user_id,
        "Người dùng đổi mật khẩu",
      ),
    ]);
    return Response.json({ ok: true });
  }
  if (url.pathname === "/sync/push" && request.method === "POST")
    return push(
      env.DB,
      await authenticate(request, env, undefined, "sync"),
      await readBody(),
    );
  if (url.pathname === "/sync/pull" && request.method === "GET")
    return pull(env.DB, await authenticate(request, env), url);
  if (url.pathname === "/staff/password" && request.method === "POST")
    return resetStaffPassword(
      env,
      await authenticate(request, env, "staff"),
      await readBody(),
    );
  if (url.pathname === "/staff" && ["GET", "POST"].includes(request.method)) {
    const actor = await authenticate(request, env, "staff");
    return staff(
      env,
      actor,
      request.method === "POST" ? await readBody() : undefined,
    );
  }
  return Response.json({ error: "Không tìm thấy chức năng." }, { status: 404 });
}
