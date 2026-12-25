# BÀN GIAO · Đồng phục Ngọc Thanh

Cập nhật: 25/12/2026 · Claude Code · AI nào mở dự án cũng đọc tệp này trước, đủ để làm tiếp. Cách dùng: mục "Bàn giao" trong [AGENTS.md](AGENTS.md).

## 1. Mục tiêu
Hoàn thiện **Web PWA** cho cửa hàng đồng phục: bán hàng nhiều quầy, kho, chuyển kho, may riêng, công nợ. Windows/Android tạm dừng. Web 0.7.8+15, schema 31 trên `main`.

## 2. Đang làm dở
**Web 0.7.9+16 đang làm** (LEVEL 3): bổ sung phần Web còn thiếu so với Windows. API xong (258/258, `web_query_budget.test.ts`, `web_completion.test.ts`): hóa đơn tối đa 48 dòng, khách đại lý, thu gộp và lịch sử thu ở `web_debts.ts`, `/web/store`, đổi giá nhiều size, nhập danh sách học sinh, chặn chuyển khoản thừa. Màn hình xong, 53 ca ở `web_completion_test.dart` và `web_ops_pages_test.dart` đạt. Còn: thử trên bản sao dữ liệu, dựng bản 0.7.9, cập nhật cổng 8080, đẩy `main`.
**[Web 0.7.8+15](docs/phases/web-tailoring-cancel-20261225.md) xong 25/12** (LEVEL 3), đã cài bản QA cổng 8080.
- Hủy đơn may: nhân viên nhập số tiền trả lại khách, cửa hàng giữ phần cọc còn lại, xóa nợ. Chỉ chủ hoặc quản lý, đơn đã giao không hủy. Tồn kho không đổi vì đơn may không trừ kho.
- `scripts/qa-web.ps1` lưu dữ liệu QA vào `artifacts/qa-web-backup` rồi chạy migration còn thiếu, không cần dừng API.
**[Web 0.7.7+14](docs/phases/web-shift-stock-20261225.md) xong 25/12.** Mở Mo-Web-DPHS.cmd. Chỉ dùng dữ liệu QA, không triển khai Cloudflare.
- Mới: trang Tiền trong ca, kiểm kê và thẻ kho ở Kho hàng, thêm tới 15 size một lần, mã vạch nội bộ, in tem nhiều size, gõ thẳng số lượng.
- Sửa: hai quầy cùng sửa thì người lưu sau bị từ chối, trùng số phiếu thì chờ ngẫu nhiên rồi lập lại, nhận lại khách cũ theo tên và số điện thoại, thông báo cũ không che nút Thanh toán, máy chủ bận không đóng phiên ngay.
- [Web 0.7.6](docs/phases/web-operations-20261225.md): giải phóng và chuyển bước may giữ nguyên mã khi mất mạng, kho so mã, đổi trả đối chiếu 8 số tiền, tải lại đúng trang.
- [Web 0.7.5](docs/phases/web-management-20261225.md) sửa lương, trường lớp, bảng giá, size, combo và phụ thu. Xuất Excel báo rõ dữ liệu chưa đủ. Không tải tệp khi đã rời trang.
- [Web 0.7.4](docs/phases/web-review-20261225.md) sửa lưu giỏ khi sắp hết dung lượng, kiểm tra QR, chấm công và lỗi tải biểu mẫu. [Web 0.7.3](docs/phases/web-main-20261225.md) sửa tra khách, in tem và quét mã.
Đã làm [khôi phục giỏ khi đóng trình duyệt](docs/phases/web-cart-restore-20261224.md) (LEVEL 3). WebCartCache lưu bản mã theo tài khoản, vai trò, cửa hàng và thiết bị, Web Locks tách quầy. F5, đóng tab và hết phiên giữ giỏ. Đăng xuất chủ động xóa nhóm giỏ của quầy hiện tại. Đơn chờ chỉ gửi lại khi chọn thử lại.
Đã thống nhất bảng chọn size ở 8 nghiệp vụ Web, giới hạn số còn giữ và chuyển, thêm hướng dẫn nhanh cho 27 mục. Khi giỏ trống, Web xóa tiền khách đưa. Đóng hộp thoại cũ khi hết phiên.
Đã hoàn thành bảo vệ giao dịch Web khi mất phản hồi (LEVEL 3). Xem [kết quả](docs/phases/web-pwa-continued-20261224.md). Phiếu giữ đối chiếu người gửi, máy và nội dung. Thử lại cùng mã cho kho, giữ, may, thu nợ, đổi trả và quầy. Ngoài quầy bán thường, các bản gửi nghiệp vụ khác chỉ ở RAM.
Đã hoàn thành đợt cải thiện thao tác Web PWA (LEVEL 3). Xem [kết quả và cách thử](docs/phases/web-counter-ux-20261224.md).
- Đăng nhập mở trang theo quyền, menu nhóm có thể thu gọn. Quầy chọn size, tính tiền nhanh, cất giỏ, mua lại, tư vấn size và hoàn tác.
- Kho nhập nhiều size và chọn chiều điều chỉnh. API tìm công nợ trước giới hạn, lọc quá hạn và tra hóa đơn theo tên không dấu.
- Bản chính chạy local ở cổng 8080, tài khoản tại `artifacts/qa-web/TAI-KHOAN-QA.txt`. Cổng 8097/8098 dùng dữ liệu cũ riêng. Không dùng tài khoản thật, không đưa tài khoản QA vào Git.
- Ba tệp sinh tự động trong app/windows/flutter có trạng thái M từ đầu phiên do xuống dòng, không có diff nội dung và không thuộc đợt này.

## 3. Làm tiếp ngay
1. Thử thoát hẳn và mở lại giao diện PWA sau khi hết phiên trên Safari và điện thoại thật. Kiểm tra máy quét và máy in khi có thiết bị QA.
2. Thử mất mạng trên thiết bị thật lúc giải phóng, chuyển bước may, thu nợ và nhận thiếu hàng. Đối chiếu dữ liệu khi hai thiết bị sửa cùng lúc. Cửa hàng mẫu thứ hai chưa có bảng phụ thu may, chỉ tạo bảng thử trên bản sao.
3. Kiểm tra bản sao lưu ngoài máy. Đo thêm với tên hàng thực tế đã ẩn danh nếu có dữ liệu QA. Phạm vi đợt này chỉ local và main GitHub. Cloud cần yêu cầu mới. Cập nhật API trước rồi Web cùng đợt, giữ SESSION_SECRET ổn định.
4. Khi được phép lên cloud: chạy migration 0031, cập nhật API rồi mới tới Web. Bản Windows/Android phải dựng lại từ schema 31 thì mới đồng bộ được.

## 4. Đã chốt, đừng làm lại
- Web bán qua "Quầy trình duyệt" (`web-counter-<cửa hàng>`); máy chủ dựng chứng từ rồi gọi `push()`, giữ nguyên mọi kiểm tra cũ.
- Hai quầy trùng số hóa đơn: đọc lại giá, số và tồn rồi ghi lại, tối đa 4 lần; không bỏ kiểm tra tồn ở lần thử lại.
- Gửi lại cùng mã nhưng khác nội dung: từ chối, không ghi đè.
- Biểu mẫu sửa gửi `lww_key` lúc mở (`base_lww`), khác bản đang có thì 409 `STALE_EDIT`. Kiểm kê gửi `expected`, tồn đã đổi thì 409 `STOCK_CHANGED`.
- Thêm đường dẫn `/web/...` phải thêm vào danh sách `allowed` trong `api/src/auth.ts`, nếu không mọi phiên Web nhận 403. `web_auth.test.ts` kiểm việc này.
- Đăng nhập Web chỉ hỏi tài khoản và mật khẩu.
- Hủy đơn may là phiếu `DT` có gốc `MR`: tổng `credit` = nợ được xóa + tiền trả lại, `deposit_kept` vẫn là doanh thu, không ghi `stock_movements`. `/sync/*` cần schema 31, các đường dẫn Web nhận từ 30.
- Miễn phí hoàn toàn: không R2, không gói trả phí, không Firebase.

## 5. Đã kiểm và chưa kiểm
| Việc | Kết quả đến 25/12 |
|---|---|
| Workers | TypeScript đạt, 248/248 kiểm thử, build dry-run đạt. Công cụ Python 66/66 |
| Định dạng API | Prettier đạt với --end-of-line auto trên Windows. Lệnh mặc định báo 113 tệp CRLF |
| Flutter | analyze sạch. Toàn bộ 417 ca đạt, 4 ca chụp ảnh bỏ qua. Nhóm Web và PDF 189/189 ở mã cuối |
| Web release | http://localhost:8080/ chạy 0.7.8+15, 78 tệp nhận qua HTTP khớp bản dựng. ZIP gần nhất là 0.7.6, chưa đóng gói 0.7.7 và 0.7.8 |
| Kiểm tra 0.7.8 | HTTP với D1 thật trên bản sao, nâng schema 30 lên 31 khi API đang chạy: trả một phần, không trả, trả đủ, sai quyền, ba người cùng hủy, hủy cùng lúc thu nợ, gửi lại cùng mã. Dữ liệu QA 84 bảng giữ nguyên số dòng. Đã xem trên trình duyệt 1280 px và 390 px |
| Kiểm tra 0.7.7 | HTTP với D1 thật trên bản sao: 12 đơn cùng lúc, tiền trong ca, kiểm kê, nhiều size, sửa trùng, tách cửa hàng. Chạy lại đủ các bước 0.7.6 ở hai cửa hàng. Đã xem trên trình duyệt 1280 px và 390 px. Chưa thử điện thoại, máy quét, máy in tem thật |
| Kiểm tra 0.7.6 | 31/31 trên Chrome. Hai lượt kiểm giỏ qua 4 tiến trình mỗi lượt. Đủ phông chữ bản phát hành. Bản sao D1 đạt thu nợ, nhận thiếu, giữ, may, bán, đổi trả và thử lại |
| Kiểm tra 0.7.4 | Chrome hai lượt, mỗi lượt bốn tiến trình, có thử gần đầy dung lượng. D1 tìm 19.999/20.000 tên mất 101–220 ms trang đầu, trang 334 đúng 19 mã cuối |
| Khôi phục giỏ | Đóng hai tab, mở lại đúng cả hai quầy, giỏ cất và tiền thừa. Thử riêng WebCartCache qua 4 tiến trình Chrome liên tiếp, có đổi người và xóa giỏ |
| QA trình duyệt | Hai tab bán cùng size, đổi giỏ, nhận thiếu 3/4, tất toán đơn may có cọc. Đã thử lại hoàn tác ở 390 px và phiếu nháp giữ 2 M, 1 L |
| Kho trên bản Web mới | Đã ghi phiếu QA 2 giảm S từ 8 xuống 7 và tăng L từ 8 lên 9. Widget đã kiểm nhập nhiều size và chặn giảm quá tồn |

## 6. Mốc code
Khớp khi commit mới nhất có sửa `HANDOFF.md` và `git status --short` trống. Lịch sử cũ: [bản lưu](docs/phases/handoff-lich-su-20261215.md), [tiến độ](docs/phases/progress.md) (dài, chỉ tìm đúng phần cần).
