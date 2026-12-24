# BÀN GIAO · Đồng phục Ngọc Thanh

Cập nhật: 24/12/2026 · Codex · AI nào mở dự án cũng đọc tệp này trước, đủ để làm tiếp. Cách dùng: mục "Bàn giao" trong [AGENTS.md](AGENTS.md).

## 1. Mục tiêu
Hoàn thiện **Web PWA** cho cửa hàng đồng phục: bán hàng nhiều quầy, kho, chuyển kho, may riêng, công nợ. Windows/Android tạm dừng. Bản 0.7.0+7, schema 30, nhánh `codex/web-counter-ux-20261224` từ main c24b18c.

## 2. Đang làm dở
Đã làm [khôi phục giỏ bán sau F5](docs/phases/web-cart-restore-20261224.md) trong cùng tab và phiên Web (LEVEL 3). WebCartCache lưu bản mã giỏ thường, giỏ cất và nội dung đơn bán chưa xác nhận. Khóa theo phiên ở auth.ts. Không tự thu lại. Đã kiểm thiếu tồn, giữ giảm giá và tiền thừa qua hai lần F5.
Đã thống nhất bảng chọn size ở 8 nghiệp vụ Web, giới hạn số còn giữ và chuyển. Khi giỏ trống, Web xóa tiền khách đưa. Đã thử lại trên trình duyệt và cập nhật bản QA cục bộ.
Đã thêm hướng dẫn nhanh cho 27 mục, chuẩn hóa nút và nhập tiền Web. Đóng hộp thoại cũ khi hết phiên.
Đã hoàn thành bảo vệ giao dịch Web khi mất phản hồi (LEVEL 3). Xem [kết quả](docs/phases/web-pwa-continued-20261224.md). Phiếu giữ đối chiếu người gửi, máy và nội dung. Thử lại cùng mã cho kho, giữ, may, thu nợ, đổi trả và quầy. Ngoài quầy bán thường, các bản gửi nghiệp vụ khác chỉ ở RAM.
Đã hoàn thành đợt cải thiện thao tác Web PWA (LEVEL 3). Xem [kết quả và cách thử](docs/phases/web-counter-ux-20261224.md).
- Đăng nhập mở trang theo quyền, menu nhóm có thể thu gọn. Quầy chọn size, tính tiền nhanh, cất giỏ, mua lại, tư vấn size và hoàn tác.
- Kho nhập nhiều size và chọn chiều điều chỉnh. API tìm công nợ trước giới hạn, lọc quá hạn và tra hóa đơn theo tên không dấu.
- Bảng size và phụ thu may tự xếp trường trên màn hình hẹp. Đổi số đo xóa gợi ý cũ. Đã kiểm phụ thu theo bậc và nhiều yêu cầu trên từng sản phẩm.
- Chỉ chạy QA local. Thư mục thử riêng trên máy phát triển là `artifacts/qa-counter`. Không dùng tài khoản thật, không đưa tài khoản QA vào Git.
- Ba tệp sinh tự động trong app/windows/flutter có trạng thái M từ đầu phiên do xuống dòng, không có diff nội dung và không thuộc đợt này.

## 3. Làm tiếp ngay
1. Nghiệm thu F5, cài PWA và thử hết phiên trên Safari, điện thoại thật. Kiểm tra máy quét và máy in khi có thiết bị QA.
2. Kiểm tra bàn phím số, nhập số đo thập phân và phụ thu nhiều yêu cầu khi dùng điện thoại thật. Các ca widget đã đạt, xem báo cáo.
3. Kiểm tra bản sao lưu ngoài máy. Cần cho phép riêng trước khi triển khai. Cập nhật API trước rồi Web cùng đợt để có khóa giỏ.

## 4. Đã chốt, đừng làm lại
- Web bán qua "Quầy trình duyệt" (`web-counter-<cửa hàng>`); máy chủ dựng chứng từ rồi gọi `push()`, giữ nguyên mọi kiểm tra cũ.
- Hai quầy trùng số hóa đơn: đọc lại giá, số và tồn rồi ghi lại, tối đa 4 lần; không bỏ kiểm tra tồn ở lần thử lại.
- Gửi lại cùng mã nhưng khác nội dung: từ chối, không ghi đè.
- Đăng nhập Web chỉ hỏi tài khoản và mật khẩu.
- Miễn phí hoàn toàn: không R2, không gói trả phí, không Firebase.

## 5. Đã kiểm và chưa kiểm
| Việc | Kết quả 24/12 |
|---|---|
| Workers | TypeScript đạt, 217/217 kiểm thử, build dry-run đạt |
| Định dạng API | Prettier đạt với --end-of-line auto trên Windows. Lệnh mặc định báo 113 tệp CRLF |
| Flutter | analyze sạch, 106/106 kiểm thử Web. Chưa chạy toàn bộ native |
| Web release | Bản giỏ F5 đã dựng, xác minh 77 tệp trong ZIP, JS của QA khớp bản dựng. http://localhost:8097/ trả HTTP 200 |
| Khôi phục giỏ | Đã thử F5 bằng trình duyệt ở 1280 và 390 px với giỏ đang bán, giỏ cất, tiền khách đưa và xóa giỏ. Tab mới trống |
| QA trình duyệt | Hai tab bán cùng size, đổi giỏ, nhận thiếu 3/4, tất toán đơn may có cọc. Đã thử lại hoàn tác ở 390 px và phiếu nháp giữ 2 M, 1 L |
| Kho trên bản Web mới | Đã ghi phiếu QA 2 giảm S từ 8 xuống 7 và tăng L từ 8 lên 9. Widget đã kiểm nhập nhiều size và chặn giảm quá tồn |

## 6. Mốc code
Khớp khi commit mới nhất có sửa `HANDOFF.md` và `git status --short` trống. Lịch sử cũ: [bản lưu](docs/phases/handoff-lich-su-20261215.md), [tiến độ](docs/phases/progress.md) (dài, chỉ tìm đúng phần cần).
