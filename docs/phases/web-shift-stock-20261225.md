# Web 0.7.7+14 · tiền trong ca, kiểm kê, nhiều size

Ngày 25/12/2026, schema 30. [Mở Web trên máy kiểm thử](web-main-20261224.md) và chọn **Hỗ trợ nâng cao** để xem phiên bản. Dùng dữ liệu mẫu. Bản trước là [Web 0.7.6](web-operations-20261225.md).

## Tính năng mới và cách thử

1. **Tiền trong ca** (nhóm Bán hàng). Bán một đơn tiền mặt, một đơn chuyển khoản, thu một khoản nợ và trả một món. Mở trang này để xem tổng tiền mặt, chuyển khoản, từng loại khoản, từng nhân viên và từng phiếu. Nhập **Tiền đầu ca** và **Tiền đếm được** để biết két khớp, thừa hay thiếu. Hai ô này không ghi vào sổ, tiền đầu ca được nhớ trên trình duyệt. Thu ngân chỉ thấy phần mình thu. Chủ, quản lý và kế toán xem được cả cửa hàng.
2. **Kiểm kê** (trang Kho hàng). Quét từng cái để đếm, hoặc chọn size rồi nhập số đếm được. Chỉ dòng lệch được ghi vào sổ kho. Nếu có người bán đúng size đó trong lúc đếm, máy chủ không ghi, trang lấy lại số trên sổ và giữ số đã đếm để xem lại.
3. **Thẻ kho**. Bấm vào một dòng ở Kho hàng để xem từng lần nhập, bán, trả, chuyển, điều chỉnh và số tồn sau đó.
4. **Thêm nhiều size một lần** (trang Sản phẩm). Nhập `S, M, L` vào ô Size, mỗi lần tối đa 15 size cùng giá. Mã hàng của từng size được ghép từ mã gốc. Có thể tự tạo mã vạch riêng cho từng size. Hàng cũ chưa có mã vạch thì bấm **Tạo mã vạch** khi sửa.
5. **In tem nhiều size**. Chọn nhiều size, đặt số bản từng dòng hoặc bấm **Số bản theo tồn quầy**. Mỗi lần in tối đa 500 tem. Bản xem trước chỉ hiện một tem cho mỗi size, khi in hoặc lưu PDF có đủ số bản.
6. **Gõ thẳng số lượng**. Bấm vào con số trong giỏ, phiếu giữ, đơn may hoặc phiếu trả để nhập số.
7. Trang Sản phẩm có **Trang trước**, tự tìm khi ngừng gõ và xếp size theo thứ tự S, M, L, XL.

## Lỗi đã sửa

- Hai quầy cùng mở một khách, sản phẩm, bảng giá, bảng size, trường lớp, tài khoản ngân hàng hoặc phụ thu may: người lưu sau được báo đã có thay đổi, không ghi đè.
- Nhiều quầy thanh toán đúng cùng lúc: máy chủ tự lấy số phiếu mới sau một khoảng chờ ngắn. Đo trên máy này, 8 đơn cùng lúc không đơn nào bị từ chối, trước đó có 24 trên 64 đơn báo bận. Với 12 đơn cùng lúc còn 1 trên 96 đơn báo bận, bấm thử lại cùng đơn là được.
- Gõ lại đúng tên và số điện thoại của khách cũ thì dùng hồ sơ cũ, không tách công nợ. Có số điện thoại mà thiếu tên thì được nhắc.
- Thông báo của trang trước không còn che nút **Thanh toán** khi chuyển sang trang Bán hàng.
- Trên điện thoại, vuốt lên danh sách size ngắn thì trang vẫn cuộn.
- Máy chủ bận trong chốc lát không đóng phiên làm việc ngay. Tải ưu đãi, lịch sử mua hoặc công nợ bị lỗi thì có nút thử lại.
- Đang lập phiếu trả mà hóa đơn vừa được trả ở quầy khác thì số còn trả được tải lại.

## Lưu ý

- Cập nhật API trước giao diện. Không đổi schema hoặc khóa phiên.
- Kiểm kê chỉ tính hàng tại quầy Web, gồm cả hàng đang giữ cho khách. Hàng nằm ở máy khác được ghi chú ở từng dòng. Muốn đếm ít hơn số đang giữ thì giải phóng phiếu giữ trước.
- Hủy đơn may chưa có trên Web. Việc này liên quan tiền cọc, nợ và hàng đã trừ kho nên cần chốt cách xử lý trước khi làm.

## Kiểm thử

- API đạt 240/240 ca, kiểm tra TypeScript, Prettier và Wrangler dry-run. Flutter analyze không báo lỗi, 173/173 kiểm thử Web và PDF đạt.
- Thử qua HTTP với Worker và D1 thật trên bản sao dữ liệu mẫu: 12 đơn cùng lúc, tổng tiền theo cửa hàng và theo người, hoàn tiền, thu nợ, khách cũ, kiểm kê có đơn bán xen giữa, thêm 3 size kèm mã vạch, mã vạch trùng, hai người cùng sửa một size, cửa hàng khác không thấy phiếu. Các bước kiểm tra của bản 0.7.6 (giữ hàng, may, bán, đổi trả, thu nợ, chuyển kho) chạy lại đều đạt ở hai cửa hàng.
- Xem trên trình duyệt với bản sao riêng: số ở Tiền trong ca khớp cơ sở dữ liệu, quét và lưu kiểm kê, thêm 3 size, xem trước 87 tem của 3 size, khổ điện thoại 390 px cho Tiền trong ca và Kiểm kê.
- Bản cài ở cổng 8080 là 0.7.7+14, 76 tệp nhận qua HTTP khớp bản dựng.
- Chưa thử: điện thoại thật, Safari, máy quét, máy in tem thật. Chưa đóng gói ZIP cho bản này. Không triển khai Cloudflare.
