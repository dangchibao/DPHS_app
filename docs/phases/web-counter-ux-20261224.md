# Web PWA ngày 24/12/2026

## Bán hàng

Thu ngân vào Bán hàng ngay sau đăng nhập. Nhân viên kho vào Kho hàng, kế toán vào Công nợ, chủ và quản lý vào Tổng quan. Các mục thường dùng nằm đầu menu hoặc dưới màn hình điện thoại. Phần Hỗ trợ nâng cao ở màn đăng nhập chứa thiết lập máy chủ.

1. Tìm hoặc quét hàng. Chọn size trong nhóm sản phẩm và màu. Số còn bán đã trừ hàng giữ và số trong giỏ. Size khác giá hiển thị giá riêng.
2. Dùng Gợi ý size khi cần tư vấn. Chọn Ưu đãi để mở giảm giá, bảng giá và khuyến mãi. Bán theo trường chỉ hiện khi có trường đang dùng.
3. Chọn mệnh giá hoặc Vừa đủ. Đối chiếu Phải thu và Trả lại khách rồi mới thanh toán. Nếu mất phản hồi, giữ tab và dùng Thử lại cùng đơn.
4. Dùng Cất giỏ để bán cho khách tiếp theo. Trong Giỏ tạm, chọn giỏ cần mở. Giỏ đang nhập được cất và giỏ mở lại phải nhận báo giá mới. Giỏ tạm không giữ tồn. Bản mới [khôi phục cả sau khi đóng trình duyệt](web-cart-restore-20261224.md) trên cùng hồ sơ, tài khoản và cửa hàng. Đăng xuất chủ động xóa giỏ của quầy hiện tại. Không cất phiếu giao hàng giữ hoặc đơn đang chờ xác nhận.
5. Chọn khách có sẵn, mở Lịch sử mua để xem tối đa 100 chứng từ gần nhất. Chỉ mua lại hóa đơn còn hiệu lực vào giỏ trống. Đơn mới lấy mặt hàng và số lượng gốc, kiểm tồn và tính lại giá. Kiểm tra số lượng nếu khách từng trả hàng. Thanh toán và ưu đãi cũ không được sao chép. Nút hoàn tác khôi phục lần thay đổi mặt hàng gần nhất trước khi phát hành.

## Kho và công nợ

Trong Nhập hàng có thể chọn nhiều size, kể cả size đã hết. Khi điều chỉnh, mỗi dòng có Tăng kho hoặc Giảm kho và số lượng dương. Đọc tồn dự kiến và số đang giữ trước khi xác nhận.

Tìm công nợ theo tên có dấu, không dấu hoặc số điện thoại trên toàn bộ khách còn nợ trong cửa hàng. Lọc trước khi lấy tối đa 200 kết quả. Tổng trên màn hình chỉ cộng các dòng đang hiện. Lọc quá hạn hiển thị tổng dư nợ của từng khách có ít nhất một khoản quá hạn. Hóa đơn vẫn nhận số ngắn, mã đầy đủ và số điện thoại.

## Kiểm chứng

- Flutter 3.50.3, analyze không có cảnh báo, 83/83 kiểm thử Web. Đã kiểm tra các kích thước 320–1440 px bằng widget, có ca bật bàn phím và phóng chữ.
- Bảng size ở 320 px xóa gợi ý cũ khi sửa số đo. Ca thử nhập 156,5 cm và 45,5 kg cho kết quả M và L ở ranh giới hai size. Đổi sang 46 kg chỉ còn L sau khi bấm Gợi ý.
- Biểu mẫu phụ thu ở 390 px gửi đúng ngưỡng 80,5 cm, bậc 1,5 cm và hai yêu cầu riêng. Với số đo 82,1 cm, phí cơ bản 35.000 đ, hai bậc 5.000 đ và hai yêu cầu 15.000 đ và 10.000 đ, phụ thu là 70.000 đ mỗi áo. Hai áo giá gốc 125.000 đ mỗi chiếc có tổng 390.000 đ. Bỏ thêu tên giảm còn 360.000 đ. Cả ba ca trên dùng API giả lập trong kiểm thử widget.
- TypeScript và 216/216 kiểm thử API đạt. Kiểm khách thứ 201, tên trùng, ký tự đặc biệt, hàng ngừng bán và phân tách cửa hàng. Wrangler build dry-run đạt. Prettier đạt khi tự nhận kiểu xuống dòng trên Windows. Lệnh lint mặc định báo 113 tệp xuống dòng CRLF có sẵn.
- Dữ liệu giả trên máy cục bộ. Hai tab bán áo M đồng thời, hóa đơn #005 và #006 mỗi đơn 125.000 đ, trả lại 75.000 đ và 375.000 đ. Quầy còn 27 thay vì 29. Đã thử F5, cất và mở giỏ, xem giỏ và hoàn tác ở khung nhìn 390 px.
- Phiếu chuyển #002 gửi 4 váy, nhận 3. Màn hình yêu cầu lý do, phiếu rời danh sách chờ. Đọc lại cơ sở dữ liệu QA khớp số lượng và lý do. Phiếu may #001 tổng 400.000 đ, đã cọc 150.000 đ, thu thêm 250.000 đ, dư nợ về 0.
- Trên bản Web mới, đã ghi một phiếu điều chỉnh áo sơ mi nam tại cửa hàng QA 2. Bảng kho hiện S từ 8 xuống 7, L từ 8 lên 9, M và XL giữ nguyên 8. Cột tình trạng hiển thị đầy đủ. Kiểm thử widget nhập hai size và chặn giảm quá tồn đã đạt. Chưa nghiệm thu thiết bị thật, dữ liệu thật hoặc dịch vụ trực tuyến.

## Bản dùng thử

Gói `artifacts/releases/ngoc-thanh-web-0.7.0-preview.zip` đã kiểm tra SHA-256 từng tệp bằng `scripts/package-web-preview.ps1`. Gói chỉ chứa giao diện và hướng dẫn, cần Worker cùng phiên bản. Không mở trực tiếp index.html từ ổ đĩa. Chưa thay đổi Cloudflare hoặc ứng dụng đang sử dụng.

Máy phát triển có thư mục riêng `artifacts/qa-counter` với cổng Web 8097 và API 8797 để không ảnh hưởng cổng 8080. Khi máy chủ đã dừng, có thể chạy `Chay-thu-DPHS.cmd` trong thư mục đó, giữ cửa sổ chạy và mở http://localhost:8097/. Tài khoản thử chỉ nằm trong tệp cục bộ `TAI-KHOAN-QA.txt`. Không chia sẻ thư mục dữ liệu thử.
