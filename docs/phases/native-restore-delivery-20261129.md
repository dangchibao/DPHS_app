# Startup restore và bộ bàn giao native — 29/11/2026

LEVEL 3 cho khởi động/khóa dữ liệu, LEVEL 2 cho build/đóng gói. Tiếp tục bản sửa restore-recovery-safety-20261129.md, không thêm tính năng.

## Startup đã kiểm chứng

Bổ sung hai case trong app/test/native_startup_test.dart, dùng provider thật và DB file schema30 trong systemTemp QA riêng, mock duy nhất PathProvider/SecureStorage:

- Journal sai checksum sau cài DB: startup báo lỗi, không trả service và giữ nguyên byte source/old/journal.
- Source/pending/old cùng có mặt: startup báo trạng thái không rõ ràng, giữ nguyên byte cả bốn file.

Trong mỗi case, chỉ sửa lại fixture QA thành nội dung checksum đã ghi (và bỏ pending mơ hồ trong fixture), invalidate provider rồi mở lại. Mở lại thành công chứng minh nhánh lỗi đã nhả file lock; giữ nguyên chi nhánh/thiết bị, chưa đăng nhập, vẫn restoreBlocked và không được bán, outbox/stock_movements rỗng/FK sạch. Journal hoàn tất, bản old giữ nguyên. Đây không phải hướng dẫn tự sửa DB thật hoặc bỏ qua đối soát.

Lượt mới native_startup_test.dart6 case + restore_journal_test.dart10 case: **16/16 đạt**; format và analyze native_startup_test.dart sạch. Log artifacts/restore-startup-20261129-tests.log và restore-startup-20261129-analyze.log. Bộ backup5 case đã đạt cùng runtime sửa trong lượt19 test trước; không cộng các lượt thành một suite mới.

## Nguồn và build

Snapshot mới505 file, SHA256 aa062a6e67ac0202b2f1fdfc5067560b02196fa172f5ebcc84ef8f83f7b36d03, gồm sửa runtime restore và test mới. ZIP ở thư mục source-snapshots ngoài repo trên cùng máy; CRC, manifest, checksum từng file và cây giải nén đạt. Proof artifacts/source-snapshot-20261129.json; không Git mutation hoặc secrets/DB, chưa phải backup ngoài máy.

Build trong bản sao snapshot riêng. Lượt Windows đầu thất bại MSB6003/DirectoryNotFoundException tại .tlog plugin flutter_secure_storage_windows với đường dẫn dài; giữ log/bản sao lỗi để đối chiếu, không sửa hệ thống hoặc dependency. Chuyển sang workspace ngắn artifacts/n29-397a3349 rồi chạy lại. Bản sao dài không dùng làm gói bàn giao.

Windows build lại ở workspace ngắn **120,3 giây/exit0**, đóng gói thành artifacts/releases/ngoc-thanh-windows-0.7.0-staging-candidate-20261129T094040Z.zip, 20.618.349 bytes, SHA256 `574f43676f263e50ca5c500176f1fc64210c5777e441959a9554d9372bdc677b`. Manifest68 file/CRC/từng checksum/17 PE x64/30 migration đạt; CRT được script kiểm chữ ký Microsoft. Hai thông báo bảo vệ restore mới hiện diện trong AOT data/app.so, chứng minh không đóng nhầm runtime cũ. EXE vẫn NotSigned; chưa mở/cài. Proof artifacts/windows-candidate-20261129-proof.json.

Android build bằng script ký hiện có, không CreateSigningKey, **thất bại sau86,5 giây**: Gradle LicenceNotAcceptedException cho NDK28.2.13676358. Inventory C:/Android/Sdk hiện chỉ có platforms/platform-tools, không có ndk/build-tools/cmdline-tools/licenses; không tìm thấy SDK thay thế ở các đường dẫn chuẩn đã kiểm. Flutter config vẫn trỏ C:/Android/Sdk, enable-android=false. Không hạ NDK trong Gradle, giả license, đổi khóa hoặc coi APK cũ là có bản sửa. Cần khôi phục bộ công cụ Android phù hợp và hoàn tất giấy phép SDK/NDK trước build lại; chưa có APK mới trong lượt này.

Chỉ bản sao script build trong candidate thêm dart-define API_BASE_URL staging và --no-pub; script gốc/khóa giữ nguyên, script ký có finally khôi phục môi trường. Không chạy EXE/APK, emulator hoặc cloudwrite; giữ artifact cũ.

Windows đã được giải nén thật vào systemTemp QA và đối chiếu toàn bộ68 manifest hash/size, không chỉ kiểm ZIP metadata. Kiểm SHA của snapshot, runtime source trong snapshot/root/candidate và hai thông báo mới trong Windows AOT đạt. Tất cả artifact/sidecar candidate24/11 kiểm hash trước/sau **không đổi**, script ký gốc khớp snapshot. Proof tổng hợp artifacts/native-delivery-20261129-proof.json và log native-delivery-20261129-verify.log. APK trong proof là null/status build_failed_missing_NDK_and_license, không có checksum/signature mới để báo.

Windows portable0.7.0+7/schema30 dùng cho QA riêng: giải nén toàn bộ ZIP, giữ EXE/DLL/data cùng nhau. Không mở trên hồ sơ Windows đang có DB bán hàng thật; chưa nghiệm thu clean machine/Authenticode. Bộ cài EXE cũ không được cập nhật trong lượt này. Snapshot trước build không chứa báo cáo kết quả lượt này, nhưng có toàn bộ runtime/test đã build.

## Giới hạn vận hành

Web không dùng SQLite restore native nên không sửa/build/deploy Web trong lượt này. Mặc định native candidate dùng API staging HTTPS, cấu hình cloud_url đã lưu vẫn ưu tiên. Cần máy/profile QA riêng để chạy Windows/Android; không cài đè, gỡ app hoặc mở dữ liệu thật để nghiệm thu.

Không commit/push/deploy hoặc phí mới, không R2/billing. Backup ngoài máy và khóa độc lập chưa xác minh; backup Windows phụ thuộc máy bật/đăng nhập/mạng, giới hạn hiện hành8GB/database. Chưa kiểm mất điện thật, disk-full hoặc phần cứng. Công cụ thực dùng Flutter/Dart, PowerShell, Git, Python stdlib, script đóng gói hiện có; skill Dart unit test/Ponytail, không agent.

Đề xuất: không thêm tính năng.
