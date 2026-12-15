# Web ngày 15/12/2026 · Nhiều quầy, kho, chuyển kho và may riêng

## Thao tác tại cửa hàng

- **Bán hàng**. Các trình duyệt của một chi nhánh cùng dùng quầy Web. Khi hai yêu cầu chọn cùng số hóa đơn hoặc cùng vị trí nhật ký, Worker đọc lại giá, số chứng từ và tồn khả dụng trước khi thử ghi lại. Tối đa bốn lần ghi cho một yêu cầu. Nếu quầy vẫn bận, thử lại đúng đơn đang mở. Khi hết hàng, kiểm tra lại giỏ.
- **Kho hàng**. Chọn Điều chỉnh kho, nhập số âm để giảm hoặc số dương để tăng. Kiểm tra tồn trước và sau, số đang giữ và số còn bán rồi ghi lý do. Số xem trước lấy lúc chọn hàng. Cơ sở dữ liệu kiểm tra lại khi ghi. Một lần lưu gồm nhiều dòng có chung một bản ghi nhật ký.
- **Chuyển kho**. Bên nhận điền số thực nhận theo từng size và màu. Nếu nhận thiếu, thay “Nhận đủ” bằng lý do thực tế. Bên gửi xem từng dòng nhận/gửi, số thiếu, người nhận và ghi chú trong Phiếu đã gửi.
- **May riêng**. Ngày hẹn theo lịch Việt Nam. Phí áp dụng cho từng sản phẩm. Khi tiền mặt vượt tổng đơn, trả phần thừa cho khách. Khi chuyển khoản vượt tổng đơn, đối chiếu lại trước khi lưu.
- Nếu báo mã đã dùng với nội dung khác, đối chiếu chứng từ đã lưu trước khi tạo yêu cầu mới. Phiếu chuyển và đơn may cũ thiếu mã băm có thể báo xung đột khi gửi lại. Không sửa chứng từ cũ.

## Kiểm chứng

Đã tái hiện lỗi tranh số chứng từ và vị trí nhật ký trên SQLite bằng cách chặn các lượt ghi đầu tiên cho đến khi mọi yêu cầu cùng đọc xong. Kiểm tra lại sau sửa với 2 và 4 quầy, thay đổi nội dung cùng mã, gửi trùng, bán chiếc cuối cùng, số tiền và sổ kho. TypeScript đạt, 215 kiểm thử API đạt trong 55 tệp.

Đã chạy Wrangler cục bộ và D1 sao chép riêng từ dữ liệu QA. Các yêu cầu HTTP gửi đồng thời cho cùng áo sơ mi trắng size M giá 125.000 đ. Hai tài khoản quản lý và thu ngân, bốn phiên trình duyệt có mã thiết bị riêng.

| Tình huống | Kết quả |
| --- | --- |
| Hai quầy, hai áo | Hai số hóa đơn khác nhau, còn 0 |
| Hai quầy, một áo | Một hóa đơn, một phản hồi 409 STOCK_CONFLICT, còn 0 |
| Gửi hai lần cùng đơn, hai áo | Cùng số hóa đơn, còn 1 |
| Bốn phiên, bốn áo | #009 đến #012, còn 0 |

Ba tình huống đầu chạy hai lượt. Đối chiếu 12 hóa đơn, mỗi hóa đơn thu 125.000 đ, trừ đúng một áo và có đúng một nhật ký. SQLite quick_check đạt. Đã dừng Worker QA. Đây là kiểm tra đồng thời qua HTTP trên máy cục bộ, chưa đo tải Cloudflare hoặc bốn trình duyệt vật lý. Không suy ra giới hạn công suất từ phép thử này.

## Chạy lại

```powershell
Push-Location api
npm.cmd run typecheck
npm.cmd test -- test/web_ops.test.ts test/web_transfers.test.ts test/web_orders.test.ts --maxWorkers=2
Pop-Location
Push-Location app
flutter.bat test --no-pub --concurrency=1 test/web_ops_pages_test.dart test/web_counter_test.dart
flutter.bat build web --release --no-pub --no-wasm-dry-run --output=build/cc15
Pop-Location
```

Chỉ thử trên dữ liệu QA. Không đổi schema, triển khai cloud, bật R2 hoặc sử dụng dịch vụ trả phí.


## Gói kiểm thử

Dart analyze sạch trên 6 tệp. 38 kiểm thử Flutter trong hai tệp đạt. Build Web release đã hoàn tất. [ZIP giao diện Web](../../artifacts/releases/ngoc-thanh-web-0.7.0-qa-ops-20261215.zip) gồm 74 tệp, 15.516.757 byte. Đã kiểm CRC, đối chiếu từng tệp với bản dựng và xác minh [SHA-256](../../artifacts/releases/ngoc-thanh-web-0.7.0-qa-ops-20261215.zip.sha256). Cần chạy Worker tương ứng. Chưa thử trực tiếp gói mới trên trình duyệt vật lý.
