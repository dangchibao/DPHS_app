# Web QA — báo cáo có giao dịch và lọc cửa hàng, 23/11/2026

LEVEL 2, tiếp tục ưu tiên Web. Dùng database local `web-qa-only`, owner/thiết bị QA riêng. Không sửa code ứng dụng hoặc schema, không build/commit/push/deploy, không emulator/cloud/R2/phí.

## Dữ liệu đối soát

Fixture báo cáo được seed bằng SQL local vào nguồn chứng từ, dòng snapshot, thanh toán, đổi trả và công nợ; đây là setup kiểm báo cáo, **không phải nghiệm thu luồng tạo đơn POS hay sync/outbox**. Không chạm dữ liệu thật. Bộ fixture có 4 chứng từ (3 HD + 1 DT), 4 thanh toán và 6 stock_movements; số dư kho do trigger sổ cái dựng, không ghi trực tiếp cache.

Chi nhánh 1: bán 2 áo ×150.000đ, giá vốn 80.000đ/cái, thu đủ 300.000đ; trả 1 áo và hoàn 150.000đ. Đơn thứ hai 150.000đ, đặt cọc chuyển khoản 50.000đ, còn nợ 100.000đ đến hạn 21/11. Chi nhánh QA 02: bán 1 áo 220.000đ, giá vốn snapshot 90.000đ, thu đủ. Các giao dịch ngày 20/11, năm học 2026–2027, mỗi chi nhánh gắn một trường QA.

| Phạm vi | Doanh thu thuần | Giá vốn | Lãi gộp | Thu | Hoàn | Thu trừ hoàn | Nợ hiện tại |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| CN01 | 300.000 | 160.000 | 140.000 | 350.000 | 150.000 | 200.000 | 100.000 |
| QA02 | 220.000 | 90.000 | 130.000 | 220.000 | 0 | 220.000 | 0 |
| Toàn hệ thống | 520.000 | 250.000 | 270.000 | 570.000 | 150.000 | 420.000 | 100.000 |

## Kiểm chứng đã đạt

- HTTP Workers/D1 local: dựng báo cáo hai chi nhánh bằng API thật; gọi lại không xử lý lại chứng từ hoặc cộng trùng. Đọc daily/details đúng bảng trên. Lọc trường CN01 cùng năm học khớp số liệu CN01; năm học 2025–2026 trả rỗng. Công nợ chỉ có một đơn 100.000đ ở CN01.
- Browser in-app 390×844: dashboard từng chi nhánh và tổng hai cửa hàng khớp doanh thu/lãi gộp/thu trừ hoàn/công nợ/nợ quá hạn. Hiển thị 3 phiếu bán và 1 đổi trả toàn hệ thống. Tổng hệ thống lọc trường CN01 trả doanh thu 300.000đ.
- Tải Excel/PDF từ dashboard CN01 qua download event thật. Excel 6 cột, một dòng `2026-11-20,300000,160000,140000,350000,150000`, tiền numeric nguyên/định dạng VND, không công thức. PDF 1 trang, đúng các số tiền/tiếng Việt/số trang; đã render Poppler và xem ảnh, không thấy cắt/chồng chữ.
- Query cuối: stock_balances CN01=8, QA02=4; tổng 6 stock_movements. `PRAGMA foreign_key_check` rỗng. Logout/đóng tab/dừng server QA; console error rỗng. Đính chính khi QA audit: query đếm phiên dùng sai kind='web' nên không chứng minh số phiên hoạt động; phiên trình duyệt thực tế là interactive. Xem web-audit-qa-20261123.md cho kiểm tra/cleanup đúng sau đó.
- Agent độc lập chạy `reports.test.ts` + `report_projection.test.ts`: **9/9 test API đạt**, review read-only không thấy vấn đề mới. Các test bao phủ replay, thu nợ không cộng lại doanh thu, DT/snapshot giá vốn, lọc và quyền owner/manager/issued role. Không sửa cùng file hoặc cùng phiên browser với root.

## Công cụ và tệp

CUA/Playwright cho UI và download; Wrangler local và Node HTTP cho API; Python bundled/openpyxl/pypdf đọc file, Poppler render, view_image xem ảnh. Áp dụng quy trình Ponytail/PDF/bảng tính đã dùng ở phase trước. Không chạy lại Flutter suite/lint/build khi không đổi mã.

Artifacts bị Git ignore: `web-financial-20261123-api.json`, `web-financial-20261123-cn01.xlsx`, `.pdf`, `.png`, `web-financial-20261123-export-verification.json`; ảnh browser `web-financial-20261123-cn01.jpg`, `-cn02.jpg`, `-all.jpg`, `-school.jpg`. Script setup/HTTP/assertions: `prepare-financial-qa.mjs`, `financial-api-qa.mjs`, `verify-web-financial.py`. Lần setup đầu dùng nhầm tên cột stores.updated_at bị từ chối trước insert; sửa harness sang created_at rồi seed đạt, không sửa schema ứng dụng.

## Giới hạn và ưu tiên tiếp theo

Mẫu chưa có MR/hoa hồng/lương; chưa thao tác POS/sync trong lượt này. Bộ lọc năm được đối soát HTTP, bộ lọc cửa hàng/trường kiểm thêm browser; không suy rằng mọi tổ hợp filter đã nghiệm thu. Chưa mở Excel desktop hoặc Safari/iPhone/PWA thật. 9 test API là scoped, không phải CI toàn bộ; các thay đổi Web từ phase trước vẫn local.

Ưu tiên Web tiếp theo: kiểm thử lương/nhân viên bằng dữ liệu QA và quyền tương ứng. Các điều kiện Free/backup giữ theo docs/operations/free-operation.md: hạn mức dung lượng/requests, Windows cần bật/đăng nhập/mạng/Cloudflare hợp lệ; bản sao ngoài máy chưa xác minh.

## Đề xuất

Không có tính năng mới.
