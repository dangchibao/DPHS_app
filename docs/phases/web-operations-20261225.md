# Web 0.7.6+13 · nghiệp vụ tại quầy

Ngày 25/12/2026, schema 30. [Mở Web trên máy kiểm thử](web-main-20261224.md) và chọn **Hỗ trợ nâng cao** để xem phiên bản. Dùng dữ liệu mẫu. Bản trước là [Web 0.7.5](web-management-20261225.md).

## Cách kiểm tra

1. Trong **Giữ hàng**, mở phiếu còn hạn lập trên Web, chọn **Giải phóng**, nhập lý do và gửi. Nếu mất phản hồi, giữ hộp thoại và chọn **Thử giải phóng lại**. Hàng chỉ được giải phóng một lần. Nếu phiếu đã giao hoặc một người khác đã giải phóng, đóng hộp thoại và đối chiếu trạng thái.
2. Trong **May riêng**, chọn một đơn, chuyển sang bước tiếp theo và nhập ghi chú. Nếu cần, chọn **Thử cập nhật lại**. Web đối chiếu mã yêu cầu, đơn may và bước. Khi tải lại đơn bị lỗi, các nút thu tiền và chuyển trạng thái chỉ hiện lại sau khi đọc được đơn. Để nhận đơn mới, cửa hàng cần có bảng phụ thu đang hoạt động. Sau khi chủ cửa hàng tạo bảng trong **Cài đặt › Phụ thu may**, chọn **Thử lại** ở cửa sổ nhận đơn.
3. Trong **Hóa đơn**, sang trang 2 và mở một chứng từ. Đóng chi tiết để quay về trang đang xem. Nếu tải lỗi, thử lại cùng trang và bộ lọc. Khi cập nhật làm trang cuối hết kết quả, danh sách lùi một trang.
4. Trong **Đổi/trả**, kiểm tra tiền hàng trả, hàng thay thế, trừ nợ, tiền cần thu, tiền hoàn, đã thu, nợ mới và tổng. Web chỉ báo thành công khi đủ tám giá trị và đúng mã phiếu. Phiếu đã hủy không cho đổi trả tiếp. Khi báo trùng mã với nội dung khác, đóng hộp thoại để đối chiếu lịch sử trước khi lập tiếp.
5. Trong **Chuyển kho**, nếu chuyển trang bị lỗi, Web ẩn phiếu cũ và khóa gửi hàng. Chọn **Thử lại** để tải đúng trang gửi và trang nhận. Khi nhận thiếu, ghi rõ lý do rồi đối chiếu ở cửa hàng gửi.
6. Nhập hoặc điều chỉnh kho rồi kiểm tra lại số lượng. Web kiểm tra mã giao dịch trên cả phản hồi ghi mới và phản hồi gửi lại.

## Lưu ý khi cập nhật

- Giữ cùng trình duyệt, hồ sơ, địa chỉ, cửa hàng và tài khoản để [mở lại giỏ tạm](web-cart-restore-20261224.md). Đăng xuất chủ động xóa giỏ của quầy hiện tại. Việc xóa dữ liệu trang hoặc dùng phiên riêng tư có thể làm mất giỏ.
- Ngoài giỏ bán, nội dung đang thử lại chỉ nằm trong cửa sổ đang mở. Khi chưa rõ kết quả, giữ nguyên cửa sổ để thử lại. Nếu đã đóng, kiểm tra lịch sử trước khi tạo phiếu khác. Không thu hoặc hoàn tiền lần nữa chỉ vì mất phản hồi.
- Hoàn tất các phiếu đang chờ trước khi chuyển phiên bản. Cập nhật API trước giao diện. Phiếu đổi trả từ bản cũ có thể cần tra cứu lịch sử nếu gửi lại sau cập nhật vì mã đối chiếu mới gắn thêm thiết bị Web. Không thay schema.

## Kiểm thử

- Đã thử qua HTTP trên Worker cục bộ với bản sao dữ liệu mẫu của hai cửa hàng. Đối chiếu tồn sau nhập, giữ, giải phóng, bán và hoàn tiền. Gửi lại cả ba bước may, thu hết công nợ rồi thử đổi phương thức trên cùng mã. Chuyển 2 món, nhận 1, gửi lại, kiểm tra phiếu rời danh sách chờ và chặn thay đổi số thực nhận. Cửa hàng thứ hai chưa có bảng phụ thu nên chỉ tạo bảng thử trong bản sao.
- API đạt 224/224 ca, kiểm tra TypeScript, Prettier với `--end-of-line auto` và Wrangler dry-run. Tám kiểm thử công cụ Web đạt.
- Flutter analyze không báo lỗi, 152/152 kiểm thử Web đạt. Chạy thêm 31/31 ca trên Chrome bằng trình chạy thử cục bộ đã sửa đường dẫn CanvasKit cho Windows. Trình chạy thử cảnh báo thiếu manifest phông chữ và không tải được Roboto từ mạng. Đã kiểm tra riêng manifest bản phát hành, máy chủ trả HTTP 200 và đúng kích thước cả năm tệp, gồm Noto Sans thường, đậm và Roboto dự phòng.
- Kiểm tra bộ lưu giỏ bằng hai lượt, mỗi lượt khởi động bốn tiến trình Chrome độc lập trên cùng hồ sơ thử. Đọc lại sau khi thoát, tách người dùng, kiểm tra xóa giỏ và thử khi bộ nhớ gần đầy.
- Xác minh gói ZIP 78 tệp, 77 tệp cài trên máy khớp bản dựng. JavaScript nhận qua HTTP khớp ZIP. Hai cửa hàng đạt 35/35 yêu cầu mỗi nơi và lần lượt 40, 36 kiểm tra bổ sung. Đọc năm bộ dữ liệu xuất và lịch sử lương, kiểm tra giới hạn quyền thủ kho.
- Chỉ dùng máy kiểm thử và nhánh main của GitHub. Chưa nghiệm thu thủ công mọi màn hình, Safari, điện thoại, máy quét, máy in thật hoặc khôi phục từ bản sao ngoài máy. Không triển khai Cloudflare.
