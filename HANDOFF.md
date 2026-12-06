# HANDOFF — Đồng phục Ngọc Thanh (cập nhật 05/12/2026)

## Mục tiêu
Phần mềm bán đồng phục: Windows/Android offline-first (Flutter + Drift/SQLite), Web quản lý online, API Cloudflare Workers + D1. Hoàn thiện tính năng, nghiệp vụ, UI/UX cho người dùng không rành công nghệ. Quy tắc gốc: [AGENTS.md](AGENTS.md), lệnh: [README.md](README.md).

## Tiến độ hiện tại
- Bản 0.7.0+7, schema 30; tính năng chính đã có (POS, kho, hóa đơn, đổi trả, cọc/công nợ, combo, trường/lớp, may riêng, giữ hàng, lương, báo cáo, đồng bộ, backup).
- Lượt 05/12: rà soát tĩnh + cải thiện UI/UX, chi tiết ở [docs/phases/ux-static-review-20261205.md](docs/phases/ux-static-review-20261205.md).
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

## Công việc còn thiếu
Phần mã đã xong; còn lại đều cần chủ hoặc máy/dữ liệu QA riêng:
1. Kiểm GUI thật Windows/Web bằng dữ liệu QA (không chạy EXE trên máy có dữ liệu thật vì thư mục dữ liệu không đổi được).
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
