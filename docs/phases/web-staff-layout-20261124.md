# Bố cục nhân viên responsive — 24/11/2026

LEVEL 1, sửa phần tiêu đề bị ép thành bốn dòng cạnh nút thao tác ở Web 390px (ảnh trước: artifacts/web-payroll-20261123-staff.jpg). Không thay chức năng/phân quyền/API hoặc dữ liệu nhân viên.

Trong app/lib/features/employees/employees_page.dart, đổi Row/Expanded của header thành Wrap với khoảng cách phù hợp. Tiêu đề và các nút tự xuống hàng theo không gian, không thêm breakpoint hoặc component mới. Shared widget cũng dùng ở native nhưng chỉ nghiệm thu Web trong lượt này.

## Kiểm chứng

- Dart format/analyze file sửa sạch.
- Web release QA build đạt 82,7s, log artifacts/web-staff-layout-20261124-build.log. Output API_URL localhost, không đóng gói/phát hành.
- Browser in-app local QA: 390×844 tiêu đề một dòng và nút hàng riêng; 320×740 tiêu đề hai dòng rõ/nút không chồng; 1280×720 tiêu đề và các nút cùng hàng. Danh sách/tên/vai trò/trạng thái vẫn hiển thị đúng. Không thấy tràn hoặc cắt header ở ba kích thước đã xem.
- Ảnh artifacts/web-staff-layout-20261124-390.jpg, -320.jpg, -desktop.jpg. Console errors rỗng; logout/reset viewport/đóng tab; query đúng loại phiên Web QA còn 0, dừng server.
- Không thêm test chỉ lặp bố cục hoặc chạy lại toàn suite cho thay đổi giao diện nhỏ; đã kiểm bản build thực ở ba kích thước. Không chạy nghiệp vụ tạo/sửa/cấp quyền nhân viên trong lượt này.

Dùng skill Flutter responsive, quy trình Ponytail, Flutter/Dart CLI, CUA/Playwright và Wrangler local. Không cần agent cho thay đổi nhỏ cùng file. Không commit/push/deploy, emulator hoặc dịch vụ trả phí.

## Phần còn lại

Chưa Safari hoặc native trên thiết bị thật. Đọc inventory Windows chưa thấy volume Removable; đã hỏi người dùng cắm USB/ổ ngoài và cho biết đích cho bản sao độc lập, chưa có câu trả lời hoặc sao chép khóa/backup ra ngoài máy. Không suy thêm một bản sao trên cùng máy là backup độc lập. Điều kiện máy bật/đăng nhập/mạng và ngân sách/hạn mức Free giữ theo docs/operations/free-operation.md.

Đã cập nhật README, backlog/progress. Đề xuất: không có tính năng mới.
