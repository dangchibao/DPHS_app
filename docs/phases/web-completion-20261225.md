# Web 0.7.9+16 · khách đại lý, thu gộp nợ, in phiếu, đổi giá hàng loạt

Ngày 25/12/2026, vẫn schema 31. [Mở Web trên máy kiểm thử](web-main-20261224.md) và chọn **Hỗ trợ nâng cao** để xem phiên bản. Dùng dữ liệu mẫu. Bản trước là [Web 0.7.8](web-tailoring-cancel-20261225.md).

Bản này bổ sung những phần bản Windows đã có mà Web còn thiếu.

## Tính năng mới và cách thử

1. **Thông tin cửa hàng** (nhóm Cài đặt, chỉ chủ). Nhập địa chỉ, số điện thoại và lời nhắn cuối phiếu, bấm **Xem phiếu mẫu** rồi **Lưu thông tin**. Hóa đơn và các phiếu in ra có đủ phần đầu này. Cùng trang có mức giảm giá tối đa cho thu ngân: giảm quá mức thì không bán được, quản lý và chủ không bị giới hạn.
2. **Khách đại lý.** Ở **Khách hàng**, bấm bút chì rồi bật **Khách đại lý**. Lọc riêng bằng nút **Khách đại lý**. Giá sỉ lập ở **Bảng giá & khuyến mãi** với **Loại khách** là Đại lý. Khi bán, chọn khách đại lý thì quầy nhắc nếu đang tính theo giá bán lẻ và cho chọn bảng giá đại lý.
3. **Thu gộp công nợ.** Khách nợ nhiều hóa đơn thì **Thu nợ** mở sẵn **Thu gộp**. Nhập một số tiền, màn hình cho thấy từng hóa đơn được trừ bao nhiêu, hóa đơn cũ trừ trước. Vẫn chọn được một hóa đơn riêng. Biểu tượng đồng hồ mở các lần đã thu, lần nào cũng in lại được phiếu thu.
4. **Lịch sử mua hàng.** Bấm vào tên khách để xem các hóa đơn, tình trạng thanh toán và mở lại hóa đơn.
5. **Đổi giá mọi size.** Ở **Sản phẩm**, bấm ba chấm rồi chọn **Đổi giá mọi size**. Đặt cùng một giá, tăng giảm theo số tiền hoặc theo %, bấm **Điền**, sửa lại từng size nếu cần rồi lưu một lần. Hóa đơn đã bán giữ giá cũ.
6. **Nhập danh sách lớp.** Ở **Trường học**, bấm **Nhập danh sách lớp**, chọn lớp rồi dán các cột chép từ Excel. Có dòng tiêu đề thì cột đứng thứ tự nào cũng được. Mỗi lần tối đa 500 em, em chưa có mã được tạo mã.
7. **In phiếu:** giữ hàng, chuyển kho, thu công nợ, đối chiếu tiền cuối ca, phiếu lương. Xem trước, in hoặc lưu PDF.

## Lỗi đã sửa

- Đang gõ mà một thông báo hiện ra hoặc biến mất phía trên thì con trỏ rời ô, chữ gõ tiếp bị mất. Lỗi này có ở mọi trang, dễ gặp nhất khi tìm ở **Kho hàng**.
- Đơn dài gọi cơ sở dữ liệu quá nhiều lần, có thể bị gói miễn phí của Cloudflare cắt giữa chừng. Bán, đổi trả và chuyển kho nay gọi số lần cố định, dù một dòng hay đủ dòng.
- Khách chuyển khoản dư thì phần mềm báo tiền thối nhưng không ghi khoản tiền mặt lấy ra, cuối ca két thiếu tiền. Nay báo ngay ở quầy và máy chủ từ chối. Tiền mặt vẫn nhận dư và thối lại như cũ.
- **Xem kỳ lương** ở tháng chưa chốt không báo gì, dễ tưởng nút hỏng. Nay ghi rõ kỳ đó chưa chốt.
- Nhiều nút ở đầu trang bị xếp thành cột hẹp bên phải. Nay xếp thành hàng dưới tiêu đề.

## Giới hạn cần biết

- Mỗi hóa đơn tối đa **48 dòng hàng**, mỗi lần thu gộp tối đa 48 hóa đơn. Một lần ghi nhận nhiều nhất 100 bản ghi, mỗi dòng hàng cần hai. Đơn dài hơn thì tách làm hai.
- Hai người cùng thu một khách hoặc một hóa đơn: người sau được báo số nợ đã đổi, màn hình hiện số mới để xem lại, không thu trùng.
- Gửi nhầm hàng sang cửa hàng khác: chưa có nút hủy phiếu chuyển. Nơi nhận nhập 0 và ghi lý do, nơi gửi lấy hàng về rồi cộng lại bằng **Điều chỉnh kho**.
- Mức giảm giá của thu ngân áp dụng cho quầy Web. Máy Windows/Android vẫn tự chặn ở 10% và máy chủ nhận hóa đơn của máy theo mức đó, vì lúc hóa đơn về thì hàng đã giao.

## Kỹ thuật

- `api/src/web_debts.ts`: `/web/debts` gồm danh sách, nợ theo khách, lịch sử theo hóa đơn và thu gộp. Thu gộp ghi một khoản thu và một dòng giảm nợ cho từng hóa đơn, chung một giao dịch và một mã yêu cầu. `expected_debt` khác số hiện tại thì 409 `DEBT_CHANGED`.
- `api/src/web_store.ts`: `/web/store`, mọi phiên Web đọc được, chỉ quyền `configure` ghi được.
- `web_ops.ts`, `web_returns.ts`, `web_transfers.ts`: tồn, tạm tính và hóa đơn gốc đọc theo lô. `web_query_budget.test.ts` giữ mức dưới 40 lần gọi D1 cho đơn 48 dòng.
- `PageBody` gắn khóa theo loại và thứ tự cho từng phần tử, nên thêm bớt thông báo không dựng lại ô đang gõ.
- `web_slips.dart` dựng mọi phiếu nhỏ, `payroll_slip.dart` dùng chung cho Windows và Web.

## Kiểm thử

- API 259/259 ca ở 61 tệp, TypeScript, Prettier và Wrangler dry-run đạt. Công cụ Python 66/66 ca. Flutter analyze không báo lỗi, toàn bộ kiểm thử Flutter đạt 440 ca, 4 ca chụp ảnh được bỏ qua theo thiết kế.
- Thử qua HTTP với Worker và D1 thật trên bản sao dữ liệu mẫu: sản phẩm 60 size và hóa đơn 48 dòng ghi trong 0,06 đến 0,12 giây, dòng thứ 49 bị từ chối, ba người cùng thu gộp một khách, hai người cùng đổi giá 60 size, 50 học sinh một đợt, thu ngân giảm 7,5% được và 8% bị từ chối, chuyển khoản thừa bị từ chối. Trên trình duyệt, quầy khác thu bớt rồi thu hết trong lúc hộp thoại đang mở: hiện số nợ mới, sau đó báo không thu thêm.
- Xem trên trình duyệt với bản sao riêng ở 1280 px: tất cả các mục trên, mở bản in của hóa đơn và từng loại phiếu, chốt thử lương một tháng. Ở 390 px: thu gộp, lịch sử mua, đổi giá, thông tin cửa hàng, nhập 60 học sinh một lần (tự chia hai đợt).
- Bản cài ở cổng 8080 là 0.7.9+16, 78 tệp nhận qua HTTP khớp bản dựng. Gói `ngoc-thanh-web-0.7.9-preview.zip` nằm trong `artifacts/releases`.
- Chưa thử: điện thoại thật, Safari, máy in thật. Không triển khai Cloudflare.
