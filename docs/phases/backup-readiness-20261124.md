# Kiểm tra lại backup Windows staging — 24/11/2026

LEVEL 3 kiểm an toàn sao lưu; không sửa mã, lịch, quyền task hoặc production. Áp dụng Ponytail, dùng script và task hiện có.

## Phát hiện và kiểm chứng

Ban đầu task Ready, LastRunTime **24/11 14:33:31+07**, result **1**; status failed/error_type RuntimeError. Không dùng success cũ để công nhận lượt này. Không có lock đang hoạt động hoặc tiến trình backup/export khác; còn 74 KB dữ liệu backup sau lượt cuối, rất dưới ngân sách 8 GB/database. Không xóa file/lock cũ.

Có ciphertext hoàn tất lúc **02:49** ngày 24/11: SHA256/sidecar khớp, `050ae72de7c1abe8f1b74f48005354ac54699328aab3954457f197ecf2de9251`. Status đã bị lượt lỗi ghi đè nên tạo metadata candidate **chỉ để kiểm chứng** trong artifacts, không thay report task thật hoặc dùng cài lịch. GPG nhập private export vào keyring mới, giải mã/restore/check schema30 đạt. Task history không đọc được; thời điểm file không đủ chứng minh trigger tự động qua đêm thành công.

Read-only Wrangler whoami và D1 info staging hiện đều exit0, không lỗi auth/network/quota. Log Wrangler của lượt 14:33 chỉ có thông tin khởi tạo, không đủ xác định lỗi gốc. Không in OAuth/SQL/private key/passphrase.

Sau kiểm tra, kích hoạt **đúng task staging hiện có một lần**, không chạy chồng:

- LastRunTime **14:54:03+07**, task kết thúc Ready/result **0**.
- Bản mới tạo **14:54:06+07**, 14.752 bytes, schema30, thời gian chạy23,4 giây. SHA256 `c88677319e15d3c38d21646d58e6e60d79e76188620e01992a145c966d9d3087` khớp file, sidecar và report.
- Chạy `scripts/free-backup-windows.ps1 -Mode Verify` bằng Python độc lập ngoài repo: **fresh keyring/decrypt/restore đạt**, proof trỏ đúng hash mới. Status và restore-drill thật hiện cùng success/hash.
- Giữ nguyên lịch **02:30/logon**, lượt tiếp theo theo task **25/11 02:30+07**; không ghi thành đã quan sát lịch chạy qua đêm. Lượt kiểm này là chạy lại thủ công có kiểm soát. Lỗi14:33 không tái hiện, nguyên nhân gốc chưa xác định.

## Công cụ, file và giới hạn

PowerShell/Task Scheduler, Wrangler CLI chỉ đọc staging/export trong task đã được phép, Python/GPG/SQLite verification có sẵn, Git. Không browser/agent/dependency hoặc bộ test mới vì không đổi mã. Proof `artifacts/backup-readiness-20261124-proof.json`; candidate và restore riêng trong artifacts; log `artifacts/backup-verify-20261124.log`. Chỉ README, vận hành, phase/backlog/progress thay đổi; không commit/push/deploy.

Không R2/subscription/nâng gói hoặc cloud write; chỉ một lượt export staging mới. Workers/D1 Free có hạn mức; billing riêng của export vẫn chưa đo. Backup cần Windows bật/đăng nhập/mạng/Wrangler hợp lệ; không cam kết máy tắt vẫn sao lưu. Ngân sách local8 GB/database, không tự xóa bản cũ; đã có5 ciphertext, tổng thư mục74.065 bytes tại lúc kiểm. Không thấy volume tháo rời; bản sao ngoài máy/khóa độc lập **chưa xác minh**. Không yêu cầu kích hoạt R2 để giải quyết việc đó.

Đề xuất: không thêm tính năng; theo dõi lượt lịch tiếp theo và nguyên nhân lỗi nếu tái hiện, không chạy backup lặp vô ích.
