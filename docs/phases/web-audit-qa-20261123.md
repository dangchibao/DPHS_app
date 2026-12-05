# Web QA — nhật ký và thu hồi phiên, 23/11/2026

LEVEL 2, tiếp tục Web với D1/thiết bị QA local riêng. Không thêm tính năng, không schema/production/cloud/emulator/phí hoặc commit/push/deploy.

## Sửa lỗi bộ lọc và cursor

CloudAuditPage từng dùng cursor của bộ lọc trước khi người dùng sửa đối tượng/cửa hàng/ngày rồi bấm Trang tiếp. Test mới tái hiện đổi entity kỳ vọng không có cursor nhưng nhận cursor cũ. Nay chụp đủ 8 bộ lọc trước request, mã hóa URI làm khóa context, chỉ gửi cursor khi context khớp lần tải thành công trước; lưu context sau response thành công. Test cùng bộ lọc vẫn giữ cursor và trang rỗng vẫn chuyển tiếp.

File: `app/lib/features/audit/cloud_audit_page.dart`, `app/test/cloud_audit_test.dart`. Agent review read-only không thấy vấn đề mới do diff.

## Bằng chứng đã chạy

- 7 test Flutter scoped cloud_audit_test.dart/web_session_test.dart đạt, gồm regression red→green. Format/analyze hai file sạch. Log `artifacts/web-audit-20261123-tests.log`, red `web-audit-pagination-before.log`.
- 12 test API ở audit_reader/audit_redaction/auth_scope/auth_protocol/web_auth đạt qua agent độc lập. Bao phủ scope/issued role, keyset cùng thời gian, giới hạn 201 đọc/200 quét/50 trả, redaction và xác thực/thu hồi/TTL. Không chạy lại toàn repo.
- Web release QA build đạt 92,6s (`web-audit-20261123-build.log`), bỏ Wasm dry-run trong lệnh này để kiểm JS release hiện dùng. Không coi đây là nghiệm thu Wasm. API_URL localhost, không dùng output để phát hành.
- HTTP local đọc **57 dòng qua [50,7]**, không trùng UUID; filter entity admin trả 37 dòng đúng đối tượng, filter không khớp trả rỗng. Không token trả 401, thu ngân trả 403, token owner sau logout gọi /auth/me trả 401. Số dòng là snapshot trước các login QA tiếp theo, không phải tổng cố định.
- Browser 390×844: nhập entity admin khi trang đầu chưa lọc còn Trang tiếp, bấm Trang tiếp rồi cuộn lên xác nhận vẫn có dòng đầu Khởi tạo hệ thống (22/11), không bỏ qua theo cursor cũ. Kết quả chỉ admin, nút tiếp cuối vô hiệu hóa; mở được lý do/JSON của dòng khởi tạo. Ảnh `web-audit-20261123-filter.jpg`; console error trước diễn tập thu hồi rỗng.
- Thu hồi phiên của đúng device-web-qa/store-cn01 bằng SQL fixture local; Kiểm tra phiên nhận 401, đóng nội dung nhật ký và trở về đăng nhập với thông báo phiên hết hạn/bị thu hồi. Ảnh `web-audit-20261123-revoked.jpg`. Đã reset viewport/đóng tab/dừng server.
- Query cuối join devices.kind='web' với sessions.kind='interactive': cả device-web-qa và device-web-pagination-api có **0 phiên interactive chưa thu hồi**; foreign_key_check rỗng. Không thu hồi phiên thiết bị thật hoặc native.

## Đính chính harness phiên

Các query ở QA tài chính/lương trước dùng sessions.kind='web', luôn đếm 0 vì phiên trình duyệt được lưu kind='interactive', còn web là loại thiết bị. Đây là lỗi kiểm chứng, không phải lỗi xác thực ứng dụng. Đã sửa hai báo cáo cũ và progress để không giữ kết luận chưa được chứng minh. Lần diễn tập đầu với kind sai không thu hồi được; query đúng phát hiện 3 phiên QA interactive còn mở trên device-web-qa, đã thu hồi chúng và xác minh 0 cùng phản ứng 401 thực trên browser. Không suy số phiên QA thành trạng thái phiên production.

## Công cụ, giới hạn, tiếp theo

Dùng Flutter/Dart CLI, Wrangler local, Node HTTP, CUA/Playwright và agent API/review độc lập. Quy trình Ponytail/widget-test/static-analysis tiếp tục áp dụng. Artifact HTTP: `audit-api-qa.mjs`, `web-audit-20261123-api.json`. Không thêm seed audit giả hoặc sửa/xóa dòng audit append-only.

Thu hồi được diễn tập trực tiếp; hết hạn theo thời gian/mất mạng/đổi role được scoped test kiểm, không báo tất cả đã thử riêng trên browser lần này. Chưa Safari/iPhone hoặc scale vượt 200 dòng trên HTTP fixture thực (unit API có 230 dòng). Danh sách giữ vị trí cuộn khi kết quả đổi; đã cuộn về đầu để đối soát, không chứng nhận tự trở về đầu.

Ưu tiên tiếp theo: tổng hợp nghiệm thu Web và đối chiếu backlog hiện hành để chọn khoảng trống cần hoàn thiện, thay vì thêm tính năng. Free/backup giữ theo docs/operations/free-operation.md: hạn mức dung lượng/requests; Windows cần bật/đăng nhập/mạng/Cloudflare hợp lệ; bản sao ngoài máy chưa xác minh.

## Đề xuất

Không có tính năng mới.
