# Tiến độ kiểm chứng — cập nhật 25/12/2026

Người dùng đã cho phép tiếp tục tự động giữa các phase. Đây là mốc tích hợp đang phát triển, chưa phải nghiệm thu toàn bộ yêu cầu và chưa dùng cho dữ liệu thật.

## Web 0.7.10+17 · schema 31

- 25/12 · [Hủy phiếu chuyển kho gửi nhầm](web-transfer-cancel-20261225.md). Mỗi phiếu chỉ nhận hoặc hủy được một lần, hàng cộng lại quầy gửi. Tệp Excel ghi loại bằng tiếng Việt.
- 25/12 · [Khách đại lý, thu gộp nợ, in phiếu, đổi giá hàng loạt, nhập danh sách lớp](web-completion-20261225.md). Sửa lỗi mất con trỏ khi đang gõ, giữ số lần gọi D1 cố định cho đơn dài, hóa đơn tối đa 48 dòng.
- 25/12 · [Hủy đơn may, in phiếu may](web-tailoring-cancel-20261225.md). Nhập số tiền trả lại khách, giữ phần cọc còn lại, xóa nợ. Dữ liệu mẫu cũ tự nâng cấp khi mở Web.
- 25/12 · [Tiền trong ca, kiểm kê, thẻ kho và nhiều size](web-shift-stock-20261225.md). Chặn hai quầy ghi đè nhau, tự lấy số phiếu mới khi nhiều quầy bán cùng lúc.
- 25/12 · [Giữ hàng, tiến độ may, đổi trả và chuyển kho](web-operations-20261225.md). Kiểm tra gửi lại cùng mã, số tiền xác nhận, lịch sử và tồn kho trên bản sao của hai cửa hàng mẫu. Xem [cách mở Web và thử giỏ tạm](web-main-20261224.md).
- 25/12 · [Lương, danh mục, trường lớp và xuất Excel](web-management-20261225.md), [lưu giỏ, QR và chấm công](web-review-20261225.md). Các mốc trước có trong [README](../../README.md).

## Mốc ngày 15/12 — 0.7.0+7/schema 30

- 15/12 · [Bán đồng thời, kho, chuyển kho và may riêng Web](web-counter-ops-20261215.md). Đã đối chiếu 12 hóa đơn QA qua Worker cục bộ, gồm bốn phiên cùng mua một size. 215 kiểm thử API, 38 kiểm thử Flutter đạt. Chưa đo tải trên Cloudflare.

15/12 · [Thu công nợ và tải báo cáo Web](web-collections-20261215.md). Đã mô phỏng 503 sau ghi trên bản sao D1, gửi lại cùng mã chỉ ghi một khoản thu. Sửa hạn nợ từ hóa đơn đã tất toán. Đối chiếu báo cáo Excel và PDF tải từ trình duyệt với D1. 14 ca Flutter và 15 ca API đạt. Chưa triển khai.

15/12 · [Mã chứng từ và hóa đơn Web](web-document-codes-20261215.md). Hiển thị năm loại chứng từ bằng tiếng Việt và số ngắn, có ngày và quầy để đối chiếu. Chi tiết và PDF đổi trả tách hàng trả, hàng giao thay thế và tiền cấn nợ. 36 ca Flutter và 14 ca API đạt. Dart và TypeScript kiểm tra phần liên quan đạt. Chưa triển khai.

13/12 · [Đăng nhập Web chỉ bằng tài khoản và mật khẩu](web-login-20261213.md). Bỏ mã cửa hàng/mã trình duyệt/mã mời; máy chủ tự nhận trình duyệt, hỏi chọn cửa hàng khi làm nhiều nơi. Chủ tạo được chủ khác và nhân viên, đặt lại mật khẩu khi nhân viên quên. API 207/207, analyze sạch, bấm thử trên trình duyệt QA. Chưa triển khai.

13/12 · [Đổi size, danh mục và nhật ký Web](web-ops-qa-20261213.md). Thu ngân đổi M sang L trên trình duyệt QA, không phát sinh thu chi và kho chi nhánh khác giữ nguyên. Đã tạo và đối chiếu tám biểu mẫu quản lý, sửa lỗi lưu giá riêng, bổ sung nhật ký cho bảy nhóm và chuẩn hóa giờ Việt Nam. Kiểm tra kiểu TypeScript đạt, 206/206 kiểm thử API và 29/29 kiểm thử Flutter liên quan đạt. Chưa triển khai.

13/12 · [Quầy bán và quản lý Web](web-counter-20261213.md) theo [kế hoạch UI/UX](web-ux-plan-20261213.md). Đã sửa quét liên tục, kiểm giá, gửi lại, giữ giỏ trong phiên, giao phiếu riêng, bộ lọc và điều hướng theo quyền. Trình duyệt QA đã bán ba áo, tạo phiếu giữ và nhận đơn may có cọc trên D1 cục bộ. Đã kiểm 64 ca Flutter và 31 ca API Web. Chưa triển khai, còn kiểm thêm thao tác ghi của các màn quản trị và thiết bị thực tế.

05/12 [UI/UX native + Web](ux-static-review-20261205.md): menu nhóm theo quyền, xác nhận thao tác không hoàn tác (đổi trả/hủy HD, nhận chuyển kho, giải phóng giữ hàng, xóa giỏ, đăng xuất), lọc/tìm hóa đơn-công nợ-giữ hàng, thông báo lỗi gọn; sửa bug backup chưa `await` đóng ZIP. Kiểm chứng cuối lượt: `flutter analyze` sạch, **toàn bộ 252/252 test đạt** (gồm `web_menu_test` mới, `return_ui_test`/`transfers_ui_test` đã cập nhật, `backup_test`), `flutter build web --release` 103s và `flutter build windows --release` 121s đạt. Build ghi đè `app/build/web` (trước là bản QA API localhost; dựng lại bằng launcher). Không đóng gói/deploy/commit; chưa kiểm GUI thật. Bàn giao: [HANDOFF.md](../../HANDOFF.md). Rà ảnh giao diện bằng widget test (`app/test/screenshots_test.dart`, chỉ chạy khi bật SCREENSHOTS): bỏ ký tự "→" bị lỗi font, thêm nút lịch cho ô ngày báo cáo; analyze sạch, 252/252 test đạt. Lượt cuối: chuẩn ngày giờ còn sót (backup/nhật ký/bàn giao/trường/lương), rút gọn banner đổi mật khẩu; 252/252 test đạt. 06/12: ưu tiên Web PWA — merge PR #1; thêm service worker trang mất mạng, banner mất mạng/phiên bản mới, manifest đủ trường, thông báo lỗi mạng; test trọng điểm 26/26, kiểm browser thật, đóng gói staging ZIP 78 file/checksum đạt, chưa deploy. [Chi tiết](web-pwa-20261206.md). 06/12 (nhánh web-pwa-redesign): Web PWA thao tác nghiệp vụ thật — giữ phiên khi F5, bán hàng/bảng giá/khuyến mãi, hóa đơn, khách, kho, công nợ, đổi trả/hủy, giữ hàng, may riêng + cọc qua "Quầy trình duyệt"; API 192 test/tsc/analyze sạch, build web + ZIP staging; chưa commit/deploy, còn chuyển kho/combo/trường/chấm công/PDF. [Chi tiết](web-operations-20261206.md).

29/11 thêm QA browser danh mục: build46,2s/analyze sạch, IAB xác nhận ngoài/Escape giữ dialog busy,503 giữ form, retry cùngUUID/payload vàACK đóng/refresh POST2/GET2, tên mới đúng/tồnfixture7/idleEscape đóng/console0. Chỉ MockClient/bộ nhớ, không server/audit/ledger thật; tab/server8087 đóng, candidate102734Z hash giữ nguyên. Không runtime/productbuild/deploy/phí. Xem [hồ sơ](web-catalog-browser-20261129.md).

29/11 sửa danh mục Web: PopScope(canPop:!busy) chặn chạm ngoài/quay lại Navigator lúc lưu; hai regression cũ GET không refresh sau ACK đã red→green,18/18 catalog+API-session đạt/analyze sạch. Snapshot516file và candidate102734Z build67,6s/78manifest/hash/giải nén đạt, gói101435Z không đổi. Không thay payload/idempotency/RBAC/kho hoặc chặn browser unload, chưa browser thật/commit/push/deploy/phí. Xem [hồ sơ](web-catalog-save-20261129.md).

29/11 bổ sung browser báo cáo: entrypoint QA dùng OnlineReportsPage thật/MockClient; build cuối46,8s/analyze sạch sau sửa headerUTF8 fixture. IAB xác nhận200k→503 không dữ liệu/xuất→330k phục hồi, ngày sai rồi sửa cũng đúng, callback Excel/PDF0→1→2→3/console0. Ảnh lỗi/phục hồi, tab/server8085/8086 đóng; chỉ QA/tài liệu, không runtime/productbuild/deploy/phí. Gói101435Z hash giữ nguyên; xem [hồ sơ browser](web-report-browser-20261129.md).

29/11 sửa OnlineReportsPage.load bỏ data/error cũ lúc tải, tránh hiển thị/xuất báo cáo trước khi request mới lỗi mạng hoặc sai ngày. Hai regression thất bại trên code cũ; sau sửa11/11 cloud-report/export/Web-session đạt, analyze2 file sạch. Snapshot513file và Web candidate101435Z build64,7s/78manifest/hash/giải nén đạt, gói cũ giữ nguyên; chưa browser thật cho lỗi này/deploy/commit/push/phí/nativebuild. Xem [hồ sơ](web-report-reload-20261129.md).

29/11 kiểm phiên Web qua mạng HTTP thật: QA entrypoint cờSESSION_HTTP_PROBE, Python server loopback có gate;3 unittest server đạt, Web release39,5s/analyze sạch, IAB4/4 và12 sự kiện started→released→returned_401 khớp/console0. Chỉ fixture danh tính, không GUI/KDF/Workers/D1 thật. Tab/server8084 đóng, runtime/candidatehash không đổi; thêm CI servertest local chưa push. Xem [hồ sơ HTTP](web-session-http-20261129.md); không deploy/phí/Android.

29/11 bổ sung kiểm browser thật sau lỗi test runner: entrypoint QA riêng gọi CloudApi/WebSession/MockClient, build release38,7s/analyze sạch, IAB hiển thị4/4 logout/verify cũ401 giữ phiên mới và401 JSON/HTML hiện tại thu hồi quyền, console0. Tab/server8083 đóng; không sửa runtime hoặc rebuild gói sản phẩm, candidate Web checksum giữ nguyên. Không coi đây là E2E Workers/D1, không cộng với20 test VM thành một suite24. Xem [bằng chứng browser](web-session-browser-20261129.md); chưa Safari/HTTP thật/deploy/phí.

29/11 ưu tiên Web: sửa CloudApi chỉ gọi onUnauthorized cho token đã gửi còn là token hiện tại, gồm JSON/media/archive và401 không JSON. Logout cũ401 không xóa phiên mới; regression red→green,20/20 test/analyze sạch. Build Web release88,4s và gói78manifest/checksum/giải nén đạt, IAB login/console error=[] đạt; tab/server QA đóng, không login/claim. Chrome headless runner iframe stalled, không tính là test browser đạt. Snapshot507file mới; không commit/push/deploy/phí, native gói trước chưa có sửa này. Xem [hồ sơ Web](web-session-race-20261129.md).

29/11 tiếp tục startup và đóng gói:2 case provider mới xác nhận journal checksum/mơ hồ chặn khởi động, giữ bytefile, nhả lock để retry; retry đúng vẫn chặn bán tới reconcile. Tổng16/16 startup+journal đạt/analyze sạch. Snapshot505file và Windows candidate mới build120,3s/68manifest/hash/giải nén/17PE/30migration/hai thông báo restore trong AOT đạt, gói cũ nguyênhash. Lượt Windows dài lỗi MSB6003 đã xử lý bằng workspace ngắn. Android build86,5s thất bại do thiếu NDK28.2.13676358/license và SDK toolchain không đủ; chưa có APK mới, không tự hạ NDK hoặc đổi khóa. Không EXE/APK runtime/emulator/cloudwrite/commit/push/deploy/phí. Xem [bàn giao native](native-restore-delivery-20261129.md).

29/11 đọc lại hướng dẫn/backlog và code/test liên quan, sửa hai nhánh journal restore: source đã cài phải khớp SHA256; đủ source/pending/old thì giữ nguyên, báo trạng thái mơ hồ. Hai regression thất bại trên code cũ, sau sửa tích hợp19/19 journal/backup/startup đạt, analyze sạch. Không schema/dependency mới; chưa build EXE/APK hoặc phát hành, candidate24/11 không chứa sửa này. Xem [hồ sơ](restore-recovery-safety-20261129.md); không dữ liệu thật/cloudwrite/commit/push/deploy/phí.

24/11 kiểm phục hồi journal trực tiếp:8 test SQLite tạm thật tại checkpoint trước/sau rename, rollback, checksum/path/corrupt/missing và gọi lại an toàn đạt. Chạy chung backup_test tổng13/13, analyze sạch. Chỉ thêm test/tài liệu, không runtime/build/cloud/commit/push/deploy/phí; chưa cắt điện thật hoặc xác minh bản sao ngoài máy. Xem [hồ sơ](restore-journal-20261124.md).

24/11 mở rộng case khóa liên tiến trình: xác nhận giữ khóa trong suốt DB mở và close(releaseLock:false), releaseFileLock/close thường nhả đúng; close/nhả lặp an toàn, mở lại quick_check ok. Lượt4 test startup/analyze sạch, chỉ test/tài liệu, không chạy restore hoàn chỉnh/EXE hoặc thay runtime. Log native-lock-lifecycle-20261124-*.log; không commit/push/deploy/phí.

24/11 bổ sung kiểm khóa SQLite hai tiến trình Windows: child Dart giữ lock thật, provider báo cửa sổ khác và chưa tạo DB; nhả khóa rồi mở lại/quick_check ok. Lượt mới4 test startup/analyze sạch, chỉ thêm test/tài liệu, không chạy lại toàn suite hoặc sửa runtime. Không EXE/APK/emulator/cloudwrite/commit/push/deploy/phí; chưa thay nghiệm thu máy thật/backup ngoài máy. Xem [hồ sơ startup](native-startup-20261124.md#bổ-sung-khóa-file-giữa-hai-tiến-trình).

Các nhóm nghiệp vụ trong yêu cầu đã có trong source và bản chạy thử: POS, kho/biến thể/size/barcode, PDF, combo, trường/lớp/học sinh, khuyến mãi/giá riêng, may riêng, đổi trả, cọc/công nợ, giữ hàng, chuyển kho, nhân viên/quyền/chấm công/lương, dashboard/báo cáo, đồng bộ, audit và sao lưu/khôi phục. Windows có bộ cài EXE và bản portable kèm CRT; Android có cả APK debug preview và APK ký release bằng khóa ngoài repo; Web/PWA staging online đã deploy.

Cloudflare staging đã hoạt động, khóa Android release đã tạo và cần chủ sao lưu độc lập. Quyết định mới miễn phí toàn bộ: không dùng R2/subscription. Backup D1 mã hóa về Windows, ảnh cục bộ, audit giữ trong D1; xem ../operations/free-operation.md. Không yêu cầu chủ kích hoạt R2. Còn nghiệm thu bản sao độc lập, tải và thiết bị vật lý. Ngày 18/11 người dùng đã cho phép riêng push mã nguồn/workflow; đã xuất bản main tại 97666f7. Không thay production hoặc bật subscription/thanh toán. Chưa có cơ sở cam kết hạn mức miễn phí đủ cho mọi tải hoặc nghiệm thu máy thật. Xem remaining-requested.md, preview-0.7.md và windows-installer.md để biết phạm vi hiện hành.

## Cách đọc các mốc bên dưới

Các phần bên dưới giữ lịch sử kiểm chứng từ các schema trước. Câu “chưa hoàn thiện” tại một mốc không phải danh sách tính năng còn thiếu của source hiện tại; mốc mới hơn ở cuối tài liệu thay thế trạng thái cũ. Đặc biệt, lương/Web/bàn giao/audit archive đã được bổ sung sau các bản 0.2–0.5. Không dùng số test của mốc cũ để mô tả lần chạy mới.

## Nền tảng local, quyền và kho

Đã có đăng nhập tiếng Việt, mật khẩu bootstrap qua môi trường, quyền theo vai trò ở service/API, thời hạn offline 7 ngày không tự gia hạn, tạo/sửa/khóa nhân viên. Quản lý chỉ khóa phân công ở cửa hàng của mình; chủ có thể khóa tài khoản toàn hệ thống. Khóa thay cho xóa hồ sơ đã có giao dịch.

Đã có sản phẩm/biến thể, size/màu, SKU/mã vạch, năm học, giá vốn/giá bán, ngưỡng sắp hết, ngừng bán; điều chỉnh có lý do, sổ cái và cache tồn, phân bổ quyền bán theo thiết bị. Đã có bảng quy đổi/gợi ý size cấu hình ở source schema 19; ảnh sản phẩm và kiểm kê phối hợp nhiều máy còn thiếu.

## Đồng bộ

Đã có outbox chụp nguyên dữ liệu cùng transaction, dependency giữa danh mục/hóa đơn/thu tiền, batch xử lý tối đa 3 thay đổi (API nhận payload cũ 5 và ack từng phần), cursor có index, LWW deterministic cho danh mục, idempotency theo ID và nội dung, kiểm tra bundle hóa đơn, quyền và phạm vi cửa hàng. Giữ mọi phiên bản giá được duyệt, kể cả revision thua LWW, để xác minh hóa đơn offline.

Phiên đồng bộ riêng theo người tạo được lưu trong secure storage, giúp đổi ca không gửi nhầm danh tính. Retry có backoff/jitter, poll 60 giây, trạng thái mất mạng/cloud giới hạn/xung đột. Quota ngày được thử lại sau 00:00 UTC. Đăng nhập offline có thể tự nối lại khi có mạng bằng proof trong RAM, không lưu mật khẩu; đổi salt yêu cầu đăng nhập lại. Phải đăng nhập lại đúng người nếu quyền gửi hàng đợi của người đó hết hạn; không bỏ giao dịch.

Schema có cửa hàng/thiết bị và ràng buộc phạm vi; màn vận hành nhiều cửa hàng, duyệt/thu hồi thiết bị và chuyển phân bổ tồn chưa hoàn thiện. Cấu hình D1 hiện là local. Chưa đo CPU/billing cloud hoặc nghiệm thu đồng bộ trên hai thiết bị thật. Xem load-simulation.md để biết ước tính và khoảng trống ngân sách Free.

## POS, hóa đơn và công nợ

Đã có tìm/nhập mã HID liên tục, giỏ, số lượng, giá được kiểm tra lại khi thanh toán, giảm giá theo quyền, tiền mặt/chuyển khoản, tiền thừa, đặt cọc, giữ đơn tạm, snapshot dòng hàng/giá vốn, PDF tiếng Việt offline và tem Code128 theo khổ cấu hình. Mã HD có chi nhánh/thiết bị/ngày; counter và ghi hóa đơn cùng transaction.

Đã có danh sách nợ, lọc quá hạn, lịch sử thu, thu nhiều lần và tất toán bằng bút toán mới. Chặn thu vượt nợ tại SQLite/D1, gửi lặp không thu hai lần. Luồng thu offline giới hạn ở thiết bị lập hóa đơn để tránh hai thiết bị cùng thu trên số nợ cũ. Chưa có bàn giao quyền thu sang thiết bị khác. Đã có combo chọn size/màu từng món và giá bộ, giữ snapshot và trừ tồn từng thành phần. Đã có DT đổi/trả, giữ giá sau ưu đãi khi đổi size, cấn nợ/thu hoàn riêng và hủy HD bằng chứng từ mới. QR ngân hàng vẫn cần cấu hình hoàn chỉnh.

## Trường, lớp và học sinh

Source schema 13 đã có thêm/sửa/ngừng theo dõi trường, lớp/niên khóa, học sinh, phụ huynh; POS gắn học sinh hoặc đơn tập thể; dùng lại khách hàng và giữ snapshot trên hóa đơn/PDF. Có lịch sử mua theo học sinh và dữ liệu mẫu khi khởi tạo mới. Xem phase-5-schools.md. ZIP/APK 0.1.0-preview trước đó ở schema 9 chưa gồm màn này; bản 0.2.0-preview dùng schema 12.

## Giá riêng và khuyến mãi

Source schema 13 có bảng giá trường/đại lý theo biến thể, danh bạ đại lý, giảm cố định/phần trăm/voucher, ngưỡng số món/tiền và ngày áp dụng; mặc định không cộng dồn. Hóa đơn giữ revision; API tính lại từ lịch sử được duyệt. 74 test Flutter và 57 test API đạt, analyze/typecheck/lint/Worker dry-run đạt. Xem phase-5-commercial.md. Gói preview 0.2.0 trước đó vẫn ở schema 12.

## May riêng

Source schema 14 có phiếu MR/số đo/phụ thu cấu hình, hẹn trả, trạng thái append-only, đặt cọc/thu nợ và phiếu đo PDF; không trừ kho hàng sẵn. 89 test Flutter và 69 test API đạt. Xem phase-6-tailoring.md. Bản ZIP/APK 0.2.0 trước đó chưa gồm phần này.

## Đổi size, đổi trả và hủy HD

Source schema 15/16 có DT nhận lại/đổi hàng, giữ giá sau ưu đãi khi đổi size, cấn nợ/thu hoàn, công nợ mới, hủy HD đúng quyền và PDF. 106 test Flutter và 83 test API đạt ở mốc đầu; bổ sung kiểm thử D1 Free sau đó. Xem phase-6-returns.md. Gói preview 0.2.0 trước đó vẫn schema 12.

## Nhật ký, sao lưu và xuất dữ liệu

Đã có audit append-only/hash chain, biên nhận cloud không sửa hash gốc, cursor riêng cho chủ/quản lý, tìm theo người/máy/mã/chứng từ/thời gian/mức độ, xem chi tiết và xuất XLSX/PDF; từ hóa đơn có đường dẫn lịch sử. XLSX thật, giữ tiền nguyên và chuỗi bắt đầu bằng `=` dưới dạng văn bản.

Đã có snapshot SQLite khi đang mở, integrity/SHA256, ZIP và AES-GCM tùy chọn, cấu hình giờ/thư mục/rotation, sao lưu bù lịch/khi thoát/trước nâng cấp, diễn tập kiểm tra hàng tuần. Android chạy nền/thoát cưỡng bức không bảo đảm thực thi đúng giờ; ứng dụng bù lịch khi mở lại.

Restore kiểm tra mật khẩu/checksum/danh tính, xác nhận hai lần và lý do; backup hiện trạng, giữ outbox/audit, từ chối nhánh audit hoặc hàng đợi cùng ID khác nội dung. Có journal phục hồi thao tác đổi file khi khởi động lại. Chặn nghiệp vụ đến khi kéo hết cloud và nâng counter. Chưa nghiệm thu mọi tình huống mất điện thật, backup cloud mã hóa, retention cloud hoặc cảnh báo tổng hợp toàn hệ thống.

## Các việc còn lại tại mốc cũ (lịch sử)

- Hoàn thiện bàn giao nhân viên giữa cửa hàng và phân bổ/chuyển tồn an toàn; đăng ký/duyệt/thu hồi máy và tạo chi nhánh đã có ở source 18.
- Nghiệm thu tích hợp trường/học sinh/combo/ưu đãi trên thiết bị thật và D1.
- Nghiệm thu chuyển kho/giữ hàng/may riêng/đổi trả trên thiết bị thật và quy trình bàn giao khi máy mất/thu hồi.
- Hoàn thiện bảng lương/phiếu lương, dashboard và báo cáo; Web/PWA quản lý online. Hồ sơ/phân quyền và chấm công đã có; công thức lương đã kiểm thử riêng, chưa phát hành kỳ.
- Backup cloud, telemetry hạn mức thực tế, nghiệm thu bảo mật/tải/restore, hướng dẫn và bộ cài cuối cùng.

## Chạy thử hiện tại

Ở gốc repository chạy `./scripts/dev.ps1`. Script đọc `.env`, migrate D1 local và mở Flutter. Tài khoản admin dùng mật khẩu đã cấu hình trong `.env`; không có mật khẩu mặc định trong source. Kiểm tra bằng `./scripts/check.ps1`; mô phỏng tải bằng `cd api; npm run simulate`.

Kiểm thử bao phủ kho, mã chứng từ/rollback, snapshot, giá LWW, quyền/phiên, outbox theo nhân viên, reconcile sau restore, PDF/tem, thanh toán/công nợ và XLSX. Báo cáo số test/build chỉ áp dụng cho lệnh đã chạy thành công ở mốc tương ứng, không thay cho nghiệm thu các mục còn thiếu.

## Mốc kiểm chứng 0.2.0

53 test Flutter và 36 test API đạt; Flutter analyze, API lint/typecheck và Worker dry-run đạt. Nâng D1 local qua migration 12 thành công. Windows release và Android APK 0.2.0 (versionCode 2) đã build thành công. APK xác minh chữ ký v2 và quyền Internet; vẫn ký bằng khóa debug. Smoke test HTTP trên runtime workerd local đạt bootstrap/challenge/login/từ chối credential sai/schema 12. Xem phase-5-combos.md để biết phạm vi; không coi đây là nghiệm thu toàn bộ phase 5.

Sau mốc đóng gói đã kiểm tra thêm nâng schema 9 → 12 với hóa đơn, đặt cọc/công nợ, sổ cái kho, bộ đếm và hàng đợi đang có: giữ nguyên dữ liệu và ràng buộc hóa đơn bất biến. Tổng cộng 54 ca Flutter đã đạt (53 ca toàn bộ + 1 regression nâng cấp bổ sung). Web release biên dịch thành công, nhưng màn quản lý online vẫn chưa hoàn thiện. ZIP đã xác minh 36 file theo manifest; ZIP/APK đều có migration 12 và SHA256 khớp.

## Mốc 0.3.0 / schema 16

Đã build Windows release 0.3.0+3. API 86 test đạt, lint/typecheck/dry-run và mô phỏng đạt. Flutter toàn bộ 106 test đạt ở mốc nghiệp vụ; nhóm 14 test migration/auth/sync/đổi trả và analyze đạt sau sửa D1 Free/schema 16. Hạn mức đọc/ghi mô phỏng vẫn là ước tính, chưa benchmark CPU cloud. Đã tạo ZIP Windows và APK 0.3.0-preview; kiểm tra 40 file ZIP theo manifest, SHA256 cả hai gói, schema 16 trong assets. APK xác minh chữ ký v2, versionCode 3 và quyền Internet; vẫn ký debug. Toàn bộ 106 test Flutter chạy lại đạt sau đóng gói; smoke HTTP workerd/schema 16 đạt. Chưa deploy.

## Đề xuất

Không bổ sung tính năng ngoài phạm vi đã duyệt. Cần đo D1 thực tế trước production: mô phỏng bảo thủ hiện chỉ còn khoảng 7,7% ngân sách ghi ở mức 900 hóa đơn/ngày × 4 dòng, chưa gồm tất cả module.


## Mốc source 0.4.0 — schema 18

Giữ hàng DH có hạn, tồn khả dụng, giải phóng/giao qua HD atomic; quản trị tạo chi nhánh, đăng ký/duyệt/thu hồi máy và phân công mới vào chi nhánh; danh tính/endpoint động trên bản cài mới. Có sửa lịch sử backup trước nâng cấp và kế thừa cấu hình mã hóa. Toàn bộ 119 test Flutter và 96 test API đạt; API lint/typecheck/Worker dry-run và Flutter analyze đạt. Smoke HTTP workerd trên database riêng đạt bootstrap/challenge/login/từ chối credential sai/schema 18; tạo chi nhánh/mời/claim máy/chặn bản cài khác/duyệt/đăng nhập tại chi nhánh mới đều đạt. Windows 0.4.0+4 build đạt, đã xác minh EXE và migration 18. APK 0.4.0 (versionCode 4) build đạt, chữ ký v2/Internet/3 kiến trúc và asset schema 18 đã kiểm tra; preview 0.3.0 trước đó vẫn schema 16. Xem phase-6-reservations.md, phase-7-device-enrollment.md và backup-upgrade-review.md. Chưa có chuyển kho, lương/báo cáo/Web quản lý hoàn chỉnh; chưa deploy cloud.


## Mốc source schema 19 — bảng size

Bảng size theo sản phẩm/dùng chung trong cửa hàng, khoảng cao/nặng cấu hình, gợi ý tất cả size khớp và UI mobile. Toàn bộ 128 test Flutter và 103 test API đạt; Flutter analyze, API lint/typecheck/dry-run và migration D1 local 19 đạt. Xem size-rules.md. Source đang ở 0.5.0+5; chưa đóng gói 0.5.0. Gói 0.4.0 đã kiểm tra 42 file manifest/ZIP và checksum ZIP/APK, vẫn schema 18. Web 0.4.0 build đạt nhưng chức năng quản lý online vẫn chưa triển khai; không coi build là nghiệm thu Web.


Sau mốc schema 19 bổ sung sửa ngày mã chứng từ: counter/code lấy mốc issued_at thay vì đọc clock lần nữa khi đã qua nửa đêm Việt Nam. 20 test nghiệp vụ liên quan đạt, có regression cả 5 loại mã HD/MR/DH/DT/CK reset ngày độc lập. Chuyển kho đang ở thiết kế transfers-implementation.md, chưa triển khai nghiệp vụ CK.


## Mốc source schema 20 — chuyển kho

CK xuất/giao/nhận, máy đích chỉ định, projection theo store, kiểm đếm thiếu/dư/0, snapshot giá vốn và outbox causal. Toàn bộ 137 test Flutter và 108 test API đạt; analyze/lint/typecheck/dry-run và D1 local migration 20 đạt. Smoke HTTP workerd hai chi nhánh đạt luồng chuyển kho/nhận thiếu/replay/scope projection. Xem transfers.md. Source 0.5.0+5, chưa đóng gói lại; preview 0.4.0 vẫn schema 18. Chưa có payroll/dashboard/Web quản lý hoàn chỉnh hoặc backup cloud.

## Mốc source schema 21 — chấm công và bảo vệ phiên

Đã có chấm công append-only, phản hồi từ chối kỳ khóa khi sync, feed riêng theo quyền, che dữ liệu lương/bí mật trong audit, đóng màn riêng tư khi đổi quyền, thanh đồng bộ xuyên các route và hàng rào schema tương thích. Xem attendance-session.md cho kiểm chứng và giới hạn. Chưa phát hành bảng lương/phiếu lương; payroll-design.md vẫn là thiết kế cho các phần đó.

Toàn bộ 157 test Flutter / 125 test API đạt; Flutter analyze, API typecheck/lint/Worker dry-run và D1 local schema 21 đạt. Smoke HTTP workerd/database riêng đạt bootstrap/đăng nhập, quản trị/đăng ký/duyệt máy, CK hai cửa hàng với nhận thiếu/replay/projection, chấm công/replay/feed riêng và chặn client cũ. Không đo CPU production hoặc triển khai cloud. Lõi lương theo công/hoa hồng/thưởng có 7 test chung mỗi nền tảng; xem payroll-calculation.md, chưa có màn/bảng lương.

Build cuối Windows 0.5.0+5, Android APK 0.5.0/versionCode 5 và Web release đạt. EXE/version/schema 21 và APK chữ ký v2/quyền Internet/3 kiến trúc đã kiểm tra; APK ký debug. Web biên dịch được nhưng chưa có chức năng quản lý online hoàn chỉnh. Phạm vi đóng gói: preview-0.5.md; chưa nghiệm thu dữ liệu thật.

Đã đóng ZIP/APK preview 0.5.0: 45 file ZIP xác minh theo manifest hash/length; EXE và migration 21 khớp bản build/source, APK đủ 3 kiến trúc; SHA256 hai gói khớp sidecar. Preview 0.4.0 cũ vẫn schema 18 và không bị thay đổi. Không có server thử hoặc Gradle daemon được chủ động giữ chạy sau kiểm chứng.

## Mốc source schema 22 — lương và phiếu lương

Cấu hình CAS, private outbox/feed, đối soát/checkpoint ngày, chốt/hủy/phát hành lại, khóa công, cờ giao dịch tới muộn, bảng lương toàn cửa hàng theo tháng và PDF A5 đã có. 166 test Flutter / 129 test API, analyze/typecheck/lint/Worker dry-run, D1 local migration 22 và build Windows release 0.6.0+6 đạt. Smoke HTTP workerd toàn luồng lương đạt; PDF đã kiểm tra trực quan một trang. Xem payroll.md. Chưa đóng gói source 0.6.0; ZIP/APK 0.5.0 vẫn schema 21. Không deploy cloud.

## Mốc source schema 24–25 — báo cáo cloud và Web online

Xem reports-cloud-web.md: 181 Flutter / 140 API đạt, build Windows/Web schema 25, workerd HTTP và Chrome release đăng ký/đăng nhập/dashboard/thu hồi phiên đạt. Hạn chế bộ test Chrome iframe được ghi rõ. Preview 0.5.0 vẫn schema 21. Pipeline backup cloud chuẩn bị, 7 test Python gồm GPG thực và restore SQL Wrangler local đạt; chưa chạy cloud/GitHub thật. Source hiện đã sang schema 26 cho QR chuyển khoản, đang kiểm chứng; chưa đóng gói lại.


## Mốc schema 27–28 — ảnh, QR, hạn mức và bàn giao

Schema 27: ảnh sản phẩm nén/cache SQLite, R2 tùy chọn, tài khoản/QR chuyển khoản, bảng cảnh báo hạn mức cloud. Windows/Web build schema 27 đạt; Worker HTTP D1/R2 local đạt. Schema 28: bàn giao quyền chờ máy drain queue, frozen interactive, current/issued RBAC, chốt nguyên tử và thu hồi grant. Toàn bộ 195 test Flutter/155 test API, analyze/typecheck/lint và 10 test backup Python đạt. HTTP workerd schema 28 đạt, gồm hóa đơn cũ gửi trong khi bàn giao và hai ACK thiết bị. Xem media-bank-usage.md và staff-handoff.md. Source schema 29 đang tích hợp; chưa đóng gói bản 0.6.0. Chưa chạy cloud thật.

## Preview 0.6.0+6 — schema 29

201 test Flutter, 163 test API và 10 test backup Python đạt; analyze/typecheck/lint/Worker dry-run đạt. Ngắt tiến trình thật trước/sau commit SQLite xác nhận mã 001/002, replay, kho, audit và outbox. Windows/Web/APK release build đạt; APK versionCode 6, v2, Internet và ba ABI đạt. Chrome release đã kiểm chứng enrollment/login/dashboard/catalog/lương online/audit desktop/mobile/revoke, không JS exception. Xem preview-0.6.md và store-settings-web-management.md. Source tiếp tục kho lưu trữ audit; không coi bản chạy thử là nghiệm thu hoàn tất hoặc cloud production.

## Source 0.7.0+7 — schema 30

Archive audit có file private/checkpoint/receipt/guard và tiếp tục chain/replay; importer cloud phục hồi bind dữ liệu lớn chỉ staging. Toàn bộ 204 test Flutter, 169 test API, 19 test Python đạt; workerd D1/R2 và Chrome release desktop/mobile/private-route revoke đạt. Windows/Web/APK 0.7 build cuối đạt. Windows ZIP 66 file/Web ZIP 75 file manifest khớp checksum; APK schema 30/versionCode 7/v2/Internet/ba ABI đạt. Process kill schema 30 đã kiểm chứng trọn lượt. Xem audit-archive-cloud-restore.md và preview-0.7.md. Còn setup/nghiệm thu cloud, GitHub, khóa ký và máy thật; không tự deploy/push/kích hoạt phí.

Bổ sung bộ cài Windows per-user và CRT app-local: đã kiểm thử lifecycle cài/sửa/nâng/hạ/chặn khóa/gỡ giữ dữ liệu fixture. ZIP có 66 tệp manifest. Xem windows-installer.md; chưa ký Authenticode hoặc nghiệm thu Windows sạch.

Lượt kiểm chứng hai file SQLite độc lập: 205 test Flutter đạt, analyze sạch; mất ACK/khởi động lại/replay/không vượt phân bổ đều đạt. Xem two-device-recovery.md. Chỉ đổi test/tài liệu; gói 0.7.0 không thay mã sản phẩm. Nghiệm thu phần cứng/cloud vẫn cần môi trường thật.

Kiểm tra môi trường phát hành 17/11: Git remote đọc được, Wrangler báo chưa xác thực, cấu hình production local và bộ biến ký Android chưa có; adb trống. Xem ../operations/environment-status.md để biết thao tác đăng nhập cần chủ tài khoản thực hiện. Chỉ đọc, không deploy/push; không chạy lại test vì không đổi mã.

Cập nhật sau đăng nhập Cloudflare: staging Web/Workers/D1 APAC schema 30 đã deploy, owner provision kiểm soát, 14 HTTP checks thực và restore D1→D1 84 bảng đạt; APK release mới ký bằng khóa ngoài repo đã build/verify. API 176 test đạt. Xem cloud-staging-release.md và ../operations/staging-access.md. R2 trả 10042/chưa bật, GitHub backup chưa kích hoạt, còn nghiệm thu thiết bị và sao lưu khóa do chủ giữ.

Ngày 18/11 chốt hồ sơ Native→Cloudflare E2E: 2 hóa đơn/2 mã, 3 payments/700.000đ, ledger/cache 7, nợ 0, QA sessions 0 và endpoint QA tắt. Khóa GPG ngoài repo đã chuẩn bị, diễn tập private-export→keyring mới→giải mã/restore đạt; 23 test Python đạt. Xem native-cloud-e2e-backup-key.md. R2 còn 10042, workflow chưa có trên main public và chưa push theo AGENTS; sao lưu định kỳ chưa hoạt động.

Hotfix Web 18/11 đã deploy: lưu/tự điền cặp ID sau đăng nhập trực tiếp, tương thích khóa cũ, không lưu token/mật khẩu/quyền; bỏ phản hồi login muộn khi đóng màn hình. 209 test Flutter/analyze đạt, Web build và Chrome/HTTPS đạt. Xem web-login-identity.md. Không migration/schema/native/API; R2/GitHub backup vẫn cần các điều kiện ngoài môi trường đã ghi.

Ngày 18/11 rà soát lại readiness: remaining-requested.md là backlog hiện hành, các ghi chú schema cũ là lịch sử. R2 còn activation-required/10042 và workflow backup trên main còn 404. Không đổi code, không có lượt test/build/deploy mới trong lần cập nhật này.

Ngày 18/11 sau quyền push riêng: 97666f7 đã lên main; GitHub CI 44309618580 completed/success (178 API, 26 Python; Flutter analyze/test, crash recovery, Windows/Web release build). Sửa gate đọc Environment sau khi job được gán; thiếu hai cờ không export/upload. R2 vẫn 10042 và tài liệu nhà cung cấp yêu cầu checkout/subscription, nên không kích hoạt trong quyền không bật thanh toán. Xem github-publish-backup.md.

Quyết định sau cùng 18/11: miễn phí toàn bộ, bỏ yêu cầu R2/subscription. free-operation.md ghi 37 test Python đạt và backup D1 mã hóa về Windows, giải mã/restore keyring mới đạt; Task Scheduler thực result 0 tạo ciphertext mới. Lịch 02:30/logon cần máy bật/đăng nhập/mạng. Backup độc lập ngoài máy và phần cứng thực vẫn chưa nghiệm thu. Không deploy hoặc sửa nghiệp vụ.

CI cuối phương án không R2: 44318069680 completed/success cho b6f79bb, 178 API/37 Python/209 Flutter, analyze/crash-recovery/build Windows/Web đạt. Task Windows vẫn Ready/result 0, Verify ciphertext do task tạo đạt. Không dùng R2, không deploy hoặc bật phí.

Ngày 22/11 tiếp tục Web theo master prompt: đăng nhập/dashboard/danh mục/audit/nhân viên/quản trị/hạn mức/giới hạn menu thu ngân đã kiểm bằng browser riêng/local QA. Sửa ký hiệu tiền tệ bị lặp trong danh mục và lương Web. 18 Flutter scoped/17 API agent test đạt; format/analyze sạch, Web build 108,3s, reload screenshot đúng. Không commit/push/deploy. Xem web-qa-20261122.md. Chưa nghiệm thu Safari hoặc export file qua browser.

Ngày 22/11 tiếp tục Web export: 4 file download thật (tồn/rỗng × XLSX/PDF), đọc/đối soát nội dung và PDF render đạt; unauth export 401, 4 audit yêu cầu, 0 stock_movements. 6 Flutter scoped test đạt. Không lỗi ứng dụng mới, không đổi code/build/commit/push/deploy. Xem web-export-qa-20261122.md; Safari/Excel desktop/báo cáo nhiều trang chưa nghiệm thu.

Ngày 22–23/11 hoàn tất Web phân trang: sửa dùng cursor cũ sau đổi bộ lọc và giữ cuộn cuối trang khi chuyển tiếp. 14 Flutter scoped/5 API đạt, format/analyze sạch; Web build cuối 95,3s và browser 390×844 đạt đến trang cuối. HTTP local 251 biến thể/6 trang không mất/trùng; fixture QA riêng, không cloud/emulator. Đã logout/dừng server, không commit/push/deploy. Xem web-pagination-qa-20261123.md. Ưu tiên tiếp: export báo cáo nhiều trang; chưa nghiệm thu Safari.

Ngày 23/11 kiểm chứng export nhiều trang: browser local tải Excel đủ 251 dòng/8 cột và PDF 11 trang, assertions tên/thứ tự/kiểu số/tiêu đề/số trang đạt; Poppler render/xem cả 11 trang đạt. Web Xem thêm 200→251 tới dòng cuối; audit tăng 4→6 yêu cầu xuất, ledger vẫn 0. Không sửa code/chạy lại suite/build/commit/push/deploy. Xem web-multipage-export-qa-20261123.md. Tiếp theo: báo cáo Web có giao dịch/giá trị dương và lọc cửa hàng; Safari/Excel desktop còn chưa nghiệm thu.

Ngày 23/11 Web tài chính: fixture local 3 HD/1 DT/4 payments/6 bút toán kho; HTTP và browser từng chi nhánh/tổng/trường khớp doanh thu toàn hệ thống 520.000đ, lãi gộp 270.000đ, nợ 100.000đ. Excel/PDF tải thật tiền dương đúng, render đạt; 9 API test scoped đạt. Kho 8/4, FK sạch, browser đã logout/dừng QA; query phiên cũ được đính chính ở phase audit. Không sửa mã/build/commit/push/deploy, không coi seed báo cáo là POS/sync E2E. Xem web-financial-qa-20261123.md. Ưu tiên Web tiếp: lương/nhân viên và quyền trên dữ liệu QA.

Ngày 23/11 Web lương: sửa dùng cursor kỳ cũ sau đổi tháng, widget regression red→green. 7 Flutter/15 API scoped đạt, format/analyze sạch, Web release build 207,9s đạt. HTTP và browser dự tính 161.000đ đúng; HTTP history 20+1, browser xem phiếu hủy/cuối và tháng 10 100.000đ, nhân viên đúng vai trò. Thu ngân nhận 403 lương/preview/staff; FK sạch, browser logout; query phiên được đính chính ở phase audit. Chỉ fixture đọc/tính, không chốt/hủy thật hoặc commit/push/deploy. Xem web-payroll-qa-20261123.md. Ưu tiên Web tiếp: audit/phân trang/hết phiên trên QA.

Ngày 23/11 Web audit/phiên: sửa cursor theo 8 bộ lọc, regression red→green; 7 Flutter/12 API scoped đạt, analyze sạch, build 92,6s và browser đạt. HTTP 57 dòng/2 trang không trùng; thu hồi đúng phiên interactive của thiết bị web QA khiến API401/Web về đăng nhập. Đính chính query kind='web' trước đó không chứng minh active=0; đã cleanup và đếm đúng hai thiết bị QA đều 0 interactive. Không sửa/xóa audit, không commit/push/deploy. Xem web-audit-qa-20261123.md; tiếp theo tổng hợp nghiệm thu Web và backlog.

Ngày 23/11 tổng hợp Web/backup: 28 Flutter test tích hợp liên quan đạt. Phát hiện backup task bị ngắt và lock sót từ 22/11; bản cũ checksum/giải mã-restore vẫn đạt. Xác nhận task dừng/không còn tiến trình, giữ/đổi tên lock, chạy lại task staging 19:17 result 0, ciphertext mới 14.752 bytes/checksum/readback/fresh-keyring restore schema 30 đạt. Không R2/phí mới, không đổi lịch/production hoặc commit/push/deploy. Backlog cập nhật 23/11; bản sao ngoài máy/phần cứng/Safari chưa nghiệm thu. Xem web-readiness-backup-20261123.md. Tiếp theo kiểm bộ bàn giao local, không tự phát hành.

Ngày 23/11 bộ bàn giao local: Windows 66 file/CRT/schema30, setup/preview APK, release APK và Web staging ZIP hash đạt; Web staging manifest 76 file đúng. Sửa packager staging chặn bản thiếu API origin staging/localhost, thiếu config và HTTP trước ghi gói; test cách ly red→green 5/5, thêm vào Windows CI nhưng chưa push/chạy CI mới. Không tạo gói thay thế hoặc deploy. Xem web-package-guard-20261123.md; còn bàn giao ngoài máy/phần cứng/Safari/phát hành riêng.

Ngày 24/11 sửa cuộn nhật ký Web: key theo loadedFilter/cursor đưa trang mới về đầu, không mất bộ lọc. Regression red→green, 8 Flutter scoped/format/analyze sạch, Web build 82,3s và browser 390×844 đạt; chi tiết và tìm entity vẫn đúng, logout/query phiên Web QA=0/dừng server. Không API/schema/commit/push/deploy. Status backup vẫn bản task 23/11 result 0, chưa thấy lượt lịch mới, không chạy lặp. Xem web-audit-scroll-qa-20261124.md.

Ngày 24/11 chỉnh header Nhân viên bằng Wrap, giữ nghiệp vụ/quyền. Format/analyze sạch, Web build 82,7s/browser320–390–1280px đạt, logout/query QA=0/dừng server. Không chạy lại toàn suite/test bố cục lặp, không commit/push/deploy. Inventory chưa có volume tháo rời; chờ người dùng cung cấp đích USB/ổ ngoài trước sao chép backup/khóa. Xem web-staff-layout-20261124.md.

Ngày 24/11 tạo source snapshot ngoài repo, gồm tracked/untracked không ignore và các sửa chưa commit; loại secrets/runtime/database/build. CRC/manifest/hash và cây giải nén thật khớp. Không sửa nghiệp vụ/chạy lại app test hoặc commit/push/deploy. Đây vẫn là bản sao cùng máy, chưa thay USB/khóa độc lập. Xem source-snapshot-20261124.md và artifact proof tương ứng.

Ngày 24/11 kiểm tích hợp sau sửa cuộn audit/header nhân viên: 29 Flutter test/9 file, 5 API danh mục, 5 test packager đạt; analyze 7 file sạch và git diff --check đạt. Không lỗi mới trong phạm vi kiểm, chỉ cập nhật tài liệu hiện có; không chạy lại toàn suite/build/browser/backup, không commit/push/deploy. Xem bổ sung trong web-readiness-backup-20261123.md. Phần còn lại cần đích sao lưu ngoài máy và nghiệm thu thiết bị thực, không thêm module mới.

Ngày 24/11 rà lệnh chạy local phát hiện dev.ps1 ghi đè toàn bộ .dev.vars khi có mật khẩu bootstrap. Đã sửa giữ binding/khóa khác, quote giá trị và thay file qua temp đã ignore; 3/4 test lỗi trước sửa, 8/8 fixture test đạt sau sửa, thêm Windows CI local. Không khởi động app/database thật, không build/commit/push/deploy. Xem dev-launcher-20261124.md.

Ngày 24/11 tiếp tục luồng Web một lệnh: dev.ps1 chưa truyền API_URL cho WebPortal. Đã nối API_BASE_URL từ môi trường/.env, mặc định localhost:8787 vào Flutter Chrome/web-server; Windows giữ đối số cũ. Hai regression lỗi trước sửa, 11/11 test launcher đạt sau sửa; chỉ fixture/stub, không browser/build/cloud hoặc dữ liệu thật. Cập nhật README và bổ sung dev-launcher-20261124.md.

Ngày 24/11 kiểm vòng đời launcher: lỗi chuyển thư mục app xảy ra ngoài try/finally làm API đã tạo không được dọn. Đã đưa bước này vào vùng bảo vệ và chỉ pop khi push thành công; regression lỗi trước sửa, tổng 15/15 test fixture/stub đạt sau sửa. Kiểm đúng PID/cây tiến trình qua stub, không tạo/kill API thật, không build/commit/push/deploy. Giới hạn kill PowerShell/mất điện ghi trong dev-launcher-20261124.md.

Ngày 24/11 kiểm bổ sung launcher với cây cmd→npm fixture→Node HTTP thật trong repo tạm: hai case thoát thường/lỗi Flutter giả lập đạt, HTTP trước thoát đúng, sau thoát PID Node dừng/cổng đóng, Node đối chứng độc lập còn sống rồi dọn bằng handle riêng. Không đổi mã sản phẩm/chạy lại suite/build/browser/cloud hoặc dữ liệu thật, không commit/push/deploy. Proof dev-process-real-20261124.json; xem dev-launcher-20261124.md.

Ngày 24/11 launcher chạy Flutter Web/Workers thật trên bản sao QA: đủ 30 migration local, health schema30, browser đăng nhập tự điền API đúng/console không lỗi tại lúc kiểm. Sửa web-server mặc định nghe 0.0.0.0 thành localhost; 15/15 launcher test đạt. Lượt chạy lại Web ::1/API127.0.0.1, HTTP200; gửi q qua PTY exit0, Worker dừng/cổng đóng. Không login/duyệt máy hoặc release build/commit/push/deploy, không dữ liệu thật/phí mới. Xem dev-launcher-20261124.md và screenshot/proof launcher-web-real-20261124.

Ngày 24/11 tiếp tục Web login/quyền bằng launcher thật: seed owner/cashier và thiết bị QA riêng, 17 HTTP assertions đạt; browser chủ dashboard/menu đầy đủ, thu ngân chỉ đổi mật khẩu, cả hai logout về login. Token logout401/syncWeb403, console không lỗi tại lúc kiểm; SQLite read-only xác nhận 0 interactive Web QA chưa thu hồi/FK sạch/quick_check ok/ledger0. Đóng tab/q exit0/cổng đóng. Không lỗi/mã sản phẩm mới, không toàn suite/build/commit/push/deploy hoặc phí mới. Xem web-launcher-auth-20261124.md.

Ngày 24/11 tiếp tục enrollment Web: origin QA mới8081 đăng ký bằng GUI/mã mời API, pending bị chặn login; duyệt qua API rồi cùng browser vào dashboard; thu hồi qua API và Kiểm tra phiên đưa Web về login. Read-only DB xác nhận claimed/status/phiên0→1→0, FK/quick_check sạch/ledger0, toàn bộ phiên Web QA=0. Thiết bị mới revoked, clipboardQA xóa/tab đóng/q exit0/cổng8787–8081 đóng. Không mã sản phẩm/buildrelease/commit/push/deploy, chưa duyệt GUI/Safari. Xem bổ sung web-launcher-auth-20261124.md.

Ngày 24/11 hoàn tất kiểm nút mời/duyệt/thu hồi thiết bị GUI: G82/G83 thu hồi, G83 quá hạn bị enroll403; tạoG84 GUI/nhận mã API/duyệt GUI/login đúngscope/thu hồi GUI/login401. Audit đủ người/lý do, FK/quick_check sạch/ledger0; cuối lượt không phiên WebQA chưa hết hạn hoạt động, logout/q exit0/cổng đóng. Clipboard copy chưa nghiệm thu, không lỗi mã mới/toàn suite/buildrelease/commit/push/deploy hoặc phí. Xem web-device-gui-20261124.md.

Ngày 24/11 kiểm nốt clipboard: G85 GUI/native AX click Sao chép và Ctrl+V có đủ64 ký tự/bằng nhau/hash D1 khớp. Hủy biểu mẫu dán, không lưu token vào audit; G85thu hồi/chưaclaim, 0 phiên WebQA chưa hết hạn hoạt động/FK/quick_check sạch/ledger0, clipboard xóa/logout/q exit0/cổng đóng. Không lỗi/sửa mã sản phẩm/suite/buildrelease/commit/push/deploy; clipboard IAB đạt thay giới hạn lượt trước. Xem bổ sung web-device-gui-20261124.md và proof web-clipboard-20261124-proof.json.

Ngày24/11 kiểm backup sau thời gian gián đoạn: task14:33 result1/RuntimeError, bản02:49 còn checksum/giải mã-restore schema30 đạt. Auth/D1 hiệnexit0, log/taskhistory chưa đủ xác định gốc lỗi/trigger qua đêm. Chạy lại đúng task một lần14:54 result0, ciphertext14.752bytes/readback/sidecar/fresh-keyring restore cùng hash đạt. Không đổi lịch/xóa file/R2/commit/push/deploy, không test/build mới vì không đổi mã. Bản sao ngoài máy chưa xác minh; xem backup-readiness-20261124.md.

Ngày24/11 bổ sung chẩn đoán lỗi backup: free_d1_backup.py ghi failed_step allowlist và failed_at UTC, giữ nguyên exception type/cơ chế giữ dữ liệu và không log stderr/SQL/secrets. Regression trước5 lỗi, sau16 test đạt; CLI thật thiếu execute-cloud từ chối đúngprepare/exit1, không export, status/ciphertext thật giữ nguyên. Không sửa lịch/chạy thêmtask/commit/push/deploy hoặc phí; chưa xác định lỗi gốc14:33. Xem backup-diagnostics-20261124.md.

Ngày24/11 cập nhật source snapshot sau launcher/chẩn đoán backup và các lượt QA Web; tạo ZIP timestamp mới ngoài repo, giữ archive/proof cũ. Guard thêm WAL/SHM/.dev.vars*; CRC/manifest/hash/cây giải nén thật là kiểm chứng, không chạy lại app suite/build. Proof source-snapshot-20261124-refresh.json; vẫn cùng máy, không dữ liệu/secrets/commit/push/deploy hoặc phí. Xem bổ sung source-snapshot-20261124.md.

Ngày24/11 tạo Web staging candidate riêng từ snapshot497file, build release130,6s/packager78file manifest/hash/giải nén đạt; IAB đọc đủ API staging trên login-screen từ ZIP local, console0 lỗi, không đăng nhập/claim/cloudwrite. Gói ZIP15567534bytes tên timestamp riêng, hash d44de491d309bd4ab8a967dbf085e30339febcf3d94165d5848f0e9e74ca8bf8; stagingZIP cũ và rootQA mainJS không đổi. Guide kèm gói sửa bỏ yêu cầuR2 cũ, provenance ghi docs overlay. Không deploy/push/commit/Windows/APK/migration/phí, tab/server8082 đã đóng. Xem web-staging-candidate-20261124.md.

Ngày24/11 Windows portable candidate từ cùng snapshot: release build129,8s/exit0, ZIP20616544bytes/hash3c43316cc34ead73aa1d1af9051cd1b526c7449c4ca773fbca7cc3192fbb77ff,68file manifest/hash/giải nén đạt;17PE x64/30migration/CRT Microsoft và imports đủ. EXE0.7.0+7 NotSigned; chưa chạy/cài vì app dùng dữ liệu theo tài khoản Windows, cần máy sạch/testuser riêng. Gói cũ không đổi, hướng dẫn bỏ bucket mặc định cũ/cập nhậtAPK vàURLstaging. Không testnghiệpvụ mới/Android/emulator/cloudwrite/commit/push/deploy/phí. Xem windows-candidate-20261124.md.

Ngày24/11 Android candidate từ cùng snapshot: release343,3s/exit0, APK79076411bytes/hashd8e0af3fd7a2211c744a7d75920ec9da41d75868b07fa70d91a49d10df4a4fb8; v2 release/cert cũ/versionCode7/min24/target36/Internet/khôngdebuggable/3ELF ABI/30migration đạt. API staging default AOT từngABI, APK cũ giữ nguyên, không thay khóa hay sửa APK sau ký. Chưa cài/chạy/thiết bị/emulator/upload/commit/push/deploy/phí; cần testprofile riêng vì cùngpackage/signer. Xem android-candidate-20261124.md và proof tương ứng.

Ngày24/11 kiểm startup native: thêm3 test provider/SQLite file tạm và mock path/SecureStorage; DBtrống khôngseed, DBenrolled giữidentity/endpoint, hashkhác chặn bán cả phiênchủ còn hạn/giữhashcũ. Tổng7 test/3file liên quan đạt, format/analyze sạch. Thêm dev interface2.1.3 đãcache/offline, lock chỉ đổi classification; không sửa app runtime/khôngEXE/APK/emulator/cloud/commit/push/deploy/phí. Ba candidatehash giữ nguyên. Xem native-startup-20261124.md.

Ngày06/12 thiết kế lại Web PWA: hệ thống thiết kế dùng chung, đăng nhập mới, menu theo nghiệp vụ/quyền, trang Tổng quan/Kho hàng/Công nợ/May riêng, làm lại 9 màn cũ; analyze sạch, test trọng điểm đạt, đã đóng gói lại ZIP staging; chưa deploy. Xem docs/phases/web-redesign-20261206.md.

Ngày06/12 Web PWA dùng độc lập hoàn thiện nghiệp vụ: phiên khôi phục F5, quầy trình duyệt, bán hàng/hóa đơn/khách/kho/công nợ/đổi trả/giữ hàng/may riêng, rồi bổ sung chuyển kho, combo, trường-lớp-học sinh và bán theo trường, chấm công, in/PDF hóa đơn, bảng giá-khuyến mãi, bảng size, phụ thu may, in tem mã vạch, sao lưu & dữ liệu (xuất Excel có nhật ký). Gửi lại yêu cầu khi mất mạng không tạo giao dịch trùng; sửa mã quầy khi nhiều cửa hàng. API 53 file/200 test, tsc/analyze sạch, 33 test Flutter web_*; chưa merge main/deploy. Còn thiếu QR chuyển khoản, bàn giao nhân viên, QA trình duyệt thật. Xem docs/phases/web-operations-20261206.md.

Ngày 06/12 chốt Web PWA: tài khoản ngân hàng & QR, chuyển kho Web độc lập, chặn xung đột bảng size, sửa sao lưu tự động bị kẹt khóa từ 24/11 (đã chạy lại, kiểm khôi phục đạt), sửa 3 lỗi chỉ lộ trên trình duyệt thật (Phải thu = 0 do `1 << 52`, batch rỗng làm thanh toán 500, sắp tên có dấu), thêm môi trường QA dữ liệu mẫu `scripts/qa-web.ps1`. API 54 file/202 test, tsc/lint sạch, analyze sạch. Chưa merge main, chưa deploy. Xem mục 10–12 của docs/phases/web-operations-20261206.md.

Ngày 08/12 bấm thử các trang Web còn lại: sửa dữ liệu mẫu QA bị trống, sửa quầy trình duyệt làm treo khóa nhân viên/chốt lương, thêm cấu hình/chốt/hủy lương trên Web, sửa lỗi dart2js và vài lỗi hiển thị. API 55 file/203 test, analyze sạch. Chưa merge main, chưa deploy. Xem mục 13 của docs/phases/web-operations-20261206.md.
