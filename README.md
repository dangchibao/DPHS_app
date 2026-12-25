# Đồng phục Ngọc Thanh

Phần mềm POS và kho đồng phục học sinh Việt Nam, nhiều cửa hàng/thiết bị, Windows và Android offline-first. Web/PWA hỗ trợ bán hàng, quản lý và báo cáo khi có mạng. Tiền nguyên VND, UI tiếng Việt.

## Web 0.7.10+17 trên nhánh main

Mở [Mo-Web-DPHS.cmd](Mo-Web-DPHS.cmd) bằng cách nhấp đúp trong thư mục dự án trên Windows. Web và API chạy trên máy này với hai cửa hàng mẫu. Khi máy chủ đã chạy, vào [Đồng phục Ngọc Thanh](http://localhost:8080/). Xem tài khoản thử trong tệp riêng `artifacts/qa-web/TAI-KHOAN-QA.txt`. Chọn **Hỗ trợ nâng cao** ở màn đăng nhập để xem phiên bản. Không dùng dữ liệu thật. Xem [cách mở lại và các bước thử](docs/phases/web-main-20261224.md).

**25/12/2026 · [Hủy phiếu chuyển kho gửi nhầm](docs/phases/web-transfer-cancel-20261225.md)**. Trong **Chuyển kho**, bấm **Hủy phiếu** ở phiếu mà nơi nhận chưa xác nhận rồi ghi lý do. Hàng tự cộng lại vào quầy. Phiếu gửi tới máy Windows/Android thì vẫn để nơi nhận nhập 0.

**25/12/2026 · [Khách đại lý, thu gộp nợ, in phiếu, đổi giá hàng loạt và nhập danh sách lớp](docs/phases/web-completion-20261225.md)**. Chủ vào **Thông tin cửa hàng** nhập địa chỉ, số điện thoại để in lên phiếu và đặt mức giảm giá tối đa cho thu ngân. Khách nợ nhiều hóa đơn thì thu một lần bằng **Thu gộp**. Mỗi hóa đơn tối đa 48 dòng hàng. Khách chuyển khoản thì nhập đúng số phải thu.

**25/12/2026 · [Hủy đơn may và in phiếu may](docs/phases/web-tailoring-cancel-20261225.md)**. Chủ hoặc quản lý mở đơn trong **May riêng**, chọn **Hủy đơn** rồi nhập số tiền trả lại khách. Phần cọc còn lại cửa hàng giữ, nợ được xóa, tồn kho không đổi. Nhận đơn xong có thể in phiếu cho khách giữ. Cập nhật API và cơ sở dữ liệu lên schema 31 trước khi dùng bản Web này.

**25/12/2026 · [Tiền trong ca, kiểm kê, thẻ kho và nhiều size](docs/phases/web-shift-stock-20261225.md)**. Cuối ca, mở **Tiền trong ca** để đối chiếu két. Trong **Kho hàng**, chọn **Kiểm kê** rồi quét hoặc nhập số đếm được. Khi thêm sản phẩm, nhập nhiều size cách nhau bằng dấu phẩy. Nếu Web báo dữ liệu vừa được người khác sửa, mở lại để xem bản mới rồi sửa tiếp.

**25/12/2026 · [Giữ hàng, tiến độ may, đổi trả và chuyển kho](docs/phases/web-operations-20261225.md)**. Nếu mất mạng khi giải phóng hàng hoặc chuyển bước may, giữ hộp thoại và chọn thử lại để dùng đúng mã đã gửi. Khi tải danh sách lỗi, chọn **Thử lại** để xem tiếp cùng trang. Web kiểm tra số tiền đã xác nhận trước khi báo lưu phiếu đổi trả.

**25/12/2026 · [Lương, trường lớp, danh mục và bản xuất Excel](docs/phases/web-management-20261225.md)**. Nếu chốt lương hoặc lưu danh mục mà chưa có phản hồi, giữ hộp thoại và thử lại cùng yêu cầu. Khi sửa học sinh có lớp cũ đã ngừng, chọn lớp còn hoạt động. Bản xuất Excel bị giới hạn số dòng có chữ “chưa đủ” trong tên tệp.

**25/12/2026 · [Giỏ tạm, chuyển khoản, chấm công và tra hàng](docs/phases/web-review-20261225.md)**. Nếu Web cảnh báo chưa lưu được giỏ đầy đủ, giữ tab mở, kiểm tra dung lượng và chọn **Thử lưu giỏ**. Khi đổi ngân hàng hoặc số tài khoản, thay hoặc bỏ ảnh QR cũ. Chọn ngày cụ thể khi chấm công bù tháng trước.

**25/12/2026 · [Quét mã, tra khách và in tem](docs/phases/web-main-20261225.md)**. Quét mã vạch hoặc nhập mã hàng và nhấn Enter. Khi khách trùng tên, tìm theo số điện thoại hoặc lật trang trong danh sách gợi ý rồi bấm **Chọn**.

**24/12/2026 · [Thao tác quầy Web](docs/phases/web-counter-ux-20261224.md) · [Hướng dẫn nhanh và giao dịch chờ xác nhận](docs/phases/web-pwa-continued-20261224.md)**. Chọn **Hướng dẫn** hoặc dấu **?** ở cạnh tài khoản để xem cách dùng trang hiện tại. Nếu vừa gửi phiếu mà chưa có kết quả, giữ tab và thử lại cùng phiếu. Khi thấy **Đã lưu trên trình duyệt này**, bạn có thể đóng trình duyệt. Mở lại đúng địa chỉ trong cùng hồ sơ và đăng nhập đúng tài khoản, cửa hàng để [tiếp tục giỏ](docs/phases/web-cart-restore-20261224.md). Đăng xuất chủ động sẽ xóa các giỏ của quầy hiện tại.

**15/12/2026 · [Bán đồng thời, kho, chuyển kho và may riêng trên Web](docs/phases/web-counter-ops-20261215.md)**. Đã kiểm tra bốn phiên cùng bán một size trên Worker cục bộ. Kho hiển thị tồn dự kiến sau điều chỉnh, phiếu chuyển ghi số thiếu theo size và đơn may hiển thị tiền trả lại. Dùng cùng phiên bản Worker và Web.

**15/12/2026 · [Thu công nợ và kiểm tra báo cáo Web](docs/phases/web-collections-20261215.md)**. Nếu mất phản hồi sau khi thu tiền, giữ hộp thoại và chọn **Thử lại cùng khoản thu**. Trước khi tạo một khoản thu mới phải đối chiếu lịch sử nếu chưa biết kết quả. Bản Web này cần Worker cùng phiên bản.

**15/12/2026 · [Tìm hóa đơn và đọc số phiếu trên Web](docs/phases/web-document-codes-20261215.md)**. Nhập `#007` để tìm theo số, `HD007` cho hóa đơn hoặc `DT007` cho phiếu đổi trả. Kiểm tra ngày và quầy trước khi chọn. Mã đầy đủ vẫn có trong chi tiết và PDF.

**13/12/2026 · [Đăng nhập Web chỉ cần tài khoản + mật khẩu](docs/phases/web-login-20261213.md)** — không còn mã cửa hàng/mã trình duyệt.

**13/12/2026 · [Đổi size, danh mục và nhật ký Web](docs/phases/web-ops-qa-20261213.md)** · [Hướng dẫn quầy Web](docs/phases/web-counter-20261213.md) · [Kế hoạch UI/UX](docs/phases/web-ux-plan-20261213.md) · [Các nghiệp vụ Web hiện có](docs/phases/web-operations-20261206.md)

Quầy Web tự lưu giỏ trên trình duyệt, nhận lần lượt các lượt quét và kiểm tra lại giá trước khi thu tiền. Nếu mất phản hồi sau khi gửi, giữ nguyên tab và chọn **Thử lại cùng đơn**. Bản đang kiểm thử cục bộ cần dùng cùng phiên bản Worker. Chưa triển khai lên Cloudflare.

Khi đổi size cùng mẫu, kiểm tra **Cách tính giá đổi** để giữ giá khách đã mua. Trước khi xác nhận, kiểm tra tiền thu thêm, tiền hoàn và công nợ. Nếu chưa nhận được phản hồi, chọn **Thử lại cùng phiếu** ngay trong tab đang mở.

Đã [kiểm lưu danh mục trực tiếp trên browser](docs/phases/web-catalog-browser-20261129.md): chạm ngoài/Escape không đóng khi đang lưu;503 giữ form, retry cùng payload,ACK đóng và refresh đúng. POST2/GET2, idle Escape vẫn đóng/console0. Dùng fixture bộ nhớ, không ghi cloud; gói Web102734Z giữ nguyên hash, chưa deploy.

Bản Web ngày 29/11 có [gói bảo vệ hộp thoại đang lưu danh mục](artifacts/releases/ngoc-thanh-web-0.7.0-staging-candidate-20261129T102734Z.zip), gồm cả sửa báo cáo và phiên trước. Đã kiểm tra 18/18 ca, phân tích mã, build và giải nén. [Phạm vi và giới hạn](docs/phases/web-catalog-save-20261129.md).

Đã [kiểm phục hồi báo cáo trực tiếp trong browser](docs/phases/web-report-browser-20261129.md):200.000đ → lỗi503 bỏ dữ liệu/nút xuất → tải lại330.000đ; ngày sai cũng bỏ dữ liệu, sửa ngày thì phục hồi. Callback Excel/PDF kiểm3 lần, console0; dùng fixture HTTP, không tải file thật hoặc ghi cloud. Gói Web101435Z giữ nguyên hash, chưa deploy.

Web candidate sửa báo cáo29/11: [gói chứa sửa báo cáo khi tải lại](artifacts/releases/ngoc-thanh-web-0.7.0-staging-candidate-20261129T101435Z.zip). Không còn giữ số liệu/nút xuất cũ nếu lần tải mới lỗi mạng hoặc sai ngày; tải thành công lại thì cho xuất. **11/11 test liên quan/analyze sạch**, Web build/78manifest/hash/giải nén đạt, chưa deploy. [Hồ sơ và giới hạn](docs/phases/web-report-reload-20261129.md).

Đã kiểm bổ sung [phiên Web qua HTTP loopback thật](docs/phases/web-session-http-20261129.md): **4/4 tình huống trong browser đạt**, server đối chiếu đúng12 sự kiện nhận/nhả/trả401;3 unittest server/analyze sạch. Đây là fixture mạng cục bộ, không phải xác thực Workers/D1 thật. Gói Web hiện có giữ nguyên hash, chưa deploy.

Ưu tiên Web29/11: [sửa 401 đến muộn làm mất phiên mới](docs/phases/web-session-race-20261129.md), **20/20 test liên quan đạt**, analyze sạch. Có [Web candidate mới](artifacts/releases/ngoc-thanh-web-0.7.0-staging-candidate-20261129T095748Z.zip): build release/manifest78file/giải nén và smoke login IAB đạt, chưa deploy. Đã bổ sung [4/4 kiểm tra phiên chạy trong browser](docs/phases/web-session-browser-20261129.md) bằng entrypoint QA riêng/HTTP giả lập; không dùng test runner Chrome bị stalled. Gói native trước chưa chứa sửa CloudApi này.

29/11: [sửa kiểm chứng restore khi mở lại](docs/phases/restore-recovery-safety-20261129.md): DB đã đổi tên phải khớp checksum journal; trạng thái đủ ba file hiện tại/chờ/cũ bị chặn để giữ dữ liệu. Hai regression tái hiện lỗi cũ; **19 test journal/backup/startup đạt**, analyze sạch. Đã build Windows candidate mới bên dưới; chưa phát hành hoặc build APK mới.

Đã có [Windows candidate chứa bản sửa restore29/11](artifacts/releases/ngoc-thanh-windows-0.7.0-staging-candidate-20261129T094040Z.zip): build/manifest68file/giải nén thật/17PE x64/30migration và dấu hiệu bản sửa trong AOT đạt, gói cũ không đổi. Thêm kiểm startup khi journal lỗi, **16/16 test startup+journal đạt**, analyze sạch. **APK mới bị chặn do SDK/NDK thiếu và giấy phép NDK chưa được chấp nhận**; chưa cài/chạy EXE hoặc đổi cloud. [Phạm vi và điều kiện thử](docs/phases/native-restore-delivery-20261129.md).

24/11: [kiểm phục hồi journal](docs/phases/restore-journal-20261124.md) tại các checkpoint đổi tên, checksum sai/đường dẫn sai và dữ liệu hỏng. 8 test mới, chạy chung bộ backup đạt **13/13**, analyze sạch. Chỉ thêm test/tài liệu; chưa mô phỏng cắt điện thật hoặc thay nghiệm thu bản sao ngoài máy.

24/11: [Web staging candidate](artifacts/releases/ngoc-thanh-web-0.7.0-staging-candidate-20261124T081648Z.zip) đã build release từ source snapshot,78 file manifest/hash/giải nén và login-screen local đúng API staging đạt. **Chưa deploy**, không thay gói staging cũ/QA build/Windows/APK. [Phạm vi và cách dùng](docs/phases/web-staging-candidate-20261124.md).

Đã có [Windows portable candidate](artifacts/releases/ngoc-thanh-windows-0.7.0-staging-candidate-20261124T082747Z.zip): build release/68file manifest/giải nén/17PE x64/30migration/CRT imports đạt. **Chưa chạy EXE hoặc cài đặt**, chưa Authenticode; chỉ thử trên máy sạch/tài khoản Windows QA riêng. [Phạm vi](docs/phases/windows-candidate-20261124.md). Gói cũ giữ nguyên, không deploy hoặc phí mới.

[Android candidate ký release](artifacts/releases/ngoc-thanh-android-0.7.0-staging-candidate-20261124T083931Z.apk) đã build/chữ ký v2/cùng chứng thư cũ/versionCode7/3ABI/30migration/Internet đạt. **Chưa cài hoặc chạy trên điện thoại**, không emulator. Chỉ thử trên thiết bị/profile QA riêng, không gỡ app có dữ liệu thật. [Phạm vi](docs/phases/android-candidate-20261124.md); APK cũ giữ nguyên, chưa xuất bản.

[Kiểm startup native](docs/phases/native-startup-20261124.md): thêm3 case provider/SQLite tạm, tổng7 test liên quan đạt/analyze sạch; giữ cấu hình đã đăng ký và chặn bán khi sai danh tính. Không sửa logic app hoặc chạy EXE/APK thật; ba candidate giữ nguyên hash.

Bổ sung kiểm khóa SQLite giữa hai tiến trình Windows: khóa đang giữ thì provider từ chối mở và chưa tạo DB; nhả khóa thì mở lại/quick_check đạt. Lượt mới **4 test startup đạt**, analyze sạch; chỉ thêm test, chưa thay nghiệm thu EXE thực tế. [Hồ sơ](docs/phases/native-startup-20261124.md#bổ-sung-khóa-file-giữa-hai-tiến-trình).

Đã kiểm thêm vòng đời khóa: đóng SQLite với releaseLock=false vẫn chặn tiến trình khác; nhả rõ ràng hoặc đóng bình thường mới mở khóa. Gọi close/nhả lặp an toàn; 4 test startup/analyze đạt. Đây là kiểm cơ chế khóa, chưa chạy restore hoàn chỉnh hoặc EXE thật.

24/11: [kiểm lại backup staging](docs/phases/backup-readiness-20261124.md): phát hiện lượt14:33 lỗi, bản02:49 còn khôi phục được. Chạy lại task một lần14:54 result0 và giải mã/restore đúng bản mới đạt. Không đổi lịch/R2/phí; nguyên nhân lỗi cũ và bản sao ngoài máy vẫn chưa xác minh.

Đã bổ sung [chẩn đoán backup](docs/phases/backup-diagnostics-20261124.md): lỗi tương lai ghi bước thất bại/thời điểm UTC, không lộ stderr/SQL/secrets. 16 test đạt; không đổi lịch hoặc chạy thêm backup trong lượt sửa này.

Đã cập nhật [snapshot mã nguồn chưa commit](docs/phases/source-snapshot-20261124.md) sau các sửa launcher/chẩn đoán backup và các lượt QA Web. ZIP mới có manifest/hash và kiểm giải nén; giữ bản cũ, không kèm database/secrets/Git metadata. Vẫn cùng máy; chưa thay bản sao ngoài máy.

24/11: [kiểm tra tích hợp sau các sửa Web](docs/phases/web-readiness-backup-20261123.md#kiểm-tra-tích-hợp-bổ-sung-24112026): 29 Flutter test/9 file, 5 API test danh mục và 5 test đóng gói đạt; analyze 7 file sạch. Không phát hiện lỗi mới trong phạm vi này; bản sửa chưa phát hành.

24/11: [sửa cuộn nhật ký khi chuyển trang](docs/phases/web-audit-scroll-qa-20261124.md), 8 test Flutter liên quan/analyze/Web build và browser mobile đạt. Danh sách mới về đầu, bộ lọc/chi tiết giữ đúng; bản sửa vẫn local, chưa phát hành.

24/11: [bố cục Nhân viên](docs/phases/web-staff-layout-20261124.md) đã gọn trên Web 320px/390px/desktop; analyze/build và kiểm browser đạt. Không thay quyền, chưa deploy; sao lưu ngoài máy còn chờ ổ đích do chủ cung cấp.

24/11: [bản sao mã nguồn chưa commit](docs/phases/source-snapshot-20261124.md) đã đóng gói ngoài repo và kiểm CRC/manifest/giải nén/hash toàn bộ file. Không kèm dữ liệu thật, secrets hoặc Git metadata; vẫn cùng máy, chưa thay backup độc lập.

Trạng thái gần nhất 23/11: [tổng hợp nghiệm thu Web và backup](docs/phases/web-readiness-backup-20261123.md), [backlog hiện hành](docs/phases/remaining-requested.md). 28 test tích hợp Web liên quan đạt; các sửa Web mới còn local. Đã xử lý khóa backup sót sau lần bị ngắt, chạy task staging và giải mã/restore bản mới đạt. Chưa xác minh bản sao ngoài máy hoặc nghiệm thu thiết bị thật; không deploy production.

[Bộ bàn giao và guard đóng gói](docs/phases/web-package-guard-20261123.md): gói 0.7.0 cũ còn nguyên hash/manifest; nhánh đóng Web staging nay chặn build chưa chứa API origin staging đã cấu hình trước khi ghi gói. 5 test PowerShell qua Python đạt, đã thêm vào CI local; chưa push/chạy CI mới.

## Stack
Flutter 3.50 / Dart 3.14, Riverpod, Drift/SQLite; Cloudflare Workers TypeScript + D1; pdf/printing. Không Firebase. GitHub Actions kiểm tra cả app/API.

## Chi phí dịch vụ — quyết định hiện hành

Không dùng R2 hoặc dịch vụ yêu cầu subscription/thanh toán. Windows/Android offline; Workers/D1 chỉ gói Free, hết hạn mức thì giữ outbox và chờ, không tự nâng gói. Ảnh lưu tại máy; backup D1 mã hóa về Windows, không lưu trên R2. [Cách vận hành và giới hạn](docs/operations/free-operation.md). Các ghi chú yêu cầu kích hoạt R2 trong báo cáo lịch sử đã được thay thế; không phải việc bạn còn phải làm.

## Trạng thái
Phase 0 đã kiểm chứng. Đã có lõi local sản phẩm/kho/RBAC, đồng bộ theo lô, POS/PDF/tem, đặt cọc/thu công nợ nhiều lần, sao lưu/khôi phục và nhật ký. Source schema 31 hiện có [trường/lớp/học sinh](docs/phases/phase-5-schools.md) và [combo](docs/phases/phase-5-combos.md), [giá riêng/khuyến mãi/đại lý](docs/phases/phase-5-commercial.md), [may riêng](docs/phases/phase-6-tailoring.md), [đổi trả/hủy HD](docs/phases/phase-6-returns.md), [giữ hàng có hạn](docs/phases/phase-6-reservations.md), [đăng ký máy/quản trị chi nhánh](docs/phases/phase-7-device-enrollment.md), [bảng size/gợi ý](docs/phases/size-rules.md), [chuyển kho CK](docs/phases/transfers.md), [chấm công/bảo vệ phiên](docs/phases/attendance-session.md), [lương/phiếu lương](docs/phases/payroll.md), [báo cáo local](docs/phases/reports-local.md), [báo cáo cloud/Web online](docs/phases/reports-cloud-web.md), [pipeline backup cloud](docs/phases/cloud-backup.md). [Ảnh/QR/hạn mức cloud](docs/phases/media-bank-usage.md) đã kiểm chứng schema 27. [Bàn giao quyền đa máy](docs/phases/staff-handoff.md) đã kiểm chứng schema 28. Schema 29 có [ngưỡng đồng bộ/nhật ký đa cửa hàng/quản lý Web](docs/phases/store-settings-web-management.md); schema 30 hoàn thiện [archive audit và restore cloud](docs/phases/audit-archive-cloud-restore.md). Source 0.7.0+7 đã build/đóng gói và kiểm chứng local; chưa triển khai production. Bản 0.2.0-preview dùng schema 12; bản 0.1.0-preview cũ ở schema 9. Xem [tiến độ và giới hạn](docs/phases/progress.md) để phân biệt chức năng đã chạy với phần còn thiếu. Toàn bộ ứng dụng chưa nghiệm thu xong; chưa dùng cho dữ liệu thật. Kế hoạch: [quyết định kiến trúc](docs/architecture/decisions.md), [ERD](docs/database/erd.md). Đã có cloud staging riêng sau yêu cầu 17/11; xem docs/operations/staging-access.md. Chưa đưa vào production.

Mô phỏng 900 hóa đơn/ngày: [báo cáo tải](docs/phases/load-simulation.md). Đây là kiểm chứng trên SQLite và ước tính hạn mức, chưa phải số đo billing/CPU Cloudflare production.

Bản chạy thử mới schema 30: [Windows 0.7.0](artifacts/releases/ngoc-thanh-windows-0.7.0-preview.zip), [Android APK 0.7.0](artifacts/releases/ngoc-thanh-android-0.7.0-preview.apk), [Web/PWA 0.7.0](artifacts/releases/ngoc-thanh-web-0.7.0-preview.zip). Windows ZIP 66 file/Web ZIP 75 file manifest đã xác minh; APK v2/Internet/versionCode 7/ba ABI/API 24+ đạt, ký debug. [Phạm vi/giới hạn 0.7](docs/phases/preview-0.7.md). Kiểm tra lại: `./scripts/verify-release.ps1 -Version 0.7.0 -Schema 30`; đóng Web: `./scripts/package-web-preview.ps1`. Giải nén toàn bộ ZIP Windows rồi mở EXE; chỉ dùng dữ liệu thử. Web preview cũ giữ cấu hình riêng; đã có URL staging public tại docs/operations/staging-access.md. Các gói 0.6.0/schema 29 vẫn giữ nguyên trong artifacts/releases.

Bản thử local schema 21: [Windows portable 0.5.0](artifacts/releases/ngoc-thanh-windows-0.5.0-preview.zip), [Android APK 0.5.0](artifacts/releases/ngoc-thanh-android-0.5.0-preview.apk). Giải nén toàn bộ ZIP rồi mở EXE; APK ký debug. Xem [phạm vi bản 0.5.0](docs/phases/preview-0.5.md). Các file trong artifacts được Git bỏ qua, không tự đưa lên GitHub. Chỉ dùng dữ liệu thử; gói 0.5.0 cần API schema 21; preview 0.6.0 cần API schema 29; source 0.7.0 cần API schema 30. Gói 0.4.0 cũ vẫn giữ nguyên ở schema 18.

## Công cụ cần có
Flutter SDK trong PATH (script hỗ trợ SDK hiện có D:\development\flutter), Node 24+, Git. Windows cần Visual Studio C++ Desktop; Android cần SDK/JDK và thiết bị/emulator.

## Chạy local

`scripts/dev.ps1` cập nhật mật khẩu bootstrap mà giữ nguyên các binding/khóa khác trong `api/.dev.vars`. Mật khẩu có dấu `#` được quote để tránh bị hiểu là comment; file được thay thế qua tệp tạm đã ignore. Nếu không có `BOOTSTRAP_PASSWORD`, file hiện có được giữ nguyên. [Kiểm chứng launcher 24/11](docs/phases/dev-launcher-20261124.md).

Với `-Target chrome` hoặc `-Target web-server`, launcher truyền `API_BASE_URL` từ môi trường/`.env` vào cấu hình Flutter `API_URL`, mặc định `http://localhost:8787`; Web dùng cổng 8080. Đổi `API_BASE_URL` cần chạy lại lệnh để nhận cấu hình build. Đây là địa chỉ công khai của API, không đặt token/mật khẩu trong URL.

Web dev chỉ lắng nghe `localhost`, không mở trên mọi interface. Đã chạy launcher thật trong bản sao QA: 30 migration, Worker health schema 30, Flutter Web đăng nhập tự điền API đúng, HTTP 200; thoát bằng `q` trả 0 và đóng Web/API. [Hồ sơ](docs/phases/dev-launcher-20261124.md).

Đã kiểm tiếp [đăng nhập/quyền Web local](docs/phases/web-launcher-auth-20261124.md): browser chủ/thu ngân đúng menu, 17 HTTP assertions đạt, token logout trả 401; cuối lượt 0 phiên QA Web đang hoạt động, FK/integrity sạch và cổng đã đóng. Tài khoản/thiết bị đều là fixture riêng.

Đăng ký browser mới qua GUI đã đạt vòng pending (bị chặn) → chủ QA duyệt qua API (đăng nhập được) → thu hồi (Web về login). Đối soát phiên 0→1→0, database sạch, thiết bị QA đã thu hồi/cổng đóng; chưa kiểm nút duyệt GUI hoặc Safari.

Bổ sung [mời/duyệt/thu hồi bằng GUI](docs/phases/web-device-gui-20261124.md): G84 hoàn tất vòng đời, audit đúng người/lý do, login sau thu hồi 401. Cuối lượt 0 phiên QA chưa hết hạn đang hoạt động/cổng đóng. Sao chép mã qua clipboard vẫn chưa nghiệm thu; không dùng dữ liệu thật.

Lượt bổ sung đã xác minh **Sao chép mã → Ctrl+V** trên IAB Chromium: đủ 64 ký tự, nội dung dán bằng mã copy và khớp hash D1 QA. G85 thử đã thu hồi, không lưu token vào audit, 0 phiên QA active/cổng đóng. Thay trạng thái clipboard chưa kiểm của lượt trước; xem bổ sung trong cùng [báo cáo GUI](docs/phases/web-device-gui-20261124.md).

Launcher dọn tiến trình API đã khởi tạo khi Flutter thoát/lỗi, kể cả lỗi chuyển vào thư mục app. 15 test launcher bằng fixture/stub đạt; không thay cho nghiệm thu ngắt nguồn hoặc dừng cưỡng bức tiến trình.

Đã kiểm thêm cây tiến trình Windows thật với HTTP server QA riêng: thoát thường/Flutter giả lập lỗi đều dừng đúng Node con và đóng cổng, giữ Node QA độc lập. Flutter/npm migration vẫn dùng fixture; chưa phải lượt chạy Worker/Flutter thật.

```powershell
.\scripts\dev.ps1
# Web quản lý:
.\scripts\dev.ps1 -Target chrome
# Kiểm tra:
.\scripts\check.ps1
```
Lần đầu script cài dependencies và migrate D1 local. Cloud không cần để phát triển local. Copy .env.example thành .env để đặt cấu hình riêng; không commit secrets.

Lệnh độc lập:
```powershell
cd api
npm ci
npm run migrate:local
npm run dev
npm run typecheck
npm test
npm run build
```
```powershell
cd app
flutter pub get
flutter analyze
flutter test
flutter build windows --release
flutter build apk --release
flutter build web --release
```

## Quy ước
Feature theo thư mục; nghiệp vụ không nằm trong widget. Immutable records, typed payloads, kiểm tra input. SQL parameterized. Không sửa migration đã phát hành. Audit/outbox cùng transaction nghiệp vụ. Tiền không float. Không secret hard-code. Test tập trung invariant: kho, mã chứng từ, quyền, sync và restore. Đọc AGENTS.md trước thay đổi.

Mỗi phase cập nhật báo cáo trong docs/phases. Không push/deploy/kích hoạt phí khi chưa được phép.

Vận hành/triển khai/ký Android: [hướng dẫn](docs/operations/release-and-cloud-setup.md). Khôi phục SQL/bundle có dữ liệu lớn: `python scripts/cloud_restore.py PATH_SQL` hoặc thêm `--bundle` cho tar.gz đã giải mã; mặc định chỉ diễn tập local, không ghi cloud. Kiểm thử tooling: `python -m unittest discover -s scripts -p "test_cloud_*.py"` (Python 3.12+, GPG cho test mã hóa).

Mốc kiểm chứng 0.7 trước hotfix Web: 205 test Flutter đạt, flutter analyze sạch; 169 test API và 19 test backup/restore Python đạt. Đã build Windows/Web/Android, kiểm manifest/checksum và chữ ký APK v2. Đăng nhập nhận thông báo bàn giao thu hồi ngay quyền offline cũ, giữ hàng đợi; kiểm thử hồi quy đã đạt. Xem docs/phases/preview-0.7.md và docs/operations/release-and-cloud-setup.md.

Bổ sung đóng gói Windows: có bộ cài EXE tiếng Việt per-user, shortcut Start/gỡ Apps; ZIP kèm 10 DLL CRT Microsoft x64. Test cài/sửa/nâng/hạ phiên bản/chặn khóa/gỡ giữ dữ liệu fixture đã đạt. Xem [kết quả](docs/phases/windows-installer.md) và [cách dùng](docs/operations/windows-installer.md). Bộ cài tại [Windows setup 0.7.0](artifacts/releases/ngoc-thanh-windows-0.7.0-setup-preview.exe), chưa ký Authenticode.

Lượt kiểm chứng hai máy offline: 205 test Flutter toàn bộ đạt; analyze sạch. Đã kiểm tra hai file SQLite riêng, mất ACK rồi đóng/mở lại, gửi lại đúng UUID/nội dung, feed lặp không nhân đôi hóa đơn/tiền/kho và chặn dùng tồn của máy khác. Xem [báo cáo](docs/phases/two-device-recovery.md). Đây là protocol fixture, chưa thay nghiệm thu thiết bị/cloud thật. Mã sản phẩm và gói cài 0.7.0 không đổi.

Kiểm tra môi trường phát hành 17/11/2026: Git remote đọc được; Wrangler chưa đăng nhập Cloudflare; chưa có cấu hình production local/bộ biến ký Android, adb chưa có thiết bị. Bước cần chủ tài khoản làm trước được ghi tại [trạng thái môi trường](docs/operations/environment-status.md). Lượt này chỉ đọc và cập nhật tài liệu, không có build/test mới hoặc deploy.

Cập nhật cloud 17/11: [mở Web staging](https://ngoc-thanh-pos-staging.ngoc-thanh-161df6.workers.dev), [APK ký release 0.7.0](artifacts/releases/ngoc-thanh-android-0.7.0-release.apk), [Web staging ZIP](artifacts/releases/ngoc-thanh-web-0.7.0-staging.zip). [Đăng nhập chủ và sao lưu khóa ký](docs/operations/staging-access.md). API 176 test đạt; 14 HTTP checks thực và restore D1→D1 84 bảng/checksum/FK đạt. R2/billing và GitHub backup chưa bật; chưa nghiệm thu thiết bị thật. Xem [báo cáo](docs/phases/cloud-staging-release.md).

Cập nhật 18/11: [POS offline qua Cloudflare thật và khóa backup](docs/phases/native-cloud-e2e-backup-key.md). Native E2E đã đạt lost ACK/restart/replay, tồn 7, tổng thu 700.000đ, nợ 0; QA endpoint tắt sau kiểm thử. 23 test Python đạt; GPG private export được nhập vào keyring mới để giải mã/khôi phục đạt. [Khóa/public key và cách chủ giữ bản sao](docs/operations/owner-backup-key.md). R2 chưa kích hoạt, workflow chưa push vào repo public; backup định kỳ chưa chạy. Không có build app mới trong lượt này.

Hotfix Web 18/11: [ghi nhớ cấu hình đăng nhập](docs/phases/web-login-identity.md) đã lên staging. Lưu cặp ID sau login/enroll trong một record, tự điền khi mở lại, không ghi đè ID tự chọn và không lưu token/mật khẩu/quyền. 209 test Flutter toàn bộ đạt, analyze sạch; build/deploy/HTTPS hash và Chrome mobile đạt. [Hướng dẫn đăng nhập hiện hành](docs/operations/staging-access.md). API/native không đổi; chưa bật R2 hoặc push GitHub.

Rà soát nghiệm thu 18/11: [danh sách hiện hành](docs/phases/remaining-requested.md) đã thay backlog cũ, ánh xạ đủ các nhóm tính năng và ghi rõ R2/workflow/khóa độc lập/nghiệm thu còn thiếu. Lượt này chỉ kiểm tra trạng thái tài khoản và cập nhật tài liệu; không có code nghiệp vụ, deploy hoặc test mới.

Xuất bản 18/11 sau khi được phép riêng: source và workflow backup đã lên main tại 97666f7. [Hồ sơ kiểm chứng](docs/phases/github-publish-backup.md). 209 Flutter/178 API đạt; 23 test Python backup/restore/key và 3 test gate mới đạt. R2 còn yêu cầu kích hoạt subscription, chưa bật thanh toán hoặc lịch backup. Không thay production.

GitHub CI cho 97666f7 đã đạt: [run 44309618580](https://github.com/dangchibao/DPHS_app/actions/runs/44309618580). Ubuntu API/26 test Python và Windows Flutter/test/crash-recovery/build Windows/Web đều xanh. Chưa có bản backup R2 hằng đêm được nghiệm thu.

Quyết định miễn phí mới nhất 18/11: [không dùng R2, backup D1 về Windows](docs/phases/free-operation.md). 37 test Python đạt; đã export/mã hóa/đọc lại hash/giải mã-restore thật và chạy Task Scheduler thành công (result 0). Lịch 02:30 và khi đăng nhập, máy phải bật/có mạng/phiên Cloudflare hợp lệ. Chưa xác minh bản sao ngoài máy. Không yêu cầu bạn kích hoạt R2; workflow R2 cũ bỏ cron/khóa job.

CI cho phương án không R2 đã đạt: [44318069680](https://github.com/dangchibao/DPHS_app/actions/runs/44318069680), source b6f79bb: 178 API/37 Python/209 Flutter, crash-recovery và build Windows/Web. Xem docs/operations/free-operation.md để kiểm tra lịch backup Windows và các giới hạn Free.

Web QA 22/11: [kiểm thử browser và sửa ký hiệu VND](docs/phases/web-qa-20261122.md). 18 test Flutter Web liên quan + 17 test API được agent chạy riêng đạt; format/analyze file sửa sạch; Web release local build và kiểm tra mobile đạt. Bản sửa giữ local, chưa commit/push/deploy. app/build/web hiện là output QA API_URL localhost, không dùng trực tiếp để phát hành.

Web export QA 22/11: [Excel/PDF tải qua browser](docs/phases/web-export-qa-20261122.md) đã kiểm trường hợp có dữ liệu/rỗng, file tiếng Việt/VND, PDF render và audit 4 yêu cầu. 6 test export/report scoped đạt; chưa thử Excel desktop/Safari, không sửa code hoặc commit/push/deploy trong lượt này.

Web phân trang QA 22–23/11: [251 biến thể, tìm kiếm và cuộn](docs/phases/web-pagination-qa-20261123.md). Sửa cursor cũ khi đổi bộ lọc và vị trí cuộn khi chuyển trang. 14 Flutter scoped/5 API test đạt, analyze sạch, Web release build và browser 390×844 đạt; HTTP local đủ 6 trang không trùng/mất bản ghi. Chưa commit/push/deploy; export nhiều trang và Safari còn chờ kiểm chứng.

Web export nhiều trang 23/11: [Excel 251 dòng và PDF 11 trang](docs/phases/web-multipage-export-qa-20261123.md) tải qua browser đạt đối soát đủ/không trùng; đã render/xem cả 11 trang, kiểm Xem thêm 200→251 trên mobile. Không phát hiện lỗi mới, không đổi mã/build/deploy. Chưa thử Excel desktop/Safari hoặc export browser có giá trị kho dương.

Web tài chính QA 23/11: [bán/hoàn/đặt cọc/công nợ và hai chi nhánh](docs/phases/web-financial-qa-20261123.md) khớp HTTP, dashboard và Excel/PDF tiền dương. Tổng fixture doanh thu 520.000đ/lãi gộp 270.000đ/nợ 100.000đ; lọc cửa hàng/trường đúng, dựng báo cáo lặp không cộng trùng. 9 test API liên quan đạt; không đổi mã/build/commit/push/deploy. Đây là fixture báo cáo, chưa thay nghiệm thu POS/sync hoặc Safari.

Web lương QA 23/11: [dự tính, lịch sử và quyền nhân viên](docs/phases/web-payroll-qa-20261123.md) đúng số mẫu 161.000đ; lịch sử HTTP đủ 21 bản ghi, thu ngân bị chặn API lương/nhân viên. Sửa cursor cũ khi đổi kỳ, test red→green; 7 Flutter/15 API scoped đạt, analyze sạch, Web build/browser mobile đạt. Chưa commit/push/deploy hoặc chốt lương thật.

Web audit/phiên QA 23/11: [lọc nhật ký, phân trang và thu hồi phiên](docs/phases/web-audit-qa-20261123.md). Sửa cursor cũ khi đổi bộ lọc; 7 Flutter/12 API scoped đạt, analyze/build/browser đạt. HTTP 57 dòng không trùng; thu hồi phiên QA đưa Web về đăng nhập. Đã đính chính query kiểm phiên cũ: loại session là interactive, web là loại thiết bị. Kết thúc cả hai thiết bị Web QA có 0 phiên interactive hoạt động; chưa commit/push/deploy.
