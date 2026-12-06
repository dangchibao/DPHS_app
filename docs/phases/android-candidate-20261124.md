# Android APK ký release candidate — 24/11/2026

LEVEL 2, tiếp tục bộ bàn giao sau Web/Windows. Chỉ build/kiểm artifact local, không emulator, cài đặt hoặc mở dữ liệu điện thoại.

## Gói và nguồn

[APK candidate](../../artifacts/releases/ngoc-thanh-android-0.7.0-staging-candidate-20261124T083931Z.apk), **79.076.411 bytes**. SHA256 `d8e0af3fd7a2211c744a7d75920ec9da41d75868b07fa70d91a49d10df4a4fb8`; sidecar `.sha256`, `.signing.json`, `.candidate.json` và `.README.md` cùng tên.

Source cùng snapshot497file/hash ea82217990450b00cf4c9c3c1edd6912d93dca07cee226f7e45cc38f77f35708, base06332ffdf2469599d67dc0aa881c9e37f3eed490, thư mục build candidate riêng. Chỉ bản sao build-signed-android.ps1 thêm dart-define API_BASE_URL staging; không sửa script sản phẩm/Gradle/version/lock hoặc tạo khóa mới. API mặc định HTTPS staging, cloud_url lưu sẵn trong DB vẫn ưu tiên.

## Kiểm chứng

- Flutter/Gradle release **343,3 giây, exit0**, APK ký bằng cơ chế hiện có, không CreateSigningKey. Các biến ký/Java/SDK được script khôi phục khi xong, mật khẩu qua môi trường/DPAPI, không argv hoặc log. Có3 warning source/target Java8 từ build, không chặn kết quả; không tự nâng/sửa phụ thuộc để che warning.
- apksigner trong script xác minh chữ ký release **v2=true**, không Android Debug. SHA256 chứng thư `16d6a8ab53070056791b81ed1b4d9ddd4f1996d6c9087179053f7c9cc6b6eb68`, cùng metadata chứng thư APK release cũ đã đối soát hash.
- aapt: applicationId `vn.ngocthanh.ngoc_thanh_pos`, versionName **0.7.0**, versionCode **7**, minSdk **24**, targetSdk **36**, có **INTERNET**, không debuggable.
- ZIP CRC đạt; **30 migration** assets so bytes với source đều khớp. **arm64-v8a/armeabi-v7a/x86_64** có libapp.so/libflutter.so, ELF little-endian đúng machine từng ABI. Default API staging hiện diện trong AOT mỗi ABI, không có mật khẩu fixture QA.
- Copy signed APK sang tên candidate mới không ghi đè, so SHA256 source/đích/sidecar đạt; **không sửa APK sau khi ký**. APK release cũ kiểm hash trước/sau không đổi; không thay keystore.

Proof `artifacts/android-candidate-20261124-proof.json`; log build/package/badging tương ứng. Helper artifact ignored finalize-android-candidate.py. Công cụ: Flutter/Gradle/JDK/Android SDK, script ký hiện có, apksigner/aapt, Python stdlib/hash/ZIP/ELF, PowerShell/Git; áp dụng Ponytail, không agent/browser hoặc test suite mới vì không sửa logic ứng dụng.

## Cách thử và giới hạn

Chỉ dùng điện thoại/hồ sơ Android QA riêng. Candidate **cùng applicationId/versionCode/chứng thư release**, không có sandbox tách biệt nếu cài lên release hiện có. Không gỡ app có dữ liệu thật để cài thử hoặc xử lý chữ ký khác với preview/debug. Đọc README cạnh APK; không chép SQLite/ID máy để tạo thiết bị bán hàng mới.

Chưa cài/chạy/đăng nhập/POS trên điện thoại thật, không kiểm Google Play hoặc nâng cấp thiết bị thực. Build/chữ ký/manifest/ELF checks không thay nghiệm thu runtime. Web/Windows candidates vẫn là các gói riêng; URL cloud không đổi. Không commit/push/deploy/upload/remote migration hoặc dịch vụ trả phí. Không R2/subscription/nâng gói; Free có hạn mức, keystore/passphrase và backup ngoài máy vẫn chưa xác minh bàn giao độc lập.

Đề xuất: không thêm tính năng.
