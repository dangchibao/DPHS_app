# BÀN GIAO · Đồng phục Ngọc Thanh

Cập nhật: 25/12/2026 · Claude Code · AI nào mở dự án cũng đọc tệp này trước, đủ để làm tiếp. Cách dùng: mục "Bàn giao" trong [AGENTS.md](AGENTS.md).

## 1. Mục tiêu
Hoàn thiện **Web PWA** cho cửa hàng đồng phục: bán hàng nhiều quầy, kho, chuyển kho, may riêng, công nợ. Windows/Android tạm dừng. Web 0.7.10+17, schema 31 trên `main`.

## 2. Đang làm dở
**[Web 0.7.10+17](docs/phases/web-transfer-cancel-20261225.md) xong 25/12** (LEVEL 3), đã cài bản QA cổng 8080. Không còn việc dở.
- Mới: nút **Hủy phiếu** ở Chuyển kho cho phiếu nơi nhận chưa xác nhận, hàng cộng lại quầy gửi. Không cần migration.
- Sửa: cửa sổ gửi và nhận khóa nút khi phiếu đã đổi ở nơi khác, tệp Excel ghi cột Loại bằng tiếng Việt.
**[Web 0.7.9+16](docs/phases/web-completion-20261225.md) xong 25/12** (LEVEL 3).
- Mới: thông tin cửa hàng và mức giảm của thu ngân, khách đại lý, thu gộp nợ và lịch sử thu, lịch sử mua, đổi giá mọi size, nhập danh sách lớp, in phiếu giữ, chuyển kho, phiếu thu, đối chiếu ca, phiếu lương. Sửa: mất con trỏ khi đang gõ (`PageBody`), số lần gọi D1 tăng theo số dòng hàng, chuyển khoản dư làm lệch két.
**[Web 0.7.8+15](docs/phases/web-tailoring-cancel-20261225.md) xong 25/12** (LEVEL 3).
- Hủy đơn may: nhân viên nhập số tiền trả lại khách, cửa hàng giữ phần cọc còn lại, xóa nợ. Chỉ chủ hoặc quản lý, đơn đã giao không hủy. Tồn kho không đổi vì đơn may không trừ kho.
- `scripts/qa-web.ps1` lưu dữ liệu QA vào `artifacts/qa-web-backup` rồi chạy migration còn thiếu, không cần dừng API.
**[Web 0.7.7+14](docs/phases/web-shift-stock-20261225.md) xong 25/12.** Mở Mo-Web-DPHS.cmd. Chỉ dùng dữ liệu QA, không triển khai Cloudflare.
- Tiền trong ca, kiểm kê, thẻ kho, thêm 15 size một lần, in tem nhiều size. Hai quầy cùng sửa thì người lưu sau bị từ chối, trùng số phiếu thì chờ ngẫu nhiên rồi lập lại.
- Trước đó: [0.7.6](docs/phases/web-operations-20261225.md) giữ, may, đổi trả, chuyển kho; [0.7.5](docs/phases/web-management-20261225.md) lương, trường lớp, danh mục, Excel; [0.7.4](docs/phases/web-review-20261225.md) giỏ tạm, QR, chấm công; [0.7.3](docs/phases/web-main-20261225.md) tra khách, in tem, quét mã.
Đã làm [khôi phục giỏ khi đóng trình duyệt](docs/phases/web-cart-restore-20261224.md) (LEVEL 3). WebCartCache lưu bản mã theo tài khoản, vai trò, cửa hàng và thiết bị, Web Locks tách quầy. F5, đóng tab và hết phiên giữ giỏ. Đăng xuất chủ động xóa nhóm giỏ của quầy hiện tại. Đơn chờ chỉ gửi lại khi chọn thử lại. Đã thống nhất bảng chọn size ở 8 nghiệp vụ Web, giới hạn số còn giữ và chuyển, thêm hướng dẫn nhanh cho 27 mục. Khi giỏ trống, Web xóa tiền khách đưa. Đóng hộp thoại cũ khi hết phiên.
Đã hoàn thành bảo vệ giao dịch Web khi mất phản hồi (LEVEL 3). Xem [kết quả](docs/phases/web-pwa-continued-20261224.md). Phiếu giữ đối chiếu người gửi, máy và nội dung. Thử lại cùng mã cho kho, giữ, may, thu nợ, đổi trả và quầy. Ngoài quầy bán thường, các bản gửi nghiệp vụ khác chỉ ở RAM. Trước đó là [đợt cải thiện thao tác Web](docs/phases/web-counter-ux-20261224.md).
- Bản chính chạy local ở cổng 8080, tài khoản tại `artifacts/qa-web/TAI-KHOAN-QA.txt`. Cổng 8097/8098 dùng dữ liệu cũ riêng. Không dùng tài khoản thật, không đưa tài khoản QA vào Git.
- Ba tệp sinh tự động trong app/windows/flutter có trạng thái M từ đầu phiên do xuống dòng, không có diff nội dung và không thuộc đợt này.

## 3. Làm tiếp ngay
1. Thử thoát hẳn và mở lại giao diện PWA sau khi hết phiên trên Safari và điện thoại thật. Kiểm tra máy quét và máy in khi có thiết bị QA.
2. Thử mất mạng trên thiết bị thật lúc giải phóng, chuyển bước may, thu nợ và nhận thiếu hàng. Đối chiếu dữ liệu khi hai thiết bị sửa cùng lúc. Cửa hàng mẫu thứ hai chưa có bảng phụ thu may, chỉ tạo bảng thử trên bản sao.
3. Kiểm tra bản sao lưu ngoài máy. Đo thêm với tên hàng thực tế đã ẩn danh nếu có dữ liệu QA. Phạm vi đợt này chỉ local và main GitHub. Cloud cần yêu cầu mới. Cập nhật API trước rồi Web cùng đợt, giữ SESSION_SECRET ổn định.
4. Khi được phép lên cloud: chạy migration 0031, cập nhật API rồi mới tới Web. Bản Windows/Android phải dựng lại từ schema 31 thì mới đồng bộ được.
5. Đề xuất, chờ chủ duyệt: **Nhật ký hoạt động** xếp từ cũ tới mới, mỗi trang đọc 200 dòng rồi mới lọc, nên muốn xem việc hôm nay phải bấm **Trang tiếp** nhiều lần. Nên đảo thành mới nhất trước (`audit_reader.ts`, `cloud_audit_page.dart`).

## 4. Đã chốt, đừng làm lại
- Web bán qua "Quầy trình duyệt" (`web-counter-<cửa hàng>`); máy chủ dựng chứng từ rồi gọi `push()`, giữ nguyên mọi kiểm tra cũ.
- Hai quầy trùng số hóa đơn: đọc lại giá, số và tồn rồi ghi lại, tối đa 4 lần; không bỏ kiểm tra tồn ở lần thử lại.
- Gửi lại cùng mã nhưng khác nội dung: từ chối, không ghi đè.
- Biểu mẫu sửa gửi `lww_key` lúc mở (`base_lww`), khác bản đang có thì 409 `STALE_EDIT`. Kiểm kê gửi `expected`, tồn đã đổi thì 409 `STOCK_CHANGED`.
- Thêm đường dẫn `/web/...` phải thêm vào danh sách `allowed` trong `api/src/auth.ts`, nếu không mọi phiên Web nhận 403. `web_auth.test.ts` kiểm việc này.
- Đăng nhập Web chỉ hỏi tài khoản và mật khẩu.
- Hủy đơn may là phiếu `DT` có gốc `MR`: tổng `credit` = nợ được xóa + tiền trả lại, `deposit_kept` vẫn là doanh thu, không ghi `stock_movements`. `/sync/*` cần schema 31, các đường dẫn Web nhận từ 30.
- Hóa đơn Web tối đa 48 dòng vì một lần ghi nhận tối đa 100 bản ghi. Đọc D1 theo lô, không gọi theo từng dòng; `web_query_budget.test.ts` giữ mức dưới 40.
- Mỗi phiếu chuyển chỉ có một dòng `transfer_deliveries`: bên nhận ghi khi xác nhận, bên gửi ghi khi hủy (`received_store_id` là chính cửa hàng gửi). Phiếu đã gửi tới máy Windows/Android không hủy được vì máy đó có thể đã nhận lúc mất mạng.
- Thu nợ gửi `expected_debt`, khác số hiện tại thì 409 `DEBT_CHANGED`. Chuyển khoản không được vượt tổng hóa đơn.
- Mức giảm của thu ngân (`store_settings`) chỉ siết quầy Web. Máy Windows/Android chưa nhận cấu hình này nên hóa đơn của máy vẫn theo 10%.
- Miễn phí hoàn toàn: không R2, không gói trả phí, không Firebase.

## 5. Đã kiểm và chưa kiểm
| Việc | Kết quả đến 25/12 |
|---|---|
| Workers | TypeScript đạt, 265/265 kiểm thử, build dry-run đạt. Prettier đạt với --end-of-line auto, lệnh mặc định báo tệp CRLF trên Windows. Công cụ Python 66/66 ở 0.7.9, không đổi nên không chạy lại |
| Flutter | analyze sạch. Toàn bộ 447 ca đạt, không chạy tệp chụp ảnh |
| Web release | http://localhost:8080/ chạy 0.7.10+17, 78 tệp nhận qua HTTP khớp bản dựng. ZIP 0.7.10 trong `artifacts/releases` đã kiểm checksum |
| Kiểm tra 0.7.10 | HTTP với D1 thật trên bản sao: hủy, gửi lại cùng yêu cầu, sai quyền, sai cửa hàng, nhận sau khi hủy, 12 vòng hai người hủy và một người nhận cùng lúc. Trình duyệt 1280 px và 390 px, bản in, thẻ kho, nhật ký. Chưa thử điện thoại, Safari, máy in, máy Windows thật |
| Kiểm tra 0.7.9 | HTTP với D1 thật trên bản sao: đơn 48 dòng, dòng 49 bị từ chối, ba người cùng thu gộp, nơi khác thu trước khi bấm Thu tiền, hai người cùng đổi giá 60 size, 50 học sinh một đợt, giảm giá và chuyển khoản quá mức. Đã xem trên trình duyệt 1280 px và 390 px, mở đủ các phiếu in. Chưa thử điện thoại, Safari, máy in thật |
| Kiểm tra 0.7.8 | HTTP với D1 thật trên bản sao, nâng schema 30 lên 31 khi API đang chạy: trả một phần, không trả, trả đủ, sai quyền, ba người cùng hủy, hủy cùng lúc thu nợ, gửi lại cùng mã. Dữ liệu QA 84 bảng giữ nguyên số dòng |
| Kiểm tra 0.7.4 đến 0.7.7 | Xem ghi chú từng bản. Đáng nhớ: 12 đơn cùng lúc đạt trên D1 thật, giỏ khôi phục qua 4 tiến trình Chrome, tìm 20.000 tên mất 101–220 ms trang đầu. Chưa thử điện thoại, máy quét, máy in tem thật |
| QA trình duyệt | Hai tab bán cùng size, đổi giỏ, nhận thiếu 3/4, tất toán đơn may có cọc. Đã thử lại hoàn tác ở 390 px và phiếu nháp giữ 2 M, 1 L |

## 6. Mốc code
Khớp khi commit mới nhất có sửa `HANDOFF.md` và `git status --short` trống. Lịch sử cũ: [bản lưu](docs/phases/handoff-lich-su-20261215.md), [tiến độ](docs/phases/progress.md) (dài, chỉ tìm đúng phần cần).
