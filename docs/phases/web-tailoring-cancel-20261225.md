# Web 0.7.8+15 · hủy đơn may, in phiếu may

Ngày 25/12/2026, schema 31. [Mở Web trên máy kiểm thử](web-main-20261224.md) và chọn **Hỗ trợ nâng cao** để xem phiên bản. Dùng dữ liệu mẫu. Bản trước là [Web 0.7.7](web-shift-stock-20261225.md).

## Tính năng mới và cách thử

1. **Hủy đơn may.** Vào **May riêng**, bấm vào một đơn chưa giao rồi chọn **Hủy đơn** (nút đỏ). Nhập **Số tiền trả lại khách**, hoặc bấm nhanh **Trả hết** hay **Không trả**. Màn hình hiện ngay số tiền **Cửa hàng giữ lại**. Nút xác nhận ghi rõ việc sắp làm, ví dụ "Hủy và trả 80.000 đ". Khách chưa trả đồng nào thì chỉ cần nhập lý do.
2. **In phiếu hủy** trong đơn vừa hủy. Phiếu ghi giá trị đơn, tiền khách đã trả, nợ đã xóa, tiền cửa hàng giữ lại và tiền hoàn khách.
3. **In phiếu may.** Nhận đơn xong, đơn vừa lưu mở sẵn để in cho khách giữ. Phiếu có ngày hẹn trả, yêu cầu thêm, ghi chú, đủ 8 số đo, tiền đã thu và còn nợ. Đơn cũ cũng in lại được.
4. Lọc **Đã hủy** ở trang May riêng. Đơn đã hủy không còn nằm trong các bước may, đơn trễ hẹn hoặc nhắc việc ở trang chủ.

## Lỗi đã sửa

- Trên điện thoại, các dòng ở Hóa đơn, Khách hàng, Công nợ, Giữ hàng, Đổi trả, May riêng, In tem và Chuyển kho bị dồn vào giữa, chỉ bấm được phần có chữ. Nay canh trái và bấm được cả dòng.
- Trạng thái đơn may vừa đổi ở quầy khác thì được báo mở lại đơn, không còn hiện câu lỗi chung.
- Trên điện thoại, các nút ở cuối hộp thoại xếp chồng sát nhau, dễ bấm nhầm. Nay xếp theo hàng và luôn cách nhau.
- Khung xem trước khi in: tên phiếu không còn dính vào nút **In**.

## Cách tính tiền

Ví dụ đơn 350.000 đ, khách đã cọc 200.000 đ, trả lại 80.000 đ:

| Khoản | Số tiền |
|---|---|
| Nợ được xóa | 150.000 đ |
| Hoàn khách, ghi vào **Tiền trong ca** | 80.000 đ |
| Cửa hàng giữ lại, vẫn là doanh thu | 120.000 đ |

- Trả lại từ 0 đồng tới đúng số khách đã trả.
- Tồn kho không đổi. Lúc nhận đơn may Web không trừ kho nên lúc hủy cũng không cộng lại.
- Giá vốn của đơn được ghi giảm đủ, nên báo cáo lãi không tính vải đã cắt dở. Phần thiệt hại đó cửa hàng tự theo dõi.

## Ai được hủy và khi nào

- Chỉ chủ cửa hàng và quản lý. Các vai trò khác không thấy nút, máy chủ cũng từ chối.
- Đơn đã giao thì không hủy được. Đơn đã hủy không mở lại, không chuyển bước và không thu nợ thêm được.
- Hai người cùng hủy, hoặc một người hủy khi người khác đang thu nợ: chỉ một việc được ghi, người còn lại được báo mở lại đơn.
- Mất mạng lúc hủy thì giữ hộp thoại và chọn **Thử hủy lại**. Máy chủ nhận ra cùng một yêu cầu nên không trả tiền hai lần.

## Kỹ thuật

- Phiếu hủy là chứng từ `DT` có gốc `MR`, `return_lines` đủ số món, sự kiện `CANCELLED` và `metadata.deposit_kept`. Tổng `credit` của các dòng bằng nợ được xóa cộng tiền trả lại, chia bằng `shareCredit`.
- Migration `0031_tailoring_cancel.sql` cho `return_lines` trỏ vào `MR`, chặn chuyển bước đơn đã hủy và chặn hủy đơn đã giao ngay trong cơ sở dữ liệu.
- `/sync/*` cần client schema 31. Các đường dẫn khác vẫn nhận 30 nên tab Web đang mở từ bản trước dùng tiếp được. Bản Windows/Android cũ phải cập nhật mới đồng bộ lại.
- `scripts/qa-web.ps1` tự nâng dữ liệu mẫu: lưu một bản đã kiểm tra vào `artifacts/qa-web-backup/`, chạy các migration còn thiếu rồi mới dựng Web. API đang mở không phải dừng.

## Kiểm thử

- API 248/248 ca, công cụ Python 66/66 ca, kiểm tra TypeScript, Prettier và Wrangler dry-run đạt. Flutter analyze không báo lỗi. Toàn bộ kiểm thử Flutter đạt 417 ca, 4 ca chụp ảnh được bỏ qua theo thiết kế. Sau các sửa giao diện cuối, nhóm Web và PDF chạy lại đạt 189/189.
- Thử qua HTTP với Worker và D1 thật trên bản sao dữ liệu mẫu, nâng cấp ngay khi máy chủ đang chạy: trả một phần cọc, không trả, trả đủ, đơn chưa cọc, sai quyền, trả quá số đã thu, ba người cùng hủy, hủy cùng lúc thu nợ, gửi lại cùng mã, khóa đơn sau khi hủy. Kho không đổi sau các lần hủy.
- So 84 bảng trước và sau khi nâng cấp: chỉ hai bảng ghi số bản tăng một dòng, kiểm tra toàn vẹn và khóa ngoại sạch.
- Xem trên trình duyệt với bản sao riêng ở 1280 px và 390 px: nhận đơn, in phiếu may, hủy và trả 30.000 đ trên 100.000 đ đã cọc, in phiếu hủy. Tiền trong ca, Hóa đơn và doanh thu ở Tổng quan khớp số.
- Bản cài ở cổng 8080 là 0.7.8+15, 78 tệp nhận qua HTTP khớp bản dựng. Dữ liệu mẫu đang dùng đã nâng lên schema 31, bản lưu trước khi nâng nằm trong `artifacts/qa-web-backup`.
- Chưa thử: điện thoại thật, Safari, máy in thật. Chưa đóng gói ZIP cho bản này. Không triển khai Cloudflare.
