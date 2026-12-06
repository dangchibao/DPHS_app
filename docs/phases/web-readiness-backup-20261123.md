# Tổng hợp Web và khôi phục lịch backup staging — 23/11/2026

Lượt đầu LEVEL 2 đối chiếu backlog/kiểm tích hợp Web; chuyển LEVEL 3 khi phát hiện backup không còn mới. Không thêm tính năng, đổi production, commit/push/deploy hoặc bật dịch vụ trả phí.

## Kết quả Web hiện hành

Đối chiếu code và các báo cáo đã kiểm bằng browser local ngày 22–23/11:

| Phần | Bằng chứng | Giới hạn |
| --- | --- | --- |
| Đăng nhập/quyền/hạn mức | web-qa-20261122.md | Chromium QA, không Safari; không dùng tài khoản thật |
| Danh mục/tìm/phân trang | web-pagination-qa-20261123.md | 251 biến thể, 6 trang; các sửa còn local |
| Excel/PDF rỗng/có dữ liệu | web-export-qa-20261122.md, web-multipage-export-qa-20261123.md | 251 dòng/11 trang render; chưa Excel desktop |
| Báo cáo có tiền/công nợ/lọc chi nhánh-trường | web-financial-qa-20261123.md | Seed nguồn báo cáo, không phải POS/sync E2E |
| Lương/lịch sử/nhân viên | web-payroll-qa-20261123.md | Đọc/dự tính QA; không chốt/hủy lương thật |
| Nhật ký/thu hồi phiên | web-audit-qa-20261123.md | Sửa cursor; revoke browser thực, expiry/offline theo test |

Chạy **một lượt tích hợp 28 Flutter test đạt**, gồm 9 file web_catalog, web_payroll, cloud_audit, web_session, web_identity, cloud_reports, report_export, xlsx, cloud_usage. Log `artifacts/web-integration-20261123-tests.log`. Đây là mốc tích hợp sau nhiều bản sửa Web, không chạy lại toàn repository. Không có test API/build mới trong lượt tổng hợp này; kết quả API/build từng phase giữ đúng mốc đã ghi.

Các bản sửa Web chưa commit/push/deploy; Web build trong app/build/web trỏ localhost QA. Installer/APK và staging chưa nhận các sửa ngày 22–23/11. Không đóng gói output localhost thành bản phát hành.

## Phát hiện và xử lý backup

Kiểm tra local Task Scheduler ban đầu: task Ready, lần chạy 23/11 18:24:57 trả 3221225786 (0xC000013A, tiến trình bị kết thúc); status success cũ vẫn từ 18/11 20:43. Không coi status success cũ là bằng chứng backup hôm nay đã đạt.

1. Ciphertext cũ còn nguyên, SHA256 khớp. Chạy Verify bằng Python độc lập đã cài ngoài repository; nhập private key vào keyring tạm mới, giải mã/restore schema 30 đạt. Không xuất hoặc in private key/passphrase/SQL.
2. Chạy task staging hiện có một lần; nó kết thúc result 1/FileExistsError. Tìm thấy `.backup.lock` rỗng có thời gian 22/11 08:15, còn sót từ lần bị ngắt. Task Ready và không có tiến trình backup/export chạy.
3. Kiểm tra đường dẫn lock nằm đúng thư mục deployment backup đã biết ngoài repo, rồi đổi tên đúng file sang `.backup.lock.stale-20261123T191736`. Đây là cách ly có thể hoàn tác, không xóa ciphertext, khóa mã hóa hoặc dữ liệu thật; không tự động bỏ qua lock đang chạy. Không đổi mã hoặc cấu hình task.
4. Chạy lại task staging hiện có lúc **19:17:36 ngày 23/11**: kết thúc **LastTaskResult=0**, task Ready. Bản mới tạo lúc 19:17:40+07, 14.752 bytes, chạy 53,2 giây, schema 30. Readback SHA256 và kiểm bundle local đạt.
5. Chạy Verify bản mới: fresh private keyring/decrypt/restore đạt, hash ciphertext `d725ee0a828c45bef9a8f1dcfa253b211ed036fc37c46cece9f91951b0deec6b` khớp file/sidecar. Không dùng R2 hoặc upload dữ liệu lên GitHub. Chỉ export đọc staging đã được phép, không ghi/thay production.

Lần chạy kế tiếp theo Task Scheduler: **24/11 02:30 giờ Việt Nam**. Đây là thời điểm cấu hình, chưa phải bằng chứng lần đó sẽ chạy thành công. Lượt thành công hôm nay được kích hoạt thủ công qua task, không ghi thành đã quan sát một đêm tự chạy.

## Công cụ và thay đổi

PowerShell, Task Scheduler, scripts/free-backup-windows.ps1 có sẵn, Python/GPG ngoài repo, Wrangler trong tác vụ và Flutter CLI. Không dùng browser/CUA trong lượt này vì kiểm chứng cần qua CLI/file/task; không có agent mới. Áp dụng Ponytail, giữ nguyên mã đang chạy và bảo vệ lock như hướng dẫn vận hành. Chỉ cập nhật README, backlog, tài liệu vận hành và báo cáo/progress; không sửa nghiệp vụ hoặc viết kiểm thử lặp lại cho tài liệu.

## Phần còn lại

- Bản sao ciphertext/khóa ký/GPG ngoài máy chưa xác minh. Backup trên cùng máy không bảo vệ mất cả máy/khóa.
- Ngân sách backup local mặc định 8 GB/database, không xóa bản cũ tự động; Workers/D1 Free vẫn có hạn mức. Không nâng gói, không R2/billing mới; chưa đo billing riêng của export.
- Máy Windows cần bật, người dùng đăng nhập, mạng và phiên Wrangler hợp lệ; mất điện/ngắt tiến trình có thể để lại lock/tệp tạm. Không tự xóa các tệp tạm cũ trong lần này.
- Safari/iPhone/PWA, Windows sạch, Android/HID/in vật lý, tải cloud thật vẫn chưa nghiệm thu; không chạy emulator theo ưu tiên người dùng.
- Nghiệm thu staging cho các sửa Web mới cần một lần phát hành riêng được yêu cầu; lượt này không suy quyền deploy từ việc tiếp tục công việc.

Không tìm thấy một module tính năng mới còn thiếu qua đối chiếu hiện tại; không tự tạo phase tính năng để thay các điều kiện phần cứng/bàn giao. Ưu tiên kế tiếp là kiểm tra hướng dẫn chạy/bộ bàn giao local và tính toàn vẹn artifact, không triển khai cloud.

## Đề xuất

Không thêm tính năng mới.

## Kiểm tra tích hợp bổ sung 24/11/2026

LEVEL 2: mốc kiểm tra chung sau sửa cuộn audit và header Nhân viên ngày 24/11, không chạy lại toàn repository. Dùng Flutter/Dart CLI, Vitest và Python chạy PowerShell packager trong thư mục fixture tạm; áp dụng Ponytail và skill Dart static analysis. Không dùng browser hoặc agent trong lượt này.

- **29 Flutter test / 9 file đạt:** web_catalog, web_payroll, cloud_audit, web_session, web_identity, cloud_reports, report_export, xlsx, cloud_usage. Có regression cuộn audit mới, thay cho số 28 của lượt tích hợp 23/11. Log: `artifacts/web-final-check-20261124-flutter.log`.
- **5 API test danh mục đạt**, gồm phân trang/tìm kiếm/tách kho theo cửa hàng; không gọi cloud thật. Log: `artifacts/web-final-check-20261124-api.log`.
- **5 test đóng gói đạt**, thực thi script PowerShell với fixture cách ly; không ghi đè các gói bàn giao thật. Log: `artifacts/web-final-check-20261124-package.log`.
- **Dart analyze 7 file thay đổi không có vấn đề:** bốn màn hình audit/nhân viên/danh mục/lương và ba file test audit/danh mục/lương. Log: `artifacts/web-final-check-20261124-analyze.log`.
- `git diff --check` đạt; chỉ có cảnh báo chuẩn hóa LF/CRLF của Git, không lỗi whitespace.

Không phát hiện lỗi mới trong phạm vi trên. Chỉ cập nhật README và tài liệu tiến độ/backlog/báo cáo hiện có; không đổi mã ứng dụng, build lại, commit/push/deploy hoặc tạo snapshot lặp. Kiểm browser/build gần nhất vẫn theo các báo cáo riêng ngày 24/11, không ghi thành một lượt browser/build mới. Snapshot mã nguồn đã tạo trước lượt này nên chưa chứa phần tài liệu bổ sung này.

Phần còn lại vẫn là bản sao ngoài máy/khóa độc lập, Safari/iPhone, thiết bị sạch/HID/in thật và nghiệm thu tải thực. Chưa có đích ổ ngoài do chủ cung cấp; chưa kiểm lại lịch backup qua đêm. Không tự mở module mới để thay các điều kiện bên ngoài đó, không R2/billing mới và không coi kiểm tra local là nghiệm thu production.
