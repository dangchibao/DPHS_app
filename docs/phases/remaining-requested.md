# Phần còn lại để vận hành — cập nhật 29/11/2026

Đây là trạng thái hiện hành, thay cho các backlog cũ được nối tiếp theo từng schema. Lịch sử và giới hạn của từng lượt vẫn nằm trong các báo cáo phase riêng. Bản chạy thử/source hiện hành thuộc họ 0.7.0+7, schema 30; chưa nghiệm thu production.

05/12: [rà soát UI/UX native + Web](ux-static-review-20261205.md) — menu nhóm, kho/mật khẩu, POS/hóa đơn/công nợ, đổi trả/giữ hàng/chuyển kho/may riêng có xác nhận, thông báo lỗi gọn; sửa bug backup chưa `await` đóng ZIP. Analyze sạch, **252/252 test đạt**, build release Web/Windows đạt; chưa kiểm GUI thật, chưa đóng gói/deploy. Bàn giao: [HANDOFF.md](../../HANDOFF.md).

Web29/11 [browser lưu danh mục](web-catalog-browser-20261129.md) đã kiểm PopScope khi pending/chạm ngoài/Escape,503 giữ form/retry nguyên payload,ACK cập nhật tên và refresh POST2/GET2; idle vẫn đóng/console0. Bổ sung cho18 test VM, không sửa runtime/gói hoặc ghi cloud. Chưa xác thực/giao dịch Workers/D1 thật hay Safari; Web candidate102734Z giữ hash, chưa deploy.

Web29/11 [bảo vệ dialog đang lưu danh mục](web-catalog-save-20261129.md): chặn pop nội bộ khi busy, nhận ACK đúng vẫn đóng/refresh, idle vẫn đóng bình thường. Hai regression red→green,18/18 test/analyze sạch; candidate102734Z build67,6s/78manifest/hash/giải nén đạt, các gói cũ không đổi. Không chặn đóng tab/reload/điều hướng trình duyệt; chưa kiểm trực tiếp dialog này bằng Safari/browser thật hoặc deploy.

Web29/11 [kiểm UI báo cáo qua browser](web-report-browser-20261129.md) bổ sung cho regression VM: lỗi503/ngày sai đều bỏ dữ liệu/nút xuất, tải lại có330.000đ mới và callback xuất hoạt động, console0. Đây là MockClient/danh tính QA, chưa phải lỗi mạng tới Workers/D1 hoặc file export thật. Không sửa runtime/rebuild gói sản phẩm; Web101435Z giữ hash, chưa deploy/Safari.

Web29/11 [sửa báo cáo cũ còn hiển thị/xuất sau lỗi tải](web-report-reload-20261129.md): hai regression lỗi mạng/ngày sai red→green,11/11 test tích hợp/analyze sạch, tải thành công lại khôi phục nút xuất. Candidate101435Z đã build64,7s/78manifest/hash/giải nén đạt, gói trước giữ nguyên; gồm cả sửa phiên CloudApi. Chưa tái hiện lỗi report này qua browser/server thật hoặc deploy; component báo cáo online native cũng đổi trong source nhưng gói native trước chưa có sửa.

Web29/11 [bổ sung HTTP thật](web-session-http-20261129.md): BrowserClient tới server loopback,4/4 case phiên đạt;12 sự kiện server đúng thứ tự,3 unittest server và analyze sạch. Giữ cờ mặc định MockClient cho QA cũ, không sửa runtime/rebuild gói sản phẩm hoặc deploy. Chưa kiểm kịch bản này với xác thực Workers/D1 thật/Safari; không gọi HTTP giả lập nữa cho lượt mới này, nhưng danh tính vẫn là fixture QA.

Ưu tiên Web29/11: [sửa phiên online](web-session-race-20261129.md) chỉ thu hồi đúng token của request401, tránh logout cũ xóa phiên mới; 401 phiên hiện tại/HTML vẫn báo hết quyền. Regression red→green,20/20 test liên quan/analyze sạch. Web candidate mới build/78manifest/hash/giải nén và IAB smoke login đạt, chưa deploy/cloudwrite. Sau đó [4/4 case trong browser](web-session-browser-20261129.md) chạy bằng entrypoint QA riêng/HTTP giả lập đạt, console0; test runner Chrome iframe stalled cũ không được tính là đạt. Tạm gác SDK Android theo yêu cầu ưu tiên Web, native candidate trước chưa có sửa CloudApi này. Còn kiểm Safari và HTTP server thật cho race này.

29/11: [sửa restore sau gián đoạn](restore-recovery-safety-20261129.md) chặn source đã cài khác checksum và trạng thái ba DB cùng tồn tại, giữ nguyên file/journal để kiểm tra. Hai regression red→green; cùng bộ backup/startup **19/19 đạt**, analyze sạch. Có sửa runtime native; không đổi cloud.

[Bộ bàn giao native29/11](native-restore-delivery-20261129.md): đã kiểm provider startup chặn journal lỗi/không kẹt lock, mở lại vẫn chặn bán tới reconcile; lượt mới16/16 startup+journal đạt/analyze sạch. Windows portable mới build/manifest/giải nén/AOT bảo vệ restore đạt, chưa chạy trên profile sạch. Android build thất bại vì SDK hiện thiếu NDK28.2.13676358/build-tools/cmdline-tools và giấy phép NDK chưa chấp nhận, cần khôi phục toolchain trước build lại. Không có APK mới; candidate24/11 cũ giữ hash, không chứa sửa restore29/11. Các yêu cầu thiết bị/backup ngoài máy vẫn còn.

24/11: [journal restore](restore-journal-20261124.md) bổ sung8 case SQLite tạm thật: checkpoint rename/idempotency/rollback/checksum/path/corrupt/missing. Tích hợp bộ backup13/13 đạt, analyze sạch; không sửa runtime hoặc phát hành. Chưa kiểm cắt điện thật/disk-full/EXE và không thay bản sao ngoài máy.

Bổ sung24/11: kiểm khóa SQLite giữa hai tiến trình Windows bằng thư mục QA riêng đạt: provider bị chặn khi khóa bận/không tạo DB, nhả khóa thì mở lại và quick_check ok. Lượt mới4 test startup/analyze sạch, chỉ sửa test/tài liệu; chưa thay chạy EXE/APK thật hoặc bản sao ngoài máy. [Hồ sơ](native-startup-20261124.md#bổ-sung-khóa-file-giữa-hai-tiến-trình).

Vòng đời khóa cũng đạt qua probe child thật: DB đang mở/đóng giữ khóa đều chặn; nhả rõ ràng hoặc close bình thường mới cho lấy khóa, nhả/close lặp không lỗi. Lượt4 test startup/analyze đạt; chưa kiểm restore hoàn chỉnh/mất điện trong lượt này, không sửa runtime hoặc phát hành.

## Các nhóm tính năng đã triển khai

| Yêu cầu | Trạng thái/phạm vi | Hồ sơ |
| --- | --- | --- |
| POS | Tìm/quét HID, giỏ, size/màu, đơn vị, giảm giá, tiền mặt/chuyển khoản, cọc/giữ đơn tạm | [Bản chạy thử](preview-0.7.md) |
| Sản phẩm | CRUD/biến thể, size/màu/giá vốn/giá bán/SKU/barcode/năm học, ảnh cục bộ; cấu hình miễn phí không dùng ảnh cloud R2 | [Ảnh và QR](media-bank-usage.md) |
| Kho | Nhập/điều chỉnh có lý do, ledger/cache, phân bổ theo máy và ngưỡng cảnh báo theo cửa hàng | [Đồng bộ ngưỡng](store-settings-web-management.md) |
| Mã vạch | Quét liên tục và tem PDF/khổ cấu hình; cần nghiệm thu HID/in thật | [Bản chạy thử](preview-0.7.md) |
| Hóa đơn | Snapshot, không sửa chứng từ đã phát hành, PDF/preview; adapter máy in theo phạm vi đã duyệt | [Bản chạy thử](preview-0.7.md) |
| Mã chứng từ | UUID client, CN/máy/ngày/counter cùng transaction, reset theo ngày và replay an toàn | [Hai máy cloud thật](native-cloud-e2e-backup-key.md) |
| Nhân viên/lương | Phân công/khóa/thay quyền, chấm công, cấu hình/chốt/hủy bảng lương, phiếu PDF; giữ lịch sử | [Lương](payroll.md), [bàn giao quyền](staff-handoff.md) |
| Đồng bộ | Outbox, batch/cursor, idempotence, backoff/quota, phân quyền API/local; tồn qua ledger | [Cloud E2E](native-cloud-e2e-backup-key.md) |
| Size | Ma trận size/màu, bảng quy đổi/gợi ý cấu hình theo chiều cao/cân nặng | [Size](size-rules.md) |
| Combo | Cấu hình thành phần/giá bộ, size riêng từng món, trừ kho thành phần, snapshot | [Combo](phase-5-combos.md) |
| Trường/lớp/học sinh | Danh mục/niên khóa, gắn hóa đơn, lịch sử mua, đơn tập thể | [Trường học](phase-5-schools.md) |
| May riêng | Số đo/yêu cầu, phụ thu cấu hình, hẹn trả/trạng thái, cọc và phiếu đo PDF | [May riêng](phase-6-tailoring.md) |
| Đổi trả | Theo hóa đơn gốc, lý do, trả/đổi/đổi size, cấn nợ/thu thêm/hoàn tiền, chứng từ mới | [Đổi trả](phase-6-returns.md) |
| Cọc/công nợ | Thu nhiều lần, lịch sử/quá hạn; thu offline ở máy lập chứng từ để tránh thu trùng | [Cloud E2E](native-cloud-e2e-backup-key.md) |
| Khuyến mãi | Combo/đầu năm/mua nhiều/voucher/bảng giá trường-đại lý, kiểm quy tắc cộng dồn | [Giá và ưu đãi](phase-5-commercial.md) |
| Giữ hàng | DH/giới hạn thời gian/tồn khả dụng/giao qua hóa đơn và giải phóng có lý do | [Giữ hàng](phase-6-reservations.md) |
| Báo cáo | Ngày/tháng, sản phẩm/size/tồn/may riêng/nợ/nhân viên/lãi gộp, lọc và Excel/PDF | [Local](reports-local.md), [cloud/Web](reports-cloud-web.md) |

Đa cửa hàng có [CK chuyển kho](transfers.md); quyền không dùng LWW. Audit có chain/receipt/checkpoint và [archive](audit-archive-cloud-restore.md), nhưng cấu hình miễn phí không dùng R2, không xóa audit trong D1 để bỏ qua giới hạn. [Backup local](backup-upgrade-review.md), mã hóa, integrity/rotation/restore đối soát đã có. Cloud đã có Worker/Web staging và D1 APAC; Web quản lý online, không POS offline. Cấu hình/chốt/in lương thực hiện native với đối soát; Web có xem/dự tính theo quyền.

## Kiểm chứng Web và vận hành gần nhất 22–23/11

[Web staging candidate24/11](web-staging-candidate-20261124.md) đã build release từ snapshot497file trong thư mục riêng, đóng gói78file manifest/hash/giải nén đạt và màn login local nhận đúng API staging. Gói có tên candidate riêng, giữ ZIP staging cũ và QA build; chưa deploy/đổi URL cloud/Windows/APK. Guide đóng gói đã bỏ yêu cầu R2 lịch sử, dùng cấu hình miễn phí hiện hành.

[Windows candidate24/11](windows-candidate-20261124.md) bổ sung portable từ cùng snapshot: release build129,8s,68file manifest/hash/giải nén,17PE x64/30migration/CRT imports đạt; EXE0.7.0+7 NotSigned. Gói cũ không đổi; chưa chạy EXE/cài đặt vì không có override dữ liệu QA, cần máy sạch/tài khoản Windows thử riêng. Không Android/emulator/cloudwrite hoặc phí mới.

[Android candidate24/11](android-candidate-20261124.md) cũng đã build release343,3s, cùng chứng thư release/v2/versionCode7/minSdk24/targetSdk36/Internet/khôngdebuggable/3ELF ABI/30migration đạt. APK tên mới/hash/sidecar, bản cũ giữ nguyên; không emulator/cài đặt/GooglePlay/cloudwrite. Cùng packageId và signer nên cần điện thoại/profile QA riêng, không gỡ app dữ liệu thật. Bộ candidate ba nền tảng đã có local, chưa thay nghiệm thu runtime/phần cứng hoặc xuất bản.

[Startup native qua test](native-startup-20261124.md):3 case mới/7 test liên quan đạt, analyze sạch; DB file tạm với provider thật giữ identity/endpoint, không seed khi thiếu bootstrap và chặn bán nếu hash khác. Dev interface dùng bản2.1.3 đã cache, không nâng runtime. Không mở EXE/APK hoặc dữ liệu thật; các điều kiện máy sạch/phần cứng vẫn còn, candidate hash không đổi.

[Backup kiểm lại24/11](backup-readiness-20261124.md): task14:33 result1/RuntimeError, bản02:49 checksum/fresh-keyring restore đạt. Auth/D1 hiện đạt; một lượt chạy lại task14:54 result0, bản mới/checksum/Verify cùng hash/schema30 đạt, không đổi lịch hoặc xóa bản cũ. Chưa xác định lỗi gốc/trigger qua đêm, không thấy ổ tháo rời và bản sao ngoài máy vẫn chưa xác minh. Mốc này thay trạng thái backup23/11 ở các đoạn lịch sử bên dưới.

[Chẩn đoán backup](backup-diagnostics-20261124.md) đã thêm failed_step/failed_at an toàn cho lỗi tương lai;16 test/CLI từ chối thiếu quyền execute đạt, bản thành công thật không đổi. Không tái hiện hoặc kết luận lỗi14:33 đã sửa, không chạy thêm task/export/đổi lịch; tiếp tục theo dõi lịch và backup ngoài máy.

[Snapshot source đã cập nhật](source-snapshot-20261124.md) sau launcher/chẩn đoán backup/QA Web, giữ archive/proof cũ. Proof refresh có đường dẫn/count/hash và kiểm giải nén thật; không kèm dữ liệu/secrets, không commit/push/deploy. Vẫn cùng máy, không thay mục bàn giao ổ ngoài/khóa độc lập.

[Launcher local 24/11](dev-launcher-20261124.md): sửa ghi đè `.dev.vars` làm mất khóa/binding khác; giữ cấu hình, quote mật khẩu và thay file an toàn. Regression trước sửa 3/4 lỗi, sau sửa 8/8 test fixture đạt; CI thêm bước local, chưa push. Không đổi build/app/cloud hoặc đụng secrets/dữ liệu thật.

Bổ sung cùng launcher: đã nối API_BASE_URL→API_URL cho Chrome/web-server, mặc định API local thay vì để trống. Hai regression Web lỗi trước sửa; tổng **11/11 test launcher đạt** sau sửa, gồm nhánh Windows và các test secrets trước đó. README cập nhật, không browser/build/phát hành mới.

Vòng đời launcher: sửa bỏ sót dọn API nếu chuyển thư mục app lỗi sau khi API khởi động. Tổng mới **15/15 test launcher fixture/stub đạt**, gồm thoát thường/lỗi pub/lỗi run/lỗi thư mục. Không tạo hoặc dừng tiến trình thật; không cam kết cleanup khi PowerShell bị kill/mất điện. [Hồ sơ](dev-launcher-20261124.md).

Kiểm tiếp tiến trình thật: hai smoke case thoát thường/lỗi Flutter giả lập đều dừng đúng Node HTTP con/cổng đóng và giữ Node QA đối chứng. Dùng launcher/Start-Process/taskkill thật, Flutter/npm migration fixture; không dữ liệu thật/cloud. Proof trong artifact; không thay các điều kiện thiết bị/backup ngoài máy.

Launcher thật với Flutter+Workers local trong bản sao QA: 30 migration/health schema 30, browser đăng nhập tự điền API đúng. Sửa Web bind mọi interface thành localhost; regression red→green, 15/15 test launcher đạt. Chạy lại chỉ nghe loopback, HTTP 200; terminal `q` exit 0/Worker dừng/cổng đóng. Không login/duyệt máy ở bản sao này, không release build hoặc deploy; xem [báo cáo launcher](dev-launcher-20261124.md).

Lượt tiếp theo đã kiểm [login/quyền qua launcher](web-launcher-auth-20261124.md): browser chủ/thu ngân đúng menu và logout, 17 HTTP assertions đạt (401/403/quyền/sync bị chặn/token logout), cuối lượt 0 phiên QA interactive Web/FK sạch/quick_check ok/ledger 0/cổng đóng. Không sửa mã mới hoặc kiểm bootstrap/duyệt máy GUI; chỉ fixture local, không production.

Đã kiểm tiếp browser mới tại origin QA 8081: **đăng ký GUI → pending bị chặn → duyệt API đăng nhập được → thu hồi API/Web đóng phiên**, DB phiên 0→1→0/FK/integrity sạch/ledger0. Thiết bị mới đã revoked, toàn bộ phiên Web QA=0, q exit0/cổng đóng. Chưa kiểm mời/duyệt bằng GUI hoặc Safari; [hồ sơ bổ sung](web-launcher-auth-20261124.md).

Lượt [quản trị thiết bị GUI](web-device-gui-20261124.md) đã bổ sung mời/duyệt/thu hồi bằng nút Web, client nhận mã qua API; G84 có đủ audit/người/lý do, login sau thu hồi401. G82/G83 cũng thu hồi, token G83 quá hạn bị chặn403. Cuối lượt 0 phiên QA **chưa hết hạn** hoạt động/FK/integrity sạch/ledger0/cổng đóng. Clipboard sao chép/Safari/phần cứng vẫn chưa nghiệm thu; không sửa mã mới hoặc phát hành.

**Clipboard đã bổ sung đạt** trên IAB Chromium local: native click Sao chép → Ctrl+V vào biểu mẫu tạm, 64 ký tự giống nhau/khớp hash D1. Hủy biểu mẫu, G85 thu hồi/không claim/không token trong audit; FK/integrity sạch/ledger0/0 phiên QA active/cổng đóng. Không lỗi mã mới hoặc phát hành. Giới hạn còn Safari/native hardware, không còn ghi clipboard Web IAB là chưa kiểm; xem [báo cáo GUI cập nhật](web-device-gui-20261124.md).

Mốc tích hợp 24/11 sau các sửa Web: **29 Flutter test/9 file + 5 API danh mục + 5 test đóng gói đạt**, analyze 7 file sạch và diff whitespace đạt. Không lỗi mới trong phạm vi kiểm; chỉ cập nhật tài liệu, không build/browser/cloud hoặc phát hành mới. Xem [bổ sung trong báo cáo tổng hợp](web-readiness-backup-20261123.md#kiểm-tra-tích-hợp-bổ-sung-24112026). Không thay các mục nghiệm thu ngoài máy/thiết bị bên dưới.

Bổ sung 24/11: [cuộn nhật ký Web](web-audit-scroll-qa-20261124.md) đã sửa giới hạn giữ cuộn cuối khi chuyển trang. Regression red→green, 8 Flutter scoped/analyze/build/browser đạt. Backup Status vẫn task 23/11 result 0, chưa có bằng chứng lượt lịch mới; không chạy lặp hoặc phát hành.

[Bố cục nhân viên 24/11](web-staff-layout-20261124.md) đã kiểm 320/390/1280px, header không bị ép cạnh nút. Chưa thấy ổ tháo rời trong inventory Windows; đã hỏi đích USB/ổ ngoài cho backup độc lập, chưa sao chép ra ngoài máy.

[Snapshot mã nguồn 24/11](source-snapshot-20261124.md) giữ các sửa chưa commit ngoài repo, đã kiểm giải nén/hash, không Git mutation hoặc secrets. Vẫn cùng máy; bàn giao ổ ngoài và khóa độc lập chưa xác minh.

- [Tổng hợp hiện hành](web-readiness-backup-20261123.md): đã kiểm browser local đăng nhập/quyền, danh mục 251 biến thể, Excel/PDF 11 trang, tài chính hai chi nhánh, lương, audit và thu hồi phiên.
- Sửa ký hiệu VND lặp, cursor cũ khi đổi bộ lọc danh mục/kỳ lương/nhật ký và vị trí cuộn trang danh mục. Một lượt tích hợp 28 Flutter test Web liên quan đạt; test API/build/browser có số lượng và phạm vi riêng trong từng báo cáo, không cộng thành toàn suite mới.
- Source sửa còn local/chưa commit/push/deploy. app/build/web hiện là bản QA API_URL localhost; installer/APK/staging không tự nhận các sửa này.
- [Kiểm bộ bàn giao/guard](web-package-guard-20261123.md): Windows 66 file/Web staging 76 file đúng manifest, setup/preview/release APK và ZIP khớp checksum; nhánh đóng Web staging chặn nhầm localhost/thiếu config/HTTP trước ghi gói. 5 test local đạt, chưa chạy GitHub CI mới.
- Task backup staging từng bị ngắt, lock cũ làm lượt chạy lại lỗi. Đã xác minh không còn tiến trình, giữ/đổi tên lock cũ, chạy task hiện có 23/11 19:17 với result 0; ciphertext mới/checksum/keyring mới/giải mã-restore schema 30 đạt. Không đổi lịch, không R2/phí mới, chưa quan sát một đêm tự chạy thành công.

## Mốc kiểm chứng lịch sử trước lượt Web 22–23/11

- 209 test Flutter toàn bộ/analyze sạch tại hotfix Web, build/deploy và Chrome mobile đạt: [báo cáo](web-login-identity.md).
- 178 test API/typecheck/lint ở mốc QA; 23 test Python backup/restore/key guard ở mốc chuẩn bị khóa. Các số thuộc những lượt riêng, không phải tất cả được chạy lại hôm nay.
- Native thật với hai file SQLite/HTTPS Cloudflare: lost ACK, restart/replay, 2 hóa đơn/2 mã, 3 payments/700.000 VND, ledger/cache 7, nợ 0. QA endpoint đã tắt, phiên đã thu hồi.
- Restore D1→D1 84 bảng/checksum/FK đạt. GPG private export đã nhập vào keyring mới để giải mã/khôi phục SQL QA thành công: [hồ sơ](native-cloud-e2e-backup-key.md).
- Windows có bộ cài/portable kèm CRT; Android có APK ký release và debug preview riêng. Chưa ký Authenticode Windows hoặc nghiệm thu phần cứng thật.

## Kiểm tra lại bộ bàn giao

Lượt tiếp tục ngày 18/11/2026: endpoint staging `/health` trả HTTP 200/schema 30. SHA256 của Windows setup/portable, Android release APK và Web staging ZIP đều khớp sidecar. Đây là kiểm tra tính toàn vẹn tệp, không thay cho chạy ứng dụng trên thiết bị sạch. `adb devices -l` không có thiết bị kết nối. R2 vẫn activation-required/10042, không phải lỗi đăng nhập. Workflow trả 404 ở lần kiểm tra trước khi được phép push; sau khi được phép riêng, source/workflow đã xuất bản main tại 97666f7. Lượt kiểm tra trước khi được cấp phép không thay cloud hoặc bật thanh toán. Sau đó, việc xuất bản và kiểm thử lại được ghi riêng trong github-publish-backup.md.
## Quyết định miễn phí và phần còn cần nghiệm thu

Người dùng đã bỏ phương án R2 vì không chấp nhận subscription/thanh toán. Không yêu cầu chủ kích hoạt R2 hoặc cấp R2 secrets nữa. Workflow R2 bỏ cron/khóa job; phương án thay thế là [backup D1 mã hóa về Windows](../operations/free-operation.md). Ảnh giữ cục bộ, audit giữ trong D1; Workers/D1 Free có hạn mức, khi hết thì giữ giao dịch chờ đồng bộ, không tự nâng gói.

1. **Bản sao độc lập ngoài máy:** giữ ciphertext/sidecar, private key GPG/passphrase và keystore Android ở nơi riêng do chủ kiểm soát. Backup trên cùng máy không bảo vệ khi mất cả máy và khóa. Chưa xác minh có USB/máy khác được bàn giao.
2. **Thiết bị và tải thực:** nghiệm thu Windows sạch/Android/iPhone/HID/in PDF trước production. Chưa có Android kết nối khi kiểm tra. Mô phỏng 900 hóa đơn/ngày vẫn sát ngân sách Free; không cam kết tải cloud vô hạn. Không tự xóa dữ liệu thật để giảm dung lượng.
3. **Giám sát backup và dung lượng:** theo dõi status/task result và D1 usage; máy phải bật/đăng nhập/có mạng. Lượt chạy lại task 23/11 result 0 và bản mới giải mã/restore đạt sau khi cách ly stale lock; không xem success report cũ là backup mới. Lịch 02:30/logon giữ nguyên, chưa quan sát một đêm tự chạy. [Hồ sơ miễn phí ban đầu](free-operation.md), [kiểm tra mới](web-readiness-backup-20261123.md). 37 test Python là mốc trước, không chạy lại trong lượt 23/11.
Hướng dẫn hiện hành: [đăng nhập và khóa ký](../operations/staging-access.md), [khóa backup](../operations/owner-backup-key.md), [pipeline backup](../operations/cloud-backup.md). Bản staging là môi trường thử, không tự đổi sang production hoặc dùng database restore drill làm app.

Không có phase tính năng bổ sung nào được suy ra từ việc các điều kiện tài khoản/phần cứng chưa sẵn sàng. Chỉ mở công việc code tiếp khi có lỗi hoặc khoảng trống cụ thể trong phạm vi yêu cầu.

Đề xuất: không thêm tính năng ngoài danh sách đã duyệt.
