# Giữ giỏ khi đóng và mở lại trình duyệt

## Cách dùng tại quầy

1. Thêm hàng và mở giỏ. Khi thấy **Đã lưu trên trình duyệt này**, bạn có thể đóng tab hoặc thoát trình duyệt. Web tự lưu cả giỏ đang bán lẫn các giỏ đã **Cất giỏ**.
2. Mở lại đúng địa chỉ bằng cùng hồ sơ trình duyệt trên máy đó. Nếu phiên hết hạn, đăng nhập lại đúng tài khoản và chọn đúng cửa hàng. Quầy có giỏ sẽ mở ở **Bán hàng**. Nếu chỉ cất giỏ, chọn **Giỏ tạm** để tiếp tục.
3. Nếu đã dùng nhiều tab, quầy sẽ mở lại nhóm giỏ gần nhất, ưu tiên đơn chưa xác nhận. Khi tải lại cùng tab, quầy ưu tiên giỏ trước đó của tab. Chọn **Giỏ đã lưu** hoặc **Giỏ tạm** để xem các quầy còn lại theo giờ lưu. Giỏ đang mở ở tab khác chỉ được tiếp tục sau khi tab đó đóng.
4. Kiểm tra giá, số lượng, tiền khách đưa và ưu đãi. Mỗi giỏ mở lại cần máy chủ xác nhận giá và số còn bán, vì giỏ tạm không đặt giữ hàng. Nếu quầy khác đã bán hết, hãy bớt số lượng hoặc bỏ món.
5. Nếu thấy **Hóa đơn chưa xác nhận**, đừng thu tiền lần hai. Đối chiếu trong **Hóa đơn**. Khi cần, bấm **Thử lại cùng đơn** để gửi đúng mã và nội dung ban đầu. Web không tự gửi thanh toán.
6. **Xóa giỏ** chỉ bỏ giỏ đang bán. Sau khi thu tiền thành công, giỏ đó cũng được bỏ trước khi hiện màn in. **Đăng xuất** chủ động xóa cả nhóm giỏ của quầy đang mở sau khi bạn xác nhận. Hết phiên tự động vẫn giữ bản mã để đúng tài khoản mở lại.

**Giới hạn**. Giỏ lưu trên máy, không tự chuyển qua máy khác hoặc hồ sơ khác. Tránh chế độ riêng tư, xóa dữ liệu trang hoặc đổi địa chỉ Web. Nếu thấy **Chỉ lưu đến khi đóng tab** hoặc **Không lưu được giỏ**, hãy hoàn tất công việc trước khi đóng. Trình duyệt có thể không cho lưu, hết dung lượng hoặc dọn dữ liệu. Cần có mạng để xác thực lại. Giỏ tạm không phải bản sao lưu ngoài máy.

## Phạm vi kỹ thuật

- Quầy bán thông thường gồm khách, trường, size, số lượng, combo, ưu đãi, tiền khách đưa và đơn chờ xác nhận. Không khôi phục giao phiếu giữ, hộp thoại kho, chuyển kho, đổi trả, thu nợ hoặc đơn may đang mở.
- Web ghi đồng bộ bản mã AES-GCM trong localStorage. Mỗi quầy có tên riêng và Web Locks ngăn hai tab ghi cùng quầy. sessionStorage chỉ ghi tên quầy ưu tiên trong chế độ này. Bản F5 cũ được chuyển khi vẫn ở đúng tab và phiên, sau khi ghi thành công bản mới.
- API cấp khóa lưu giỏ sau khi xác thực, theo tài khoản, vai trò, cửa hàng và thiết bị Web đã duyệt. Web còn kiểm tra địa chỉ API và tên quầy. Khóa chỉ ở bộ nhớ khi dùng. Không ghi mật khẩu, token, khóa, thông tin ngân hàng hay mã QR vào bản lưu. Không có thay đổi cấu trúc cơ sở dữ liệu.
- Triển khai API trước rồi Web cùng đợt. Giữ nguyên cấu hình bí mật SESSION_SECRET của môi trường. Đổi khóa máy chủ, đổi quyền hoặc thay thiết bị có thể khiến bản cũ không mở được. Nếu thiếu cấu hình khóa, trình duyệt chặn localStorage hoặc không có Web Locks, ứng dụng lui về chế độ cùng tab. Dùng môi trường phát triển riêng và không đưa tệp cấu hình bí mật vào Git.
- Lưu mã hóa giúp bảo vệ bản ghi trên đĩa. Khi dùng chung máy, khóa màn hình khi rời quầy vì phiên có thể còn hiệu lực. Nếu bàn giao máy cho người khác, hãy xử lý các giỏ còn lại và đăng xuất.

## Kết quả kiểm tra lưu giỏ khi đóng trình duyệt ngày 24/12/2026

- Dùng Web release tại http://localhost:8098/ với dữ liệu giả của cửa hàng QA 2. Quầy thứ nhất cất giỏ áo M rồi thêm hai áo thể dục size 10. Quầy thứ hai bán khăn quàng. Sau khi đóng cả hai tab và mở lại từ địa chỉ Web, đã tìm thấy giỏ khăn 25.000 đ, giỏ hai áo 170.000 đ và giỏ áo M 125.000 đ. Giỏ cất vẫn có 200.000 đ khách đưa và 75.000 đ trả lại. Đã bỏ các món thử, không phát hành hóa đơn.
- Kiểm tra riêng mô-đun WebCartCache biên dịch từ mã dự án trên bốn tiến trình Chrome chạy nối tiếp, mỗi tiến trình thoát hẳn trước khi mở tiến trình mới. Dùng cùng hồ sơ thử riêng, Web Locks và localStorage thật, khóa phiên và danh tính mô phỏng. Lần đầu ghi giỏ rồi thoát khi vẫn giữ khóa quầy. Lần hai đổi người dùng và không thấy giỏ. Lần ba quay lại đúng người với khóa phiên mới, đối chiếu đủ giỏ đang bán, giỏ đã cất, tiền khách đưa và đơn chờ rồi xóa. Lần bốn không thấy giỏ đã xóa.
- Kiểm thử giao diện Flutter xác nhận quầy đang mở ở tab khác bị khóa. Khi tab kia đóng, chuyển qua lại giữ đủ hai đơn. Khi phiên hết hạn giữa lúc thanh toán, đăng nhập lại không tự gửi hóa đơn. Thử lại giữ nguyên mã và nội dung. Đã kiểm tra chuyển giỏ từ bản F5, tách tài khoản và cửa hàng, lỗi lưu và đăng xuất.
- Flutter analyze sạch, 113/113 kiểm thử Web đạt. API đạt 218/218 kiểm thử trong 55 tệp. TypeScript, Prettier nhận dạng xuống dòng Windows và Wrangler dry-run đạt. Bản dựng Web release khớp JavaScript tại trang QA, đã xác minh 77 tệp trong gói ZIP.
- Môi trường QA chỉ ở máy phát triển. Bản cũ tại cổng 8097 dùng cấu hình cũ, không dùng để thử tính năng này. Chưa triển khai lên môi trường thật. Chưa kiểm tra việc thoát toàn bộ giao diện PWA trên thiết bị di động thật, Safari, máy quét, máy in hoặc bản sao lưu ngoài máy.

## Kết quả bản F5 trước khi bổ sung lưu qua lần đóng trình duyệt

- Cửa hàng QA 2, trình duyệt ở 1280 px. Cất giỏ áo nam M giá 125.000 đ, khách đưa 200.000 đ. Thêm hai áo thể dục size 10 vào giỏ khác. Sau F5, trang mở đúng quầy với hai áo tổng 170.000 đ và một giỏ tạm. Mở giỏ tạm thấy đúng áo M, khách đưa 200.000 đ, trả lại 75.000 đ. Tab mới độc lập mở Tổng quan, vào Bán hàng thấy giỏ trống.
- Ở 390 px, cất giỏ gồm một áo nữ L và tải lại. Đã mở lại được áo 125.000 đ từ **Giỏ tạm**. Chọn mệnh giá 150.000 đ rồi F5 lần nữa, màn hình khôi phục đúng áo và tiền thừa 25.000 đ. Xóa giỏ, F5 trở lại Tổng quan theo vai trò chủ. Không phát hành chứng từ trong các lần thử trình duyệt này.
- Kiểm thử mô phỏng F5 khi đang gửi, sau khi mất phản hồi và khi hiện biên nhận. Không tự gửi, bấm thử lại giữ nguyên nội dung kể cả mã đơn. Khi đã xác nhận chỉ còn giỏ của khách khác. Đã thử dữ liệu hỏng, sai khóa, khác phạm vi phiên, đăng xuất, hết hạn và không đủ chỗ lưu.
- Flutter analyze không báo lỗi. 106/106 kiểm thử Web đạt, trong đó có 9 bài kiểm tra khôi phục giỏ. Đã kiểm tra trường hợp thiếu tồn sau F5. Người bán có thể bớt hàng và tính lại giá. Với món 100.000 đ, giảm 15.000 đ và khách đưa 90.000 đ, sau hai lần tải lại vẫn trả 5.000 đ.
- API đạt 217/217 kiểm thử trong 55 tệp. TypeScript, Prettier với tùy chọn nhận dạng xuống dòng Windows và Wrangler dry-run đều đạt. Bản Flutter Web release khớp mã JavaScript trên trang QA. Đã kiểm tra 77 tệp trong gói ZIP bằng SHA-256.
- Không dùng dữ liệu thật, không triển khai cloud. Chưa nghiệm thu trên thiết bị di động thật, Safari, máy quét, máy in hoặc kiểm tra bản sao lưu ngoài máy.
