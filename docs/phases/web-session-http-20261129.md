# Phiên Web qua HTTP loopback thật — 29/11/2026

LEVEL 3. Tiếp tục kiểm web-session-browser-20261129.md: thay tầng MockClient bằng BrowserClient/HTTP thật để kiểm thứ tự phản hồi khi phiên Web đổi token. Không sửa runtime sản phẩm hoặc thêm tính năng nghiệp vụ.

## Đã làm và kiểm chứng

Entrypoint QA web_session_probe.dart có cờ SESSION_HTTP_PROBE (mặc định false). Khi bật, CloudApi gửi request thật tới cùng origin loopback/qa/tên-case. Server Python stdlib giữ request auth đến khi browser gọi release. Browser chỉ thay token/accept danh tính QA sau khi endpoint started xác nhận server đã nhận request cũ, nên không dựa vào sleep hoặc timing may rủi. Chế độ MockClient cũ vẫn giữ để kiểm độc lập không cần server.

Server scripts/web_session_http_probe.py chỉ bind127.0.0.1, serve thư mục build/web-session-http-probe, không serve source/data cửa hàng. Chỉ cho bốn case định trước; danh tính Bearer qa-old là fixture công khai, không dùng secret thật hoặc endpoint cloud. Sai route/identity, release khi chưa có request và lặp case bị từ chối; trường hợp không release có timeout. Nhật ký chỉ ghi tên case/hành động, không lưu Authorization hoặc request body.

- Ba unittest server đạt, gồm4 subcase gate, trả401 JSON/HTML đúng sau release, chặn request lặp/sai và cấm bind0.0.0.0.
- Flutter Web release dùng HTTP thật build **39,5 giây/exit0**, format/analyze entrypoint sạch.
- IAB tab riêng hiển thị **4/4 đạt**: logout cũ401 giữ phiên/quyền mới; verify cũ401 giữ phiên/quyền mới;401 JSON và401 HTML hiện tại xóa user/token/quyền.
- Đọc /qa/results: đúng12 sự kiện, mỗi case **started → released → returned_401**, không timeout/request thừa. Console error=[] tại lần đọc.
- Đóng tab và dừng đúng server theo PID/argv; cổng8084 đóng. CloudApi/WebSession runtime và Web candidate095748Z đối chiếu hash giữ nguyên.

Đây là kiểm HTTP transport thật với **danh tính/phiên được seed trong QA**, không phải đăng nhập GUI/KDF hoặc xác thực trên Workers/D1 thật. Không suy kết quả4/4 thành nghiệm thu Safari, cloud hoặc toàn phần mềm. Không cộng với các lượt20 test VM/4 MockClient trước thành một suite mới.

## Chạy lại

Từ app:

```powershell
flutter build web --release --no-pub --no-wasm-dry-run --target=test/browser/web_session_probe.dart --output=build/web-session-http-probe --dart-define=SESSION_HTTP_PROBE=true
```

Từ repo: `python scripts/web_session_http_probe.py`, mở tab riêng http://127.0.0.1:8084 và đọc4/4; mỗi lượt browser cần server mới vì gate chỉ dùng một lần. Dừng server sau kiểm. Unittest không cần build app: `python -m unittest discover -s scripts -p test_web_session_http_probe.py -v`.

Log/proof artifacts/web-session-http-20261129-build.log, -analyze.log, -server-tests.log, -browser.json, -server.json và ảnh -20261129.jpg. Bằng chứng server và browser riêng, không giả mạo response bằng mã chạy trong DOM.

## File và giới hạn

Sửa app/test/browser/web_session_probe.dart; thêm scripts/web_session_http_probe.py và test_web_session_http_probe.py; thêm lệnh kiểm server vào CI API/Python job, cập nhật README/backlog/progress và báo cáo này. CI chỉ sửa local, chưa push/chạy GitHub. Dùng Flutter/Dart, Python stdlib unittest/HTTP, PowerShell/Git/apply_patch và CUA IAB; áp dụng Ponytail/Dart unit test, không agent hoặc dependency mới.

Không rebuild gói sản phẩm vì chỉ đổi code QA. Không commit/push/deploy, thay production, emulator, dịch vụ phí hoặc R2. Candidate Web hiện có vẫn local; gói native trước chưa chứa sửa CloudApi. Chưa xác minh Safari/iPhone, kịch bản này với Workers/D1 thật, backup ngoài máy/khóa độc lập. Đề xuất: không thêm tính năng.
