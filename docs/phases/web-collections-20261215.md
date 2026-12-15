# Thu công nợ trên Web · 15/12/2026

## Tại quầy

1. Mở **Công nợ** và chọn khách, hoặc mở một hóa đơn và chọn **Thu nợ**. Kiểm tra số, ngày và quầy lập chứng từ.
2. Nhập số tiền thực nhận, chọn tiền mặt hoặc chuyển khoản. Đối chiếu **Còn nợ sau thu** rồi bấm **Thu tiền** một lần. Số thu phải lớn hơn 0 và không vượt số dư.
3. Nếu chưa có xác nhận, không nhận tiền thêm từ khách. Giữ hộp thoại và bấm **Thử lại cùng khoản thu**. Máy gửi lại cùng mã, chứng từ, số tiền và hình thức. Khi đã ghi thành công, màn hình hiển thị số tiền đã thu cùng số dư hiện tại và ẩn nút thu.
4. Nếu đã đóng tab, hết phiên hoặc có thông báo không khớp, đối chiếu lịch sử thanh toán trên chứng từ và nhật ký **Thu công nợ** trước khi tạo khoản thu khác. Không khôi phục yêu cầu chưa xác nhận sau khi đóng tab.

## Nghiệp vụ và kiểm tra

- LEVEL 3. Đã tái hiện lỗi phản hồi thử lại chỉ có cờ thành công, thiếu số dư và có thể hiển thị nhầm 0 đ. API tra giao dịch đã ghi theo cửa hàng và mã yêu cầu, kiểm người thu, quầy, chứng từ, số tiền và hình thức. Giao dịch bán ban đầu không thể dùng làm biên nhận thu nợ. Nếu không thể đối chiếu, API báo xung đột. Số dư được đọc lại từ sổ công nợ.
- Danh sách khách lấy hạn sớm nhất từ các chứng từ còn dư nợ tại chi nhánh. Dùng bảng số dư sẵn có với chỉ mục cho các khoản chưa tất toán. Không thay đổi cấu trúc dữ liệu. Danh sách hiển thị tối đa 200 khách và tính tổng trên kết quả đang hiển thị.
- Đã kiểm gửi lại, đổi số tiền, đổi hình thức, sai người thu, sai chứng từ, hạn cũ đã tất toán và thu nhiều lần. Kiểm thử giao diện 320 px gồm bấm đúp, mất phản hồi, thiếu số dư, chặn thu vượt, giữ nguyên mã yêu cầu và chặn thu tiếp sau thành công.
- AI Agents V4 dùng một lượt trợ lý miễn phí để gợi ý tình huống với số liệu giả. Mã, dữ liệu và tài khoản dự án chỉ dùng trong môi trường phát triển.


## Kết quả QA cục bộ

- Dùng Flutter Web release và Worker cục bộ với bản sao SQLite của D1 thử nghiệm. Proxy thử nghiệm chỉ thay phản hồi thành HTTP 503 sau khi Worker trả 200 cho lần thu đầu tiên. [Màn hình chờ xác nhận](../../artifacts/collect15-qa/thu-no-cho.jpg). Bấm **Thử lại cùng khoản thu** cho hóa đơn #003. Số dư từ 230.000 đ còn 180.000 đ sau khi thu 50.000 đ. Tổng dư nợ QA01 từ 600.000 đ còn 550.000 đ.
- D1 từ 9 lên 10 thanh toán và thêm một nhật ký thu cho hóa đơn. Hai nguồn số dư đều bằng 180.000 đ. Vẫn có 39 dòng sổ kho. Không thay đổi cơ sở dữ liệu QA gốc. Kiểm tra toàn vẹn và khóa ngoại đạt.
- Tải trực tiếp [Excel](../../artifacts/collect15-qa/doanh-thu.xlsx) và [PDF](../../artifacts/collect15-qa/doanh-thu.pdf) báo cáo 01–15/12/2026. Đọc bảng XML trong XLSX, kiểm CRC và xem PDF qua Poppler. Hai bảng khớp nhau. Ngày 13/12 doanh thu thuần 2.420.000 đ, thu 1.945.000 đ, hoàn 125.000 đ. Ngày 15/12 thu 50.000 đ, doanh thu phát sinh 0 đ. Khoản thu nợ không tính lại vào doanh thu. Chưa kiểm bằng Excel desktop, Safari hoặc máy in thật.
- 14 ca Flutter và 15 ca API đạt. Kiểm tra kiểu TypeScript và phân tích Dart đạt. Nhật ký trong `artifacts/collect15-*.log`. Đã đăng xuất và dừng hai máy chủ QA.
- [Gói Web QA](../../artifacts/releases/ngoc-thanh-web-0.7.0-qa-collection-20261215.zip) có 74 tệp, kiểm CRC, so từng tệp với bản dựng và đối chiếu [SHA-256](../../artifacts/releases/ngoc-thanh-web-0.7.0-qa-collection-20261215.zip.sha256) đạt. Chỉ chứa giao diện, cần dùng cùng Worker đã sửa. Không triển khai Cloudflare.

## Lệnh kiểm tra từ gốc dự án

```powershell
Push-Location app
flutter test --no-pub --concurrency=1 test/web_ops_pages_test.dart test/cloud_audit_test.dart
flutter build web --release --no-pub --no-wasm-dry-run --output=build/collect15
Pop-Location
Push-Location api
npm.cmd run typecheck
npm.cmd test -- test/web_ops.test.ts test/web_orders.test.ts test/web_schools.test.ts --maxWorkers=1
Pop-Location
```
