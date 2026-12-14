# Thiết kế lại Web PWA — 06/12/2026

Phạm vi: chỉ Web PWA (Android/Windows/iOS native tạm dừng). Không đổi nghiệp vụ, API hay phân quyền; không dùng dữ liệu thật; chưa deploy production; chi phí 0 VNĐ.

## Hệ thống thiết kế dùng chung (`app/lib/core/ui/`)
- `app_theme.dart`: bảng màu `AppColors`, khoảng cách `Gap`, điểm ngắt `Breakpoints` (điện thoại < 700, máy tính bảng < 1100), `buildAppTheme()` (nút chính/phụ, ô nhập, thẻ, hộp thoại, bảng thống nhất; font NotoSans).
- `widgets.dart`: `PageBody`, `PageHeader` (tên chức năng + một câu giải thích + nút chính), `SectionCard`, `KpiCard/KpiGrid`, `InlineMessage` (thông báo ngắn theo mức), `EmptyState`, `StatusPill`, `SearchBox`, `AppTable` (bảng ≥ 700px, thẻ trên điện thoại), `BusyBar`.

## Đăng nhập (`web_login.dart`, `web_portal.dart`)
- Chỉ hỏi Tài khoản + Mật khẩu. Nhớ tài khoản (không bao giờ lưu mật khẩu). Trình duyệt chưa đăng ký chỉ hỏi "Mã mời trình duyệt".
- Địa chỉ máy chủ, mã cửa hàng, mã trình duyệt chuyển sang "Cài đặt kết nối" (hộp thoại riêng).
- Lỗi ngắn tiếng Việt. Phiên chịu được tối đa 2 lần mất mạng ngắn liên tiếp (lần thứ 3 mới đóng); thu hồi, đổi quyền, hết hạn vẫn đóng ngay. Token vẫn chỉ giữ trong RAM (tải lại trang phải đăng nhập lại) — giữ nguyên quyết định bảo mật; đề xuất cho chủ: nếu muốn không đăng nhập lại khi F5 thì cần cơ chế phiên riêng phía API (cookie HttpOnly), chưa làm.

## Khung và menu (`web_shell.dart`)
- Menu nhóm theo nghiệp vụ và quyền: Tổng quan · Kinh doanh (Báo cáo, Kho hàng, Công nợ, May riêng, Sản phẩm) · Nhân sự (Nhân viên, Lương) · Hệ thống (Cửa hàng và máy, Nhật ký hoạt động, Giới hạn sử dụng). Menu cố định bên trái ≥ 1000px, ngăn kéo trên điện thoại.

## Màn hình
- Mới (đọc từ dữ liệu báo cáo, không thêm API): Tổng quan (số liệu chính, biểu đồ doanh thu, lối tắt), Kho hàng, Công nợ, May riêng.
- Thiết kế lại: Báo cáo, Sản phẩm (danh sách thẻ + trạng thái Hết hàng/Sắp hết/Ngừng bán, hộp thoại chia nhóm), Nhân viên (có chữ viết tắt, vai trò, trạng thái), Lương (dự tính/đã chốt có nhãn trạng thái), Cửa hàng và máy, Nhật ký hoạt động, Giới hạn sử dụng (thanh mức dùng, thông tin kỹ thuật thu gọn), Đổi mật khẩu.
- `EmployeesPage`, `ManagementPage`, `CloudAuditPage`, `CloudUsagePage` dùng chung với bản native nên native cũng đổi theo thiết kế mới (không đổi logic).

## Chưa có trên Web (không có API Web — không tự bịa nghiệp vụ)
Bán hàng/POS, hóa đơn, đổi trả, khách hàng và tiền cọc, trường/lớp/đơn tập thể, combo, giữ hàng, khuyến mãi, chấm công, sao lưu. Các nghiệp vụ này vẫn ở ứng dụng Windows/Android (offline-first). Đề xuất theo thứ tự giá trị: (1) tra cứu hóa đơn/khách hàng chỉ đọc, (2) chấm công chỉ đọc, (3) trạng thái sao lưu chỉ đọc — mỗi mục cần endpoint `/web/*` có kiểm quyền ở API trước khi làm UI.

## Kiểm chứng
- `flutter analyze` toàn dự án: sạch.
- Test trọng điểm đạt: web_menu, web_identity, web_session, web_status, web_catalog (8), web_payroll (3), cloud_audit (4, đã thêm cuộn trước khi bấm Trang tiếp), cloud_usage, web_password, management_ui, cloud_reports, reports_ui, widget_test.
- Ảnh giao diện 1280 và 390 (`flutter test test/screenshots_test.dart --dart-define=SCREENSHOTS=true --plain-name "Web: chủ"` / `"Web: kế toán"`, ảnh ở `app/build/screenshots`, không commit). Đã bỏ ký tự "≤" vì font không có.
- Trình duyệt thật (build release, API staging, phục vụ tĩnh cổng 8090): màn đăng nhập đúng ở máy tính và điện thoại, service worker đăng ký, manifest đúng, không lỗi console. Chưa đăng nhập thật (không dùng tài khoản/dữ liệu thật).
- Gói: `artifacts/releases/ngoc-thanh-web-0.7.0-staging.zip` — SHA-256 `a98cb03174b12c2e3aa9360120986ee757c335d997b2a64a77a0de5175626c3c`. Chưa deploy.
