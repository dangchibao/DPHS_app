# Chẩn đoán lỗi backup theo bước — 24/11/2026

LEVEL 3, tiếp tục khoảng trống đã thấy ở lỗi task14:33: report chỉ có RuntimeError, không đủ biết export hay GPG/ghi đĩa lỗi. Không thể suy ngược nguyên nhân lỗi cũ từ thay đổi này.

## Thay đổi

`scripts/free_d1_backup.py` gắn tên bước vào exception và giữ nguyên loại exception/luồng fail-fast hiện có. Report thất bại bổ sung `failed_step` trong allowlist và `failed_at` UTC; giá trị không thuộc allowlist hoặc không phải chuỗi trở thành unknown. Không ghi exception message/stderr/SQL/token/private key/passphrase vào report hoặc stdout.

Các bước: prepare, lock, export, bundle, verify_bundle, encrypt, persist, readback, sidecar, cleanup. Lỗi bên trong giữ bước gần nhất, không bị wrapper prepare đổi thành lỗi cấu hình. Dạng success hiện hành không đổi. Giữ nguyên exclusive lock, file không ghi đè, fsync/readback, sidecar chỉ sau kiểm chứng, cleanup và giữ bản cũ; không retry mới, đổi lịch hoặc tăng hạn mức.

## Kiểm chứng

- Đã tìm caller: launcher PowerShell, CLI main và test hiện có; Status đọc JSON linh hoạt, Install/Verify vẫn kiểm status/hash như cũ. CI hiện có discover `test_cloud_*.py`, không thêm workflow.
- Regression trước sửa:14 test với5 lỗi do thiếu bước/timestamp. Sau sửa: **16 test file test_cloud_free_backup.py đạt**; gồm export/encrypt và che nội dung nhạy cảm, chuẩn bị lỗi không export, metadata lạ, lỗi persist/sidecar không công nhận bản mới, lock cũ giữ nguyên, readback sai không tạo sidecar và restore guards.
- CLI thật bằng Python độc lập ngoài repo, cố ý không truyền execute-cloud: exit1, failed_step prepare, failed_at UTC; không đọc secrets hoặc export. Report riêng trong artifacts, không ghi đè status thật.
- Kiểm status backup thật vẫn success/hash14:54 cùng baseline; đọc lại ciphertext SHA256 đúng. Không tạo backup cloud mới hoặc chạy lại task trong lượt này.
- `git diff --check` đạt. Không chạy lại Flutter/API hoặc toàn suite vì không ảnh hưởng các module đó.

Log `artifacts/backup-diagnostics-20261124-before.log`, `backup-diagnostics-20261124-tests.log`, `backup-diagnostics-safe-cli-20261124.log`; report smoke `backup-diagnostics-safe-cli-20261124.json`. Công cụ: Python unittest/CLI, PowerShell và Git; áp dụng Ponytail, không agent/browser/dependency mới.

File đổi: free_d1_backup.py, test_cloud_free_backup.py, README, free-operation.md và phase/backlog/progress. Task đang trỏ script này nên lượt chạy sau dùng chẩn đoán mới trên máy; không thay action/config/schedule, không commit/push/deploy hoặc dịch vụ có phí.

## Giới hạn

Chưa tái hiện nguyên nhân gốc của lỗi14:33, không ghi thành đã sửa lỗi export/auth. Chẩn đoán chỉ áp dụng lỗi tương lai trong pipeline, không bảo đảm có report khi Python/Windows bị kill hoặc lỗi ghi chính file report. Lịch cần máy bật/đăng nhập/mạng; backup local8GB/database, không xóa bản cũ tự động; bản sao ngoài máy/khóa độc lập chưa xác minh. Không R2/subscription hoặc nâng Free.

Đề xuất: không thêm tính năng.
