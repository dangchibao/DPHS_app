# Sửa kiểm chứng restore khi mở lại — 29/11/2026

LEVEL 3. Đọc lại AGENTS.md, backlog hiện hành, trạng thái Git và code/test backup, journal, startup liên quan. Các module nghiệp vụ đã có; phần còn lại chủ yếu là nghiệm thu thiết bị/backup độc lập. Không mở phase tính năng mới. Phát hiện hai nhánh journal chưa được bảo vệ bởi bộ kiểm ngày24/11 nên sửa trong phạm vi an toàn dữ liệu đã yêu cầu.

## Lỗi và hành vi mới

1. Sau khi pending đã đổi tên thành source nhưng journal chưa bị xóa, recoverRestore trước đây chỉ chạy integrity_check. Một SQLite vẫn hợp lệ nhưng khác nội dung/checksum trong journal vẫn được chấp nhận, journal bị xóa. Nay nhánh source + old có mặt/pending không còn phải khớp SHA256 đã ghi trước khi kết thúc restore. Không khớp: báo lỗi và giữ nguyên source, old, journal.
2. Khi cả source, pending và old cùng tồn tại, code trước đây bỏ qua pending rồi chấp nhận source nếu SQLite hợp lệ, xóa journal. Đây không phải checkpoint bình thường của chuỗi rename; nay báo trạng thái không rõ ràng và giữ nguyên cả bốn file để kiểm tra, không tự chọn hoặc ghi đè DB.

Không đổi schema, định dạng journal, phân quyền hoặc cơ chế reconcile. Vẫn tiếp tục restore ở các checkpoint hợp lệ và rollback từ old khi source/pending thiếu. Mọi kiểm tra/rename nằm dưới file lock của openAppDatabase hoặc luồng restore đã giữ khóa; không thêm tính năng phục hồi tự chọn từ trạng thái mơ hồ.

## Kiểm chứng

Thêm hai regression case vào app/test/restore_journal_test.dart. Case checksum sửa nội dung SQLite sau rename, xác nhận DB vẫn qua integrity_check nhưng checksum khác; case mơ hồ chuẩn bị đủ ba DB có marker khác nhau. Cả hai test **đã thất bại trên code cũ** vì recoverRestore hoàn tất thay vì báo lỗi. Sau sửa, xác nhận byte các file liên quan giữ nguyên, kể cả journal.

- Flutter test --no-pub: restore_journal_test.dart (10), backup_test.dart (5), native_startup_test.dart (4): **19/19 đạt** trong cùng lượt. Gồm restore giữ pending outbox/chặn bán, backup mã hóa, khóa liên tiến trình và ba checkpoint hợp lệ/idempotency.
- dart analyze lib/core/backup/restore_journal.dart test/restore_journal_test.dart: **No issues found**. dart format đạt.
- Flutter khôi phục package_config khi test lần đầu; không nâng phiên bản dependency. pubspec.lock vẫn chỉ có thay đổi phân loại direct dev từ lượt trước.
- Mọi DB là fixture systemTemp riêng; test kiểm đường dẫn trước cleanup. Không mở database thật, đăng nhập cloud hoặc chạy EXE/APK.

Log local: artifacts/restore-recovery-20261129-red.log, restore-recovery-20261129-ambiguous-red.log, restore-recovery-20261129-integration.log và restore-recovery-20261129-analyze.log.

Cách kiểm lại từ app: `flutter test --no-pub test/restore_journal_test.dart test/backup_test.dart test/native_startup_test.dart --reporter expanded`, trong tiến trình test không có BOOTSTRAP_PASSWORD. Lượt này tạm bỏ biến khỏi tiến trình QA rồi khôi phục, không in hoặc đổi mật khẩu thật.

## File và giới hạn

Sửa app/lib/core/backup/restore_journal.dart; bổ sung test hiện có; cập nhật README, progress, remaining-requested và báo cáo này. Công cụ thực dùng PowerShell, Git, Flutter/Dart, apply_patch; skill Ponytail và Dart unit test. Không agent, browser hoặc Android Emulator.

Đây là sửa runtime native, Web không dùng restore SQLite nên không chạy lại QA Web hoặc sửa UI/API. Chưa rebuild EXE/APK: **candidate ngày24/11 và cloud đang chạy chưa chứa bản sửa mới**; cần build/kiểm gói trước phát hành sau này. Không commit/push/deploy, thay production, thêm dịch vụ hoặc phát sinh phí.

Chưa kiểm cắt điện thật, disk-full hay runtime thiết bị sạch. Backup ngoài máy/khóa độc lập vẫn chưa được xác minh; lịch backup trên Windows còn phụ thuộc máy bật, đăng nhập, mạng và dung lượng (giới hạn hiện hành8GB/database), không đổi trong lượt này. Không suy kết quả test local thành nghiệm thu production.

Ưu tiên tiếp theo: nghiệm thu bản sửa qua luồng khởi động khi journal lỗi và đóng gói native mới ở mốc bàn giao phù hợp; phần cứng/bản sao độc lập cần môi trường thật. Đề xuất: không thêm tính năng.

Lượt tiếp theo cùng ngày đã [kiểm startup và tạo Windows candidate](native-restore-delivery-20261129.md):16 test startup/journal đạt, Windows mới chứa sửa restore; APK build bị chặn do SDK/NDK thiếu và giấy phép chưa chấp nhận. Mốc này cập nhật trạng thái “chưa rebuild” ở trên, không thay nghiệm thu runtime/profile sạch hoặc backup ngoài máy.
