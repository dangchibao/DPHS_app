# Tra cứu chứng từ Web · 15/12/2026

## Cách dùng ở quầy

| Màn hình | Cách đọc | Từ khóa |
| --- | --- | --- |
| Hóa đơn | Hóa đơn #007 | HD007 |
| Hóa đơn, đổi trả | Phiếu đổi trả #007 | DT007 |
| Giữ hàng | Phiếu giữ hàng #007 | DH007 |
| May riêng | Đơn may #007 | MR007 |
| Chuyển kho | Chuyển kho #007 | Xem quầy gửi, nơi nhận và ngày trên dòng phiếu |

- Ở **Hóa đơn**, nhập `#007` hoặc `7` rồi nhấn Enter để xem các loại chứng từ có số 007. Có thể tìm bằng mã đầy đủ, tên hoặc điện thoại. Số hơn ba chữ số nên nhập kèm dấu # hoặc tiền tố, ví dụ `#1007`.
- Mỗi quầy có thể bắt đầu lại từ 001 ngày hôm sau. Kiểm tra **ngày, chi nhánh, quầy, khách và số tiền** trước khi chọn. Nếu thấy nhiều kết quả, dùng **Chọn ngày** hoặc dán mã đầy đủ. Danh sách hóa đơn hiển thị tối đa 100 kết quả gần nhất. Giữ hàng lọc trong danh sách đã tải.
- Sau khi bán hoặc khi xem chi tiết hóa đơn, chọn biểu tượng sao chép để lấy nguyên mã. Ví dụ `HD-CN01-A2-20261215-007` hiển thị **Hóa đơn #007**, kèm **15/12/2026 · CN01 · Quầy A2**. Khi liên hệ giữa các chi nhánh, dùng mã đầy đủ.
- Khi xem phiếu đổi trả, kiểm tra chứng từ gốc, hàng khách trả, hàng giao thay thế và giá trị cấn nợ. PDF giữ mã đầy đủ và số phiếu, ghi rõ nếu hóa đơn đã hủy. Tên tệp PDF vẫn dùng mã đầy đủ để tránh ghi đè giữa các quầy.

## Giới hạn và quyết định

- LEVEL 2 cho giao diện Web và PDF. LEVEL 3 cho đối chiếu chứng từ cùng số. Không đổi khóa, mã đã phát hành, bộ đếm, lược đồ hoặc dữ liệu lịch sử. Các mã không nhận diện được giữ nguyên. Chỉ dùng số rút gọn để tra cứu, mọi thao tác theo UUID của dòng đã chọn.
- Cần dùng cùng phiên bản Worker có `documentSearch`, `returned_lines` và số dư từ sổ công nợ. Không yêu cầu dịch vụ mới. Bản Windows và Android không thay đổi.
- AI Agents V4 nhận một bài kiểm thử UX công khai bằng số giả. Không chuyển mã nguồn, hồ sơ, thông tin đăng nhập hoặc dữ liệu bán hàng cho trợ lý ngoài. Claude Code chưa được V4 xác minh chi phí khi được gọi từ phiên Codex.



## Kiểm thử

- Flutter đạt 36/36 ca gồm kiểm chứng từ trùng số tại 320, 390 và 1280 px, xử lý ngày không hợp lệ, số trên 999, thanh toán, gửi lại và quầy bán. Đã kiểm tra bố cục ba mẫu PDF A5 bằng Poppler. Phiếu đổi M sang L có chênh lệch 0 đ. Phiếu trả hàng trị giá 125.000 đ cấn nợ 35.000 đ, hoàn khách 90.000 đ.
- API đạt 14/14 ca. Dữ liệu giả có hai quầy cùng số 007, số 1007 và bản ghi hai phía mốc 00:00 giờ Việt Nam. Đã kiểm tìm theo số, tiền tố, mã đầy đủ, ngày và cách ly cửa hàng. TypeScript và Dart báo sạch trong phạm vi kiểm tra.
- Lệnh chạy tại thư mục gốc với Flutter SDK và Node.js có sẵn.

```powershell
Push-Location app
flutter test --no-pub --concurrency=1 --dart-define=WRITE_REPORT_QA=true --dart-define=REPORT_QA_DIR=../artifacts/ref15 test/web_invoice_pdf_test.dart test/web_ops_pages_test.dart test/web_counter_test.dart
flutter build web --no-pub --release --no-wasm-dry-run --output=build/ref15
Pop-Location
Push-Location api
npm.cmd test -- test/web_ops.test.ts test/web_orders.test.ts --maxWorkers=1
npm.cmd run typecheck
Pop-Location
```

## Xác minh bản Web phát hành cục bộ

Đã dùng thu ngân QA và D1 thử nghiệm. [Ảnh tìm #002](../../artifacts/ref15/tim-002.jpg) có hai dòng. `HD002` chỉ trả hóa đơn 290.000 đ. `DT002` chỉ trả phiếu đổi hàng chênh lệch 0 đ. Mở phiếu đổi thấy đúng mã gốc hóa đơn #006, phần hàng trả và hàng giao thay thế. Đã mở xem trước PDF và xác nhận sự kiện tải xuống của trình duyệt. Đã đăng xuất và dừng máy chủ thử nghiệm. Chưa kiểm tra máy in vật lý hoặc Safari trên thiết bị thật.

[Gói ZIP giao diện Web](../../artifacts/releases/ngoc-thanh-web-0.7.0-qa-codes-20261215.zip) có 74 tệp, nén còn 15.513.757 byte. Kiểm tra CRC, nội dung từng tệp và [SHA-256](../../artifacts/releases/ngoc-thanh-web-0.7.0-qa-codes-20261215.zip.sha256) đạt. Máy chủ thử nghiệm phục vụ đúng main.dart.js của bản dựng. Cần Worker tương ứng. Chưa triển khai lên Cloudflare.
