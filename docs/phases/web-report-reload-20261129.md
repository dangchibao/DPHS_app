# Báo cáo Web: bỏ số liệu cũ khi tải lại — 29/11/2026

LEVEL 2. Rà OnlineReportsPage và các caller WebPortal/Workspace, CloudReports và kiểm thử báo cáo/xuất file. Phát hiện báo cáo lần trước và nút xuất vẫn hiển thị sau khi yêu cầu mới lỗi mạng hoặc sai ngày. Dù tiêu đề dữ liệu cũ có mốc riêng, việc giữ báo cáo dưới bộ lọc đang yêu cầu gây nhầm khi đọc/xuất số liệu.

## Sửa và kiểm chứng

OnlineReportsPage.load nay đặt data=null/error=null cùng lúc bắt đầu busy. Trong lúc tải và khi tải thất bại, không còn bảng, số tiền và nút xuất từ lượt trước. Chỉ khi đọc mới thành công mới gán data và cho xuất lại. Giữ thông báo lỗi, không sửa bộ lọc, logic tổng hợp, giá trị tiền hoặc API. Component dùng cả Web và mục báo cáo online của native; báo cáo SQLite offline không đổi.

Thêm hai widget regression vào cloud_reports_test.dart:

- Lần đầu đọc thành công có dữ liệu200đ/nút Excel, lần sau request daily lỗi ClientException.
- Lần đầu thành công, lần sau bộ lọc từ ngày không hợp lệ.

Cả hai đã thất bại trên code cũ vì nút Xuất Excel vẫn tồn tại. Sau sửa, kiểm không còn Excel/PDF, số200đ hoặc DataTable cũ; sửa ngày/kết nối rồi tải tiếp thì dữ liệu/nút xuất trở lại, không có exception layout.

Lượt tích hợp cloud_reports_test.dart5 case + report_export_test.dart1 case + web_session_test.dart5 case: **11/11 đạt**. Bao gồm snapshot merge/cursor/cancel, số VND lớn, báo cáo mobile và callback export, xuất file và phiên Web. Format/analyze2 file sạch. Không chạy lại toàn repo hoặc test native không liên quan.

Log: artifacts/web-report-reload-20261129-red.log, -tests.log, -analyze.log. Chạy lại từ app: `flutter test --no-pub test/cloud_reports_test.dart test/report_export_test.dart test/web_session_test.dart --reporter expanded`.

## Bàn giao

Snapshot513 file SHA256 `2cbc00d25304abbc126e97065c752bb7ad22eeea99d21bcf6c3d7dea3a47caff` gồm runtime/test sửa, CRC/manifest/hash/cây giải nén đạt, không secret/database; proof artifacts/source-snapshot-web-report-20261129.json. Snapshot trước báo cáo kết quả lượt này, vẫn trên cùng máy.

Web release build **64,7 giây/exit0** trong artifacts/w29-d9973ae6 với API_URL staging HTTPS. [Gói Web mới](../../artifacts/releases/ngoc-thanh-web-0.7.0-staging-candidate-20261129T101435Z.zip), 15.567.656 bytes, SHA256 `09906dbb943e06e8e220dc1d95e156384707d53be8169e3b4503f57df727a634`; manifest78 file/CRC/hash từng file và cây giải nén thật đạt. Có cả sửa CloudApi của lượt trước và sửa report reload hiện tại trong snapshot nguồn. Compiled JS kiểm API staging/không endpoint QA, không kèm database/secrets. Không ghi đè source build QA hoặc gói staging cũ; candidate095748Z kiểm hash giữ nguyên. Proof artifacts/web-report-candidate-20261129-proof.json, log web-report-candidate-package-20261129.log.

## File và giới hạn

Sửa app/lib/features/reports/online_reports_page.dart, bổ sung test hiện có và cập nhật README/backlog/progress cùng báo cáo này. Công cụ thực dùng Flutter/Dart, PowerShell/Git/apply_patch, Python snapshot/packager; áp dụng Ponytail, giữ cấu trúc widget test sẵn có, không agent/dependency mới.

Kiểm UI bằng WidgetTester/MockClient, chưa tái hiện lỗi tải báo cáo qua browser/server thật trong lượt này. Không claim đã nghiệm thu toàn bộ báo cáo/production, không cài EXE/APK, emulator, cloudwrite/commit/push/deploy hoặc phí mới. Candidate native trước chưa chứa sửa UI này; backup ngoài máy/khóa độc lập và Safari chưa xác minh. Đề xuất: không thêm tính năng.

Lượt tiếp theo đã [kiểm UI báo cáo trong browser](web-report-browser-20261129.md): lỗi503 và ngày sai đều bỏ dữ liệu/nút xuất, tải lại phục hồi330.000đ và callback xuất hoạt động. Đây vẫn là HTTP MockClient, chưa phải lỗi mạng tới Workers/D1; bản ghi này bổ sung kiểm browser cho bản sửa trên, không chạy lại suite11 test hoặc đổi gói sản phẩm.
