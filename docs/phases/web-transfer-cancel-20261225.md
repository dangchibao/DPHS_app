# Web 0.7.10+17 · hủy phiếu chuyển kho gửi nhầm

Ngày 25/12/2026, vẫn schema 31. [Mở Web trên máy kiểm thử](web-main-20261224.md) và chọn **Hỗ trợ nâng cao** để xem phiên bản. Dùng dữ liệu mẫu. Bản trước là [Web 0.7.9](web-completion-20261225.md).

## Tính năng mới và cách thử

1. Vào **Chuyển kho**, tìm phiếu trong **Phiếu đã gửi** rồi bấm **Hủy phiếu**. Hộp thoại nhắc lại nơi nhận và số hàng sẽ cộng lại. Nhập lý do, bấm nút đỏ **Hủy phiếu**.
2. Hàng cộng lại ngay vào quầy. Thẻ kho ghi **Hủy chuyển**, nhật ký ghi người hủy và lý do. Nơi nhận không còn thấy phiếu trong danh sách chờ.
3. Phiếu vẫn nằm trong danh sách với chữ **Đã hủy**. Bấm vào để in lại, bản in có chữ đỏ và lý do hủy.

## Khi nào hủy được

| Phiếu | Hủy trên Web |
|---|---|
| Gửi tới quầy Web của cửa hàng khác, chưa xác nhận | Được |
| **Chưa gửi**, vì lúc gửi bị gián đoạn | Được, rồi lập phiếu mới |
| Nơi nhận đã xác nhận, kể cả nhận 0 | Không. Nhờ nơi nhận lập phiếu chuyển ngược lại |
| Đã gửi tới máy Windows/Android | Không, vì máy đó có thể đã nhận lúc mất mạng. Nơi nhận nhập 0 và ghi lý do, nơi gửi cộng lại bằng **Điều chỉnh kho** |

- Chủ, quản lý và thủ kho hủy được. Các vai trò khác không vào trang này, máy chủ cũng từ chối.
- Chỉ hủy khi hàng còn ở cửa hàng mình hoặc đã mang về. Phần mềm không biết hàng đang ở đâu, chỉ nhắc trong hộp thoại.
- Một bên hủy đúng lúc bên kia nhận: chỉ một việc được ghi. Người còn lại được báo lý do, nút khóa lại, đóng cửa sổ thì danh sách tải lại.
- Mất mạng lúc hủy thì giữ hộp thoại và chọn **Thử hủy lại**. Máy chủ nhận ra cùng một yêu cầu nên không cộng hàng hai lần.

## Lỗi đã sửa

- Cửa sổ gửi và nhận hàng vẫn cho bấm xác nhận sau khi máy chủ báo phiếu đã đổi ở nơi khác. Nay khóa nút và tải lại danh sách khi đóng.
- Tệp Excel tải về ghi cột **Loại** bằng mã tiếng Anh như `transfer_out`. Nay ghi tên tiếng Việt.

## Kỹ thuật

- Mỗi phiếu gửi chỉ có một dòng `transfer_deliveries`. Bên nhận ghi khi xác nhận, bên gửi ghi khi hủy với `received_store_id` là chính cửa hàng gửi và số đếm bằng 0. Ràng buộc duy nhất trên bảng này bảo đảm không thể vừa nhận vừa hủy, nên không cần migration.
- `POST /web/transfers` với `action: "cancel"` ghi sự kiện `TRANSFER_CANCELLED`, một dòng `stock_movements` loại `reversal` cho từng size và nhật ký `TRANSFER_CANCEL` trong cùng một giao dịch. Phiếu chưa gửi thì chiếm luôn lượt gửi duy nhất để lần gửi đến muộn không đi được nữa.
- Phiếu đã đổi thì 409 `DOCUMENT_CHANGED` kèm câu giải thích.
- Phiếu đã gửi hiển thị thành dòng như trang Giữ hàng, để nút luôn nhìn thấy ở mọi cỡ màn hình.
- Máy Windows/Android cùng cửa hàng nhận phiếu hủy qua đồng bộ. Mã nguồn đã sửa để ghi **Đã hủy** thay vì "Đã nhận" thiếu hàng, có hiệu lực khi dựng lại bản đó.

## Kiểm thử

- API 265/265 ca ở 62 tệp, TypeScript, Prettier và Wrangler dry-run đạt. Flutter analyze không báo lỗi, toàn bộ kiểm thử Flutter đạt 447 ca, không chạy tệp chụp ảnh giao diện. Cố ý bỏ từng quy tắc trên bản nháp (lượt gửi, bên nhận kiểm phiếu hủy, máy Windows) thì bài thử đều báo lỗi.
- Thử qua HTTP với Worker và D1 thật trên bản sao dữ liệu mẫu: hủy phiếu hai món, gửi lại cùng yêu cầu, sai quyền, sai cửa hàng, thiếu lý do, nhận sau khi hủy, hủy sau khi nhận. 12 vòng hai người hủy và một người nhận bấm cùng lúc: mỗi vòng đúng một người được, tổng tồn hai cửa hàng không đổi.
- Xem trên trình duyệt với bản sao riêng ở 1280 px và 390 px: hủy, bên kia nhận trong lúc hộp thoại đang mở, bên gửi hủy trong lúc đang nhận, bản in, thẻ kho và nhật ký.
- Bản cài ở cổng 8080 là 0.7.10+17, 78 tệp nhận qua HTTP khớp bản dựng. Gói `ngoc-thanh-web-0.7.10-preview.zip` nằm trong `artifacts/releases`, đã kiểm checksum.
- Chưa thử: điện thoại thật, Safari, máy in thật, gửi tới máy Windows/Android thật (chỉ có trong bài thử tự động). Không triển khai Cloudflare.
