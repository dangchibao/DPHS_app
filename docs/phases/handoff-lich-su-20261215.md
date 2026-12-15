> Bản lưu `HANDOFF.md` đến 13/12/2026. Chỉ mở khi cần tra lịch sử, không dùng làm việc tiếp theo.

# HANDOFF — Đồng phục Ngọc Thanh (cập nhật 06/12/2026)

## Mục tiêu
Phần mềm bán đồng phục: Windows/Android offline-first (Flutter + Drift/SQLite), Web quản lý online, API Cloudflare Workers + D1. Hoàn thiện tính năng, nghiệp vụ, UI/UX cho người dùng không rành công nghệ. Quy tắc gốc: [AGENTS.md](../../AGENTS.md), lệnh: [README.md](../../README.md).

## Tiến độ hiện tại
- Bản 0.7.0+7, schema 30; tính năng chính đã có (POS, kho, hóa đơn, đổi trả, cọc/công nợ, combo, trường/lớp, may riêng, giữ hàng, lương, báo cáo, đồng bộ, backup).
- Lượt 05/12: rà soát tĩnh + cải thiện UI/UX, chi tiết ở [docs/phases/ux-static-review-20261205.md](ux-static-review-20261205.md).
- Kiểm chứng đã chạy giữa lượt: `flutter analyze` sạch; toàn bộ `flutter test` 249 đạt/1 lỗi (backup_test khóa file) — lỗi này dẫn tới sửa bug thật bên dưới. Sau sửa **chưa chạy lại** toàn bộ (chủ yêu cầu tạm dừng test/build).

## Thay đổi đã thực hiện (chưa commit)
- `app/lib/core/friendly_error.dart`, `app/lib/core/format.dart`: thông báo lỗi gọn, ngày giờ dd/MM/yyyy giờ VN.
- `app/lib/features/shell/workspace.dart` + `workspace_dialogs.dart`: menu ngăn kéo nhóm theo quyền, điều hướng theo id trang, xác nhận đăng xuất, banner nhắc đổi mật khẩu (chỉ nhắc, không bắt buộc — chủ đã chốt), dialog kho Nhập hàng/Điều chỉnh, lọc hàng sắp hết.
- `app/lib/features/pos/pos_page.dart`: nhập số lượng, xóa giỏ có xác nhận, chặn giảm giá > tiền hàng.
- `app/lib/features/pos/invoices_page.dart`, `sales_service.dart`: tìm mã + lọc theo ngày (giờ VN).
- `app/lib/features/debt/debts_page.dart`: tìm kiếm, tổng nợ.
- `app/lib/features/web/web_portal.dart`: menu Web nhóm/biểu tượng, menu cố định ≥1000px, tiêu đề trang, xác nhận đăng xuất, nhắc đổi mật khẩu.
- `app/lib/main.dart`: theme thống nhất.
- **Sửa bug dữ liệu** `app/lib/core/backup/backup_native.dart` `_pack`: `await encoder.close()` (archive 4.x trả Future; trước đó ZIP có thể chưa ghi xong khi đổi tên/mã hóa).
- Test mới chưa chạy: `app/test/web_menu_test.dart`.
- Đổi trả (`returns_page.dart`), giữ hàng (`reservations_page.dart`), chuyển kho (`transfers_page.dart`), may riêng (`tailoring_page.dart`): xác nhận thao tác không hoàn tác, chặn đóng khi đang lưu, ngày dễ đọc, lọc/trạng thái màu. Test UI cập nhật: `return_ui_test.dart`, `transfers_ui_test.dart`.
- Thay thế `e.toString()` bằng `friendlyError(e)` ở hầu hết màn hình.

- Ảnh giao diện: `app/test/screenshots_test.dart` (xem phase 05/12). Đã bỏ ký tự "→" (font không có), thêm nút lịch cho ô ngày báo cáo (`app/lib/core/date_field.dart`). analyze sạch, 252/252 test đạt.
- Lượt cuối 05/12: ngày giờ thô còn sót (backup, nhật ký lưu trữ, bàn giao, trường, phiếu lương) dùng `formatDateTime`; banner đổi mật khẩu rút gọn. Đã rà hết các màn native/Web, không còn việc UI/UX nào chắc chắn cần sửa.

- **06/12 — mục tiêu mới: ưu tiên Web PWA** (Android/Windows tạm dừng, không cài SDK/NDK). PR #1 đã merge (CI 2/2). Đã làm: service worker tối giản + trang mất mạng, banner mất mạng/phiên bản mới (`web_status.dart`), manifest đủ trường, thông báo lỗi mạng, đóng gói `artifacts/releases/ngoc-thanh-web-0.7.0-staging.zip`. Chi tiết: [web-pwa-20261206.md](web-pwa-20261206.md). Cần PowerShell 7 (`pwsh`) để chạy script đóng gói — đã cài.

- **06/12 — thiết kế lại toàn diện Web PWA** (nhánh `web-pwa-redesign-20261206`, chưa commit): hệ thống thiết kế `app/lib/core/ui/`, đăng nhập mới, menu nhóm theo quyền, trang mới Tổng quan/Kho hàng/Công nợ/May riêng, làm lại Báo cáo, Sản phẩm, Nhân viên, Lương, Cửa hàng và máy, Nhật ký, Giới hạn sử dụng, Đổi mật khẩu. analyze sạch, test trọng điểm đạt, trình duyệt thật đã kiểm đăng nhập/PWA. ZIP staging đã đóng gói lại (SHA-256 trong doc). Chi tiết và danh sách nghiệp vụ chưa có API Web: [web-redesign-20261206.md](web-redesign-20261206.md).

- **06/12 — Web PWA dùng độc lập** (nhánh trên, PR #2, đã commit): F5 không đăng nhập lại (cookie HttpOnly `__Host-dphs_restore` + `POST /auth/web/restore`, hạn tuyệt đối 8h, thu hồi khi đăng xuất/đổi mật khẩu/khóa nhân viên); nghiệp vụ Web thật qua "Quầy trình duyệt" (thiết bị native ảo `web-counter-<store>`, `Actor.online_proxy`, máy chủ dựng bản ghi rồi gọi `push()` nên mọi validator/trigger/audit giữ nguyên): Bán hàng (+bảng giá/khuyến mãi/voucher), Hóa đơn, Khách hàng, Kho (nhập/điều chỉnh), Công nợ (thu nợ), Đổi trả/hủy/đổi size, Giữ hàng, May riêng + tiền cọc. API `api/src/web_ops.ts`, `web_returns.ts`, `web_orders.ts`; UI `app/lib/features/web/web_*_page.dart`. Kiểm: API 192 test, tsc sạch, analyze sạch, 12 test Flutter trọng điểm, build web + ZIP staging. Chi tiết và danh sách: [web-operations-20261206.md](web-operations-20261206.md).

- **06/12 — hoàn thiện Web PWA (đã commit + push lên PR #2)**: chuyển kho, combo, trường/lớp/học sinh + bán theo học sinh/trường, chấm công, in/PDF hóa đơn, bảng giá & khuyến mãi, bảng size, phụ thu may, in tem mã vạch, sao lưu & dữ liệu (xem + xuất Excel có nhật ký), chống giao dịch trùng khi mất mạng (`processed()`), sửa mã thiết bị quầy khi có nhiều cửa hàng, menu nhóm Kinh doanh/Danh mục. API 53 file/200 test đạt, tsc + analyze sạch, 33 test Flutter `web_*` đạt. Phần chưa làm so với native nằm ở mục 10 của tài liệu trên (QR chuyển khoản, bàn giao nhân viên, kho nhật ký, QA trình duyệt thật).

- **06/12 — chốt Web PWA + môi trường QA** (nhánh trên, PR #2): tài khoản ngân hàng & QR (`web_bank.ts`), chuyển kho Web độc lập (tự tạo quầy nhận), chặn xung đột bảng size (`STALE_VERSION`), sửa sao lưu tự động bị kẹt khóa từ 24/11 (`free_d1_backup.py`, đã chạy lại + kiểm khôi phục đạt), và 3 lỗi chỉ lộ khi chạy trình duyệt thật (`1 << 52` = 0 trên JS làm Phải thu = 0; `db.batch([])` rỗng bị D1 từ chối nên thanh toán 500; sắp tên có dấu). Chạy thử: `.scriptsqa-web.ps1` (Web http://localhost:8080, tài khoản ở `artifacts/qa-web/TAI-KHOAN-QA.txt`, dữ liệu mẫu bịa, chỉ local). Chi tiết mục 10–12 của [web-operations-20261206.md](web-operations-20261206.md).

- **08/12 — bấm thử các trang còn lại** (nhánh trên, PR #2): sửa môi trường QA bị trống dữ liệu, nạp đủ dữ liệu mẫu; sửa "Quầy trình duyệt" làm treo khóa nhân viên/chốt lương và có thể bị thu hồi nhầm; thêm cấu hình/chốt/hủy lương trên Web; sửa lỗi JavaScript do dart2js ở nút chốt lương; sửa ngày, thứ tự size và vài lỗi hiển thị. Chi tiết và danh sách chưa bấm: mục 13 của [web-operations-20261206.md](web-operations-20261206.md). Lưu ý khi viết Dart cho Web: test máy ảo không bắt được lỗi sinh mã dart2js, phải bấm thử bản build.

- **13/12 — đăng nhập Web đơn giản** (nhánh trên, PR #2): Web chỉ hỏi tài khoản + mật khẩu, máy chủ tự nhận trình duyệt và hỏi chọn cửa hàng khi cần; chủ tạo được chủ khác/nhân viên và đặt lại mật khẩu cho nhân viên. Chi tiết: [web-login-20261213.md](web-login-20261213.md).

## Công việc còn thiếu
Việc Web còn lại: widget test khối Ưu đãi POS và các trang mới (bảng giá/size/phụ thu), chủ tự trải nghiệm bằng `scripts/qa-web.ps1` rồi phản hồi, rà bố cục máy tính rộng bằng mắt, rà UI/UX trên điện thoại thật, xác minh bản sao sao lưu ngoài máy. Ngoài ra cần chủ hoặc thiết bị/QA riêng:
1. Thử cài PWA trên Android Chrome/iOS Safari thật với API staging (cần HTTPS khi deploy) và đăng nhập bằng tài khoản QA. Windows/Android native: tạm dừng.
2. Nghiệm thu thiết bị (máy in, máy quét, máy sạch), sao lưu ngoài máy, Android toolchain (NDK/licenses) — xem docs/phases/remaining-requested.md.
3. Commit/đóng gói/deploy khi chủ cho phép.

## Quy tắc bắt buộc
- Tiếng Việt, tiền VND nguyên. Không Firebase, không dịch vụ trả phí, không push/deploy/commit khi chưa được phép.
- Tồn kho chỉ qua `stock_movements`; chứng từ/audit append-only; ghi dữ liệu + audit + outbox cùng transaction; RBAC kiểm ở service/API.
- Không viết lại chức năng đang chạy; không refactor diện rộng; không thêm tính năng ngoài danh sách đã duyệt (ghi Đề xuất).
- UI: thực dụng, nút/biểu mẫu thống nhất (FilledButton chính, TextButton "Đóng"), lỗi qua `friendlyError`, ngày qua `formatDateTime/formatDate`, thao tác nhầm lẫn phải có dialog xác nhận, dialog lưu dùng `PopScope(canPop: !busy)`.
- Không để hai AI sửa cùng file một lúc.

## Thứ tự tiếp theo
1. Đã kiểm 05/12: analyze sạch, 252/252 test đạt, build release Web/Windows đạt. Việc tiếp: kiểm GUI thật bằng dữ liệu QA riêng (không dùng dữ liệu thật), rồi đóng gói candidate bằng `scripts/package-*.ps1` nếu chủ cần. Lưu ý PowerShell 5.1: không dùng `Get-Content`/`Set-Content` không chỉ định encoding cho file tiếng Việt (đã từng làm hỏng UTF-8).
2. UI/UX đã rà xong: khung native/Web, POS, hóa đơn, công nợ, kho, đổi trả, giữ hàng, chuyển kho, may riêng (lương có xác nhận sẵn). Có thể xem nhẹ thêm: schools, attendance, reports, sizes, commercial — chưa thấy thao tác không hoàn tác thiếu xác nhận.
3. Cập nhật `docs/phases/progress.md` và file này sau mỗi nhóm việc.
