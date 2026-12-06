# Web xuất Excel/PDF qua browser — 22/11/2026

LEVEL 2, tiếp tục nhiệm vụ Web được duyệt. Tái sử dụng bản build QA và database local riêng từ web-qa-20261122.md. Không sửa module đang hoạt động, không tạo tài khoản/cloud resource thật, không dùng R2 hoặc dịch vụ trả phí.

## Đã kiểm chứng

- Browser CUA/Playwright ở 390×844: đăng nhập owner QA, chọn Tồn kho hiện tại, tải Excel và PDF từ nút đang hiển thị. Đây là file download thật, không phải chỉ gọi callback mock.
- Excel tồn kho mở được bằng openpyxl read-only; 2 hàng/8 cột (1 header + 1 dòng QA), đúng tên Áo sơ mi kiểm thử Web, size M/màu Trắng; các ô số là numeric integers; tiền dùng #,##0 với đơn vị VND, không số lẻ. Có freeze A2, autofilter A1:H2 và header xanh/chữ đậm. Không có ô công thức.
- PDF tồn kho 1 trang, tiếng Việt/đơn vị VND đúng. Đã render Poppler và xem ảnh: tiêu đề, tên báo cáo, 8 cột, dòng dữ liệu và số trang rõ, không thấy chồng/cắt chữ hoặc ô đen. Trích text pypdf bỏ khoảng trắng giữa từ nhưng glyph/dấu đúng; đối chiếu text sau chuẩn hóa whitespace cùng kiểm tra ảnh, không coi đây là lỗi render của app.
- Browser chuyển sang Doanh thu theo ngày không có dữ liệu, vẫn tải được cả Excel/PDF. Excel chỉ có header; PDF có tiêu đề/header bảng/số trang, không tạo dòng sản phẩm giả. Đã render và xem PDF rỗng.
- API POST /reports/export không token trả 401. SQL QA xác nhận 4 REPORT_EXPORT_REQUEST tương ứng 4 file và 0 stock_movements. Audit chỉ xác nhận yêu cầu xuất, không dùng riêng audit để khẳng định file đã lưu; có download event/file/kiểm tra file riêng.
- Logout QA, console error cuối rỗng, reset viewport và đóng tab. Cổng localhost 8793 được kiểm tra sau khi dừng server.

Lần click semantic đầu khi nút dưới vùng cuộn không tới được nút; đã chụp màn hình, cuộn tới vùng thực sự hiển thị và dùng thao tác tại đó. Không ghi đây là lỗi ứng dụng. Không sửa code để né giới hạn công cụ.

## Test và công cụ thực dùng

6 test Flutter ở 3 file xlsx_test.dart, report_export_test.dart, cloud_reports_test.dart đạt (artifacts/web-exports-20261122-tests.log). Bao gồm chuỗi bắt đầu = không thành công thức, số lớn >15 chữ số giữ nguyên dạng text, từ chối tiền có số lẻ, báo cáo mẫu bán hàng thật từ LocalService và callback xuất online. Đây là lượt test scoped, không báo toàn suite đã chạy lại.

CUA MCP/Playwright dùng cho browser. Skills PDF/bảng tính dùng để kiểm file; workspace-dependencies loader cung cấp Python/Poppler, pypdf/openpyxl chỉ đọc; không author lại file bằng thư viện khác. Không có agent mới vì các bước kiểm browser/file phụ thuộc nhau, không có phần độc lập đáng chia.

Bộ kiểm artifact ban đầu cần điều chỉnh chuẩn hóa whitespace pypdf và chạy Python UTF-8 cho ký hiệu ₫; không thay đổi ứng dụng vì lỗi harness. Không cần cài PyMuPDF: đã có Poppler. Không chạy format/analyze/build lại vì lượt này không sửa Dart/TypeScript.

## Tệp và trạng thái

Bằng chứng ở artifacts, bị Git ignore:

- web-exports-20261122-stock.xlsx và web-exports-20261122-stock.pdf: tải trực tiếp từ Web với 1 dòng tồn QA.
- web-exports-20261122-empty.xlsx và web-exports-20261122-empty.pdf: báo cáo rỗng.
- web-exports-20261122-stock.png, web-exports-20261122-empty.png: PDF render đã xem.
- web-exports-20261122-browser.jpg: màn Web mobile sau tải file.
- web-exports-20261122-verification.json, web-exports-20261122-empty-verification.json, web-exports-20261122-audit.json: đối soát.

Chỉ cập nhật README, docs/phases/progress.md và báo cáo này; giữ nguyên các thay đổi UI/test/AGENTS chưa commit từ lượt trước. Không commit, push hoặc deploy. Không thay database thật, không xóa ciphertext backup hoặc khóa của chủ.

## Giới hạn và bước tiếp theo

Chưa mở file trong Microsoft Excel desktop hoặc thử Safari/iPhone/PWA thật; không suy kiểm Chromium thành Safari đã đạt. Dữ liệu browser ở lượt này chỉ một dòng tồn/giá trị 0 và một báo cáo rỗng; số tiền lớn/thu nhập dương kiểm bằng test scoped, chưa nghiệm thu dữ liệu nhiều trang qua browser. Chưa phát hiện lỗi mới trong phạm vi đã thử.

Ưu tiên tiếp theo: mở rộng QA Web cho bảng nhiều dòng/phân trang và tìm kiếm; Safari/PWA cần môi trường phù hợp. Đề xuất: không thêm tính năng mới.