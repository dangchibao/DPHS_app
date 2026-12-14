# Kế hoạch nâng cấp Web Ngọc Thanh · 13/12/2026

**Mục tiêu** là giúp thu ngân bán đúng hàng, quản lý nhìn ra việc cần làm và nhân viên kho hiểu số nào có thể bán. Ưu tiên Web/PWA online. Đợt đầu tập trung vào **Bán hàng, Tổng quan và Kho hàng**. Xem [kết quả triển khai, kiểm thử và phần còn lại](web-counter-20261213.md).

## 1. Căn cứ và thứ tự ưu tiên

Đã đối chiếu mã tại `4cdf304`, [nhật ký nghiệp vụ Web](web-operations-20261206.md) và ảnh QA ngày 06/12 của Tổng quan 390 px, Sản phẩm 1280 px. Ảnh cũ chỉ dùng để nhận biết cách bố trí. Cần chụp lại bản hiện tại trước khi sửa. Web đã có POS online, trường/lớp, combo, đổi trả, chuyển kho, chấm công, lương và các màn quản trị.

| Ưu tiên | Hiện trạng trong mã | Thay đổi và cách xác nhận |
|---|---|---|
| P0 · Quét nhanh | [ProductPicker](../../app/lib/features/web/web_ops_widgets.dart) hẹn tìm sau 350 ms. Enter gửi thêm một yêu cầu dùng chung bộ đếm kết quả. | Mô phỏng mạng chậm để xác nhận nguy cơ bỏ lượt quét. Hủy lượt tìm hẹn giờ khi Enter, xử lý từng lần quét theo thứ tự. Quét cùng mã hai lần phải tăng hai, một lần Enter chỉ thêm một. Tìm ra nhiều size thì cho chọn. |
| P0 · Giá vừa thay đổi | [scheduleQuote](../../app/lib/features/web/web_pos_page.dart) tăng số thứ tự khi bắt đầu gửi sau 400 ms. Phản hồi trước có thể đến trong khoảng chờ hoặc sau khi bỏ ưu đãi. | Kiểm thử phản hồi đảo thứ tự. Vô hiệu kết quả cũ ngay khi thay đầu vào, gồm cả xóa giỏ. Chỉ dùng giá đúng giỏ hiện tại. Hiện “Đang tính giá…” và khóa thu tiền khi còn chờ giá bắt buộc. |
| P0 · Giỏ và thanh toán | Tổng và nút thanh toán nằm cuối nội dung cuộn. [WebWorkspace](../../app/lib/features/web/web_shell.dart) thay cây trang theo tiêu đề. Việc giữ đối tượng widget chưa đảm bảo giữ trạng thái giỏ. | Luôn thấy số phải thu. Kiểm tra đổi trang, giao phiếu giữ, quay lại và đổi chiều rộng. Giữ giỏ trong phiên đúng người và đúng cửa hàng hoặc cảnh báo trước khi bỏ. Không tự hứa khôi phục giỏ sau F5. |
| P1 · Điều hướng | Điện thoại lấy ba trang đầu theo thứ tự khai báo. Trang Tổng quan có thể liệt kê lại hầu hết menu. | Chọn lối tắt theo công việc sau khi lọc quyền. Mỗi màn chỉ có một tiêu đề chính. Mục thường dùng truy cập trong tối đa hai lần chạm từ Tổng quan. |
| P1 · Việc cần xử lý | [Cảnh báo](../../app/lib/features/web/web_pages.dart) đã có đếm hết hàng, nợ và đơn may quá hạn. Khi bấm chỉ truyền tên trang. | Mở đúng danh sách có sẵn bộ lọc, nhãn cửa hàng và nút bỏ lọc. Khi xem nhiều cửa hàng, cho xem chi tiết đúng phạm vi trước khi mở bất kỳ thao tác ghi nào. |
| P1 · Size và tồn | [Sản phẩm](../../app/lib/features/web/web_catalog_page.dart) tách từng biến thể. Dấu cộng dùng để thêm biến thể. [Kho](../../app/lib/features/web/web_stock_page.dart) có tồn cửa hàng và tồn quầy. | Ghi rõ “Thêm size/màu”, “Sửa”, “Nhập kho”. Tìm theo mã mở đúng biến thể. Hiển thị riêng tồn cửa hàng, lượng ở quầy và số có thể bán theo dữ liệu API. |

Hai rủi ro về thời gian phản hồi đã được tái hiện bằng kiểm thử trước khi sửa. Những chỉ tiêu bên dưới là mục tiêu nghiệm thu.

## 2. Bố cục đề xuất

### Quầy bán

- **Máy tính** đặt tìm kiếm và kết quả bên trái, giỏ bên phải. Thanh cuối giỏ giữ cố định số món, phải thu, tiền thừa hoặc còn nợ và một nút chính. Danh sách món cuộn riêng. Không cố chia đôi khi thanh bên làm vùng làm việc quá hẹp.
- **Điện thoại** dành màn đầu cho ô quét và sản phẩm. Thanh cuối ghi “Xem giỏ · 3 món · 420.000 đ”. Chạm để xem giỏ, quay lại vẫn giữ lựa chọn. Khi mở bàn phím, ô tiền và bước tiếp theo phải còn trong vùng nhìn thấy.
- **Bán lẻ** là đường ngắn mặc định. Khách lẻ trả đủ không phải mở ô trường, học sinh, voucher hay ghi nợ. Đưa lựa chọn “Học sinh”, “Cả trường”, “Combo” vào nhóm dễ tìm. Khi đã chọn phải thấy tên, size từng món và ưu đãi đang áp dụng kể cả khi thu gọn.
- **Thu tiền** dùng “Phải thu”, “Khách đưa”, “Trả lại khách”. Khi chuyển khoản dùng “Đã nhận”, hiển thị QR cũng như số tiền. Không tự coi việc mở QR là thanh toán thành công. Khi thiếu tiền, ghi rõ người nợ và số còn thiếu trước khi xác nhận. Giao phiếu giữ luôn hiện mã phiếu và khách, tách khỏi giỏ bán lẻ.
- **Khi có lỗi** giữ dữ liệu đã nhập, đưa lỗi sát ô sai. Phân biệt “Chưa gửi được” với “Chưa xác nhận được kết quả”. Khóa gửi lặp. Khi chưa rõ giao dịch đã ghi hay chưa, đối chiếu hóa đơn hoặc thử lại cùng mã và cùng nội dung trước khi cho tạo giao dịch mới.

### Tổng quan và điều hướng

- Thanh đầu giữ tên trang, chi nhánh đang thao tác và tài khoản. Bộ lọc báo cáo ghi rõ khi đang xem toàn hệ thống. Trạng thái mạng dùng lại thông báo hiện có. Lỗi và đổi mật khẩu vẫn dễ thấy.
- Trên điện thoại đưa **Việc cần xử lý** lên trước biểu đồ và danh sách dài. Khi có quyền báo cáo, ưu tiên doanh thu kỳ đã chọn và nợ quá hạn hiện tại, ghi rõ mốc thời gian. Người không có quyền báo cáo thấy các thao tác được phép.
- Ví dụ “2 đơn may quá hẹn” mở đúng hai đơn chưa giao trên bộ dữ liệu QA cố định. “Hết tồn” và “Đã giữ hết” phải phân biệt nếu nguồn dữ liệu đủ. Nếu dữ liệu đã đổi, dùng kết quả mới nhất và hiển thị thời điểm tải.
- Chọn trang bằng mã ổn định khi thay tên nhãn. Dùng lại danh sách trang theo [quyền](../../app/lib/core/auth/permissions.dart). Không dựa vào nhãn hiển thị để cấp quyền hay chọn chi nhánh.

| Vai trò | Ba mục ưu tiên trên điện thoại, sau đó là Menu |
|---|---|
| Chủ hệ thống | Tổng quan · Báo cáo · Kho hàng |
| Quản lý cửa hàng | Tổng quan · Bán hàng · Kho hàng |
| Thu ngân | Bán hàng · Hóa đơn · Giữ hàng |
| Kho | Kho hàng · Chuyển kho · Giữ hàng |
| Kế toán | Công nợ · Báo cáo · Lương |

Đây là thứ tự đề xuất. Khi quyền thay đổi, bỏ mục không còn hợp lệ, xóa dữ liệu nhạy cảm khỏi màn hình và chọn trang hợp lệ. API tiếp tục kiểm quyền mỗi yêu cầu.

### Quy chuẩn dùng chung

- Giữ [AppColors, Gap, Noto Sans](../../app/lib/core/ui/app_theme.dart) và [các thành phần có sẵn](../../app/lib/core/ui/widgets.dart). Nền xám nhạt, mặt nội dung trắng, xanh dương cho hành động chính. Màu cảnh báo đi cùng chữ. Giảm thẻ lồng nhau và lời hướng dẫn lặp lại.
- Chữ nội dung 15–16 px, tiêu đề 20–24 px, số tiền chính 22–24 px. Căn phải cột tiền, ví dụ **150.000 đ**. Ngày theo **dd/MM/yyyy**. Dùng khoảng cách 8, 16, 24 px và vùng chạm tối thiểu 44 × 44 px, nút thu tiền cao ít nhất 52 px.
- Dùng chiều rộng thực của khung nội dung qua `LayoutBuilder`. Khung hẹp dùng danh sách một cột, khung vừa dùng bảng gọn hoặc thẻ, khung đủ rộng mới chia hai cột. Kiểm tra ở sát các ngưỡng 700, 900, 1100 px và sau khi trừ menu 264 px.
- Bảng rộng ưu tiên tên, size/màu, số lượng, tiền, trạng thái. Trên điện thoại giữ thông tin quyết định ở dòng đầu, thông tin phụ mở khi cần. Ô tìm có nhãn rõ, bộ lọc đang dùng có thể bỏ từng mục. Khi quay lại danh sách, giữ bộ lọc nếu còn đúng quyền và cửa hàng.
- Thống nhất các trạng thái đang tải, trống, không tìm thấy, mất mạng, chạm giới hạn, lỗi nhập và đã lưu. Nút có nhãn tiếng Việt, trạng thái bàn phím rõ, không giành con trỏ khi đang gõ tiền. Không bắt người dùng đoán tác dụng của biểu tượng.

## 3. Các đợt triển khai

| Đợt | Phạm vi và kết quả cần bàn giao | Điều kiện chuyển tiếp |
|---|---|---|
| 0 · Đo hiện trạng · LEVEL 2 | Dùng môi trường QA riêng. Chụp bản hiện tại, đếm thao tác cho bán nhanh, đổi size, tìm đơn may trễ và thu nợ. Ghi số yêu cầu mạng theo luồng. | Có dữ liệu và bước lặp lại để so trước/sau, có cả giỏ 1 và 20 dòng. |
| 1 · Bán đúng · LEVEL 3 | Xác minh hai rủi ro quét và báo giá. Kiểm tra giữ giỏ, lỗi mất phản hồi, gửi lặp. Tách thay đổi logic khỏi thay đổi bố cục. | Đạt các ca P0. Cùng một giao dịch chỉ có một hóa đơn, số thu và bút toán kho tương ứng. |
| 2 · Bán nhanh · LEVEL 2 | Sửa bố cục quầy, thanh tổng, trường tiền, bàn phím, QR, thông báo. Tận dụng thành phần dùng chung. | Một mã hợp lệ, khách lẻ trả đủ bằng tiền mặt, tối đa một lần bấm sau quét để gửi. Giỏ dài vẫn thấy tổng. Không tăng bước cho bán lẻ. |
| 3 · Điều hướng và Tổng quan · LEVEL 2/3 | Menu theo quyền, tiêu đề và chi nhánh, lối tắt, cảnh báo có bộ lọc. Kiểm tra phạm vi dữ liệu trước khi nối trang. | Mỗi cảnh báo mở đúng bộ lọc trong một lần chạm. Kiểm đủ 5 vai trò, 2 chi nhánh và chế độ tổng hợp. Không ghi nhầm chi nhánh. |
| 4 · Hàng hóa và sau bán · LEVEL 2/3 | Sản phẩm, kho, chuyển kho, hóa đơn, đổi size, giữ hàng, may riêng, công nợ. Đưa lý do, hạn hẹn, tiền cọc và số cần thu/hoàn lên đúng bước. | Đổi size liên kết hóa đơn gốc, hiện chênh lệch trước xác nhận. Nhập/nhận kho đúng biến thể. Thử tạo phiếu giữ và đơn may mới trên Web QA. |
| 5 · Quản lý và bàn giao · LEVEL 2/3 | Đồng bộ cách nhập liệu trên trường/lớp, combo, bảng giá, bảng size, phụ thu, nhân sự, lương, báo cáo, cài đặt. Kiểm tra bản Web phát hành cục bộ. | Thử ghi dữ liệu mẫu cho các biểu mẫu chưa được kiểm ở [đợt trước](web-operations-20261206.md), tải và mở Excel/PDF, so số liệu, kiểm quyền lương, lưu ảnh trước/sau và hướng dẫn ngắn. |

Mỗi đợt cập nhật tài liệu tiến độ, chạy phân tích và kiểm thử phần ảnh hưởng. Nếu phát hiện sai tiền, tồn hoặc phân quyền, ưu tiên xử lý trước khi mở rộng giao diện. Chỉ chạy bộ tích hợp rộng tại mốc liên quan. Sau khi Web đạt yêu cầu mới đưa những thành phần phù hợp sang Windows/Android, giữ các đường bán offline riêng.

## 4. Danh sách kiểm chứng

- [ ] Flutter widget test tại 320, 390, 768, 1024, 1280 và 1440 px, kiểm thêm cỡ chữ 130%, bàn phím ảo, tên trường dài và tiền nhiều chữ số. Không tràn, cắt số hoặc che nút chính.
- [ ] Quét liên tiếp A, A, B khi tìm kiếm chậm. Enter không tự thanh toán. Đổi số lượng, bỏ ưu đãi và xóa giỏ trong lúc chờ giá. Không dùng lại phản hồi cũ.
- [ ] Thu tiền mặt đủ/thừa/thiếu, chuyển khoản, combo khác size, đơn học sinh và bán cho trường. Phân biệt số nhận, nợ và tiền trả lại. Không làm tròn sai VND.
- [ ] Mô phỏng bấm đúp, mất mạng trước và sau khi gửi, 429, 5xx và hết phiên. So hóa đơn, thu tiền, sổ kho và nhật ký trên cơ sở dữ liệu QA. Không xác nhận bán Web offline.
- [ ] Kiểm cả giao diện và API với quyền thiếu, thu hồi phiên và chi nhánh khác. Cảnh báo quá hạn dùng giờ Việt Nam. Không tự đổi chi nhánh ghi theo bộ lọc báo cáo.
- [ ] Kiểm bản Flutter Web release trên trình duyệt bằng tài khoản QA, phân biệt mô phỏng kích thước với Safari trên thiết bị thật. Đo lại số thao tác và yêu cầu mạng, không tăng tần suất gọi nền. Ghi riêng phần chưa có thiết bị kiểm.

**Giới hạn**. Tái sử dụng Flutter, Workers và D1 Free. Không thêm dịch vụ trả phí, R2, Firebase, thay đổi production hoặc tự triển khai. Không ghi trực tiếp số tồn hay sửa hóa đơn đã phát hành. Mọi thay đổi hợp đồng API cần có kiểm thử riêng. Không mở rộng sang lưu giỏ nhạy cảm lâu dài trên trình duyệt trong kế hoạch này.
