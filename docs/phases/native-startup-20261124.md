# Kiểm khởi động native với SQLite tạm — 24/11/2026

LEVEL 3: kiểm an toàn danh tính/dữ liệu trước nghiệm thu runtime. Không mở EXE/APK hoặc application-support directory thật.

## Đã kiểm

Thêm `app/test/native_startup_test.dart`, gọi **localServiceProvider thật**, SQLite file và NativeDatabase background isolate thật. Chỉ thay PathProvider bằng thư mục tạm riêng, SecureStorage bằng mock trong tiến trình test; không gọi cloud. BOOTSTRAP_PASSWORD được bỏ ở process chạy test rồi khôi phục, không đọc/in mật khẩu thật.

Ba test mới đạt:

1. DB trống: migration đến schema30, không tự seed user/kho hoặc đăng nhập khi không có bootstrap env.
2. DB enrolled đã chuẩn bị: giữ nguyên cửa hàng, thiết bị và cloud_url đã lưu; không thay bằng mặc định candidate hoặc tự tạo user/session. FK sạch.
3. DB khác installation hash: lưu restore_blocked/reason identity, giữ hash cũ; **chặn Permission.sell ngay cả khi gán một phiên chủ QA còn hạn**, không tạo stock_movements.

Teardown đóng DB/lock/timer/container, khôi phục mock platform và đối chiếu đường dẫn đã resolve là đúng thư mục tạm do test tạo trước xóa. Không xóa dữ liệu bên ngoài fixture.

## Kết quả và thay đổi

- Lượt đầu3 test mới đạt. Lượt tích hợp cuối **7 test/3 file** native_startup/device_enrollment/local_auth_revocation đạt, gồm enroll không seed sai, không thay danh tính bản có dữ liệu, thu hồi lease và chặn bản sao.
- Format đạt; dart analyze test/native_startup_test.dart cuối lượt **No issues found**.
- Thêm dev dependency trực tiếp **path_provider_platform_interface2.1.3**, đã có sẵn dạng transitive. `flutter pub get --offline` không tải/nâng phiên bản; pubspec.lock chỉ đổi một dòng từ transitive sang direct dev. Không thêm runtime technology hoặc sửa logic provider/database/auth.
- Ba candidate Web/Windows/Android đối chiếu hash vẫn nguyên; không rebuild vì chỉ thêm test/dependency phân loại dev.

Log `artifacts/native-startup-20261124-tests.log`, `native-startup-20261124-integration.log`, `native-startup-20261124-analyze.log`, `native-startup-20261124-pub.log`. Công cụ: Flutter/Dart test/analyze/format/pub offline, PowerShell/Git; dùng skill Dart unit test và Ponytail, không agent/browser/emulator.

File đổi: native_startup_test.dart, pubspec.yaml/lock, README và phase/backlog/progress. CI Flutter hiện có tự discover file mới; chưa push/chạy GitHub CI mới. Không phát hiện lỗi ứng dụng mới, không commit/push/deploy/cài đặt/phí.

## Giới hạn

Đây là kiểm provider/native SQLite qua Flutter test, **không thay chạy candidate EXE/APK trên máy/profile sạch**. SecureStorage/đường dẫn hệ điều hành được mock; chưa kiểm tương tác OS thật, chấm công/POS/printing hoặc mất điện trong lượt này. Source snapshot/candidate đã tạo trước chưa chứa các test/dev-dependency mới; mã ứng dụng và version runtime không đổi. Backup ngoài máy/khóa độc lập, Safari và phần cứng vẫn chưa nghiệm thu.

Đề xuất: không thêm tính năng.

## Bổ sung khóa file giữa hai tiến trình

Thêm một case trong cùng native_startup_test.dart: tạo script Dart `dart:io` trong thư mục QA tạm và chạy bằng SDK Dart từ package_config hiện hành. Tiến trình con giữ khóa exclusive của đúng ngoc_thanh.sqlite.lock, báo ready qua stdout; provider thật ở tiến trình test phải báo StateError chứa “cửa sổ khác”. Xác nhận SQLite chưa được tạo khi bị chặn. Gửi tín hiệu nhả khóa, chờ child exit0, invalidate provider lỗi rồi mở lại: DB mới không tự seed, PRAGMA quick_check trả ok.

Cleanup trong finally kết thúc đúng tiến trình con do test tạo; teardown cũ đóng DB/timer và chỉ xóa thư mục QA đã kiểm đường dẫn. Không mở dữ liệu thật, dùng mạng hoặc thêm dependency. Đây là tranh chấp khóa OS giữa hai tiến trình thật, không phải hai đối tượng lock trong cùng tiến trình.

Lượt đầu fixture lỗi vì Flutter test không hỗ trợ Isolate.resolvePackageUri; sửa riêng cách tìm SDK bằng .dart_tool/package_config.json. Lượt cuối **4/4 test startup đạt**, format và analyze file test sạch. Không chạy lại bộ tích hợp 7 test/3 file từ mốc trước hoặc toàn dự án; không cộng số test các lượt thành một kết quả mới. Log: artifacts/native-lock-20261124-tests.log và native-lock-20261124-analyze.log.

Chỉ đổi test và tài liệu README/phase/backlog/progress. Dùng Flutter/Dart, PowerShell, Git/apply_patch; skill Dart unit test/Ponytail. Không sửa code runtime, rebuild/cài/chạy candidate, emulator, commit/push/deploy hoặc dịch vụ phí. Chưa kiểm mất điện hoặc lock qua EXE đóng gói/Android thực tế; bản sao ngoài máy vẫn chưa xác minh. Không có đề xuất tính năng mới.

### Vòng đời khóa khi đóng DB

Mở rộng chính case trên, không tạo bộ kiểm trùng: child Dart có chế độ probe lấy khóa rồi thoát ngay (exit0 khi được, exit73 khi FileSystemException). Khi provider mở DB, probe bị chặn. Sau `close(releaseLock: false)`, SQLite đã đóng nhưng probe vẫn bị chặn; đây là cơ chế được backup_native dùng trong restore. Chỉ sau `releaseFileLock()` probe mới lấy được khóa. Gọi nhả lần hai không lỗi. Mở lại DB thật, quick_check ok và probe lại bị chặn; đóng bình thường rồi gọi close lần hai vẫn an toàn, probe lấy khóa được.

Lượt mới **4/4 test startup đạt**, format/analyze sạch. Log riêng `artifacts/native-lock-lifecycle-20261124-tests.log` và `native-lock-lifecycle-20261124-analyze.log`. Không thêm test case vào số đếm, chỉ tăng các kiểm chứng trong case liên tiến trình. Không còn child probe sau lượt chạy. Chỉ đổi native_startup_test.dart và tài liệu; không phát hiện lỗi runtime mới.

Phạm vi là vòng đời lock của AppDatabase/openAppDatabase trên Windows, **không phải chạy quy trình restore hoàn chỉnh**, EXE đóng gói hoặc mô phỏng mất điện. Không sửa logic backup/restore, thêm dependency, chạy cloud/emulator hoặc phát sinh phí. Đề xuất: không thêm tính năng.
