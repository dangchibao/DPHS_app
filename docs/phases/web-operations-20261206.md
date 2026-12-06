# Web PWA dùng độc lập — phiên đăng nhập và nghiệp vụ bán hàng (06/12/2026)

Mục tiêu: Web PWA tự dùng được để quản lý và bán đồng phục, không chỉ xem số liệu.
Nhánh `web-pwa-redesign-20261206`. Chưa deploy production, chưa đụng native Android/Windows/iOS.

## 1. F5 không phải đăng nhập lại (phiên an toàn)
- Đăng nhập Web tạo thêm một phiên loại `restore` (bảng `sessions`, không cần migration). Máy chủ trả cookie
  `__Host-dphs_restore` (HttpOnly, Secure, SameSite=Strict, Path=/), tuổi đúng bằng hạn tuyệt đối 8 giờ của phiên.
- `POST /auth/web/restore`: chỉ chấp nhận khi có header `X-Client-Schema` và `Origin` đúng; kiểm phiên chưa thu hồi/hết hạn,
  người dùng/phân công/trình duyệt/cửa hàng còn hoạt động, bản cài đặt khớp, chưa bị đóng băng; cấp phiên `interactive` mới với
  **cùng hạn tuyệt đối** (không kéo dài vô hạn). Nhiều tab cùng khôi phục được (cookie không xoay).
- Token vẫn chỉ nằm trong RAM; cookie không dùng làm Bearer được (403 `TOKEN_SCOPE`).
- Đăng xuất, đổi mật khẩu, khóa/đổi vai trò nhân viên, thu hồi trình duyệt đều thu hồi cả phiên `restore`.
- Dart: `CloudApi.restoreWeb()`, `WebPortal.restoreOnStart` (mặc định chạy trên Web).
- Test: `api/test/web_auth.test.ts` (3), `app/test/web_session_test.dart` (khôi phục có/không cookie).

## 2. Quầy trình duyệt (thiết kế nghiệp vụ Web)
Trigger migration 0025 cấm trình duyệt ghi sổ kho (`WEB_STOCK_FORBIDDEN`). Thay vì gỡ trigger (ảnh hưởng native),
mọi thao tác bán/kho của Web được ghi dưới **quầy trình duyệt** của cửa hàng: thiết bị native ảo
`web-counter-<store_id>` (mã `WEB`, tên "Quầy trình duyệt"), tự tạo lần đầu, `installation_hash` ngẫu nhiên nên
không ai đăng nhập vào được. Nhờ vậy:
- Kho quầy đi qua đúng `stock_movements` / `device_stock_allocations`, trigger tồn kho vẫn bảo vệ.
- Máy native nhận đồng bộ hóa đơn Web như hóa đơn của một máy khác; số hóa đơn dạng `HD-<cửa hàng>-WEB-<ngày>-<số>`.
- `Actor.online_proxy` cho phép quầy thu nợ/trả hàng/cập nhật may cho chứng từ của máy khác
  (`collections.ts`, `returns.ts`, `tailoring.ts`). Người dùng thật (`user_id`, vai trò) vẫn được giữ cho RBAC và audit.
- Máy chủ tự dựng bản ghi từ giá/tồn đã xác thực rồi gọi lại `push()` của đồng bộ: mọi validator (giá, tổng, kho, công nợ,
  trần giảm giá thu ngân, idempotency) áp dụng y như native.

## 3. API Web mới (api/src/web_ops.ts, web_returns.ts, web_orders.ts)
| Đường dẫn | Quyền | Việc |
|---|---|---|
| `GET /web/sell/products` | sell | Sản phẩm, giá, tồn quầy, số đang giữ |
| `POST /web/sell/checkout` | sell | Bán hàng (tiền mặt/chuyển khoản, giảm giá, bán nợ, giao hàng giữ qua `reservation_id`) |
| `GET /web/invoices` | sell | Danh sách (mã/khách/ngày) và chi tiết (`?id=`) |
| `GET/POST /web/customers` | sell | Danh sách + công nợ, thêm/sửa khách |
| `GET/POST /web/stock` | stock | Tồn cửa hàng/quầy, nhập hàng, điều chỉnh |
| `GET/POST /web/debts` | collect | Nợ theo khách/hóa đơn, thu nợ từng phần (chặn thu vượt) |
| `GET/POST /web/returns` | returns (+voidInvoice) | Tra hóa đơn, tính chênh lệch (`quote`), đổi/trả/hủy |
| `GET/POST /web/reservations` | reserve (+sell) | Giữ hàng, giải phóng; giao hàng qua checkout |
| `GET/POST /web/tailoring` | tailoring (+sell) | Bảng phụ thu, nhận đơn may + tiền cọc, tiến độ |

Mọi yêu cầu ghi có `id` do trình duyệt sinh (UUID v7) → gửi lại không tạo trùng. Lỗi trả tiếng Việt qua `ApiError`.
Giới hạn hiện có: giữ hàng/giải phóng/giao chỉ cho phiếu do Web lập (phiếu máy khác chỉ xem, hãy xử lý trên máy đó).
Số dư công nợ tính từ `receivable_ledger` (có cả bút toán cấn nợ khi trả hàng).

## 4. Giao diện (Design System mới)
`web_ops_widgets.dart` (ProductPicker quét mã + Enter, CustomerPicker, MoneyField, OpsDialog),
`web_pos_page.dart`, `web_invoices_page.dart`, `web_customers_page.dart`, `web_debts_page.dart`, `web_stock_page.dart`,
`web_returns_page.dart` (ReturnFlowDialog dùng chung cho hủy hóa đơn), `web_reservations_page.dart`, `web_tailoring_page.dart`.
Menu Web nhóm "Bán hàng" (Bán hàng, Hóa đơn, Khách hàng, Giữ hàng, Đổi trả, May riêng) theo quyền; Kho hàng/Công nợ/May riêng
dùng trang thao tác khi có quyền, ngược lại rơi về trang báo cáo chỉ xem.

## 5. Bảng giá, khuyến mãi, voucher trên Web
- `GET /web/rules`: danh sách bảng giá/khuyến mãi đang hiệu lực (`kind`, `needs_voucher`, `school_only`); luật chỉ áp cho trường bị ẩn.
- `POST /web/sell/checkout` nhận thêm `price_list_id`, `promotion_id`, `voucher`, `quote:true`. Máy chủ dùng chính
  `commercial.ts` (`eligible`, `priceListItems`, `promotionDiscount`) như native: khuyến mãi không cộng với giảm tay khi đã
  dùng bảng giá, phần trăm theo basis point, voucher viết hoa. `quote:true` chỉ tính, không ghi sổ.
- Màn Bán hàng: chọn bảng giá/khuyến mãi, ô voucher, tính lại tổng ở máy chủ (debounce 400 ms), dòng "Khuyến mãi", chặn bán khi luật không hợp lệ.

## 6. Kiểm chứng
- API: `npx vitest run` 45 file/192 test đạt (thêm `web_ops.test.ts` 4, `web_orders.test.ts` 6 gồm luật thương mại), `npx tsc --noEmit` sạch.
- Flutter: `flutter analyze` sạch; `web_ops_pages_test`, `web_menu_test`, `web_session_test` đạt (12 test).
- `flutter build web --release` đạt; ZIP staging `artifacts/releases/ngoc-thanh-web-0.7.0-staging.zip` (78 file) đã đóng gói lại. Chưa deploy.

## 7. Chưa có trên Web (chưa hoàn tất phạm vi — bàn giao việc tiếp)
1. Chuyển kho giữa quầy/cửa hàng (`transfers.ts`: đề nghị, nhận, chênh lệch) — hiện hàng vào quầy bằng "Nhập hàng".
2. Combo (`combos.ts`) trong Bán hàng — `conditions.combos` đang để `false` ở checkout Web.
3. Trường/lớp/học sinh và bán theo trường (`schools`): luật chỉ dành cho trường bị loại khỏi Web.
4. Chấm công (`attendance.ts`); tính lương thủ công mới có xem.
5. In/xuất PDF hóa đơn, trạng thái sao lưu.
6. Kiểm thử trình duyệt thật với API staging có dữ liệu QA (chưa chạy: không deploy, không dùng dữ liệu thật); chưa có widget test riêng cho khối "Ưu đãi" ở Bán hàng (API đã có test).
Thay đổi chưa commit/push trên nhánh `web-pwa-redesign-20261206` (PR #2).
