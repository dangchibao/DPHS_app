# Hoàn thiện Web quầy ngày 24/12/2026

Đợt này tiếp nối [bản Web quầy](web-counter-ux-20261224.md). Các thao tác ghi chỉ thử với dữ liệu giả trên máy phát triển.

## Khi mất phản hồi

- Nếu vừa thu tiền, giữ nguyên tab. Chưa thấy xác nhận thì không thu lần hai. Vào Hóa đơn để đối chiếu rồi bấm Về giỏ. Nút Thử lại cùng đơn gửi lại mã và nội dung ban đầu. Nếu đăng xuất hoặc bị đóng phiên khi hóa đơn còn chờ, cần kiểm tra chứng từ trước khi bán tiếp.
- Khi nhập hoặc điều chỉnh kho, gửi hoặc nhận chuyển kho, giữ hàng và nhận may, hệ thống giữ bản gửi đầu trong bộ nhớ khi hết thời gian chờ, máy chủ bận hoặc phản hồi thiếu. Biểu mẫu bị khóa và cho thử lại cùng phiếu. Nếu mã đã dùng cho nội dung khác, cần đối chiếu. Nút Đóng yêu cầu xác nhận trước khi bỏ phiếu đang chờ. Quy tắc đóng này cũng áp dụng cho thu nợ và đổi trả.
- Hóa đơn và đơn may phải khớp mã, tổng, tiền thu, tiền thừa và dư nợ. Chỉ xác nhận phiếu chuyển đi khi máy chủ báo đã gửi. API giữ hàng đối chiếu người gửi, trình duyệt và nội dung gốc. Với phiếu giữ của phiên bản cũ thiếu thông tin đối chiếu, việc gửi lại cùng mã bị từ chối. Phiếu đã lập vẫn giữ nguyên.
- Khi có giao dịch chờ, đang quét mã hoặc không lưu được giỏ, ứng dụng tạm ẩn nút tải lại phiên bản mới và yêu cầu trình duyệt cảnh báo khi rời trang. Trình duyệt có thể không hiện cảnh báo, nhất là khi hệ điều hành đóng ứng dụng. Bản mới [khôi phục giỏ bán lẻ khi mở lại trình duyệt](web-cart-restore-20261224.md) nếu dùng đúng hồ sơ, tài khoản và cửa hàng. Giữ nguyên tab đối với phiếu giao hàng giữ và các biểu mẫu khác. Web không tự gửi lại giao dịch.

## Hướng dẫn ngay trong ứng dụng

Chọn **Hướng dẫn** ở góc trên bên phải. Trên điện thoại, chạm biểu tượng **?** cạnh ảnh tài khoản. Hướng dẫn bám theo trang đang mở và quyền hiện tại trong cả 27 mục. Ví dụ, khi vào Kho hàng, kế toán thấy cách tra cứu, nhân viên kho thấy thêm cách nhập và điều chỉnh. Chạm **Đã hiểu** để quay lại vị trí cũ.

### Bán đơn đầu tiên

1. Vào Bán hàng. Kiểm tra cửa hàng ở đầu trang và tìm hoặc quét mã. Chạm vào size dưới đúng tên và màu. Số bên dưới là số còn có thể thêm vào giỏ.
2. Trên điện thoại, chạm **Xem giỏ**. Kiểm tra số lượng, giá và số phải thu. Nếu khách chưa quyết định, dùng **Cất giỏ** và mở lại qua **Giỏ tạm** trong cùng tab.
3. Chọn **Vừa đủ** hoặc nhập tiền khách đưa. Nếu nhận chuyển khoản, kiểm tra giao dịch ngân hàng trước. Chọn **Thanh toán** một lần, chờ **Đã bán xong** rồi đối chiếu tiền thừa và in hóa đơn khi cần.
4. Nếu khách mua lại, chọn khách đã có trong giỏ trống rồi mở **Lịch sử mua**. Kiểm tra size, giá và số lượng trước khi thu tiền.

## Nhập liệu và kết thúc phiên

- Các ô tiền của quầy, sản phẩm, combo, bảng giá, giảm giá, đổi trả, thu nợ, đơn may, bảng phụ thu và cấu hình lương hiển thị dấu chấm phân nhóm. Ví dụ nhập 1250000 sẽ thấy 1.250.000 đ. Giá trị gửi đi là số nguyên đồng. Ô số lượng, ngày công, phần trăm và số đo có quy tắc nhập riêng.
- Các nút xác nhận ghi rõ nghiệp vụ, chẳng hạn **Xác nhận chuyển kho**, **Xác nhận số thực nhận** và **Lưu bảng phụ thu**.
- Khi hết phiên, màn hình đăng nhập không còn hộp thoại hay thông báo nổi của quầy cũ. Nếu phiên kết thúc lúc đang gửi hóa đơn, thông báo nhắc đối chiếu trước khi thu tiền.

## Chọn size và kiểm tra tồn

- Bán hàng, giữ hàng, đổi hàng, kho, chuyển kho, may riêng, in tem và bảng giá dùng chung bảng chọn size theo sản phẩm và màu. Nếu giá khác nhau, mỗi size hiện giá riêng.
- Tại quầy và khi giữ hàng, bấm thêm từng chiếc đến khi hết số còn bán. Ví dụ quầy có 3 áo M và đã giữ 1 chiếc thì phiếu mới chọn được tối đa 2 chiếc. Khi chuyển kho, chọn mỗi size một lần rồi nhập số lượng có thể chuyển. Vẫn chọn được size đã hết khi nhập hàng, đặt may, in tem hoặc lập bảng giá.
- Khi máy đang tra mã vừa quét, nút xác nhận ở quầy, kho, chuyển đi, giữ hàng, may riêng và bảng giá chờ đến khi có kết quả.
- Hoàn tác, bớt một chiếc hoặc bỏ dòng khiến giỏ trống sẽ xóa tiền khách đưa. Ô tiền và nút **Vừa đủ** hoạt động lại khi có hàng. Món đầu của lượt tiếp theo tự điền số phải thu theo giỏ mới.

## Kiểm thử

- API đạt 217/217 qua 55 tệp, gồm việc gửi lặp phiếu giữ khi hết hàng khả dụng, thay đổi người, máy, số lượng hoặc thời hạn, và phiếu cũ thiếu thông tin đối chiếu. TypeScript, Wrangler dry-run và Prettier với --end-of-line auto đều đạt.
- Flutter analyze sạch. 63/63 bài kiểm thử thuộc năm tệp liên quan đến quầy, nghiệp vụ, thông báo, tài khoản và phiên đã đạt. Đã mô phỏng mất phản hồi, đối chiếu hóa đơn khi có phiếu chờ, từ chối đóng nhầm, thử lại đúng phiếu và giữ cảnh báo cho đến khi mọi giỏ đã xong. Phát hiện và sửa thông báo che nút thử lại khi từ trang Giữ hàng trở về quầy.
- Đã kiểm tra mở trợ giúp ở 320 px, giới hạn thao tác theo vai trò, định dạng tiền và giá trị gửi đi. Đã tái hiện lỗi hộp thoại còn sau khi hết phiên và kiểm tra lại sau sửa.
- Ở 390 px, kiểm thử dùng API giả lập xác nhận size S đã giữ hết bị khóa, giữ được 2 áo M và 1 áo L, chuyển được 1 áo M và 1 áo L trên cùng phiếu chuyển. Nút tăng số lượng dừng ở mức còn bán.

## Nghiệm thu bản đóng gói trên máy

- Sau lần sửa cuối, Flutter analyze sạch và 97/97 kiểm thử Web đạt, gồm ba cách làm trống giỏ. Đã dựng Web release và đối chiếu SHA-256 cho 77 tệp theo danh mục trong gói `ngoc-thanh-web-0.7.0-preview.zip`. Mã `main.dart.js` đang phục vụ trên máy trùng bản dựng. Trang [thử cục bộ](http://localhost:8097/) trả HTTP 200.
- Đã mở hướng dẫn ở chiều rộng 1280 và 390 px. Kiểm tra trên trình duyệt ở 390 px phát hiện tiền khách đưa vẫn còn khi hoàn tác món cuối. Sau sửa, chọn áo M giá 125.000 đ, chọn mệnh giá 200.000 đ, quầy báo trả 75.000 đ. Hoàn tác làm trống ô tiền và khóa thanh toán. Thêm áo thể dục size 10 giá 85.000 đ, quầy tự điền 85.000 đ và trả lại 0 đ. Không phát hành hóa đơn trong lần thử này.
- Trên trình duyệt ở 1280 px, phiếu giữ nháp 2 áo M và 1 áo L làm số còn chọn được giảm từ 8 xuống 6 và 9 xuống 8. Trình duyệt phản hồi chậm lúc bấm Hủy lần đầu. Sau khi đóng phiếu đã kiểm tra danh sách vẫn trống.
- Chưa xác minh hộp cảnh báo gốc của trình duyệt khi tải lại với giỏ đang mở. Cần thử trên điện thoại thật, Safari, máy quét mã và máy in. Chưa xác minh bản sao lưu ngoài máy. Chỉ dùng dữ liệu giả trên máy phát triển. Khi triển khai cần cập nhật cả API và Web trong cùng đợt.
