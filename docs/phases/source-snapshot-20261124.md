# Bản sao mã nguồn chưa commit — 24/11/2026

LEVEL 2, chuẩn bị bàn giao local trong khi chờ ổ ngoài máy. Đây là artifact mã nguồn, không phải tính năng mới của ứng dụng hoặc backup database. Không commit/push/deploy và không dịch vụ trả phí.

## Nội dung và kiểm chứng

Đóng gói file tracked và untracked không bị Git ignore, gồm các sửa Web/test/workflow/tài liệu chưa commit. Không đưa .git, build, node_modules, artifacts, SQLite/database, .env thực, cấu hình cloud local, private key, keystore hoặc credential XML vào archive. .env.example được giữ để cấu hình sau khôi phục. Các đường dẫn phải nằm trong repo, không đi theo symlink ra ngoài; phát hiện file riêng tư trong danh sách sẽ dừng thay vì âm thầm đóng gói.

Archive và sidecar SHA256 nằm ngoài repo tại `%LOCALAPPDATA%/NgocThanhPOSDeployment/source-snapshots/`. Tên có timestamp UTC và tạo chế độ không ghi đè. Manifest bên trong `SOURCE-SNAPSHOT-MANIFEST.json` ghi base commit, đường dẫn/kích thước/hash từng file và includes_uncommitted=true.

Đã kiểm CRC ZIP, số lượng entry, byte/hash từng file và giải nén vào cây tạm riêng rồi hash lại tất cả file; self-check đạt. Bằng chứng lượt đầu nằm ở `artifacts/source-snapshot-20261124.json` (Git ignore), gồm đường dẫn/hash/số file thực tế. Không dùng kết quả kiểm archive để khẳng định ứng dụng đã build/test lại; không đổi mã nghiệp vụ trong lượt này.

Helper một lần ở artifacts/create-source-snapshot.py; dùng Python bundled/stdlib và Git chỉ đọc danh sách/base commit. Không tạo script/tính năng mới trong mã sản phẩm. Kiểm lại trạng thái Git để xác nhận không staging hoặc tạo commit; các thay đổi cũ giữ nguyên.

## Khôi phục mã nguồn

1. Chọn archive đã đối soát, so SHA256 với sidecar trước khi dùng.
2. Giải nén vào thư mục mới, không đè dự án đang làm. Đối chiếu manifest/hash trước khi đưa vào sử dụng.
3. Cài dependencies và chạy các lệnh trong README theo stack hiện hành. Cấu hình .env/Cloudflare local và khóa ký nằm ngoài snapshot; không lấy dữ liệu hay secrets từ fixture QA để làm production.
4. Git metadata không nằm trong archive; base_commit là mốc đối chiếu với repository, không phải một commit mới hoặc lịch sử Git đầy đủ.

## Giới hạn

Bản này vẫn cùng máy, không thay bản sao độc lập USB/ổ ngoài hoặc backup D1/SQLite/media. Chưa có đích USB do chủ cung cấp nên không tự chép sang một ổ/thư mục khác và gọi là ngoài máy. Không có secrets/khóa ký trong source archive; việc chủ giữ khóa/passphrase độc lập vẫn cần thực hiện theo docs/operations/owner-backup-key.md.

Các test/build Web trước giữ nguyên phạm vi báo cáo; lượt này chỉ kiểm snapshot/restore file. Hạn mức Free và điều kiện Windows bật/đăng nhập/mạng cho backup D1 không đổi. Không cần chạy emulator hoặc dùng tài khoản thật.

Đề xuất: không có tính năng mới.

## Snapshot cập nhật sau launcher và chẩn đoán backup

Lượt tiếp tục24/11 tạo thêm snapshot timestamp mới, giữ nguyên các ZIP và proof lượt đầu. Bao gồm các thay đổi launcher, test launcher, báo cáo Web enrollment/quản trị/clipboard, chẩn đoán backup và tài liệu hiện hành chưa commit. Proof mới `artifacts/source-snapshot-20261124-refresh.json` ghi đường dẫn/count/hash thực tế, không ghi đè proof cũ.

Helper artifact bổ sung guard cho file SQLite WAL/SHM và các file `.dev.vars*`, gồm tệp tạm mới được dùng bởi launcher; nếu chúng lọt vào Git file list thì dừng, không đóng gói. CRC/manifest/hash từng entry và cây giải nén thật là kiểm chứng của lượt này; không chạy lại test/build ứng dụng khi không đổi mã sản phẩm. Không commit/push/deploy hoặc cloud. Archive vẫn cùng máy, không thay backup D1/SQLite/media hoặc bản sao USB/khóa độc lập chưa xác minh.
