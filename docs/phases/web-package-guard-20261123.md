# Bộ bàn giao local và chặn đóng nhầm Web QA — 23/11/2026

LEVEL 2, tiếp tục sau tổng hợp Web/backup. Không chạy app thiết bị thật, không build gói mới, không commit/push/deploy hoặc bật dịch vụ trả phí.

## Kiểm tra bộ bàn giao đã có

- `verify-release.ps1 -Version 0.7.0 -Schema 30 -RequireRuntime -Installer` đạt: Windows ZIP 66 file đúng manifest/hash/length, có CRT và migration schema 30; preview APK đúng schema và 3 ABI; checksum setup/ZIP/APK đạt.
- Release APK đã ký và Web staging ZIP khớp SHA256 sidecar. Web staging ZIP có 76 file trong manifest (không tính chính file manifest), từng hash/length khớp. Đây là gói staging có thêm STAGING-ACCESS.md, khác Web preview 75 file trước đó.
- Main JS của gói staging cũ chứa đúng API origin đã cấu hình; build QA hiện tại chứa localhost 8793 và không chứa staging origin. Không ghi đè gói cũ hoặc đóng output QA để phát hành. Các gói này chưa chứa các sửa Web 22–23/11.

## Lỗi đóng gói và bản sửa

Script `package-web-preview.ps1 -Channel staging` trước đây chỉ kiểm version, có thể đóng nhầm build localhost vào ZIP staging và ghi đè gói cũ. Test cách ly với ZIP/sidecar sentinel tái hiện ba trường hợp không bị chặn: localhost, thiếu cấu hình staging, origin HTTP.

Nay nhánh staging kiểm **trước khi tạo thư mục gói hoặc ghi ZIP/sidecar**:

1. Có `api/wrangler.staging.local.jsonc` và vars.ALLOWED_ORIGIN.
2. Origin HTTPS tuyệt đối, không loopback/userinfo/path/query/fragment.
3. Main JS đã biên dịch chứa origin staging đã cấu hình; nếu thiếu thì yêu cầu build lại với API_URL staging, không đóng gói bản QA.

Preview local giữ cách dùng cũ. Đây là kiểm tra chống đóng nhầm origin theo hằng API_URL hiện có, không phải chữ ký/attestation mật mã hoặc bảo đảm nội dung minified bất kỳ không chứa origin khác. Không hard-code endpoint riêng vào script.

## Kiểm thử

`python -m unittest discover -s scripts -p test_web_package.py -v`: **5/5 đạt**, trước sửa 3/5 thất bại. Mỗi test chạy script PowerShell thật trong repository tạm riêng, không dùng thư mục release thật; các ca bị chặn phải giữ nguyên ZIP/sidecar cũ và không tạo staging directory. Có ca staging HTTPS đúng đóng ZIP/manifest thành công và preview localhost không cần staging config.

Log: `artifacts/web-package-guard-before.log`, `artifacts/web-package-guard-tests.log`. Thêm test vào Windows job CI; chỉ chạy local lần này, chưa push/chạy GitHub Actions. Không chạy lại Flutter/API/build vì script đóng gói không đổi Dart/TypeScript.

File sửa: scripts/package-web-preview.ps1, scripts/test_web_package.py, .github/workflows/ci.yml, README, backlog, progress và hướng dẫn staging. Giữ các thay đổi chưa commit từ những lượt trước.

## Giới hạn và tiếp theo

Kiểm checksum/manifest không thay nghiệm thu Windows sạch/Android/HID/in vật lý/Safari. Không xác minh chữ ký Authenticode Windows hoặc chạy lại apksigner trong lượt này. Bản sao khóa/ciphertext ngoài máy vẫn chưa được xác minh. Lịch backup cần máy bật/đăng nhập/mạng/phiên Wrangler; ngân sách local 8 GB và hạn mức Workers/D1 Free vẫn áp dụng, không R2/phí mới.

Không tìm thấy module nghiệp vụ mới còn thiếu ở backlog hiện hành. Phần còn lại là bàn giao độc lập, nghiệm thu phần cứng/Safari/tải thật và phát hành riêng các sửa Web sau yêu cầu tương ứng; không tự suy quyền deploy/push.

## Đề xuất

Không thêm tính năng mới.
