# Mời, duyệt và thu hồi thiết bị qua Web GUI — 24/11/2026

LEVEL 3, tiếp nối kiểm xác thực/enrollment local. Dùng bản sao QA và chủ qa_owner/thiết bị quản trị qa-launcher-web; không tài khoản, database hay trình duyệt chủ. Không sửa mã sản phẩm.

## Kết quả

- **Mời trình duyệt bằng GUI:** thiếu lý do bị API từ chối với thông báo “Lý do không hợp lệ”; nhập đủ mã/tên/lý do thì hiển thị mã đăng ký một lần.
- G82 đã tạo nhưng chưa nhận mã; đã thu hồi bằng GUI. Nút Sao chép mã được bấm nhưng API clipboard của môi trường trả rỗng; **chưa nghiệm thu thao tác sao chép**, không kết luận đây là lỗi ứng dụng. Không ghi trạng thái sao chép đạt.
- Lượt thử gián đoạn, G83 hết hạn. Đọc mã từ màn hình khớp hash trong D1, nhưng API enroll từ chối 403 vì đã quá hạn; không sửa hạn hoặc bỏ qua xác thực. Đã thu hồi G83 bằng GUI, tạo lời mời G84 mới.
- **G84:** mã hiển thị trên GUI được client QA riêng nhận qua API, trạng thái pending. Bấm Tải lại thấy “Đã đăng ký · chờ duyệt”; bấm Duyệt máy, nhập lý do, xác nhận → “Đã duyệt”. HTTP login/me xác minh đúng thiết bị và device_kind web, sau đó logout.
- **Thu hồi G84 bằng GUI:** nhập lý do, xác nhận → “Đã thu hồi”. HTTP login sau thu hồi nhận 401.
- **Đối soát SQLite read-only:** G82/G83/G84 đều revoked; G84 có đủ DEVICE_INVITE/DEVICE_ENROLL/DEVICE_APPROVE/DEVICE_REVOKE. Ba thao tác quản trị có user qa_owner và lý do đúng; enroll là hành động nhận mã chưa xác thực nên user null. Foreign keys sạch, quick_check ok, stock_movements=0.
- **0 phiên Web QA đang hoạt động chưa hết hạn**: kiểm kind interactive, thiết bị web, revoked=0 và expires_at trong tương lai. Những phiên của lượt trước đã hết hạn trong thời gian gián đoạn không được tính là active; không tự sửa/xóa chúng để làm đẹp kết quả.
- Chủ QA logout về login; tab đóng, clipboard QA xóa; launcher q exit 0 và cổng 8787/8080 đều đóng.

## Bằng chứng và phạm vi

Ảnh `artifacts/web-device-gui-approved-20261124.jpg`, `web-device-gui-revoked-20261124.jpg`; không lưu ảnh chứa mã mời để bàn giao. Proof `web-device-gui-claim-20261124.json`, `web-device-gui-login-20261124.json`, `web-device-gui-login-revoked-20261124.json`, `web-device-gui-final-20261124.json`. Helper ignored `artifacts/device-gui-check.mjs`; log `web-device-gui-20261124.log` và `web-device-gui-resumed-20261124.log`.

Browser từng chậm ở Playwright/focus sau thời gian gián đoạn; chuyển sang điều khiển native AX/bàn phím do CUA hỗ trợ, kiểm dữ liệu hiển thị trước submit. Không dùng công cụ trình duyệt khác hoặc truy cập state nội bộ của Flutter. Công cụ thực: CUA IAB, Flutter/Workers local, Node fetch/crypto, Python SQLite, PowerShell/Git. Không agent, emulator, dependency mới hoặc toàn suite/release build.

Chỉ README, phase/backlog/progress được cập nhật; không commit/push/deploy, production hoặc phí mới. Chưa nghiệm thu clipboard sao chép, Safari/iPhone, phần cứng thật và backup ngoài máy. Kết quả enrollment GUI + duyệt API trước đó nằm ở web-launcher-auth-20261124.md; lượt này bổ sung đúng phần mời/duyệt/thu hồi bằng GUI, không coi client nhận mã qua API là bước GUI mới.

Đề xuất: không thêm tính năng.

## Bổ sung: sao chép và dán mã đã xác minh

Tiếp tục LEVEL 2 để giải quyết đúng giới hạn clipboard của lượt trước; không sửa sản phẩm. Tạo lời mời G85 bằng GUI trong D1 QA, đặt clipboard một giá trị kiểm soát rồi dùng **native AX click** vào Sao chép mã. Sau khi sự kiện hoàn tất, readback có 64 ký tự và đã thay giá trị kiểm soát. Không kết luận Playwright click ở lượt trước tương đương thao tác native này.

Mở biểu mẫu tạm, focus ô Lý do rồi Ctrl+V bằng điều khiển trình duyệt. Nội dung dán đủ 64 ký tự, bằng nội dung vừa sao chép. Hash SHA256 của nội dung đó khớp token_hash của lời mời G85 trong D1 QA; không đưa token vào proof/tài liệu hoặc ảnh bàn giao. Biểu mẫu dán được **hủy**, không submit hoặc lưu mã vào lý do audit.

Đây là bằng chứng copy/paste trên IAB Chromium local, thay cho trạng thái **chưa nghiệm thu clipboard** ghi ở lượt GUI trước. Không phát hiện lỗi ứng dụng mới, không thêm fallback/notification hoặc thay cơ chế clipboard chỉ vì automation trước đó trả rỗng.

Cleanup: G85 đã thu hồi qua GUI, chưa từng claim. Audit G85 chỉ có invite/revoke với lý do QA dự kiến, không lưu token. 0 phiên Web QA chưa hết hạn hoạt động, FK sạch/quick_check ok/ledger 0; clipboard xóa, chủ logout, tab đóng, launcher q exit0 và cổng8787/8080 đóng.

Proof `artifacts/web-clipboard-20261124-proof.json` (hash/độ dài/kết quả, không chứa token), ảnh `artifacts/web-clipboard-cleanup-20261124.jpg`, log `artifacts/web-clipboard-20261124.log`. Công cụ: CUA native AX/keyboard/clipboard và đọc DOM ô nhập hiển thị, Node crypto, Python SQLite read-only, PowerShell, Flutter/Workers local. Chỉ cập nhật README/phase/backlog/progress; không mã sản phẩm/new test suite/release build/commit/push/deploy/phí mới. Safari/iPhone và clipboard Windows/Android native vẫn chưa kiểm thêm.
