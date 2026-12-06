# Đăng nhập/quyền Web qua launcher thật — 24/11/2026

LEVEL 3: kiểm xác thực/phân quyền trên bản sao QA của lượt launcher trước. Không sửa logic sản phẩm hoặc provision tài khoản thật. Tái sử dụng Flutter Web và Workers local qua `dev.ps1 -Target web-server`, chỉ loopback; không cloud/emulator.

## Phạm vi và fixture

Bản sao `artifacts/launcher-web-b71dc8b271af496b80cb32bb3c1b5aea` có D1 riêng. Seed cửa hàng QA, tài khoản qa_owner/qa_cashier và hai thiết bị web riêng (browser/controller). Credential dùng PBKDF2-SHA256/600000 và hash lớp ngoài đúng giao thức hiện có. Mật khẩu chỉ là fixture local, không đưa vào mã ứng dụng; token chỉ ở bộ nhớ của script/browser, không log. `must_change_password=0` là fixture chuẩn bị trước để kiểm login, không phải kiểm bootstrap/đổi mật khẩu/duyệt thiết bị.

Không claim thiết bị/trình duyệt chủ, không dùng dữ liệu thật. Các insert fixture không được tính là nghiệp vụ đăng ký/duyệt máy đã nghiệm thu qua giao diện.

## Kết quả thực

- **17 HTTP assertions đạt:** chưa đăng nhập `/auth/me` 401; hai tài khoản challenge/login/me đúng vai trò và device_kind web; chủ đọc management 200, thu ngân management/staff/lương 403; cả hai sync pull 403; logout 200 và token vừa đăng xuất nhận 401. Web login không trả sync token. Script `artifacts/launcher-auth-check.mjs`, proof `artifacts/launcher-auth-api-20261124.json`.
- **Browser IAB:** chủ vào dashboard rỗng đúng cửa hàng QA, menu có báo cáo/sản phẩm/lương/nhật ký/nhân viên/hạn mức/quản trị; đăng xuất về login. Sau đó thu ngân đăng nhập, menu chỉ có đổi mật khẩu, không có màn quản trị/lương/báo cáo; không nhập hay thay mật khẩu. Đăng xuất về login. Console error không có tại lúc kiểm.
- Ảnh: `artifacts/launcher-auth-owner-20261124.jpg`, `artifacts/launcher-auth-cashier-menu-20261124.jpg`.
- **Đối soát SQLite read-only:** hai thiết bị QA có **0 phiên interactive Web chưa thu hồi** (join devices.kind=web và sessions.kind=interactive); foreign_key_check sạch, quick_check ok, stock_movements=0. D1 state có hai file SQLite; chọn đúng file có bảng sessions và thiết bị fixture, không suy file đầu tiên là DB nghiệp vụ. Proof `artifacts/launcher-auth-final-20261124.json`.
- Đóng tab QA, terminal `q` exit 0; kiểm cổng 8080/8787 không còn listener. Log `artifacts/launcher-web-auth-20261124.log`.

## Thay đổi và giới hạn

Không phát hiện lỗi ứng dụng mới trong phạm vi này. Chỉ README, báo cáo phase, backlog/progress; scripts/fixtures/proof nằm trong artifacts đã ignore. Công cụ thực: Flutter CLI, npm/Wrangler/workerd, Node crypto/fetch, Python sqlite3 read-only, PowerShell, CUA IAB và Git. Không agent, cài dependency mới, chạy lại toàn suite/release build/commit/push/deploy hoặc bật phí.

Đây là local development QA, chưa là nghiệm thu production hoặc toàn bộ nghiệp vụ quản trị. Safari/iPhone, đăng ký/duyệt máy mới bằng GUI, mật khẩu bắt buộc đổi, thiết bị thật và backup ngoài máy chưa được kiểm thêm trong lượt này. Các kiểm chứng cloud/phiên thu hồi trước đó giữ phạm vi/mốc riêng.

Đề xuất: không thêm tính năng.

## Bổ sung: đăng ký trình duyệt mới → duyệt → thu hồi

Tiếp tục LEVEL 3 trên cùng D1 QA, dùng **origin mới localhost:8081** để có danh tính trình duyệt riêng. Chỉ bản sao launcher/config QA đổi cổng Web và ALLOWED_ORIGIN sang 8081; source launcher chính vẫn mặc định 8080. API chỉ loopback 8787. Không claim máy hoặc trình duyệt chủ.

1. Chủ QA qua API tạo lời mời loại web, mã máy E81, UUIDv7 mới. Token chỉ ở fixture ignored, không đưa vào tài liệu hoặc mã ứng dụng. Mỗi lượt controller đăng nhập và logout trong finally.
2. Browser nhập mã ở màn đăng ký: nhận thông báo chờ chủ duyệt; cửa hàng và device ID tự điền. Lần gõ tự động đầu bị timeout/thiếu ký tự và API từ chối; dán đủ mã qua clipboard thì đăng ký thành công. Đây là điều chỉnh thao tác automation, không lỗi ứng dụng mới. Clipboard QA đã xóa sau lượt thử.
3. Khi pending, nhập credential đúng vẫn bị từ chối bằng thông báo chung. SQLite read-only xác nhận thiết bị đã claim, status pending, **0 phiên interactive**.
4. Chủ QA duyệt **qua API management** (không claim đã kiểm nút duyệt GUI). Cùng browser đăng nhập thành công vào dashboard; DB status approved và **1 phiên interactive**.
5. Chủ QA thu hồi qua API; bấm Kiểm tra phiên trên browser khiến Web về login với thông báo phiên hết hạn/thu hồi. DB status revoked, **0 phiên interactive**; toàn bộ các thiết bị web QA cũng không còn phiên chưa thu hồi.

Ba mốc DB đều foreign_key_check sạch, quick_check ok, ledger 0. Proof `artifacts/web-enrollment-pending-20261124.json`, `web-enrollment-approved-login-20261124.json`, `web-enrollment-revoked-20261124.json`. Ảnh tương ứng `web-enrollment-pending-20261124.jpg`, `web-enrollment-approved-20261124.jpg`, `web-enrollment-revoked-20261124.jpg`.

Đóng tab; launcher nhận q, exit 0, kiểm cổng 8787/8081 đều đóng. Log `artifacts/web-enrollment-20261124.log`. Helpers ignored: `launcher-enrollment.mjs`, `enrollment-state.py`; dùng Node crypto/fetch, Python SQLite read-only, CUA IAB, PowerShell và Flutter/Workers local thật. Không chạy lại suite/build release hoặc sửa sản phẩm/CI, không commit/push/deploy/dữ liệu thật/phí mới.

Lượt này hoàn tất kiểm đăng ký qua GUI và vòng duyệt/thu hồi qua API; **chưa kiểm tạo lời mời/duyệt bằng GUI**, Safari/iPhone hoặc enrollment cloud production. Các mục giới hạn ở phần trước là lịch sử tại thời điểm lượt login, không phủ nhận bằng chứng đăng ký mới này.
