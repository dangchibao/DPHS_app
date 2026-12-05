# Kiểm phục hồi journal sau gián đoạn — 24/11/2026

LEVEL 3: đối chiếu backup_native/restore_journal và kiểm thử hiện có trước khi bổ sung. backup_test.dart đã kiểm restore đầy đủ giữ outbox/chặn bán và mật khẩu, nhưng chưa gọi recoverRestore trực tiếp ở các checkpoint đổi tên file. crash_recovery_test.py kiểm transaction bán hàng, không phải journal restore.

## Phạm vi và kết quả

Thêm app/test/restore_journal_test.dart: SQLite file thật trong thư mục systemTemp riêng nt-restore-journal-QA-; gọi recoverRestore thật, không mock filesystem hoặc chạm application-support directory. Fixture DB tối giản có marker phân biệt bản hiện trạng/bản phục hồi, không phải bản dữ liệu cửa hàng đầy đủ.

8 test mới đạt:

1. Journal/pending còn nguyên, chưa đổi tên: cài bản phục hồi, giữ bản hiện trạng.
2. Đã đổi tên hiện trạng sang old: tiếp tục cài pending.
3. Pending đã thành source: kiểm integrity rồi kết thúc journal.
4. Source/pending đều thiếu: lấy lại old.
5. Pending checksum sai: từ chối trước đổi tên, byte source/pending giữ nguyên và journal còn.
6. Journal trỏ pending ra ngoài thư mục: từ chối, không đổi file hiện trạng/pending hoặc tạo old. Không tạo/đọc file bên ngoài thư mục QA.
7. Source hỏng sau cài đặt: lỗi, journal và old giữ nguyên để kiểm tra; không tự ghi đè mất bằng chứng.
8. Không còn source/pending/old: lỗi, giữ journal.

Ba checkpoint thành công đều kiểm gọi lại không thay byte DB và old vẫn đọc được. Kiểm integrity qua SQLite read-only cho các DB hợp lệ. Teardown resolve đường dẫn, xác nhận đúng systemTemp và prefix fixture trước xóa thư mục do test tạo.

Lượt đầu8/8 đạt. Lượt tích hợp backup_test.dart + restore_journal_test.dart **13/13 đạt**, gồm restore giữ pending outbox/chặn bán tới reconcile và backup mã hóa/sai mật khẩu. Format đạt; dart analyze test/restore_journal_test.dart: No issues found. Không chạy lại toàn dự án hoặc bộ startup vì không sửa runtime và các bài đó vừa đạt ở lượt trước.

Log: artifacts/restore-journal-20261124-tests.log, restore-journal-20261124-integration.log và restore-journal-20261124-analyze.log. Công cụ thực dùng Flutter/Dart, PowerShell, Git/apply_patch; skill Dart unit test/Ponytail. Không agent/browser/emulator hoặc cloudwrite.

## File đổi và giới hạn

Chỉ thêm test và cập nhật README, progress, remaining-requested cùng báo cáo này. Không sửa logic backup/restore, thêm dependency, rebuild/cài/chạy candidate, commit/push/deploy hoặc phát sinh phí. CI Flutter hiện có tự discover file test khi source được đưa lên; chưa chạy CI remote cho thay đổi này.

Đây là mô phỏng trạng thái file tại checkpoint, **không phải cắt điện thật hoặc kill tiến trình giữa rename**. Kiểm restore đầy đủ là fixture local, không thay nghiệm thu EXE/Android, disk-full, hỏng ổ đĩa hoặc bản sao ngoài máy/khóa độc lập. Các candidate/source snapshot trước vẫn chưa chứa test mới; runtime không đổi.

Không phát hiện lỗi runtime mới trong phạm vi kiểm. Đề xuất: không thêm tính năng.
