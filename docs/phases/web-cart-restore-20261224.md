# Giữ giỏ bán hàng sau khi tải lại Web

## Cách dùng tại quầy

1. Chọn hàng như bình thường. Trình duyệt tự lưu từng thay đổi của giỏ đang bán. Khi cần phục vụ khách khác, chọn **Cất giỏ**.
2. Nếu tải lại trang trong cùng tab và phiên vẫn còn, Web mở **Bán hàng**. Giỏ đang nhập hiện lại ngay. Nếu chỉ có giỏ đã cất, chọn **Giỏ tạm** rồi chọn khách.
3. Đối chiếu số lượng, giá, ưu đãi và tiền khách đưa trước khi thanh toán. Mỗi giỏ mở lại đều phải được máy chủ kiểm tra giá và tồn. Giỏ tạm không đặt giữ hàng. Nếu quầy khác vừa bán hết, điều chỉnh số lượng hoặc bỏ món trước khi tiếp tục.
4. Nếu thấy **Hóa đơn chưa xác nhận**, đừng thu tiền lần hai. Đối chiếu trong **Hóa đơn**. Khi cần, bấm **Thử lại cùng đơn** để gửi lại đúng mã và nội dung lần trước. Tải lại trang không tự thu tiền.

**Nếu Web báo không lưu được giỏ**, hãy giữ nguyên tab và hoàn tất công việc trước khi tải lại. Trình duyệt có thể chặn lưu trữ hoặc hết chỗ. Không dựa vào hộp thoại cảnh báo của trình duyệt để bảo vệ giỏ.

## Phạm vi và dữ liệu

- Áp dụng cho quầy bán thường, gồm cả dòng hàng theo trường, combo và ưu đãi. Mỗi tab có vùng lưu riêng. Dùng tab mới cho quầy khác, tránh nhân bản tab vì trình duyệt có thể sao chép giỏ lúc nhân bản.
- Cần kết nối để khôi phục phiên. Hoàn tất công việc trước khi đóng tab, đăng xuất, đổi tài khoản, đổi cửa hàng hoặc hết phiên. Không dùng giỏ tạm thay phiếu giữ hàng. Việc khôi phục không áp dụng cho giao phiếu giữ, hộp thoại nhập kho, chuyển kho, đổi trả, thu nợ hay đơn may đang mở.
- Web dùng sessionStorage của tab và AES-GCM từ thư viện cryptography. API cấp khóa riêng cho giỏ khi đăng nhập Web hoặc khôi phục phiên bằng cookie HttpOnly. Khóa không được ghi cùng dữ liệu. Bản lưu gắn với địa chỉ API, cửa hàng, thiết bị, người dùng, vai trò và hạn phiên. Không ghi mật khẩu, mã đăng nhập, thông tin ngân hàng hoặc mã QR trong giỏ.
- Web lưu mã đơn cùng nội dung trước khi gửi. Khi máy chủ xác nhận, Web bỏ giỏ vừa bán trước khi hiện màn in và giữ các giỏ còn lại. Khi đăng xuất hoặc bị thu hồi phiên, tab xóa bản lưu và dừng ghi. Nếu trình duyệt từ chối thao tác xóa, bản mã cũ không dùng được trong phiên mới.
- Cập nhật API và Web cùng đợt, API trước. Không đổi cơ sở dữ liệu và không cần thêm dịch vụ. Nếu API cũ không cấp khóa, Web báo lỗi lưu và giỏ chỉ ở bộ nhớ trong trang đang mở.

## Kết quả trên máy phát triển ngày 24/12/2026

- Cửa hàng QA 2, trình duyệt ở 1280 px. Cất giỏ áo nam M giá 125.000 đ, khách đưa 200.000 đ. Thêm hai áo thể dục size 10 vào giỏ khác. Sau F5, trang mở đúng quầy với hai áo tổng 170.000 đ và một giỏ tạm. Mở giỏ tạm thấy đúng áo M, khách đưa 200.000 đ, trả lại 75.000 đ. Tab mới độc lập mở Tổng quan, vào Bán hàng thấy giỏ trống.
- Ở 390 px, cất giỏ gồm một áo nữ L và tải lại. Đã mở lại được áo 125.000 đ từ **Giỏ tạm**. Chọn mệnh giá 150.000 đ rồi F5 lần nữa, màn hình khôi phục đúng áo và tiền thừa 25.000 đ. Xóa giỏ, F5 trở lại Tổng quan theo vai trò chủ. Không phát hành chứng từ trong các lần thử trình duyệt này.
- Kiểm thử mô phỏng F5 khi đang gửi, sau khi mất phản hồi và khi hiện biên nhận. Không tự gửi, bấm thử lại giữ nguyên nội dung kể cả mã đơn. Khi đã xác nhận chỉ còn giỏ của khách khác. Đã thử dữ liệu hỏng, sai khóa, khác phạm vi phiên, đăng xuất, hết hạn và không đủ chỗ lưu.
- Flutter analyze không báo lỗi. 106/106 kiểm thử Web đạt, trong đó có 9 bài kiểm tra khôi phục giỏ. Đã kiểm tra trường hợp thiếu tồn sau F5. Người bán có thể bớt hàng và tính lại giá. Với món 100.000 đ, giảm 15.000 đ và khách đưa 90.000 đ, sau hai lần tải lại vẫn trả 5.000 đ.
- API đạt 217/217 kiểm thử trong 55 tệp. TypeScript, Prettier với tùy chọn nhận dạng xuống dòng Windows và Wrangler dry-run đều đạt. Bản Flutter Web release khớp mã JavaScript trên trang QA. Đã kiểm tra 77 tệp trong gói ZIP bằng SHA-256.
- Không dùng dữ liệu thật, không triển khai cloud. Chưa nghiệm thu trên thiết bị di động thật, Safari, máy quét, máy in hoặc kiểm tra bản sao lưu ngoài máy.
