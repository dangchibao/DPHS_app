# BÀN GIAO · Đồng phục Ngọc Thanh

Cập nhật: 15/12/2026 · Claude Code · AI nào mở dự án cũng đọc tệp này trước, đủ để làm tiếp. Cách dùng: mục "Bàn giao" trong [AGENTS.md](AGENTS.md).

## 1. Mục tiêu
Hoàn thiện **Web PWA** cho cửa hàng đồng phục: bán hàng nhiều quầy, kho, chuyển kho, may riêng, công nợ. Windows/Android tạm dừng. Bản 0.7.0+7, schema 30, nhánh `web-pwa-redesign-20261206` (PR #2).

## 2. Đang làm dở
**Đang bấm thử bản mới trên QA** (chạy `qa-web.ps1 -Rebuild` vì mã mới hơn bản dựng, tài khoản thử trong `artifacts/qa-web`). Đã đạt: điều chỉnh kho (chặn quá tồn, trừ đúng), gửi phiếu chuyển 3 size từ QA 1 sang QA 2. Đang dừng ở: cửa hàng QA 2 **nhận thiếu** phiếu #001 ngày 15/12 (đăng nhập bấm "Đổi cửa hàng"). Còn lại: đơn may có cọc, hai tab cùng bán, cỡ điện thoại.
Đã sửa khi bấm thử: bảng chung cắt mất dòng khi nhiều mặt hàng, cột Tình trạng của phiếu chuyển bị khuất, bỏ dấu "→" vì phông không có. Ngày 20/12 (Windows): thanh đồng bộ thiếu `Material` nên chữ quá to, đã sửa trên nhánh `fix/sync-status-bar-text`.

Đợt 15/12 (Codex làm, Claude chạy lại kiểm thử) đã xong ba phần:
- Mã chứng từ và hóa đơn dễ đọc: [báo cáo](docs/phases/web-document-codes-20261215.md)
- Thu công nợ không ghi trùng, tải báo cáo: [báo cáo](docs/phases/web-collections-20261215.md)
- Nhiều quầy bán cùng lúc, kho, chuyển kho, may riêng: [báo cáo](docs/phases/web-counter-ops-20261215.md)

## 3. Làm tiếp ngay
1. **Bấm thử bản mới trên trình duyệt QA** bằng `scripts/qa-web.ps1`: điều chỉnh kho (xem trước tồn), chuyển kho nhận thiếu, đơn may có cọc và tiền thừa, hai tab cùng bán. Các phần này mới đạt bằng kiểm thử tự động và HTTP, chưa bấm trực tiếp trên gói mới. Giao diện: `app/lib/features/web/web_stock_page.dart`, `web_transfers_page.dart`, `web_tailoring_page.dart`, `web_pos_page.dart`.
2. Xem bố cục trên màn hình rộng và cỡ điện thoại, sửa chỗ vỡ.
3. Rà kiểm thử giao diện cho ưu đãi ở quầy, bảng giá, bảng size, phụ thu may. `web_counter_test.dart` và `web_pricing_scope_test.dart` đã có một phần, chỉ bổ sung chỗ thiếu.

Cần chủ cửa hàng: thử PWA trên điện thoại thật (Android Chrome, Safari), máy in, máy quét, bản sao lưu ngoài máy, cho phép triển khai.

## 4. Đã chốt, đừng làm lại
- Web bán qua "Quầy trình duyệt" (`web-counter-<cửa hàng>`); máy chủ dựng chứng từ rồi gọi `push()`, giữ nguyên mọi kiểm tra cũ.
- Hai quầy trùng số hóa đơn: đọc lại giá, số và tồn rồi ghi lại, tối đa 4 lần; không bỏ kiểm tra tồn ở lần thử lại.
- Gửi lại cùng mã nhưng khác nội dung: từ chối, không ghi đè.
- Đăng nhập Web chỉ hỏi tài khoản và mật khẩu.
- Miễn phí hoàn toàn: không R2, không gói trả phí, không Firebase.

## 5. Đã kiểm và chưa kiểm
| Việc | Kết quả 15/12 |
|---|---|
| `api`: `npm.cmd run typecheck` và `npm.cmd test -- --maxWorkers=2` | Đạt, 215/215 (khoảng 10 giây) |
| `app`: `flutter.bat analyze --no-pub` | Sạch |
| `app`: `flutter.bat test --no-pub --concurrency=1` với `test/web_ops_pages_test.dart test/web_counter_test.dart test/web_invoice_pdf_test.dart` | Đạt, 40/40 |
| Toàn bộ kiểm thử Flutter | Chưa chạy lại từ 05/12 |
| Bấm thử gói `ngoc-thanh-web-0.7.0-qa-ops-20261215.zip` | Chưa |
| Triển khai Cloudflare, Safari, máy in | Chưa |

Lưu ý: lỗi sinh mã của dart2js không lộ trong kiểm thử, phải bấm thử bản dựng Web. PowerShell 5.1 phải chỉ định UTF-8 khi ghi tệp tiếng Việt.

## 6. Mốc code
Khớp khi commit mới nhất có sửa `HANDOFF.md` và `git status --short` trống. Lịch sử cũ: [bản lưu](docs/phases/handoff-lich-su-20261215.md), [tiến độ](docs/phases/progress.md) (dài, chỉ tìm đúng phần cần).
