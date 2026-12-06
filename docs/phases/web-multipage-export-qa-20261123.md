# Web QA — xuất báo cáo nhiều trang, 23/11/2026

LEVEL 2, tiếp tục phần chưa nghiệm thu ở web-pagination-qa-20261123.md. Tái sử dụng Web release QA và D1 local riêng với 251 biến thể; không sửa code ứng dụng, không build/commit/push/deploy hoặc chạy emulator. Không dùng R2/cloud/dịch vụ trả phí.

## Kết quả thực tế

- Browser in-app CUA ở 390×844: đăng nhập owner fixture, chọn Tồn kho hiện tại, tải Excel/PDF bằng hai nút đang hiển thị. File nhận từ download event và được sao chép nguyên bản để kiểm tra.
- Excel: 252 hàng gồm header + 251 dòng, 8 cột; đúng toàn bộ tên sản phẩm theo thứ tự fixture, không mất/trùng dòng. Size M/màu Trắng/cửa hàng NT-CN01 đúng; bốn cột số là numeric integer, không công thức. Freeze A2, autofilter A1:H252, header đậm và định dạng VND đạt.
- PDF: 11 trang, số dòng mỗi trang `[22,25,25,25,25,25,25,25,25,25,4]`. Đối chiếu text chuẩn hóa whitespace xác nhận mỗi sản phẩm xuất hiện đúng một lần, tiêu đề 8 cột lặp ở mọi trang, số trang 1/11–11/11 đúng.
- Render Poppler và xem từng ảnh của cả 11 trang: tiếng Việt rõ, lề/bảng/số trang không thấy chồng hoặc cắt chữ. Trang cuối có bốn dòng cuối, không có trang trắng thừa.
- Web mặc định hiển thị 200 dòng để giới hạn bảng; xuất file vẫn đủ 251 dòng ngay trước khi bấm Xem thêm. Cuộn cuối bảng thấy “Xem thêm · 200/251 dòng”; bấm và cuộn tiếp thấy sản phẩm cuối Áo sơ mi kiểm thử Web, nút Xem thêm biến mất.
- D1 QA có 6 REPORT_EXPORT_REQUEST tổng cộng (4 lượt trước + 2 lượt mới) và 0 stock_movements. Không dùng audit đơn lẻ để suy rằng file đã tải; đã kiểm file thực riêng. Browser console errors rỗng, logout và đóng tab, dừng server QA.

## Công cụ và bằng chứng

CUA/Playwright cho UI/download; Wrangler Workers/D1 local; Python bundled với openpyxl/pypdf chỉ đọc, Poppler render và view_image xem 11 ảnh. Dùng quy trình Ponytail, PDF và bảng tính; không tạo agent mới vì các bước phụ thuộc cùng phiên/file.

Bằng chứng trong artifacts bị Git ignore:

- `web-multipage-20261123-stock.xlsx` và `web-multipage-20261123-stock.pdf`: file tải thật.
- `web-multipage-20261123-verification.json`, `verify-web-multipage.py`: đối soát 251 dòng, kiểu ô, header và số trang; script assertions chạy thành công.
- `web-multipage-20261123-page-01.png` đến `page-11.png`: ảnh render đã xem.
- `web-multipage-20261123-browser.jpg`, `web-multipage-20261123-last-row.jpg`: Web mobile trước/sau mở rộng bảng.

Thao tác typeText/fill qua proxy semantics ban đầu không đưa đúng giá trị vào Flutter, đăng nhập trả 401; nhập bằng pressSequentially thành công, API fixture riêng cũng xác nhận hợp lệ. Click semantic nút xuất làm thay vị trí cuộn và không phát download; đã xác nhận chưa có file, chụp lại/cuộn tới nút hiển thị rồi click tại vị trí thực. Đây là giới hạn thao tác công cụ trong lượt QA, chưa có bằng chứng lỗi logic ứng dụng; không sửa auth/UI để né công cụ.

Không chạy lại suite/lint/build vì không thay Dart/TypeScript. Kiểm chứng mới là browser/file thực và script đối soát; kết quả test scoped ở phase trước giữ nguyên, không tính thành test mới trong lượt này.

## Giới hạn và ưu tiên tiếp theo

Fixture tồn/giá trị kho bằng 0; chưa nghiệm thu export browser với tồn/giá trị dương hoặc tên cực dài. Chưa mở Microsoft Excel desktop, Safari/iPhone/PWA thật. Lượt này không chứng nhận toàn bộ hệ thống hoặc production. Ưu tiên Web tiếp theo: đối soát báo cáo tài chính có giao dịch/dữ liệu dương và bộ lọc cửa hàng trên fixture riêng.

Free/backup vẫn theo docs/operations/free-operation.md: có hạn mức dung lượng/requests, cần máy Windows bật/đăng nhập/có mạng và phiên Cloudflare hợp lệ; bản sao ngoài máy chưa được xác minh.

## Đề xuất

Không thêm tính năng mới.
