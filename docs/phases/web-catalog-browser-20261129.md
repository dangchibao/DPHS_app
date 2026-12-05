# Danh mục Web: kiểm lưu và retry trên browser — 29/11/2026

LEVEL 3, hoàn tất kiểm browser cho web-catalog-save-20261129.md. Chỉ thêm entrypoint QA, không sửa runtime sản phẩm lần nữa.

## Cách kiểm

app/test/browser/catalog_save_probe.dart dùng WebCatalogPage và CloudApi thật, với MockClient/danh mục fixture trong bộ nhớ. API gửi bình thường qua lớp client nhưng không phát request ra fixture.test. F8 ở wrapper QA nhả phản hồi đang giữ: lần đầu503, lần sauACK đúng mutation ID; không phải phím tắt của phần mềm sản phẩm. Phản hồi có header JSON UTF-8, không mật khẩu/tài khoản hoặc dữ liệu thật.

Giữ timeout15 giây của CloudApi, nhả bằng F8 ngay sau thao tác kiểm; không sửa timeout hoặc dựa vào sleep. So sánh nguyên chuỗi request.body giữa hai POST, gồm UUID và records, không chỉ so tên sản phẩm. ACK thành công cập nhật fixture tên/giá/version, giữ tồn mẫu7, trả GET mới cho màn hình.

## Kết quả browser

Build QA release **46,2 giây/exit0**, format/analyze entrypoint sạch. Cờ pwa-strategy=none chỉ cho QA và có cảnh báo deprecated; không đổi PWA của gói sản phẩm.

CUA IAB tab riêng, static server loopback8087:

1. Mở biến thể QA, sửa tên thành “Áo QA đã sửa”, nhập lý do.
2. Bấm Lưu rồi chạm vị trí ngoài hộp thoại: form vẫn hiện Đang lưu, các trường/Đóng bị khóa.
3. F8 trả503: form/lý do/tên được giữ, hiện thông báo lỗi QA và cho thử lại.
4. Bấm Lưu lần nữa rồi Escape: form vẫn Đang lưu. F8 trảACK: dialog đóng, tên mới hiển thị ở danh mục.
5. Banner xác nhận **POST2/GET2/payload retry giống nhau**, tồn mẫu7 và giá150.000đ giữ nguyên. Mở lại editor lúc rảnh rồi Escape: đóng được, không phát thêmPOST.

Console error=[] ở lần đọc cuối; có ảnh form sau lỗi503 và danh mục sau ACK. Tab đóng, server đúng PID/argv đã dừng/cổng8087 đóng. Candidate102734Z kiểm SHA giữ nguyên; không rebuild gói sản phẩm vì chỉ thêm QA.

Đây là kiểm UI/idempotent payload trong browser qua HTTP giả lập; **không kiểm giao dịch/audit/tồn kho hoặc xác thực Workers/D1 thật**. Con số tồn7 thuộc fixture, không dùng làm bằng chứng ledger thật. Không coi chặn pop dialog là chặn đóng tab/reload/điều hướng browser. Hai regression VM/quay lại Navigator và18 test trước có phạm vi riêng, không cộng các bước browser thành suite mới hoặc chạy lại khi runtime không đổi.

## Chạy lại và bằng chứng

Từ app:

```powershell
flutter build web --release --no-pub --no-wasm-dry-run --target=test/browser/catalog_save_probe.dart --output=build/web-catalog-save-probe --pwa-strategy=none
```

Serve duy nhất build/web-catalog-save-probe trên loopback/cổng QA trống, mở tab riêng. Dùng dữ liệu có sẵn; F8 chỉ nhả request đã bấm lưu. Không để request chờ quá15 giây khi kiểm giữ form. Entrypoint không import từ lib/main.dart/không đóng kèm gói sản phẩm.

Artifacts/web-catalog-browser-20261129-build.log, -analyze.log, -proof.json, -retry.jpg và -saved.jpg ghi kết quả. Không lưu payload có danh tính thật hoặc cần trao credential.

File đổi: entrypoint QA mới, README/backlog/progress, hồ sơ này và link bổ sung trong báo cáo sửa lỗi. Công cụ Flutter/Dart, PowerShell/Git/apply_patch, Python static server, CUA IAB; áp dụng Ponytail, không agent/dependency mới.

Chưa Safari/iPhone hoặc thao tác này với server thật; không commit/push/deploy, emulator, dữ liệu thật hoặc phí mới. Web candidate mới nhất vẫn102734Z, native gói trước chưa chứa các sửa Web dùng chung; backup ngoài máy/khóa độc lập chưa xác minh. Đề xuất: không thêm tính năng.
