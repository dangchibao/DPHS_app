# Rà soát tĩnh và cải thiện UI/UX native — 05/12/2026

Phạm vi: sửa giao diện/luồng thao tác và một bug backup. Không đổi schema, API, đồng bộ hoặc quy tắc kho/chứng từ.

**Kiểm chứng cuối:** `flutter analyze` sạch; toàn bộ **252/252** Flutter test đạt; build release Web và Windows đạt. Chưa mở GUI thật/trình duyệt, chưa đóng gói hay deploy. Trong lượt có một lần PowerShell đọc sai bảng mã làm hỏng tiếng Việt `transfers_page.dart`; đã khôi phục và đối chiếu diff git trước khi test.

## Đã sửa/bổ sung

- Khung chính: menu 22 mục lộn xộn (Đăng xuất nằm giữa) thay bằng ngăn kéo “Chức năng” chia 5 nhóm có biểu tượng, chỉ hiện mục đúng quyền; xác nhận trước khi đăng xuất. Điều hướng chính ánh xạ theo danh sách mục thật, không còn phụ thuộc vị trí (trước đây vai trò có quyền nhân viên mà không có quyền bán sẽ mở nhầm trang).
- Nhắc đổi mật khẩu khi tài khoản còn `mustChangePassword`; dialog đổi mật khẩu có nhập lại, hiện mật khẩu, giữ form khi lỗi.
- Kho: dialog nhập/điều chỉnh chọn rõ “Nhập hàng” (`receipt`, chỉ số dương) hoặc “Điều chỉnh”, xem trước tồn sau khi ghi, kiểm số trước khi gửi (trước đây `int.parse` lỗi thô), giữ form khi lỗi. Lọc “Chỉ hàng sắp hết”, trạng thái tồn có màu/biểu tượng. Tìm kiếm bỏ kết quả cũ khi gõ nhanh.
- Ngừng bán biến thể: giải thích hệ quả, lý do bắt buộc.
- POS: nhập số lượng trực tiếp, nút xóa giỏ có xác nhận, chặn thanh toán khi giảm giá lớn hơn tiền hàng, giờ đơn tạm định dạng dd/MM/yyyy HH:mm.
- Hóa đơn: tìm theo mã (lọc SQL `instr`, vẫn giới hạn 300), ngày giờ dễ đọc.
- Công nợ: tìm theo tên/SĐT/mã, tổng còn nợ, ghi chú vì sao không thu được ở máy khác, ngày dễ đọc.
- Thông báo lỗi: `friendlyError` bỏ tiền tố “Bad state:/Invalid argument(s):”, lỗi định dạng số thành câu tiếng Việt; áp dụng cho các màn native/Web.
- Theme: AppBar/Card/SnackBar/OutlinedButton thống nhất.

- Web portal: menu nhóm (Kinh doanh/Nhân sự/Hệ thống/Tài khoản) có biểu tượng, hiện vai trò; màn ≥1000px có menu cố định bên trái, hẹp hơn dùng ngăn kéo. Tiêu đề AppBar là tên trang đang mở. Trang chọn giữ theo tên, không theo vị trí. Đăng xuất có xác nhận. Banner nhắc đổi mật khẩu (có nút ẩn) khi `must_change_password`.

- Đổi trả/hủy hóa đơn: dialog xác nhận nêu tiền hoàn/thu và cảnh báo phiếu không sửa được; nút Hủy hóa đơn màu cảnh báo; chặn đóng dialog khi đang lưu; báo kiểm số lượng vượt mức; sau khi tạo phiếu chuyển sang danh sách phiếu, có nút Xem PDF; ngày giờ dễ đọc. `test/return_ui_test.dart` đã cập nhật bước xác nhận (chưa chạy).
- Giữ hàng: lọc mặc định “Chỉ phiếu đang giữ” (có số đếm), trạng thái có màu, hạn giữ dd/MM/yyyy HH:mm, giải thích hệ quả trước khi giải phóng, báo thành công, thông báo khi danh sách trống, ghi rõ phiếu lập ở máy khác chỉ xử lý tại máy đó.
- Chuyển kho: nhận hàng có bước xác nhận liệt kê món lệch (số nhận chỉ ghi một lần), kiểm tra số/lý do trước khi gửi, chặn đóng dialog khi đang lưu; `test/transfers_ui_test.dart` cập nhật bước “Chốt nhận hàng” (chưa chạy).
- May riêng: hẹn trả dd/MM/yyyy, đánh dấu “Quá hẹn” màu cảnh báo khi chưa giao; dialog chuyển trạng thái nói rõ không quay lại được và nhắc khoản còn nợ khi giao.
- **Sửa bug dữ liệu backup**: `_pack` trong `core/backup/backup_native.dart` chưa `await encoder.close()` (archive 4.x trả Future) nên ZIP có thể chưa ghi xong khi đổi tên/mã hóa; lộ ra qua `backup_test` lỗi khóa file khi chạy song song. Toàn bộ test lần đầu 249 đạt/1 lỗi đó; chạy riêng backup_test 5/5 đạt; sau sửa chưa chạy lại toàn bộ.
- `flutter analyze` sạch (trước khi sửa returns/backup). Test mới chưa chạy: `test/web_menu_test.dart`.

## Rà ảnh giao diện (widget test, dữ liệu mẫu)

- Công cụ: `app/test/screenshots_test.dart`, chỉ chạy với `--dart-define=SCREENSHOTS=true`, ảnh ở `app/build/screenshots/` (không vào Git). Chạy từng test bằng `--plain-name` (chạy liền nhiều test native trong một tiến trình có thể treo lúc dọn dẹp).
- Đã chụp: POS/kho/dialog kho/ngăn kéo/báo cáo native 1280px, POS và ngăn kéo 390px, Web đăng nhập/menu chủ 1280px, menu kế toán 390px, xác nhận đăng xuất.
- Sửa sau khi xem ảnh: ký tự "→" không có trong font NotoSans đóng gói (hiện ô vuông) nên đổi sang chữ ở dialog kho ("Tồn hiện tại X, sau khi ghi: Y"), may riêng ("Sang: …"), nhật ký cloud, lưu trữ nhật ký, phiếu lương Web. Ô "Từ ngày/Đến ngày" ở báo cáo trên máy và báo cáo online có nút lịch (`core/date_field.dart`), giá trị vẫn là năm-tháng-ngày nên không đổi kiểm tra định dạng.
- Kiểm chứng: `flutter analyze` sạch, toàn bộ **252/252** test đạt (4 test chụp ảnh bỏ qua mặc định).
- Lượt tiếp: banner nhắc đổi mật khẩu rút gọn (Web 390px còn 2 dòng), ô "Năm học" bỏ nhãn dài bị cắt, gợi ý "Trống = tất cả". Ngày giờ ISO thô còn sót ở sao lưu (kèm trạng thái "Thành công"), lưu trữ nhật ký, bàn giao nhân sự, chứng từ trường, phiếu lương PDF/Web đổi sang dd/MM/yyyy HH:mm giờ VN. Rà màn trường/chấm công/size/giá/thiết bị: thao tác không hoàn tác đều đã có bước xác nhận hoặc form lý do (thu hồi máy ghi rõ "vĩnh viễn"). analyze sạch, 252/252 test đạt.

## Quyết định của chủ

- 05/12: chỉ **nhắc** đổi mật khẩu lần đầu, không chặn dùng app (native và Web).

- 05/12: chủ giao tự quyết phần còn lại. Hóa đơn thêm lọc **một ngày** (giờ VN, so khoảng ISO UTC trên `issued_at`) kết hợp tìm mã, vẫn giới hạn 300; đủ để tra hóa đơn cũ khi đổi trả mà không cần phân trang. Công nợ chỉ liệt kê khoản còn nợ và đã có lọc quá hạn/tìm kiếm, nên không thêm lọc ngày.

## Cần kiểm thử ở lượt sau

`flutter analyze`; test `pos_ui_test`, `combo_pos_ui_test`, `commercial_pos_ui_test`, `school_pos_ui_test`, `reports_ui_test`, `local_core_test`, các test Web (thông báo lỗi đổi văn bản). Kiểm GUI: ngăn kéo theo từng vai trò (chủ/quản lý/thu ngân/kho/kế toán), màn hẹp <1000px, dialog kho nhập/điều chỉnh âm, POS nhập số lượng/xóa giỏ/giảm giá vượt, tìm hóa đơn/công nợ, đăng xuất có xác nhận, banner đổi mật khẩu bootstrap. Lọc ngày hóa đơn quanh nửa đêm giờ VN (hóa đơn 23:59 và 00:01). Web: menu theo từng vai trò ở 390px/1280px, chuyển trang, banner đổi mật khẩu, xác nhận đăng xuất; các test browser QA cũ nếu có bấm menu theo vị trí.
