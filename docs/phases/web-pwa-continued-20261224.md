# Hoàn thiện Web quầy ngày 24/12/2026

Đợt này tiếp nối [bản Web quầy](web-counter-ux-20261224.md). Các thao tác ghi chỉ thử với dữ liệu giả trên máy phát triển.

## Khi mất phản hồi

- Nếu vừa thu tiền, giữ nguyên tab. Chưa thấy xác nhận thì không thu lần hai. Vào Hóa đơn để đối chiếu rồi bấm Về giỏ. Nút Thử lại cùng đơn gửi lại mã và nội dung ban đầu. Nếu đăng xuất hoặc bị đóng phiên khi hóa đơn còn chờ, cần kiểm tra chứng từ trước khi bán tiếp.
- Khi nhập hoặc điều chỉnh kho, gửi hoặc nhận chuyển kho, giữ hàng và nhận may, hệ thống giữ bản gửi đầu trong bộ nhớ khi hết thời gian chờ, máy chủ bận hoặc phản hồi thiếu. Biểu mẫu bị khóa và cho thử lại cùng phiếu. Nếu mã đã dùng cho nội dung khác, cần đối chiếu. Nút Đóng yêu cầu xác nhận trước khi bỏ phiếu đang chờ. Quy tắc đóng này cũng áp dụng cho thu nợ và đổi trả.
- Hóa đơn và đơn may phải khớp mã, tổng, tiền thu, tiền thừa và dư nợ. Chỉ xác nhận phiếu chuyển đi khi máy chủ báo đã gửi. API giữ hàng đối chiếu người gửi, trình duyệt và nội dung gốc. Với phiếu giữ của phiên bản cũ thiếu thông tin đối chiếu, việc gửi lại cùng mã bị từ chối. Phiếu đã lập vẫn giữ nguyên.
- Khi còn giỏ hàng hoặc giao dịch chờ, ứng dụng tạm ẩn nút tải lại phiên bản mới và yêu cầu trình duyệt cảnh báo khi rời trang. Trình duyệt có thể không hiện cảnh báo, nhất là khi hệ điều hành đóng ứng dụng. Nếu tải lại, đóng tab, đăng xuất hoặc phiên kết thúc, giỏ và khả năng thử lại sẽ mất. Web không lưu giao dịch ngoại tuyến hay tự gửi lại.

## Kiểm thử

- API đạt 217/217 qua 55 tệp, gồm việc gửi lặp phiếu giữ khi hết hàng khả dụng, thay đổi người, máy, số lượng hoặc thời hạn, và phiếu cũ thiếu thông tin đối chiếu. TypeScript, Wrangler dry-run và Prettier với --end-of-line auto đều đạt.
- Flutter analyze sạch. 63/63 bài kiểm thử thuộc năm tệp liên quan đến quầy, nghiệp vụ, thông báo, tài khoản và phiên đã đạt. Đã mô phỏng mất phản hồi, đối chiếu hóa đơn khi có phiếu chờ, từ chối đóng nhầm, thử lại đúng phiếu và giữ cảnh báo cho đến khi mọi giỏ đã xong. Phát hiện và sửa thông báo che nút thử lại khi từ trang Giữ hàng trở về quầy.
