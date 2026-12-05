# Web QA — lương và quyền nhân viên, 23/11/2026

LEVEL 2. Tiếp tục Web trên database/thiết bị local QA riêng; không emulator, dữ liệu thật, cloud hoặc phí. Sửa một lỗi phân trang hiện có; không thêm tính năng.

## Lỗi và bản sửa

Lịch sử lương gửi cursor kỳ cũ nếu sửa tháng rồi bấm Lịch sử tiếp, có thể bỏ qua phiếu ở đầu kỳ mới. Hai regression cùng kỳ/đổi kỳ được thêm vào `app/test/web_payroll_test.dart`: trước sửa, đổi kỳ kỳ vọng không có cursor nhưng thực nhận `old-period-last-id`; sau sửa cả hai đạt.

`app/lib/features/web/web_payroll_page.dart` nay chụp nhân viên/tháng trước request, chỉ gửi cursor khi tiếp lịch sử cùng nhân viên và tháng đã tải thành công. Preview không mang cursor; chỉ response lịch sử thành công cập nhật context. Giữ các sửa VND từ lượt trước, không thay API/schema. Agent review read-only không thấy tác động phụ mới.

## Kiểm chứng

- 7 Flutter scoped test trong web_payroll_test.dart và web_session_test.dart đạt; format/analyze hai file liên quan sạch. Log `artifacts/web-payroll-20261123-tests.log`; bằng chứng red `web-payroll-pagination-before.log`.
- Agent chạy 4 API file web_payroll.test.ts, payroll_calculation.test.ts, payroll.test.ts, management.test.ts: **15/15 đạt**. Kiểm quyền owner/accountant, issued role, sync token, người ngoài cửa hàng; semantics theo công, net sales snapshot/credit, thưởng mức cao nhất, BigInt và đối soát.
- Web release QA build đạt **207,9 giây**, log `artifacts/web-payroll-20261123-build.log`. Output API_URL localhost, không dùng phát hành.
- HTTP thật: doanh số admin tại CN01 300.000đ, 3 đơn vị nửa công = 1,5 ngày; lương cơ bản 2.600.000đ/26 ngày → 150.000đ, hoa hồng 2% → 6.000đ, thưởng ngưỡng 200.000đ → 5.000đ, tổng **161.000đ**. Kỳ tháng 11 chưa hoàn tất (`period_complete=false`).
- HTTP lịch sử 21 bản ghi tháng 11 qua `[20,1]`, không trùng; tháng 10 một bản ghi tổng 100.000đ. Kỳ sai trả 400; người không thuộc cửa hàng trả 403. Thu ngân QA nhận **403 tại cả /web/payroll, /payroll/preview và /staff**, không chỉ ẩn giao diện.
- Browser in-app 390×844 trên build mới: dự tính hiện rõ nhãn chưa phải phiếu lương và các thành phần 150.000/6.000/5.000/161.000đ; lịch sử đầu có 20 phiếu hủy, Trang tiếp tới phiếu cuối đã chốt, không còn nút tiếp. Đổi ô kỳ và Xem kỳ lương tháng 10 hiển thị đúng 100.000đ. Danh sách nhân viên hiển thị admin/thu ngân, vai trò và trạng thái đúng. Không thao tác cấp quyền/chốt/hủy thật.
- Console error rỗng, logout/đóng tab/dừng server; foreign_key_check rỗng. Đính chính khi QA audit: query phiên kind='web' không chứng minh số phiên hoạt động vì loại thực tế là interactive. Xem web-audit-qa-20261123.md cho cleanup/đếm đúng sau đó.

Browser đổi kỳ qua nút Xem kỳ lương được kiểm trực tiếp; regression **đổi kỳ rồi Lịch sử tiếp** được chứng minh bằng widget test red→green, không ghi là đã nghiệm thu riêng chuỗi đó trong browser. Proxy nhập liệu của Flutter có lúc chỉ đổi giá trị accessibility; đã xác nhận ảnh thực rồi dùng input chỉnh sửa của Flutter để đổi kỳ thành công.

## Fixture và tệp

Seed lương/chấm công/lịch sử bằng SQL trên QA là setup để kiểm đọc/tính lương, không phải luồng chốt kỳ native/sync. Có 21 lịch sử tổng hợp tháng 11 (20 hủy, 1 mẫu chốt) và một mẫu tháng 10; các trạng thái này là fixture, không chứng nhận chốt kỳ đang mở là hợp lệ. Dự tính thật vẫn báo kỳ chưa hoàn tất.

Artifacts bị Git ignore: `prepare-payroll-qa.mjs`, `payroll-api-qa.mjs`, `web-payroll-20261123-api.json`; ảnh `web-payroll-20261123-preview.jpg`, `-history.jpg`, `-october.jpg`, `-staff.jpg`. Dùng Flutter/Dart CLI, Wrangler local, Node HTTP, CUA/Playwright và agent độc lập. Áp dụng Ponytail/widget-test/static-analysis; không cài thêm dịch vụ.

Chỉ đổi hai file Flutter trên và README/progress/báo cáo này trong lượt; các thay đổi chưa commit từ phase trước giữ nguyên. Không commit/push/deploy.

## Giới hạn và ưu tiên tiếp theo

Chưa nghiệm thu browser kế toán/manager, thay đổi quyền hoặc chốt/hủy/in phiếu native ở lượt này; những logic đó chỉ được scoped API test đã nêu. Chưa Safari/iPhone/Excel desktop, không báo toàn bộ CI đã chạy lại. Ưu tiên Web tiếp: nhật ký thao tác/phân trang và xử lý hết phiên với dữ liệu QA.

Free/backup giữ theo docs/operations/free-operation.md: giới hạn dung lượng/requests, cần Windows bật/đăng nhập/có mạng/phiên Cloudflare hợp lệ; bản sao độc lập ngoài máy chưa xác minh.

## Đề xuất

Không có tính năng mới.
