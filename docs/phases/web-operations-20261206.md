# Web PWA dùng độc lập — phiên đăng nhập và nghiệp vụ bán hàng (06/12/2026)

Mục tiêu: Web PWA tự dùng được để quản lý và bán đồng phục, không chỉ xem số liệu.
Nhánh `web-pwa-redesign-20261206`. Chưa deploy production, chưa đụng native Android/Windows/iOS.

## 1. F5 không phải đăng nhập lại (phiên an toàn)
- Đăng nhập Web tạo thêm một phiên loại `restore` (bảng `sessions`, không cần migration). Máy chủ trả cookie
  `__Host-dphs_restore` (HttpOnly, Secure, SameSite=Strict, Path=/), tuổi đúng bằng hạn tuyệt đối 8 giờ của phiên.
- `POST /auth/web/restore`: chỉ chấp nhận khi có header `X-Client-Schema` và `Origin` đúng; kiểm phiên chưa thu hồi/hết hạn,
  người dùng/phân công/trình duyệt/cửa hàng còn hoạt động, bản cài đặt khớp, chưa bị đóng băng; cấp phiên `interactive` mới với
  **cùng hạn tuyệt đối** (không kéo dài vô hạn). Nhiều tab cùng khôi phục được (cookie không xoay).
- Token vẫn chỉ nằm trong RAM; cookie không dùng làm Bearer được (403 `TOKEN_SCOPE`).
- Đăng xuất, đổi mật khẩu, khóa/đổi vai trò nhân viên, thu hồi trình duyệt đều thu hồi cả phiên `restore`.
- Dart: `CloudApi.restoreWeb()`, `WebPortal.restoreOnStart` (mặc định chạy trên Web).
- Test: `api/test/web_auth.test.ts` (3), `app/test/web_session_test.dart` (khôi phục có/không cookie).

## 2. Quầy trình duyệt (thiết kế nghiệp vụ Web)
Trigger migration 0025 cấm trình duyệt ghi sổ kho (`WEB_STOCK_FORBIDDEN`). Thay vì gỡ trigger (ảnh hưởng native),
mọi thao tác bán/kho của Web được ghi dưới **quầy trình duyệt** của cửa hàng: thiết bị native ảo
`web-counter-<store_id>` (mã `WEB`, tên "Quầy trình duyệt"), tự tạo lần đầu, `installation_hash` ngẫu nhiên nên
không ai đăng nhập vào được. Nhờ vậy:
- Kho quầy đi qua đúng `stock_movements` / `device_stock_allocations`, trigger tồn kho vẫn bảo vệ.
- Máy native nhận đồng bộ hóa đơn Web như hóa đơn của một máy khác; số hóa đơn dạng `HD-<cửa hàng>-WEB-<ngày>-<số>`.
- `Actor.online_proxy` cho phép quầy thu nợ/trả hàng/cập nhật may cho chứng từ của máy khác
  (`collections.ts`, `returns.ts`, `tailoring.ts`). Người dùng thật (`user_id`, vai trò) vẫn được giữ cho RBAC và audit.
- Máy chủ tự dựng bản ghi từ giá/tồn đã xác thực rồi gọi lại `push()` của đồng bộ: mọi validator (giá, tổng, kho, công nợ,
  trần giảm giá thu ngân, idempotency) áp dụng y như native.

## 3. API Web mới (api/src/web_ops.ts, web_returns.ts, web_orders.ts)
| Đường dẫn | Quyền | Việc |
|---|---|---|
| `GET /web/sell/products` | sell | Sản phẩm, giá, tồn quầy, số đang giữ |
| `POST /web/sell/checkout` | sell | Bán hàng (tiền mặt/chuyển khoản, giảm giá, bán nợ, giao hàng giữ qua `reservation_id`) |
| `GET /web/invoices` | sell | Danh sách (mã/khách/ngày) và chi tiết (`?id=`) |
| `GET/POST /web/customers` | sell | Danh sách + công nợ, thêm/sửa khách |
| `GET/POST /web/stock` | stock | Tồn cửa hàng/quầy, nhập hàng, điều chỉnh |
| `GET/POST /web/debts` | collect | Nợ theo khách/hóa đơn, thu nợ từng phần (chặn thu vượt) |
| `GET/POST /web/returns` | returns (+voidInvoice) | Tra hóa đơn, tính chênh lệch (`quote`), đổi/trả/hủy |
| `GET/POST /web/reservations` | reserve (+sell) | Giữ hàng, giải phóng; giao hàng qua checkout |
| `GET/POST /web/tailoring` | tailoring (+sell) | Bảng phụ thu, nhận đơn may + tiền cọc, tiến độ |

Mọi yêu cầu ghi có `id` do trình duyệt sinh (UUID v7) → gửi lại không tạo trùng. Lỗi trả tiếng Việt qua `ApiError`.
Giới hạn hiện có: giữ hàng/giải phóng/giao chỉ cho phiếu do Web lập (phiếu máy khác chỉ xem, hãy xử lý trên máy đó).
Số dư công nợ tính từ `receivable_ledger` (có cả bút toán cấn nợ khi trả hàng).

## 4. Giao diện (Design System mới)
`web_ops_widgets.dart` (ProductPicker quét mã + Enter, CustomerPicker, MoneyField, OpsDialog),
`web_pos_page.dart`, `web_invoices_page.dart`, `web_customers_page.dart`, `web_debts_page.dart`, `web_stock_page.dart`,
`web_returns_page.dart` (ReturnFlowDialog dùng chung cho hủy hóa đơn), `web_reservations_page.dart`, `web_tailoring_page.dart`.
Menu Web nhóm "Bán hàng" (Bán hàng, Hóa đơn, Khách hàng, Giữ hàng, Đổi trả, May riêng) theo quyền; Kho hàng/Công nợ/May riêng
dùng trang thao tác khi có quyền, ngược lại rơi về trang báo cáo chỉ xem.

## 5. Bảng giá, khuyến mãi, voucher trên Web
- `GET /web/rules`: danh sách bảng giá/khuyến mãi đang hiệu lực (`kind`, `needs_voucher`, `school_only`); luật chỉ áp cho trường bị ẩn.
- `POST /web/sell/checkout` nhận thêm `price_list_id`, `promotion_id`, `voucher`, `quote:true`. Máy chủ dùng chính
  `commercial.ts` (`eligible`, `priceListItems`, `promotionDiscount`) như native: khuyến mãi không cộng với giảm tay khi đã
  dùng bảng giá, phần trăm theo basis point, voucher viết hoa. `quote:true` chỉ tính, không ghi sổ.
- Màn Bán hàng: chọn bảng giá/khuyến mãi, ô voucher, tính lại tổng ở máy chủ (debounce 400 ms), dòng "Khuyến mãi", chặn bán khi luật không hợp lệ.

## 6. Kiểm chứng
- API: `npx vitest run` 45 file/192 test đạt (thêm `web_ops.test.ts` 4, `web_orders.test.ts` 6 gồm luật thương mại), `npx tsc --noEmit` sạch.
- Flutter: `flutter analyze` sạch; `web_ops_pages_test`, `web_menu_test`, `web_session_test` đạt (12 test).
- `flutter build web --release` đạt; ZIP staging `artifacts/releases/ngoc-thanh-web-0.7.0-staging.zip` (78 file) đã đóng gói lại. Chưa deploy.

## 7. Mô-đun đã bổ sung sau đó (cùng nhánh, PR #2)
Mọi API ghi đều nhận `id` UUID v7 do trình duyệt sinh; `processed()` (web_ops.ts) trả lại kết quả cũ nếu mã đã xử lý,
nên mất mạng rồi gửi lại không tạo giao dịch trùng. Chuyển kho dùng kiểm tra chứng từ đã tồn tại thay cho `processed()`.

| Mô-đun | API | Trang Web | Ghi chú nghiệp vụ |
|---|---|---|---|
| Chuyển kho | `web_transfers.ts` `/web/transfers` (quyền stock) | Chuyển kho | Gửi: kiểm tồn khả dụng của quầy (trừ hàng đang giữ), tạo phiếu CK `transfer_out` + `transfer_events` (dispatch). Nhận: phải kiểm đủ từng dòng, chặn nhận vượt số gửi (`TRANSFER_EXCESS`). Đích gửi chỉ là máy native đã duyệt ở cửa hàng khác; quầy Web chỉ nhận đề nghị gửi đúng quầy. |
| Combo | `web_commerce.ts` `/web/combos` | Combo + chọn size/màu khi bán | Tạo/sửa/ngừng bán (quyền catalog), lịch sử `combo_versions` giữ nguyên; checkout xác minh phiên bản combo hiện hành và giá lẻ/combo ở máy chủ. |
| Trường, lớp, học sinh | `web_schools.ts` `/web/schools` | Trường học; Bán hàng chế độ "Học sinh" / "Đơn của trường" | Khách trường/phụ huynh tạo bằng id suy ra (SHA-256) nên gửi lại không nhân đôi; mã học sinh trùng → 409 `STUDENT_CODE`; chỉ owner/manager tạo khách loại trường. Luật giá dành riêng cho trường chỉ hiện khi bán đúng trường đó. |
| Chấm công | `web_attendance.ts` `/web/attendance` (quyền attendance) | Chấm công | Công theo nửa ngày (0/1/2), bản mới nhất của ngày thắng; chặn ngày tương lai; kỳ lương đã chốt → `PAYROLL_LOCKED`. |
| In / PDF hóa đơn | (dùng `/web/invoices?id=`) | Hóa đơn, hộp thoại sau khi bán | `web_invoice_pdf.dart`: A5, font Noto Sans có sẵn, gồm combo, trường/học sinh, đã thu/hoàn/còn nợ; in bằng hộp thoại của trình duyệt hoặc lưu PDF. |
| Bảng giá & khuyến mãi | `web_pricing.ts` `/web/pricing` (quyền catalog để ghi) | Bảng giá & khuyến mãi | Dùng `parseRule` + validator đồng bộ như native; giá theo trường/loại khách/thời gian/số lượng/voucher; lịch sử phiên bản bất biến nên hóa đơn cũ giữ giá đã bán. |
| Bảng size | `web_sizes.ts` `/web/sizes` | Bảng size (gợi ý theo cm/kg) | Chỉ tư vấn, không đổi hàng trong hóa đơn. |
| Phụ thu may | `web_tailoring_rules.ts` `/web/tailoring-rules` | Phụ thu may | Phí cơ bản, phụ thu khi số đo vượt bậc, yêu cầu may thêm; trước đó Web không tạo được bảng nên không nhận được đơn may nếu chưa có bảng từ máy native. |
| In tem mã vạch | (dùng `/web/stock` có thêm `barcode`, `price`) | In tem mã vạch | Dùng lại `barcodeLabelsPdf` của native (Code128). |
| Sao lưu & dữ liệu | `web_backup.ts` `/web/backup` (quyền configure) | Sao lưu & dữ liệu | Xem số lượng bản ghi, lần thay đổi gần nhất, phiên bản dữ liệu; tải bản xuất Excel (khách+nợ, hàng+tồn, hóa đơn, dòng hàng, sổ kho), mỗi lần tải ghi nhật ký `DATA_EXPORT_REQUEST` và idempotent. |

Menu Web: nhóm **Kinh doanh** (kho, chuyển kho, công nợ, báo cáo) và nhóm **Danh mục** (trường học, combo, sản phẩm, bảng giá,
bảng size, phụ thu may, in tem).

Sửa lỗi nền tảng trong lượt này: mã thiết bị quầy `WEB` là UNIQUE toàn hệ thống nên cửa hàng thứ hai được đặt mã `WEB<MÃ CỬA HÀNG>`
(không có dấu gạch vì mã chứng từ được tách theo `-`).

## 8. Sao lưu và khôi phục trên Web — vì sao chỉ có "xem + xuất"
Sao lưu D1 là tác vụ định kỳ trên máy chủ của chủ (`scripts/free_d1_backup.py`, mã hóa GPG); khôi phục là quy trình cô lập có
chủ cho phép (`scripts/cloud_restore.py`, xem `docs/operations/cloud-restore.md`) trên cơ sở dữ liệu mới. Trình duyệt không được
và không nên làm hai việc này, nên Web chỉ cung cấp tình trạng dữ liệu, bản xuất Excel có nhật ký và hướng dẫn rõ ràng.

## 9. Kiểm chứng (lượt cuối)
- API: `npx vitest run` 53 file / 200 test đạt, `npx tsc --noEmit` sạch (thêm web_transfers, web_combos, web_schools,
  web_attendance, web_backup, web_pricing, web_sizes, web_tailoring_rules).
- Flutter: `flutter analyze` toàn dự án sạch; 33 test `web_*` đạt (menu chủ dùng cửa sổ cao 2600 px vì danh sách cuộn chỉ dựng phần đang thấy).
- CI trên PR #2 chạy toàn bộ bộ test.

## 10. Hoàn thiện cuối (cùng nhánh, 06/12/2026)
- **Tài khoản ngân hàng và QR**: `api/src/web_bank.ts` (`/web/bank`), trang "Tài khoản & QR" (quyền cấu hình), Bán hàng hiện tài khoản và QR khi chọn Chuyển khoản.
  Ghi vào `bank_accounts` như native (ảnh PNG ≤ 64 KB, kiểm tra IHDR), nhật ký `BANK_ACCOUNT_SAVE`. QR tĩnh không tự điền số tiền và không xác nhận đã nhận tiền.
- **Chuyển kho độc lập trên Web**: Web tự tạo "Quầy trình duyệt" cho mọi cửa hàng đang hoạt động khi lập phiếu chuyển, nên gửi hàng tới cửa hàng
  chưa từng dùng Web hoặc chưa có máy native vẫn được; không cần máy native ở hai đầu.
- **Xung đột bảng size**: Web gửi `base_version` (= `updated_at` đang xem); máy chủ trả 409 `STALE_VERSION` nếu bản đã đổi, nên không ghi đè âm thầm.
  (Ghi chú cũ "native lưu lww_key rỗng" không đúng: native đặt `lww_key` chuẩn; rủi ro còn lại chỉ là hai người sửa cùng lúc, nay đã chặn ở Web.)
- **Sao lưu tự động — phát hiện thật**: tác vụ Windows chạy `scripts/free_d1_backup.py` đã **thất bại từ 24/11** vì một lần chạy bị ngắt
  để lại khóa `.backup.lock` và mọi lần sau bị chặn. Đã sửa: khóa cũ hơn 6 giờ được đổi tên `.backup.lock.stale-…` (không xóa) rồi sao lưu tiếp; khóa mới vẫn chặn
  chạy chồng. Chạy lại thành công, kiểm tra khôi phục (`verify_free_backup.py`) đạt. Còn thiếu: bản sao ngoài máy chưa được xác minh (`off_machine_copy: not_verified`).
- **Rà soát phụ thuộc Windows/Android**: mọi nghiệp vụ bán hàng, nhập kho, thanh toán, đổi trả, công nợ, giữ hàng, may, chuyển kho, danh mục, bảng giá, combo, trường,
  chấm công, lương (xem mục 13: bản 06/12 mới chỉ xem được lương), báo cáo, tài khoản & QR, bảng size chạy trên Web + API. Còn phụ thuộc native: bán khi mất mạng, máy in nhiệt/ngăn kéo,
  in phiếu lương, kho lưu nhật ký (`audit_archives`), giữ hàng của phiếu do máy khác lập (chỉ xem).
- **Lỗi chỉ lộ khi chạy trình duyệt thật (đã sửa)**:
  1. `1 << 52` bằng 0 khi biên dịch ra JavaScript, làm "Phải thu" và nút "Thanh toán" luôn 0 đ ở Bán hàng và Đơn may. Dùng hằng `maxVnd`.
  2. Thanh toán Web luôn 500 trên D1 thật/miniflare vì gọi `db.batch([])` khi không có combo (D1 từ chối batch rỗng). Đã bảo vệ; DB giả lập trong test nay cũng từ chối batch rỗng.
  3. Danh sách sản phẩm xếp "Áo…" sau "Váy…" (SQLite so sánh byte); nay sắp theo tên không dấu (`sortByNameVi`).
  4. Lưu phiếu đổi/trả không có thông báo thành công; đã thêm.
  5. Khi chạy local, lỗi 500 được ghi ra console của `wrangler dev` (chỉ `ENVIRONMENT=development`).

## 11. Môi trường chạy thử (QA) với dữ liệu mẫu bịa
```powershell
.scriptsqa-web.ps1            # tạo nếu chưa có, chạy API :8787 và Web :8080 (cùng origin qua proxy)
.scriptsqa-web.ps1 -Reset     # xóa và tạo lại với mật khẩu mới
.scriptsqa-web.ps1 -Rebuild   # build lại Web sau khi sửa mã Flutter
.scriptsqa-web.ps1 -Stop
```
- Mật khẩu QA sinh ngẫu nhiên lúc tạo, chỉ ghi trong `artifacts/qa-web/TAI-KHOAN-QA.txt` (đã gitignore). Không có mật khẩu trong mã.
- Dữ liệu: 2 cửa hàng (`qa-store-1/2`), 6 sản phẩm / 22 biến thể, nhập kho, 3 khách, 3 hóa đơn (tiền mặt, chuyển khoản, còn nợ), 1 phiếu trả, bảng size,
  tài khoản ngân hàng MẪU + ảnh QR minh họa (không quét được), 2 phiếu chuyển kho (1 đã nhận, 1 đang chờ cửa hàng 2), 2 trường / 3 lớp / 4 học sinh, 1 combo,
  1 bảng giá theo trường, 1 khuyến mãi, bảng phụ thu + 1 đơn may đang may, 1 phiếu giữ hàng, chấm công tháng trước và tháng này, cấu hình lương 2 nhân viên.
  Toàn bộ do `api/scripts/seed-qa-local.mjs` tạo qua API thật.
- Chỉ chạy local (từ chối nạp nếu API không phải localhost). Không dùng cloud/production, không phát sinh chi phí.
- Mỗi "mã trình duyệt" gắn vĩnh viễn với trình duyệt đầu tiên đăng nhập (kiểm soát bảo mật, trigger `DEVICE_IDENTITY_IMMUTABLE`); cần trình duyệt khác thì dùng mã còn lại hoặc `-Reset`.
- Kiểm thử bằng trình duyệt thật: lượt 06/12 (khung di động) đăng nhập, F5 giữ phiên, tổng quan, bán chuyển khoản + QR, nhập kho, đổi trả, báo cáo (bán tiền mặt và gửi/nhận
  chuyển kho lúc đó **chưa** bấm trên giao diện); lượt 08/12 xem mục 13.

## 12. Còn thiếu so với native (ghi thật)
1. Kho lưu nhật ký và in phiếu lương — chỉ có trên native.
2. Giữ hàng/giải phóng/giao chỉ cho phiếu do Web lập; phiếu của máy khác chỉ xem.
3. Bản sao sao lưu ngoài máy chưa xác minh.
4. Chưa widget test riêng cho khối "Ưu đãi" ở Bán hàng và trang Bảng giá/Bảng size/Phụ thu may (API đã có test).
Chưa merge main, chưa deploy production.

## 13. Bấm thử các trang còn lại (08/12/2026)
**Sửa lỗi của môi trường QA**: `-Reset` không xóa `seeded.flag` nên bản QA tạo lại bị trống, không có dữ liệu mẫu (báo cáo 06/12 ghi có dữ liệu là sai).
Nay cơ sở dữ liệu mới luôn nạp lại.

**Lỗi nghiệp vụ do "Quầy trình duyệt" (đã sửa)** — quầy là thiết bị kiểu native nên bị coi như một máy thật:
- Khóa/đổi vai trò nhân viên tạo yêu cầu bàn giao chờ quầy xác nhận mãi mãi; chốt lương bị chặn vì quầy không bao giờ gửi điểm đối soát.
  Nay các kiểm tra này bỏ qua `web-counter-<cửa hàng>`.
- Nút "Thu hồi máy" trên quầy sẽ khóa vĩnh viễn bán hàng/kho Web; nay ẩn ở giao diện và API từ chối.

**Lương trên Web**: trước đó chỉ xem và dự tính, mà dự tính cần cấu hình lương chỉ tạo được trên native. Thêm `POST /web/payroll` (cấu hình, chốt, hủy chốt),
dựng đúng yêu cầu lương rồi đi qua `payrollPush` như native.

**Lỗi dart2js**: gom lỗi vào biến cục bộ trong `catch` rồi đọc sau `try` (hàm chốt/hủy lương) sinh JavaScript tham chiếu biến không tồn tại
(`ReferenceError: t3`), dù test trên máy ảo Dart đạt. Đã viết lại hàm; rà `main.dart.js` không còn mẫu đó.

**Giao diện**: ngày hạn/hẹn/kỳ lương hiển thị kiểu Việt Nam; size xếp XS→XXXL và số theo giá trị; ẩn cột ô tích thừa trong bảng; nhãn trạng thái không bị kéo dài;
biểu đồ doanh thu không còn một mảng phủ kín khi chỉ có một ngày; câu hướng dẫn giỏ hàng trống.

**Đã bấm trên trình duyệt thật (bản sao dữ liệu riêng, khung máy tính)**: bán combo tiền mặt + xem in hóa đơn, thu nợ một phần, giao hàng đã giữ, chuyển trạng thái
đơn may, gửi và nhận chuyển kho giữa 2 cửa hàng, khóa nhân viên, chấm công, cấu hình/chốt/hủy lương, xem trước tem mã vạch; mở và xem trường học, combo,
sản phẩm, bảng giá, bảng size, phụ thu may, tài khoản & QR, sao lưu, cửa hàng và máy.
**Chưa bấm thao tác ghi** trên: thêm/sửa trường-lớp-học sinh, sản phẩm, combo, bảng giá, bảng size, phụ thu may; lập đơn may mới và phiếu giữ mới; tải Excel; in thật ra máy in.

**Kiểm chứng**: API 55 file / 203 test đạt, tsc + prettier sạch; `flutter analyze` sạch; test Web + quản trị đạt.
