# Ưu tiên Web: chống 401 của phiên cũ — 29/11/2026

LEVEL 3, lỗi vòng đời phiên online. Tiếp tục yêu cầu ưu tiên Web; không thêm tính năng hoặc xử lý Android SDK trong lượt này. Đọc code portal/session, báo cáo và lớp CloudApi để tìm lỗi cụ thể thay vì bổ sung kiểm thử trùng.

## Lỗi và sửa

Web logout xóa token RAM ngay và gửi /auth/logout bằng token cũ. Nếu người dùng đăng nhập lại trước khi phản hồi logout cũ về, HTTP401 từ request cũ từng gọi onUnauthorized vô điều kiện và xóa cả phiên mới. Cùng vấn đề có thể xảy ra với request đang chờ từ trước khi đổi token. Kiểm thử WebSession đã tái hiện: phiên mới bị active=false trên mã cũ.

CloudApi nay chụp token dùng trong header trước khi gửi; chỉ gọi onUnauthorized khi HTTP401 thuộc chính token hiện tại. Áp dụng cùng quy tắc cho JSON, media và archive; tokenOverride của phiên khác vẫn trả lỗi request nhưng không thu hồi phiên đang hoạt động. HTTP401 của phiên hiện tại vẫn gọi callback, kể cả JSON lỗi/HTML. Xử lý trước parse/đọc stream, không chờ body hợp lệ mới báo hết quyền. Request authenticated=false không ảnh hưởng phiên hiện tại.

Không thay RBAC/API/session timeout hoặc lưu token/mật khẩu. Native dùng chung CloudApi nên kiểm thêm các luồng media/archive đang có; không bật R2 hoặc thay phương án miễn phí.

## Kiểm chứng

- Regression logout muộn đã thất bại trước sửa vì session.active=false, sau sửa đạt.
- cloud_api_session_test.dart10 case: JSON/media/archive với token hiện tại, đăng nhập lại lúc request đang chờ, tokenOverride khác; 401 HTML với authenticated=true/false.
- Lượt tích hợp cloud_api_session_test/web_session_test/media_test/audit_archives_ui_test: **20/20 đạt**. Test phiên Web có timer/thu hồi/đổi role/offline/hết hạn và logout; fixture media/archive không gọi cloud thật. Fixture archive ban đầu dùng ID sai định dạng nên lỗi/timeout, đã đổi UUID QA hợp lệ và thêm timeout handshake; lượt cuối mới là kết quả nêu trên.
- Format và dart analyze ba file thay đổi: **No issues found**. Không nâng dependency.

Log: artifacts/web-session-race-20261129-red.log, web-session-race-20261129-tests.log và web-session-race-20261129-analyze.log. Chạy lại từ app: `flutter test --no-pub test/cloud_api_session_test.dart test/web_session_test.dart test/media_test.dart test/audit_archives_ui_test.dart --reporter expanded`.

## Nguồn và gói Web

Snapshot507 file SHA256 `88f0e920b11a35aeedc9b97481e950c84529aaf45303c6a33e975660bdbd6d84`, đã kiểm CRC/manifest/hash/cây giải nén; proof artifacts/source-snapshot-web-session-20261129.json. Source snapshot gồm thay đổi runtime/test, không chứa database/secrets; vẫn cùng máy, không thay backup ngoài máy.

Web release build **88,4 giây/exit0** trong artifacts/w29-5d85beba từ snapshot riêng với API_URL staging HTTPS. Gói mới [ngoc-thanh-web-0.7.0-staging-candidate-20261129T095748Z.zip](../../artifacts/releases/ngoc-thanh-web-0.7.0-staging-candidate-20261129T095748Z.zip), 15.567.671 bytes, SHA256 `03b2d2801be2e2f99b7d762c5aebd3bf7d68c64bd5011e541344cef6477ec750`. Manifest78 file, CRC/hash từng file/cây giải nén thật đạt; compiled JS chứa API staging đúng, không endpoint/password QA. Gói staging cũ giữ hash; root app/build/web/main.dart.js đã không tồn tại trước lượt này và vẫn không được tạo/ghi đè. Proof artifacts/web-session-candidate-20261129-proof.json.

Lượt bổ sung `flutter test --platform chrome test/cloud_api_session_test.dart` **không đạt điều kiện chạy test**: test iframe bị stalled, Flutter chẩn đoán host Chrome vẫn responsive/WebSocket active. Đã dừng đúng cây tiến trình runner của lượt này theo argv chứa tên file/--platform chrome, không dừng Chrome người dùng. Không báo10 test đã đạt trên browser hoặc suy lỗi runner thành lỗi ứng dụng. Log web-session-race-20261129-chrome.log; không sửa SDK/test harness ngoài phạm vi.

Kiểm bản release từ ZIP đã giải nén qua Python static server loopback8082 và IAB tab riêng: màn login render đúng tiếng Việt, API staging mặc định hiển thị trên canvas, admin mặc định/ID/pwd chưa nhập và cảnh báo online-only có mặt; console error=[] ở lần đọc. Đây là smoke login, **không phải tái hiện race HTTP401 qua browser đã đăng nhập**. Không login/claim/cloudwrite. Lưu screenshot artifacts/web-session-release-20261129.jpg; tab đóng/server đúng sở hữu đã dừng/cổng8082 đóng.

## File và giới hạn

Sửa app/lib/core/sync/cloud_api.dart, thêm app/test/cloud_api_session_test.dart và case vào web_session_test.dart; cập nhật README/backlog/progress và báo cáo này. Công cụ Flutter/Dart, PowerShell, Git, Python stdlib/script đóng gói, Chrome test runner và CUA IAB; áp dụng Ponytail/Dart unit test, không agent.

Không đăng nhập/claim trình duyệt chủ, cloudwrite/commit/push/deploy, cài EXE/APK hoặc emulator/phí. Windows candidate trước chứa sửa restore nhưng chưa có thay đổi CloudApi mới; APK mới vẫn bị chặn bởi toolchain. Safari/iPhone, tải thực và backup ngoài máy/khóa độc lập chưa xác minh. Đề xuất: không thêm tính năng.

Lượt tiếp theo đã [xác minh4/4 tình huống trong browser](web-session-browser-20261129.md) bằng Flutter Web release với entrypoint QA riêng/HTTP giả lập, console0. Kết quả này bổ sung smoke login ở trên, không biến lượt test runner Chrome stalled thành đạt và chưa thay kiểm E2E Workers/D1 thật.
