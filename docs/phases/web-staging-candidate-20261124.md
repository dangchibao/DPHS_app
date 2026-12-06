# Web staging candidate local — 24/11/2026

LEVEL 2: đóng gói các sửa Web hiện có thành artifact review, không thêm tính năng hoặc phát hành cloud.

## Gói và nguồn

[ZIP candidate](../../artifacts/releases/ngoc-thanh-web-0.7.0-staging-candidate-20261124T081648Z.zip), 15.567.534 bytes, version **0.7.0+7/schema30**. Không tăng version hoặc ghi đè ZIP staging cũ; đây là candidate chưa triển khai, không phải release mới đã xuất bản.

SHA256: `d44de491d309bd4ab8a967dbf085e30339febcf3d94165d5848f0e9e74ca8bf8`, có sidecar cùng tên `.sha256`.

Source lấy từ snapshot497file đã kiểm, SHA256 `ea82217990450b00cf4c9c3c1edd6912d93dca07cee226f7e45cc38f77f35708`, base06332ffdf2469599d67dc0aa881c9e37f3eed490/includes_uncommitted=true. Giải nén source vào thư mục candidate riêng, kiểm từng hash trước build. Chỉ sao chép cấu hình origin tối thiểu cho guard packager, không đưa account/secrets/database local vào gói.

API build: `https://ngoc-thanh-pos-staging.ngoc-thanh-161df6.workers.dev`. Không chứa URL QA cũ `http://127.0.0.1:8793` hoặc mật khẩu fixture trong main JS. CANDIDATE-INFO.json có provenance/version/schema/origin/deployed=false và hash của hai tài liệu overlay sau snapshot.

## Kiểm chứng

- Flutter release Web **130,6 giây, exit0**, từ bản sao source; không build lại/ghi đè app/build/web gốc. Dependencies theo lock, không upgrade.
- Dùng packager staging có sẵn, guard origin đạt. **78 file manifest**, CRC/count/bytes/SHA từng entry và cây giải nén thật đạt; bản sao ZIP đích/hash/sidecar khớp. Không có .env/.dev.vars/database/keystore trong manifest.
- Gói staging cũ và main JS QA gốc đối chiếu hash trước/sau **không đổi**.
- Phục vụ chính nội dung ZIP giải nén qua HTTP loopback8082. IAB Chromium hiện login, đọc đầy đủ trường API đúng HTTPS staging; console errors0 tại lúc kiểm. Không nhập tài khoản/ID, claim trình duyệt hoặc login cloud. Tab/HTTP preview đã đóng, cổng8082 không còn nghe.
- Không chạy lại toàn suite khi source ứng dụng không đổi so với các lượt Web QA đã kiểm. Đây là build/package/browser-login-screen mới, không phải lượt test lại đăng nhập hoặc nghiệp vụ trên staging.

Proof `artifacts/web-staging-candidate-20261124-proof.json`; log build/package tương ứng và ảnh `artifacts/web-staging-candidate-login-20261124.jpg`. Helper một lần trong artifacts (ignore): prepare-web-candidate.py/finalize-web-candidate.py; không thêm công cụ vào mã sản phẩm.

## Hướng dẫn và giới hạn

Sửa `docs/operations/release-and-cloud-setup.md` vì còn yêu cầu R2 cũ: thay bằng cấu hình miễn phí hiện hành, phân biệt preview/release APK đã ký, yêu cầu API_BASE_URL rõ trước build. Bản hiện hành của guide và free-operation.md được overlay vào candidate, metadata ghi hash để phân biệt với tài liệu trong source snapshot. Gói kèm free-operation.md và RELEASE-INFO.md nhắc không subscription/nâng gói.

ZIP cần được phục vụ qua HTTP(S), không phải EXE hoặc mở index.html bằng file://. Preview local ở đây chỉ xem login; đăng nhập cần origin được API staging chấp nhận. Không tắt/bỏ CORS để thử. Khi có yêu cầu phát hành riêng mới dùng quy trình staging đã duyệt; URL cloud hiện vẫn là bản đang deploy trước đó. Không dùng candidate hoặc QA credential cho production.

Gói Web không cập nhật Windows/APK, Python backup hay Worker/D1. Không deploy/push/commit/remote migration hoặc thay production, không R2/phí mới. Safari/iPhone, phần cứng và backup độc lập ngoài máy vẫn chưa nghiệm thu. Công cụ thực: Git chỉ đọc, Python stdlib, PowerShell/packager, Flutter, CUA IAB; áp dụng Ponytail, không agent mới.

Đề xuất: không thêm tính năng.
