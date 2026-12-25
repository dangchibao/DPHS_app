# BÀN GIAO · Đồng phục Ngọc Thanh

Cập nhật: 25/12/2026 · Codex · AI nào mở dự án cũng đọc tệp này trước, đủ để làm tiếp. Cách dùng: mục "Bàn giao" trong [AGENTS.md](AGENTS.md).

## 1. Mục tiêu
Hoàn thiện **Web PWA** cho cửa hàng đồng phục: bán hàng nhiều quầy, kho, chuyển kho, may riêng, công nợ. Windows/Android tạm dừng. Web 0.7.3+10, schema 30 trên `main`.

## 2. Đang làm dở
Đã rà soát Web và cập nhật [Web 0.7.3+10](docs/phases/web-main-20261225.md) (LEVEL 3) trên máy, nhánh main. Dùng Mo-Web-DPHS.cmd để mở lại. Phạm vi gồm máy này và GitHub main, không triển khai Cloudflare.
- Đã đo trên D1 tạm với 20.000 khách và 20.000 biến thể. Quét tìm mã vạch rồi SKU trước khi tìm gần đúng. Nhập số điện thoại sau tên tra đúng số, gợi ý có phân trang. Kiểm tra màn hình in tem 320 px.
- Đã sửa lỗi 500 của D1 khi tìm tên dài không dấu. API dùng instr và chuẩn hóa dấu tiếng Việt trước khi phân trang. Kiểm tra lại 64 trường hợp bổ sung trên D1 ở hai cửa hàng, gồm "khan quang do".
- Thêm phân trang, lọc trước khi giới hạn danh sách, tìm không dấu, chặn phản hồi cũ. Chọn lớp theo trường, ưu tiên mã vạch chính xác. Thủ kho chuyển hàng qua dữ liệu kho.
- Thêm khách có mã chống ghi trùng. Khi mất phản hồi, thử lại trong hộp thoại hiện tại. Nếu đã đóng, tra lại trước khi tạo.
Đã làm [khôi phục giỏ khi đóng trình duyệt](docs/phases/web-cart-restore-20261224.md) (LEVEL 3). WebCartCache lưu bản mã theo tài khoản, vai trò, cửa hàng và thiết bị, Web Locks tách quầy. F5, đóng tab và hết phiên giữ giỏ. Đăng xuất chủ động xóa nhóm giỏ của quầy hiện tại. Đơn chờ chỉ gửi lại khi chọn thử lại.
Đã thống nhất bảng chọn size ở 8 nghiệp vụ Web, giới hạn số còn giữ và chuyển. Khi giỏ trống, Web xóa tiền khách đưa. Đã thử lại trên trình duyệt và cập nhật bản QA cục bộ.
Đã thêm hướng dẫn nhanh cho 27 mục, chuẩn hóa nút và nhập tiền Web. Đóng hộp thoại cũ khi hết phiên.
Đã hoàn thành bảo vệ giao dịch Web khi mất phản hồi (LEVEL 3). Xem [kết quả](docs/phases/web-pwa-continued-20261224.md). Phiếu giữ đối chiếu người gửi, máy và nội dung. Thử lại cùng mã cho kho, giữ, may, thu nợ, đổi trả và quầy. Ngoài quầy bán thường, các bản gửi nghiệp vụ khác chỉ ở RAM.
Đã hoàn thành đợt cải thiện thao tác Web PWA (LEVEL 3). Xem [kết quả và cách thử](docs/phases/web-counter-ux-20261224.md).
- Đăng nhập mở trang theo quyền, menu nhóm có thể thu gọn. Quầy chọn size, tính tiền nhanh, cất giỏ, mua lại, tư vấn size và hoàn tác.
- Kho nhập nhiều size và chọn chiều điều chỉnh. API tìm công nợ trước giới hạn, lọc quá hạn và tra hóa đơn theo tên không dấu.
- Bảng size và phụ thu may tự xếp trường trên màn hình hẹp. Đổi số đo xóa gợi ý cũ. Đã kiểm phụ thu theo bậc và nhiều yêu cầu trên từng sản phẩm.
- Bản chính chạy local ở cổng 8080, tài khoản tại `artifacts/qa-web/TAI-KHOAN-QA.txt`. Cổng 8097/8098 dùng dữ liệu cũ riêng. Không dùng tài khoản thật, không đưa tài khoản QA vào Git.
- Ba tệp sinh tự động trong app/windows/flutter có trạng thái M từ đầu phiên do xuống dòng, không có diff nội dung và không thuộc đợt này.

## 3. Làm tiếp ngay
1. Thử thoát hẳn và mở lại giao diện PWA sau khi hết phiên trên Safari và điện thoại thật. Kiểm tra máy quét và máy in khi có thiết bị QA.
2. Kiểm tra bàn phím số, nhập số đo thập phân và phụ thu nhiều yêu cầu khi dùng điện thoại thật. Các ca widget đã đạt, xem báo cáo.
3. Xem xét tốc độ với từ khóa khớp gần hết danh mục (khoảng 0,9 giây khi khớp 19.999/20.000 tên trong bài thử cục bộ). Kiểm tra bản sao lưu ngoài máy. Phạm vi đợt này chỉ local và main GitHub. Cloud cần yêu cầu mới. Cập nhật API trước rồi Web cùng đợt, giữ SESSION_SECRET ổn định.

## 4. Đã chốt, đừng làm lại
- Web bán qua "Quầy trình duyệt" (`web-counter-<cửa hàng>`); máy chủ dựng chứng từ rồi gọi `push()`, giữ nguyên mọi kiểm tra cũ.
- Hai quầy trùng số hóa đơn: đọc lại giá, số và tồn rồi ghi lại, tối đa 4 lần; không bỏ kiểm tra tồn ở lần thử lại.
- Gửi lại cùng mã nhưng khác nội dung: từ chối, không ghi đè.
- Đăng nhập Web chỉ hỏi tài khoản và mật khẩu.
- Miễn phí hoàn toàn: không R2, không gói trả phí, không Firebase.

## 5. Đã kiểm và chưa kiểm
| Việc | Kết quả đến 25/12 |
|---|---|
| Workers | TypeScript đạt, 224/224 kiểm thử và bài đo D1 riêng, build dry-run đạt |
| Định dạng API | Prettier đạt với --end-of-line auto trên Windows. Lệnh mặc định báo 113 tệp CRLF |
| Flutter | analyze sạch, 124/124 kiểm thử Web, 8/8 kiểm thử công cụ Web. Chưa chạy toàn bộ native |
| Web release | Đã xác minh 78 tệp trong ZIP. http://localhost:8080/ chạy 0.7.3+10, 77 tệp khớp bản dựng. HTTP 35/35 ở cả hai cửa hàng và 76 trường hợp bổ sung đạt |
| Kiểm tra 0.7.3 | Chạy lại WebCartCache qua bốn tiến trình Chrome đạt. Widget tra khách, nhãn ở 320 px và sửa số bản in đạt |
| Khôi phục giỏ | Đóng hai tab, mở lại đúng cả hai quầy, giỏ cất và tiền thừa. Thử riêng WebCartCache qua 4 tiến trình Chrome liên tiếp, có đổi người và xóa giỏ |
| QA trình duyệt | Hai tab bán cùng size, đổi giỏ, nhận thiếu 3/4, tất toán đơn may có cọc. Đã thử lại hoàn tác ở 390 px và phiếu nháp giữ 2 M, 1 L |
| Kho trên bản Web mới | Đã ghi phiếu QA 2 giảm S từ 8 xuống 7 và tăng L từ 8 lên 9. Widget đã kiểm nhập nhiều size và chặn giảm quá tồn |

## 6. Mốc code
Khớp khi commit mới nhất có sửa `HANDOFF.md` và `git status --short` trống. Lịch sử cũ: [bản lưu](docs/phases/handoff-lich-su-20261215.md), [tiến độ](docs/phases/progress.md) (dài, chỉ tìm đúng phần cần).
