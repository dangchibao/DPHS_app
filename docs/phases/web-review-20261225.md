# Web 0.7.4+11 · 25/12/2026

Mở [Web trên máy](http://localhost:8080/) hoặc nhấp đúp [Mo-Web-DPHS.cmd](../../Mo-Web-DPHS.cmd). Xem [hướng dẫn về cửa hàng mẫu và tài khoản](web-main-20261224.md). Khi kiểm thử, dùng dữ liệu giả.

## Kiểm tra giỏ tạm

1. Tại **Bán hàng**, thêm một món rồi bấm **Cất giỏ**. Thêm món khác và nhập số tiền khách đưa. Chờ dòng **Đã lưu trên trình duyệt này**.
2. Tải lại trang, sau đó đóng hẳn trình duyệt. Mở lại đúng địa chỉ trong cùng hồ sơ trình duyệt và đăng nhập cùng tài khoản, vai trò và cửa hàng. Kiểm tra giỏ đang bán, tiền khách đưa và **Giỏ tạm**. Web kiểm tra lại giá và tồn, không tự gửi thanh toán.
3. Nếu không đủ dung lượng, giữ nguyên tab. Kiểm tra chỗ trống mà không xóa dữ liệu trang này. Chọn **Thử lưu giỏ** và kiểm tra lại thông báo. Nút này chỉ lưu trên máy. Nếu vừa thanh toán mà chưa thấy kết quả, kiểm tra **Hóa đơn** trước khi thu lại.

Khi không thể ghi toàn bộ, Web ưu tiên giữ bản đơn chờ đã lưu nếu trùng khớp, hoặc giữ những giỏ vẫn đang cất. Web không dùng giỏ đang bán cũ thay cho giỏ ghi lỗi. Khi giải mã được bản lưu nhưng một giỏ không đọc được, Web bỏ qua giỏ lỗi và cảnh báo. Không bảo đảm khôi phục thay đổi chưa lưu, dữ liệu đã xóa, hồ sơ ẩn danh đã đóng hoặc bộ nhớ bị chặn. Đăng xuất chủ động xóa các giỏ của quầy hiện tại.

## Các mục cần thử

- **Tài khoản & QR chuyển khoản**. Đổi ngân hàng hoặc số tài khoản khi có ảnh QR. Phải bỏ ảnh cũ hoặc chọn ảnh mới trước khi lưu. Tại quầy, chọn chuyển khoản và quay lại sau khi đổi trang. Nếu không tải được thông tin, chọn **Thử lại**. Kiểm tra đúng người nhận và giao dịch ngân hàng trước khi ghi thanh toán. Web không đọc nội dung ảnh để xác nhận chủ tài khoản.
- **Chấm công**. Chọn tháng trước và chấm bù. Chọn ngày trong tháng đó. Khi sửa một bản công, Web giữ nguyên người và ngày. Nếu mất phản hồi, giữ hộp thoại và chọn **Thử lưu lại**. API kiểm tra mã và nội dung lần gửi trước khi xác nhận lại.
- **Bảng size, combo, bảng giá và phụ thu may**. Khi tải lỗi, Web bỏ dữ liệu cũ, khóa thao tác thêm và cho phép thử lại. Đã thử bố cục ở chiều rộng 320 px.
- **Tra hàng tại quầy và kho**. Nhập tên không dấu, thử cả đầu tên và giữa tên. Với các cụm ngắn ở đầu tên, API đối chiếu trực tiếp các chữ có dấu. Các trường hợp còn lại vẫn dùng bước chuẩn hóa trước khi phân trang.

## Kết quả trên máy

- Flutter analyze sạch, đạt 137/137 kiểm thử Web, 224/224 kiểm thử API và 8/8 kiểm thử công cụ Web. TypeScript, Prettier với `--end-of-line auto` và Wrangler dry-run đều đạt.
- Kiểm tra WebCartCache qua bốn tiến trình Chrome độc lập dùng chung hồ sơ tạm. Lặp lại với hồ sơ khác khi bộ nhớ trang gần đầy, xác nhận giữ được giỏ đã cất, tách người dùng và xóa được giỏ. Đây là bài thử lớp lưu trữ. Các thao tác giao diện giỏ được kiểm tra bằng Flutter.
- Chạy `npm run simulate -- load/web_search.test.ts --reporter=verbose` trong `api` với D1 cục bộ, 20.000 khách và 20.000 biến thể. Tìm “ao dong phuc” khớp 19.999 mặt hàng. Hai lần đo trang đầu mất 220 ms và 101 ms, [lần đo bản trước](web-main-20261225.md) mất 902 ms. Lần cuối kiểm tra thêm đúng 19 mã hàng còn lại ở trang 334 và hết trang. Thời gian phụ thuộc tải máy và vị trí từ khóa.
- Xác minh 78 tệp trong gói Web, 77 tệp cài trên máy khớp bản dựng và mã JavaScript tải qua HTTP có cùng SHA-256. Mỗi cửa hàng mẫu trả đúng 35/35 yêu cầu cơ bản. Đạt thêm 40 trường hợp ở cửa hàng thứ nhất và 36 ở cửa hàng thứ hai. Thủ kho xem được kho và phiếu nhận, bị chặn ở nghiệp vụ bán hàng.

Phạm vi phát hành gồm máy này và mã nguồn trên GitHub main. Không triển khai Cloudflare hoặc thay đổi dữ liệu thật. Cần chạy Web và API cùng bản. Chưa kiểm tra thủ công từng màn hình trên Safari, điện thoại, máy quét và máy in thật. Bản sao ngoài máy chưa được xác minh.
