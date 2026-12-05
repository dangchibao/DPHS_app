# Nhật ký Web — trở về đầu khi chuyển trang, 24/11/2026

LEVEL 2, xử lý giới hạn cuộn đã ghi trong web-audit-qa-20261123.md. Không thêm tính năng, đổi API/schema, dữ liệu thật, commit/push/deploy hoặc dùng dịch vụ trả phí.

## Bản sửa và kiểm thử

Nhật ký dài từng giữ vị trí cuộn cuối sau Trang tiếp, khiến các dòng đầu trang mới không nằm trong vùng nhìn thấy. Thêm key theo bộ lọc đã tải và cursor cho ListView hiện có; khi kết quả trang/bộ lọc đổi, trạng thái cuộn được tạo lại. Các controller và bộ lọc vẫn nằm trong State của màn hình, không mất nội dung nhập.

File: `app/lib/features/audit/cloud_audit_page.dart` (một dòng key), `app/test/cloud_audit_test.dart` (regression). Test tạo hai trang 50 dòng, cuộn cuối rồi chuyển trang: trước sửa không tìm thấy target-50 trong phần được dựng, sau sửa thấy dòng đầu trang mới. Các test giữ/đổi filter và mở chi tiết cũ vẫn đạt.

- **8 Flutter test scoped đạt** ở cloud_audit_test.dart và web_session_test.dart. Log `artifacts/web-audit-scroll-20261124-tests.log`; red trước sửa `web-audit-scroll-20261124-before.log`.
- Dart format và analyze hai file liên quan sạch.
- Web release build đạt **82,3s**, JS release với no-wasm-dry-run/API_URL localhost QA; log `web-audit-scroll-20261124-build.log`.
- Browser in-app 390×844, Worker/D1 QA local riêng: cuộn cuối trang đầu rồi Trang tiếp trở về đầu, thấy bộ lọc và dòng đầu trang kế là Xem lịch sử lương online lúc 23/11 12:00:59. Mở dòng đó hiển thị lý do và JSON kỳ lương đúng. Tìm entity admin đưa danh sách về đầu và vẫn giữ chữ admin trong ô lọc; thấy dòng Khởi tạo hệ thống đầu tiên.
- Ảnh thật `artifacts/web-audit-scroll-20261124-page.jpg`, `web-audit-scroll-20261124-filter.jpg`. Console error rỗng; logout/đóng tab/reset viewport, query đúng devices.kind=web/sessions.kind=interactive xác nhận 0 phiên Web QA còn mở; dừng server sau kiểm tra.

Không chạy lại API/toàn repository vì chỉ đổi trạng thái cuộn widget. Không coi 8 scoped test là một lượt toàn bộ CI mới; mốc tích hợp 28 test ngày 23/11 vẫn là lịch sử trước bản sửa này. Không có agent mới vì thay đổi nhỏ trong cùng vùng UI/test.

## Trạng thái vận hành và giới hạn

Đầu lượt đọc Status backup: Ready/result 0, lần thành công vẫn là task 23/11 19:17; chưa thấy bằng chứng lượt lịch mới nên không chạy lặp. Không suy NextRunTime thành một lượt đã thành công. Không đổi task/lock/cloud trong lượt này.

Build mới chỉ QA localhost, staging/gói phát hành cũ không đổi. Chưa Safari/iPhone hoặc nghiệm thu phần cứng. Free và backup theo docs/operations/free-operation.md: ngân sách dung lượng có giới hạn, Windows cần bật/đăng nhập/mạng; bản sao ngoài máy chưa xác minh.

Đã cập nhật README, backlog và progress. Giữ các thay đổi chưa commit từ lượt trước. Ưu tiên kế tiếp: hoàn thiện nghiệm thu Web trong các khoảng trống đã ghi, không tự thêm module hoặc phát hành cloud.

## Đề xuất

Không có tính năng mới.
