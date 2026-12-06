# Windows portable candidate — 24/11/2026

LEVEL 2, tiếp tục bộ bàn giao sau Web. Build/đóng gói local từ cùng snapshot source; không cài đè ứng dụng, chạy emulator hoặc mở database thật.

## Gói và nguồn

[ZIP Windows candidate](../../artifacts/releases/ngoc-thanh-windows-0.7.0-staging-candidate-20261124T082747Z.zip), **20.616.544 bytes**, version0.7.0+7/schema30. SHA256 `3c43316cc34ead73aa1d1af9051cd1b526c7449c4ca773fbca7cc3192fbb77ff`, sidecar cùng tên `.sha256`.

Source snapshot497file/SHA ea82217990450b00cf4c9c3c1edd6912d93dca07cee226f7e45cc38f77f35708; dùng thư mục candidate riêng đã giải nén/đối chiếu trong lượt Web. Compile `API_BASE_URL=https://ngoc-thanh-pos-staging.ngoc-thanh-161df6.workers.dev` làm **mặc định khi chưa có cloud_url lưu sẵn**. Không đưa mật khẩu/key/database vào build. Giữ version hiện hành, không coi đây là release đã phát hành hoặc nâng cấp đã nghiệm thu.

## Kiểm chứng

- `flutter build windows --release --dart-define=API_BASE_URL=...`: **129,8 giây, exit0**. Không build vào app/build/windows gốc hoặc mở EXE.
- Dùng scripts/package-preview.ps1/windows-runtime.ps1 hiện có trong bản sao: ProductVersion EXE đúng0.7.0+7, CRT release x64 có chữ ký Microsoft hợp lệ; packager không dùng debug/onecore CRT.
- **68 file manifest**: CRC/count/bytes/SHA từng entry đạt; copy ZIP đích/hash/sidecar khớp; giải nén vào thư mục riêng và đọc lại mọi hash đạt.
- **17 PE EXE/DLL x64**, đủ DLL Flutter/plugin/SQLite/PDF và CRT. dumpbin đọc import dependencies của native files: MSVCP140.dll, VCRUNTIME140.dll và VCRUNTIME140_1.dll đều có trong bundle. Không dùng kết quả này để khẳng định đã chạy trên Windows sạch.
- **30 migration** trong assets đối chiếu bytes với source đều đạt; EXE trong ZIP giống EXE vừa build. Default API staging hiện diện trong AOT app.so, không có mật khẩu fixture QA đã dùng.
- ZIP/installer Windows cũ đối chiếu hash trước/sau **không thay đổi**. EXE hiện **NotSigned** (chưa Authenticode); không tự tạo/mua chứng thư.

Proof `artifacts/windows-candidate-20261124-proof.json`, log build/package tương ứng. Helper artifact ignored `finalize-windows-candidate.py`; không thêm script sản phẩm hoặc workflow. Công cụ: Flutter, PowerShell/packager, Python stdlib/ZIP/hash, Visual Studio dumpbin và Git; áp dụng Ponytail, không agent/browser mới. Không chạy lại suite nghiệp vụ vì không sửa logic ứng dụng trong lượt này.

## Tài liệu và cách thử

Gói kèm WINDOWS-CANDIDATE-INFO.json, CANDIDATE-README.md và free-operation.md. HUONG-DAN/TIEN-DO lấy bản hiện hành, metadata ghi hash overlay sau snapshot. Cập nhật docs/huong-dan-chay-thu.md để bỏ hướng dẫn bucket mặc định cũ, ghi cấu hình không R2 hiện hành, phân biệt APK preview/debug và release ký riêng, dẫn staging public thay câu chưa có URL cũ.

Giải nén toàn bộ ZIP, giữ EXE cùng DLL/data. **Chỉ thử trên máy sạch hoặc tài khoản Windows thử riêng**; ứng dụng dùng application-support directory của người dùng, không có override database QA trong gói. Không tự mở trên tài khoản/dữ liệu thật hoặc hai phiên cùng database. Không lấy SQLite/ID thiết bị QA để tạo thiết bị bán hàng mới. API mặc định staging không ghi đè cloud_url đã lưu trong DB.

## Giới hạn

Chưa chạy EXE/đăng nhập/POS trên Windows sạch, chưa cài/uninstall hoặc kiểm mất điện ở candidate này. Build/package/import checks không thay nghiệm thu runtime/thiết bị. Gói portable này không cập nhật installer cũ, APK, Web cloud, Worker hoặc D1; không commit/push/deploy/cài đặt hoặc phát sinh phí. Không R2/subscription/nâng gói; Free có hạn mức, backup Windows cần máy bật/đăng nhập/mạng và bản sao ngoài máy vẫn chưa xác minh.

Đề xuất: không thêm tính năng.
