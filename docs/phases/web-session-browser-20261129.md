# Xác minh phiên Web trong trình duyệt — 29/11/2026

LEVEL 3, hoàn tất khoảng trống kiểm chứng của web-session-race-20261129.md. Không thêm tính năng sản phẩm hoặc sửa runtime lần nữa.

## Cách kiểm và kết quả

Flutter test runner Chrome trước đó bị iframe JS stalled. Thay vì đổi SDK/dependency hoặc coi lượt đó là đạt, thêm entrypoint QA riêng app/test/browser/web_session_probe.dart: ứng dụng Flutter Web nhỏ dùng **CloudApi và WebSession thật** với http.MockClient/Completer. Không import từ lib/main.dart, không mở database hoặc gọi fixture.test thật. Dùng kiểm tra tường minh ném StateError, không dùng assert vốn bị tắt ở release.

Build release cuối **38,7 giây/exit0**. Mở bản build trên Python static server loopback8083 bằng IAB tab riêng; đọc AX và chụp kết quả **ĐẠT4/4**:

1. Logout cũ đang chờ, đăng nhập lại rồi phản hồi401: token/phiên mới và quyền báo cáo vẫn còn.
2. Verify cũ đang chờ, đăng nhập lại rồi phản hồi401: phiên mới và quyền vẫn còn.
3. 401 JSON của chính phiên hiện tại: xóa user/token và không còn quyền báo cáo.
4. 401 HTML của chính phiên hiện tại: cùng hành vi thu hồi quyền, không phụ thuộc parse JSON thành công.

Console error=[] tại lần đọc. Mọi session/timer/client được dispose trong finally; tab đóng và server QA đã dừng đúng PID/argv, cổng8083 đóng. Không tài khoản/mật khẩu thật, không lưu token hoặc cloudwrite. Đây là kiểm **client đã biên dịch chạy trong browser với HTTP giả lập**, không phải E2E tới Workers/D1 thật hoặc thao tác đăng nhập GUI hoàn chỉnh.

Format/analyze entrypoint sạch (đã bỏ import thừa được analyzer chỉ ra). Không chạy lại20 test VM vì không sửa runtime; kết quả20/20 của lượt trước vẫn có phạm vi riêng, không cộng thành24 test cùng một suite. Test runner Chrome cũ vẫn là lượt lỗi; kết quả4/4 đến từ entrypoint QA mới.

## Chạy lại và bằng chứng

Từ app:

```powershell
flutter build web --release --no-pub --no-wasm-dry-run --target=test/browser/web_session_probe.dart --output=build/web-session-probe
```

Serve thư mục build/web-session-probe bằng static server bind127.0.0.1 trên cổng QA trống, rồi mở tab riêng và đọc kết quả4/4; không serve thư mục source hoặc application data. File này không có hậu tố _test.dart nên không bị flutter test mặc định discover; cần lệnh build target trên để kiểm browser.

Bằng chứng: artifacts/web-session-probe-20261129-build.log, -analyze.log, -browser.json, -hashes.json và screenshot web-session-probe-20261129.jpg. Hashes ghi entrypoint, CloudApi/WebSession runtime, compiledJS và screenshot. Web candidate095748Z kiểm SHA vẫn không đổi: chỉ thêm code QA nên không rebuild/ghi đè gói sản phẩm.

## File và giới hạn

Thêm app/test/browser/web_session_probe.dart; cập nhật README/backlog/progress và báo cáo này, bổ sung link vào báo cáo lỗi trước. Công cụ Flutter/Dart, PowerShell/Git/apply_patch, Python static server và CUA IAB; áp dụng Ponytail/Dart unit test. Không agent, Android Emulator, commit/push/deploy hoặc phí.

Chưa kiểm Safari/iPhone hoặc race qua HTTP server thật. Web candidate đã có từ lượt trước vẫn local, cloud chưa nhận sửa; native gói trước chưa chứa sửa CloudApi. Backup ngoài máy/khóa độc lập chưa xác minh. Đề xuất: không thêm tính năng.

Lượt tiếp theo đã [bổ sung HTTP loopback thật](web-session-http-20261129.md):4/4 browser/12 sự kiện server khớp. Mốc này thay phần “chưa kiểm HTTP server thật” ở trên; vẫn chưa phải xác thực Workers/D1 hoặc Safari.
