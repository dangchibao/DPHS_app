# Web 0.7.5+12 · 25/12/2026

Mở [Web trên máy](http://localhost:8080/) hoặc chạy [Mo-Web-DPHS.cmd](../../Mo-Web-DPHS.cmd). Dùng [tài khoản và cửa hàng thử](web-main-20261224.md). Trên màn hình đăng nhập, chọn **Hỗ trợ nâng cao** để kiểm tra phiên bản. Cần cập nhật API trước khi dùng Web mới. Không đổi schema hoặc khóa phiên.

## Kiểm tra lương

- Chọn **Lương**, chọn nhân viên và nhập kỳ theo năm-tháng. **Nhóm nhân viên tiếp** giữ các nhân viên đã tải. **Lịch sử tiếp** thêm phiếu của đúng người, đúng kỳ. Đổi kỳ hoặc người sẽ bỏ lịch sử cũ. Khi chưa tải được nhân viên, dùng **Thử lại**.
- Xem **Cấu hình lương**. Hoa hồng nhận tối đa hai số lẻ, chẳng hạn 5,12%. Điền đủ doanh số và tiền thưởng ở từng bậc. Xem **Dự tính hiện tại**, kiểm tra người, kỳ và tổng. Chỉ chốt khi đã đối soát. Không thử ghi trên dữ liệu thật.
- Khi chưa nhận được kết quả chốt, hủy chốt hay cấu hình, giữ hộp thoại và thử lại cùng nội dung. Máy chủ kiểm tra người gửi, thiết bị, hành động và dữ liệu của yêu cầu. Nếu đã đóng hoặc hết phiên, mở lại kỳ để đối chiếu trước khi gửi mới. Web không tự gửi lại khi đăng nhập.

## Kiểm tra trường, lớp và danh mục

- Từ danh bạ, mở một học sinh thuộc lớp đã ngừng. Chọn **Sửa thông tin**. Web yêu cầu chọn rõ lớp đang hoạt động tại trường còn hoạt động. Có thể quay lại mà không lưu. Không tự đổi lớp.
- Khi mất phản hồi lúc lưu trường, lớp, học sinh, bảng size, combo, bảng giá, khuyến mãi hoặc phụ thu may, dùng **Thử lưu lại**. Nếu mã không khớp hoặc bản ghi đã thay đổi, đóng hộp thoại và tải lại danh sách để đối chiếu.
- Giỏ tạm vẫn dùng [cách khôi phục trên cùng trình duyệt](web-review-20261225.md). Khác với giỏ bán, yêu cầu chờ của biểu mẫu chỉ được giữ trong hộp thoại đang mở.

## Kiểm tra báo cáo và xuất dữ liệu

- Tìm theo tên không dấu trong các danh sách báo cáo. Khi tải lại dữ liệu trong cùng trang, ô tìm vẫn hiện từ khóa đang lọc. Xóa từ khóa để xem lại cả danh sách.
- Trong **Sao lưu & dữ liệu**, nếu tải lỗi, chọn **Tải lại**. Lúc này Web ẩn các số đếm và nút xuất. Khi phản hồi đến sau khi rời trang, Web không tự tải tệp về.
- Bản xuất Excel chứa tối đa 20.000 dòng khách hàng, sản phẩm hoặc hóa đơn, tối đa 50.000 dòng hàng hoặc sổ kho. Web chỉ đánh dấu “chưa đủ” khi thực sự còn dòng chưa xuất. Mỗi lần yêu cầu xuất đều có nhật ký. Giữ tệp riêng vì có thể chứa thông tin khách hàng và công nợ.
- Excel là bản trích xuất để kiểm tra, không dùng để khôi phục cơ sở dữ liệu. Bản sao ngoài máy chưa được xác minh.

## Phạm vi đã kiểm tra

- Flutter analyze không báo lỗi. 146/146 kiểm thử Web, 224/224 kiểm thử API và 8/8 kiểm thử công cụ đạt. Đã kiểm tra TypeScript, Prettier với `--end-of-line auto` trên Windows và Wrangler dry-run.
- Chạy thêm 25 ca trên Chrome gồm lương, định giá, trường lớp, chấm công, QR, báo cáo và xuất dữ liệu. Trình chạy Flutter thử nghiệm dùng bản sao công cụ cục bộ đã chuẩn hóa dấu phân cách đường dẫn CanvasKit trên Windows. Không sửa SDK đã cài. Kiểm tra nội dung trang tính bên trong XLSX bằng dữ liệu giả, gồm giữ số 0 đầu điện thoại và số nguyên VND.
- Đã thử vừa đủ 20.000 khách và thêm một khách vượt giới hạn. Kiểm tra chống gửi trùng hoặc đổi nội dung cho các thao tác ghi bằng cơ sở dữ liệu thử riêng. Đã thử giữ nguyên mã cho cả chốt và hủy chốt khi phản hồi sai mã.
- Gói Web đã xác minh 78 tệp. 77 tệp cài tại máy khớp bản dựng. Đối chiếu mã JavaScript trong ZIP, bản dựng và qua HTTP. Hai cửa hàng mẫu đạt 35/35 yêu cầu cơ bản mỗi cửa hàng, cùng 40 và 36 trường hợp bổ sung. Đã đọc cả năm bộ dữ liệu xuất và lịch sử lương ở mỗi cửa hàng. Quyền thủ kho xem tồn và phiếu nhận, bị chặn truy cập bán hàng, lương và sao lưu.
- Chỉ cập nhật máy này và GitHub main. Không đưa dữ liệu mẫu hoặc tài khoản vào Git, không triển khai Cloudflare. Chưa kiểm tra thủ công từng màn hình, Safari, điện thoại, máy quét và máy in thật.
