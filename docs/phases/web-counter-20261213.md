# Quầy bán và quản lý Web · 13/12/2026

Phạm vi theo [kế hoạch UI/UX](web-ux-plan-20261213.md). LEVEL 3 cho quét, tính giá, gửi lại, tiền, kho và phạm vi cửa hàng. LEVEL 2 cho bố cục và điều hướng. Bản cục bộ trên nền 0.7.0+7, schema 30. Không cần migration, dịch vụ mới hoặc R2.

## Dùng tại quầy

- Vào **Bán hàng**, nhấn **F2** khi đang ở quầy để đặt con trỏ vào ô tìm. Quét mã và Enter, hoặc bấm mặt hàng. Nếu có nhiều kết quả, chọn đúng size và màu. Số còn hiển thị trong danh sách trừ cả số đã chọn ở giỏ này. Máy chủ kiểm lại tồn khi ghi.
- Màn hình đủ chỗ có hai cột. Màn hẹp có **Xem giỏ** và **Thêm sản phẩm**. Tổng và nút thanh toán nằm ngoài danh sách cuộn. **Vừa đủ** đặt tiền khách đưa bằng số phải thu và cho phép số này cập nhật theo giỏ. Khi đã tự nhập tiền, quầy giữ số đã nhập để tính thừa hoặc thiếu.
- Dùng **Thêm khách hàng** nếu cần ghi nợ. Kiểm tra tên và số nợ trong bước xác nhận. **Ưu đãi** mở bảng giá và khuyến mãi đang có. Khi chờ giá, quầy chưa cho thanh toán. Nếu giá thay đổi trên máy chủ, kiểm lại số tiền mới rồi mới bấm thanh toán.
- Nếu mạng ngắt sau khi gửi, giữ nguyên tab, kiểm tra hóa đơn và chọn **Thử lại cùng đơn**. Không nhập lại đơn khác để thay thế trong lúc chưa rõ kết quả. Giỏ chỉ ở trong bộ nhớ phiên hiện tại. Tải lại trang, đóng tab hoặc hết phiên có thể mất giỏ. Web chỉ bán khi có mạng.
- Chuyển qua Hóa đơn rồi quay về vẫn giữ giỏ. Giao phiếu giữ dùng một giỏ riêng, không cộng hàng đang giữ vào đơn bán lẻ. Xóa giỏ có bước xác nhận.

## Thay đổi và cách kiểm chứng

| Hạng mục | Cách xử lý |
|---|---|
| Quét và tìm | Tách các lần Enter khỏi tìm kiếm gợi ý sau 350 ms. Xử lý theo thứ tự, tránh để phản hồi tìm kiếm cũ hủy lần quét mới. Không dùng phím Enter để thanh toán. |
| Báo giá | Đánh dấu kết quả cũ hết hiệu lực ngay lúc thay đầu vào. Không dùng giá ưu đãi đã bỏ để điền tiền nhận. Gửi `expected_total` để API kiểm tra số phải thu. |
| Gửi lại | Giữ nguyên nội dung và UUID của đơn chưa xác nhận. API so dấu băm dữ liệu đã chuẩn hóa, trả số đã thu và tiền thừa trong snapshot gốc. Mã đã dùng nhưng nội dung khác nhận 409. Hóa đơn cũ thiếu dấu băm cần đối chiếu thủ công khi có yêu cầu gửi lại. |
| Điều hướng | Trang dùng mã ổn định. Điện thoại có ba lối tắt theo quyền và Menu. Khung trang giữ tên cửa hàng theo mã phiên. Không lưu giỏ hay thông tin khách vào bộ nhớ trình duyệt dài hạn. |
| Tổng quan | Cảnh báo mở báo cáo chỉ xem, đã lọc cùng phạm vi, có thể bỏ lọc. Khi xem tất cả, dòng chi tiết kèm cửa hàng. Không truyền bộ lọc báo cáo sang API ghi. |
| Kho và sau bán | Tồn thực, số tại quầy, hàng giữ và khả dụng tại quầy được tách rõ. Có tìm phiếu giữ, lọc khách quá hạn và đơn may trễ theo ngày Việt Nam. Trạng thái và thao tác trên danh sách hẹp xuống dòng. |
| Quản lý | Chọn loại báo cáo gọn trên màn hẹp. Đổi kỳ lương ẩn kết quả cũ. Hộp thoại dùng chung chặn thao tác quay lại khi đang lưu. Sản phẩm ghi rõ Sửa và Thêm size/màu. |

## Bằng chứng cục bộ

- Trước khi sửa, kiểm thử tái hiện mất mã khi chờ 350 ms, chuỗi A/A/B chỉ còn B, báo giá cũ quay lại sau khi bỏ ưu đãi và mất giỏ khi chuyển trang. Khi gửi lại giao dịch 190.000 đ nhận 200.000 đ, API cũ trả thừa 0 đ. Các bản ghi kiểm thử ở `artifacts/ux13-red.log` và `artifacts/ux13-api-red.log`.
- Kiểm thử API Web 15 tệp, 31 ca đạt. TypeScript và Prettier đạt. Có kiểm bán, gửi lại, xung đột nội dung, giá thay đổi, giữ 4/5 và giao xong còn 1/5, số giữ trở về 0. Kho tìm chính xác mã vạch có số 0 đầu. Đã kiểm thêm việc gửi lại đơn chuyển khoản sau thu nợ. Biên nhận vẫn ghi 50.000 đ đã thu ban đầu, công nợ hiện tại chỉ còn 50.000 đ sau lần thu tiếp 100.000 đ.
- Trình duyệt trên bản QA đầu dùng Worker chạy local, D1 riêng và tài khoản thu ngân mẫu. Mở Hóa đơn rồi quay về vẫn thấy ba áo. Hóa đơn `HD-QA01-WEB-20261213-005` bán 2 áo L, 1 áo M, tổng 375.000 đ, nhận 400.000 đ, trả lại 25.000 đ. D1 ghi 4 → 5 hóa đơn, 6 → 7 thanh toán, 33 → 35 dòng kho, 4 → 5 nhật ký INVOICE_SYNC. Quầy còn 28 áo L và 28 áo M. Kiểm tra SQLite quick_check đạt, không có lỗi khóa ngoại.
- Phiếu `DH-QA01-WEB-20261213-002` giữ 1 áo S, sổ kho vẫn 35 dòng. Khi thu hẹp cửa sổ, bản đầu làm mất bộ lọc. Khi nhập Enter sát nhau trong trình duyệt đã bật trợ năng, một lượt nhập bị hụt và phải nhập lại để hoàn tất đơn trên. Bổ sung xử lý Enter vật lý và giữ cây nội dung khi thay bố cục.
- Thử lại trên bản `ux13-delivery` với trợ năng bật. Quét L, L, M liên tiếp nhận đủ 3 áo, ô quét giữ con trỏ. Đổi khung 1280 → 390 → 1280 px giữ đủ giỏ và bộ lọc không dấu “giu 13”. Hóa đơn `HD-QA01-WEB-20261213-006` tổng 375.000 đ, nhận 400.000 đ, trả lại 25.000 đ. Bán đơn mới đưa con trỏ về ô quét và xóa giỏ. Ảnh QA lưu trong `artifacts/ux13-delivery.jpg`, `ux13-phone.jpg` và `ux13-receipt-final.jpg`.
- Đơn may `MR-QA01-WEB-20261213-002` dùng tám số đo mẫu, hẹn 20/12. Giá áo 125.000 đ, phí cơ bản 30.000 đ, thêm túi 15.000 đ, tổng 170.000 đ. Cọc 50.000 đ, còn 120.000 đ. Sau hai giao dịch, D1 có 6 hóa đơn, 9 khoản thu, 37 dòng kho và 6 nhật ký INVOICE_SYNC. Quầy còn 26 áo L và 27 áo M. SQLite quick_check đạt, không có lỗi khóa ngoại.
- Flutter đạt 64 ca trong 13 tệp. Có kiểm 5 vai trò, 6 chiều rộng 320–1440 px, giỏ 20 dòng, thời gian phản hồi đảo thứ tự, bấm đúp và phiếu giữ tách giỏ bán lẻ. Bổ sung sau lần chạy trình duyệt phần báo lỗi khi nhận 429, giới hạn dịch vụ hoặc 503. Các ca mô phỏng xác nhận quầy không tự bán tiếp và gửi lại cùng UUID, cùng nội dung.
- Không chạy Android Emulator, không thay đổi dữ liệu thật hay triển khai. Khi đưa ra sử dụng cần cập nhật cả Worker và giao diện Web cùng phiên bản. Kiểm thử bằng bàn phím mô phỏng không thay cho máy quét HID tại cửa hàng. Không dùng kết quả trên để kết luận về Safari, in ra máy thật hoặc khôi phục sau khi đóng tab.

Ngoài 64 ca trên, một ca bổ sung riêng đạt ở khung 390 × 844 px với chữ 130%, bàn phím mô phỏng chiếm 300 px và tên dài. Nhập 123.456.789 đ cho đơn 100.000 đ hiện đúng 123.356.789 đ tiền thừa, ô nhập và nút thanh toán đều chạm được sau khi cuộn đến ô tiền. Phân tích Dart không còn cảnh báo trong 19 tệp đã thay đổi và bổ sung.

## Kiểm tra tệp xuất

Đã chạy lại hai ca xuất tệp với thư mục riêng `artifacts/ux13-exports`. Đọc lại các ô dữ liệu trong `bao-cao-lai-gop-mau.xlsx`, kiểm tra CRC, tiêu đề, dữ liệu và không có công thức. Đối chiếu số liệu với bản kết xuất PDF bằng Poppler. Hai áo có doanh thu 190.000 đ, giá vốn 100.000 đ và lãi gộp 90.000 đ. Kiểm tra thêm mẫu hóa đơn Web riêng, tổng 290.000 đ, đã thu 200.000 đ, còn nợ 90.000 đ. Cả hai PDF đều một trang và hiển thị đúng dấu tiếng Việt. Đây là dữ liệu kiểm thử của hàm xuất, độc lập với đơn đã bán trong trình duyệt.

## Gói Web QA

Đã dựng `app/build/ux13-release` và kiểm tra [ZIP quầy Web](../../artifacts/releases/ngoc-thanh-web-0.7.0-qa-pos-20261213.zip). Có 74 tệp tĩnh, tổng dung lượng nén 15.753.669 byte. Kiểm CRC và so từng tệp đã giải nén với bản dựng đều đạt. Đã loại tệp ẩn và bản đồ mã nguồn. [Mã SHA-256](../../artifacts/releases/ngoc-thanh-web-0.7.0-qa-pos-20261213.zip.sha256) cũng được đối chiếu bằng PowerShell. Đây là gói dùng cục bộ, cần chạy cùng mã API trong dự án.

## Cách kiểm tra lại

Trong `app`, dùng SDK Flutter đã cài và phụ thuộc đã tải.

```powershell
flutter test --no-pub --concurrency=2 test/web_counter_test.dart test/web_menu_test.dart test/web_ops_pages_test.dart test/web_catalog_test.dart test/web_payroll_test.dart test/web_session_test.dart test/web_status_test.dart test/web_identity_test.dart test/web_sort_test.dart test/web_pricing_scope_test.dart test/web_invoice_pdf_test.dart test/cloud_reports_test.dart test/report_export_test.dart
flutter test --no-pub --concurrency=1 --dart-define=WRITE_REPORT_QA=true --dart-define=REPORT_QA_DIR=../artifacts/ux13-exports test/report_export_test.dart test/web_invoice_pdf_test.dart
flutter build web --release --no-pub --no-wasm-dry-run --output=build/ux13-release
```

Trong `api`, chạy kiểm thử trên cơ sở dữ liệu mẫu.

```powershell
npm.cmd run typecheck
npm.cmd test -- test/web_ --maxWorkers=2
```

Để thử giao diện khi Worker QA cục bộ và D1 riêng đã sẵn sàng ở cổng 8793, chạy `node scripts/qa-static-proxy.mjs ../app/build/ux13-release 8080 8793` trong `api`. Mở `http://localhost:8080` bằng tài khoản QA. Trong Bán hàng, thử hai lần mã `8930000000102` và một lần mã `8930000000101` với dữ liệu mẫu. Chỉ bấm thanh toán sau khi kiểm tra đúng quầy QA và số tiền. Gói Web tĩnh không chứa Worker, dữ liệu hoặc thông tin đăng nhập.

## Phạm vi chưa nghiệm thu

- Đợt 0 chưa có số liệu trước và sau cho mọi luồng, gồm số yêu cầu mạng khi đổi size và thu nợ. Không suy ra mức tăng tốc từ thời gian chạy kiểm thử.
- Đợt 1–4 đã tập trung vào quầy bán. Đã [đổi size trên trình duyệt và đối chiếu hai chi nhánh trong D1](web-ops-qa-20261213.md). Chưa thử hai quầy đồng thời trên hai trình duyệt, bàn phím thật trên thiết bị cảm ứng hoặc Safari.
- Đợt 5 đã thử ghi tám biểu mẫu quản lý trên trình duyệt QA. Việc dựng tệp bằng hàm xuất dữ liệu chưa kiểm được hộp thoại tải xuống của từng trình duyệt.
