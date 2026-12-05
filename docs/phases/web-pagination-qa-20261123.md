# Web QA — phân trang và tìm kiếm, 22–23/11/2026

Phạm vi LEVEL 2: hoàn tất kiểm thử danh mục Web hiện có. Không thêm tính năng, không đổi schema/API nghiệp vụ, không commit/push/deploy. Dùng Flutter CLI, Wrangler local, trình duyệt in-app qua CUA và một agent kiểm thử API độc lập.

## Hai lỗi đã sửa

- Đổi từ khóa rồi bấm “Trang tiếp” từng gửi cursor của bộ lọc cũ, có thể bỏ qua sản phẩm khớp ở đầu danh sách. Màn hình nay chụp bộ lọc trước request, chỉ tiếp tục cursor khi bộ lọc khớp lần tải thành công trước. Có test cả lúc sửa từ khóa trong khi request đầu đang chờ.
- Cuộn cuối trang rồi chuyển tiếp từng giữ vị trí cuộn, mở danh sách mới ở các sản phẩm 92–100. Key của ListView theo bộ lọc đã tải/cursor tạo lại trạng thái cuộn khi đổi trang thành công. Test tái hiện thất bại trước sửa và đạt sau sửa.

File sản phẩm: `app/lib/features/web/web_catalog_page.dart`. Test hồi quy: `app/test/web_catalog_test.dart`. Agent chỉ bổ sung `api/test/web_catalog.test.ts`, không sửa cùng vùng Flutter.

## Kiểm chứng đã chạy

- 14 test Flutter thuộc `web_catalog_test.dart`, `web_identity_test.dart`, `web_session_test.dart` đạt. Log: `artifacts/web-pagination-tests-final.log`.
- Dart format và analyze hai file Flutter liên quan đạt, không có issue.
- 5 test API trong `web_catalog.test.ts` đạt; bao phủ hơn 200 biến thể, trang rỗng còn cursor, tìm kiếm chữ hoa/dấu tiếng Việt, hàng ngừng bán và tồn/ngưỡng riêng cửa hàng. Prettier file test đạt. Agent review bản sửa cuộn không thấy vấn đề mới.
- Web release build cuối đạt trong 95,3 giây: `artifacts/web-pagination-build-final.log`. Output dùng `API_URL=http://127.0.0.1:8793` chỉ dành QA, không dùng để phát hành.
- HTTP thật với Workers/D1 local: 251 biến thể qua 6 trang `[50,50,50,50,50,1]`, không mất/trùng UUID; tìm SKU/mã vạch ở sau 200 bản ghi vẫn lấy được sau trang rỗng. Kết quả: `artifacts/web-pagination-api-qa.json`.
- Browser bản release ở 390×844: cuộn đến sản phẩm 50 → Trang tiếp thấy sản phẩm 51 ở đầu; tiếp tục thấy đầu trang 101/151/201; trang cuối có WEB-QA-001 và nút Trang tiếp bị vô hiệu hóa. Đổi “ĐÍCH” thành “PAGE-QA-001” rồi bấm Trang tiếp vẫn thấy kết quả đầu, không dùng cursor cũ. Console error trả danh sách rỗng.
- Ảnh thật: `artifacts/web-pagination-scroll-fixed.jpg`, `artifacts/web-pagination-filter-fixed.jpg`. Đã đăng xuất, đóng tab và dừng server QA.

Database/thiết bị QA riêng trên máy; 250 biến thể tổng hợp được thêm vào fixture cũ thành 251, không tác động dữ liệu thật/cloud. Các log và fixture nằm trong artifacts bị Git bỏ qua. Không dùng emulator, R2 hoặc dịch vụ trả phí.

## Giới hạn và ưu tiên tiếp theo

Chỉ chạy test phần ảnh hưởng; không coi là một lượt toàn bộ CI/native. Bản sửa còn local, staging chưa có thay đổi này. Chưa nghiệm thu Safari/iPhone, Excel desktop hoặc export báo cáo nhiều trang; ưu tiên tiếp theo là export nhiều trang trên Web. Giới hạn Free và điều kiện backup Windows giữ theo `docs/operations/free-operation.md`: máy cần bật/đăng nhập/mạng; bản sao độc lập ngoài máy chưa được xác minh.

## Đề xuất

Không có tính năng mới trong lượt này.
