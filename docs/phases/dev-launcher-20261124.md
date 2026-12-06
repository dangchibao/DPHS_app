# Giữ cấu hình bí mật khi chạy local — 24/11/2026

LEVEL 2 điều tra lệnh chạy thử; xử lý phần ghi secrets theo yêu cầu an toàn dữ liệu. Không thêm tính năng nghiệp vụ. Áp dụng Ponytail, chỉ sửa launcher và kiểm thử trực tiếp script trong repository tạm.

## Lỗi và thay đổi

`scripts/dev.ps1` trước đây ghi đè toàn bộ `api/.dev.vars` bằng một dòng khi có BOOTSTRAP_PASSWORD. Các binding khác như SESSION_SECRET bị mất; mật khẩu chứa `#` còn có thể bị dotenv hiểu là comment.

Launcher nay giữ nội dung khác, thay toàn bộ assignment bootstrap cũ (kể cả quoted multiline), quote giá trị mới và không nhân đôi assignment khi chạy lại. Cách đọc quote đối chiếu với parser dotenv đóng gói trong Wrangler đang cài. Nếu không thể biểu diễn an toàn bằng delimiter hiện có, dừng với thông báo chung trước khi ghi file; không in mật khẩu. Không có biến bootstrap thì không sửa file.

Ghi vào file tạm cùng thư mục rồi File.Replace/Move, dọn đúng file tạm của lượt chạy. `.gitignore` bỏ qua tên tạm nếu tiến trình bị ngắt. Không sửa file secrets hoặc database hiện có của người dùng trong lượt kiểm chứng này.

## Kiểm chứng

- Thêm `scripts/test_dev_launcher.py`: thực thi dev.ps1 thật trong thư mục tạm, stub Flutter/npm/Start-Process; không khởi động server, migrate database thật hoặc emulator.
- Trước sửa: 3/4 test thất bại, chứng minh mất cấu hình và lỗi dấu `#`. Log `artifacts/dev-launcher-20261124-before.log`.
- Sau sửa: **8/8 test đạt**: giữ khóa/comment, thay mật khẩu nhiều dòng, không có bootstrap giữ nguyên file, quote dấu `#`/khoảng trắng, chạy lặp không trùng, chọn delimiter khác khi có nháy đơn, từ chối giá trị không biểu diễn được mà giữ file/không lộ giá trị trong output, và giữ dòng giống assignment nằm trong giá trị nhiều dòng của binding khác. Không còn file tạm sau các lượt thử. Log `artifacts/dev-launcher-20261124-tests.log`.
- Thêm bước test vào Windows CI local; chưa push hoặc chạy GitHub CI mới.

File đổi: launcher, test, `.gitignore`, workflow CI, README và tài liệu phase/backlog/progress. Công cụ thực dùng: PowerShell 7, Python unittest, Git và mã parser trong Wrangler cài sẵn; không cài dependency, không agent hoặc browser mới.

## Giới hạn

Đây là kiểm chứng launcher bằng fixture/stub, chưa chạy lại toàn bộ Flutter/API hoặc lệnh dev với dữ liệu thật. Không thay build/gói/phát hành, không commit/push/deploy hoặc bật phí. Snapshot mã nguồn trước đó chưa chứa bản sửa này. Phần nghiệm thu phần cứng và backup ngoài máy vẫn giữ nguyên trong backlog.

Đề xuất: không thêm tính năng.

## Bổ sung: địa chỉ API cho Web local

Rà soát tiếp luồng một lệnh xác định `WebPortal` đọc compile-time `API_URL`, nhưng launcher chỉ truyền cổng Web, bỏ qua `API_BASE_URL` trong `.env`. Màn đăng nhập có thể để trống địa chỉ API dù Worker local đã chạy.

Sửa đúng nhánh Chrome/web-server: truyền `--dart-define API_URL=<API_BASE_URL>`, mặc định `http://localhost:8787` khớp Worker local; giữ cổng Web 8080. Nhánh Windows không thêm đối số Web. Không đổi endpoint cloud, source Flutter hoặc xác thực.

Thêm ba regression vào test launcher hiện có. Hai test Web thất bại trước sửa do thiếu API_URL; sau sửa **11/11 test đạt**, gồm tám test bảo vệ cấu hình cũ và ba test Chrome mặc định/web-server cấu hình/Windows giữ nguyên đối số. Fake Flutter ghi lại đối số thực nhận từ dev.ps1 trong fixture tạm. Log `artifacts/dev-web-endpoint-20261124-before.log` và `artifacts/dev-web-endpoint-20261124-tests.log`. Kiểm fixture chỉ chạy script/stub, không dùng server/database hoặc bí mật thật; không coi đây là lượt browser/build mới.

Cập nhật README, backlog và progress; CI hiện có đã discover toàn bộ file test này nên không cần thêm job. Không commit/push/deploy hoặc cài dependency. Các giới hạn thiết bị/backup ngoài máy vẫn giữ nguyên.

## Bổ sung: dọn API khi chuyển thư mục thất bại

LEVEL 2 kiểm tra vòng đời launcher. Nếu API đã khởi động nhưng Push-Location vào app lỗi, lệnh này trước đây nằm ngoài try/finally nên API bị bỏ lại. Đưa bước này vào try và chỉ Pop-Location khi push thành công; giữ dọn cây tiến trình theo đúng PID đã tạo, không dừng các Node/Worker khác theo tên.

Thêm bốn test vòng đời: thoát bình thường, pub get lỗi, Flutter run lỗi và không có thư mục app. Trước sửa chỉ test thiếu thư mục thất bại, ba trường hợp còn lại đạt; sau sửa tổng **15/15 test launcher đạt**. Stub Start-Process/taskkill ghi lại việc khởi tạo và đối số PID, không tạo/dừng tiến trình API thật. Log `artifacts/dev-process-cleanup-20261124-before.log` và `artifacts/dev-process-cleanup-20261124-tests.log`.

Đã cập nhật launcher/test/README/backlog/progress; CI hiện có tự discover test mới. PowerShell, Python unittest và Git thực dùng; không agent/browser/emulator, không build hoặc chạy lại toàn suite. Không xác minh dọn tiến trình khi PowerShell bị kill/Windows mất điện; finally không bảo đảm chạy trong các trường hợp đó. Không thay dữ liệu thật hoặc commit/push/deploy.

## Bổ sung: cây tiến trình Windows thực

Tiếp tục LEVEL 2 bằng smoke check local `artifacts/verify-launcher-process.py` (artifact bỏ qua Git). Script tạo repository tạm, copy launcher thật; npm migration/Flutter dùng fixture. Launcher dùng Start-Process và taskkill thật để tạo/dừng cmd→npm.cmd fixture→Node HTTP server trên cổng động loopback. Một Node QA độc lập làm đối chứng, không sử dụng tiến trình có sẵn của người dùng.

**Hai lượt đạt:** thoát thường trả 0; giả lập Flutter run lỗi trả 1. Mỗi lượt đã gọi HTTP thành công trước thoát, kiểm PID Node con không còn và cổng không kết nối được sau thoát. Node đối chứng còn sống, rồi được smoke script dọn bằng handle riêng. Có finally dọn đúng PID fixture nếu assertions lỗi; không tìm/kill theo tên. Những lượt đầu điều chỉnh fixture (phân giải npm.cmd và Content-Type HTTP), không phát hiện thêm lỗi launcher.

Proof `artifacts/dev-process-real-20261124.json`, log `artifacts/dev-process-real-20261124.log`. Công cụ: Python chuẩn, PowerShell 7, cmd/taskkill/tasklist, Node HTTP. Không sửa mã sản phẩm, không thêm dependency/test lặp hoặc chạy lại suite/build/browser. Chỉ cập nhật README và tài liệu tiến độ. Không dữ liệu/Worker/cloud thật; không commit/push/deploy hoặc phí mới. Chưa kiểm kill PowerShell/mất điện, Flutter/Workers thật hoặc Ctrl+C tương tác.

## Bổ sung: launcher với Flutter và Workers local thật

LEVEL 2, tiếp tục kiểm một lệnh theo ưu tiên Web. Tạo bản sao source không ignore trong `artifacts/launcher-web-b71dc8b271af496b80cb32bb3c1b5aea`; chỉ tái sử dụng node_modules qua junction, không xóa junction hoặc thư mục gốc. `.env`, `.dev.vars`, Drift/SQLite/D1 state và build đều là QA riêng; không copy secrets/database thật. Không dùng staging/remote.

Chạy `dev.ps1 -Target web-server` thực:

- Wrangler áp dụng đủ **30 migration local**; `/health` trả `ok=true`, schemaVersion 30.
- Flutter pub get và debug Web compile thành công. Browser IAB riêng hiển thị màn đăng nhập, tự điền `http://localhost:8787` từ launcher; console error không có tại thời điểm kiểm. Không đăng nhập/tạo phiên/duyệt thiết bị hoặc thay mật khẩu qua browser.
- Screenshot `artifacts/launcher-web-real-20261124.jpg`; log `artifacts/launcher-web-real-20261124.log`. Lượt đầu stdin pipe đã đóng, nên dừng đúng PID Flutter QA theo command line; launcher báo lỗi Flutter và finally dọn Worker, cổng 8080/8787 đều đóng. Không ghi thành thoát `q` thành công ở lượt này.

Quan sát lượt thật phát hiện web-server mặc định bind `0.0.0.0`. Sửa nhánh Web launcher thêm `--web-hostname localhost`; bổ sung assertion regression (thất bại trước sửa), sau sửa **15/15 launcher test đạt**. Không thay API URL/CORS hoặc mở truy cập mạng mới. Log `artifacts/launcher-loopback-20261124-before.log` và `artifacts/launcher-loopback-20261124-tests.log`.

Chạy lại launcher đã sửa trong cùng bản sao QA, dùng PTY:

- Web chỉ bind `::1:8080`, Worker `127.0.0.1:8787`; kiểm không có listener ngoài loopback trên hai cổng.
- Flutter debug compile 36,3 giây, Web HTTP 200 sau khi sẵn sàng. Lần probe trong lúc compile timeout không tính đạt; probe sau đó trả 200 và proof đã cập nhật.
- Gửi `q` qua terminal: **exit 0**, Worker QA dừng, cả hai cổng đóng. Log `artifacts/launcher-web-loopback-real-20261124.log`; proof `artifacts/launcher-web-real-20261124-proof.json`.

Công cụ thực: PowerShell, Flutter/Dart, npm/Wrangler/workerd, CUA IAB và Git. Không agent/emulator, không upgrade dependency (chỉ pub get theo lock), không release build/commit/push/deploy hoặc phí mới. Chỉ sửa launcher/test, README và tài liệu tiến độ; chưa kiểm toàn bộ luồng đăng nhập/đăng ký thiết bị ở bản sao mới, Safari/thiết bị thật hoặc mất điện. Các phase Web QA trước vẫn giữ phạm vi riêng, không cộng thành nghiệm thu production.
