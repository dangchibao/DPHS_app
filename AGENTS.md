# Quy tắc dự án Đồng phục Ngọc Thanh

## Bàn giao giữa các AI (Claude Code, Codex, AI khác)
1. **Mở phiên**: đọc `HANDOFF.md`, chạy `git log --stat -1` và `git status --short`. Commit mới nhất có sửa `HANDOFF.md` và không có tệp đang sửa: tin tệp đó, làm ngay mục 3, không đọc lại dự án, README hay `progress.md`. Nếu lệch: chỉ xem `git diff` của các tệp bị lệch rồi cập nhật lại `HANDOFF.md`.
2. **Trong lúc làm**: ghi mục 2 (việc, tệp, bước đang dừng) trước khi sửa code, vì hết hạn mức thường đến đột ngột. Xong một bước: kiểm thử, cập nhật mục 2, 3, 5 rồi commit code cùng `HANDOFF.md`.
3. **Giữ ngắn**: `HANDOFF.md` tối đa 60 dòng, đúng 6 mục, thay nội dung cũ chứ không nối thêm. Chi tiết dài để ở `docs/phases/`. Chỉ ghi kết quả đã thật sự chạy.
4. Một thời điểm chỉ một AI sửa code.

## Tiết kiệm hạn mức của AI chính
- Một AI chính làm trọn việc. Mỗi việc lớn mở một phiên mới từ `HANDOFF.md`, không kéo dài một phiên nhiều ngày.
- Tìm bằng từ khóa rồi đọc đúng đoạn cần. Chỉ chạy kiểm thử liên quan và chỉ in phần cuối hoặc phần lỗi.
- Giao AI phụ miễn phí việc chữ nghĩa không cần code: gợi ý ca thử, nháp hướng dẫn, đặt tên, câu thông báo. Gom vào một lần giao, yêu cầu trả lời ngắn. Chỉ dùng nội dung công khai hoặc số giả; không gửi mã nguồn, dữ liệu cửa hàng, tài khoản.
- Việc tìm kiếm, đọc nhiều tệp: dùng agent phụ với model nhỏ của chính ứng dụng đang mở, chỉ nhận về kết luận.
- AI chính giữ phần tiền, tồn kho, đồng bộ, bảo mật và nghiệm thu. Không giao việc nhỏ làm được trong vài lệnh.

## Quy tắc chung
- Stack cố định: Flutter/Dart, Riverpod, Drift/SQLite, Workers TypeScript, D1. Không Firebase.
- Giao diện tiếng Việt; tiền nguyên VND. Windows/Android offline-first; Web/PWA quản lý online, không POS offline.
- Phân loại LEVEL 1/2/3 trước nhiệm vụ. Chỉ đọc file liên quan; kiểm thử phù hợp, không sửa module ngoài phạm vi.
- LEVEL 1: chỉnh sửa nhỏ, xử lý nhanh; LEVEL 2: hoàn thiện module và test phần ảnh hưởng; LEVEL 3: thiết kế/điều tra trước với đồng bộ, bảo mật, tồn kho và dữ liệu. Không tuyên bố đổi model nếu môi trường chưa đổi thật; không dừng chỉ để yêu cầu đổi model.
- Dùng code/component/test hiện có, không đọc lại toàn repo hoặc chạy lại toàn bộ test khi không có thay đổi/rủi ro mới. Ưu tiên an toàn dữ liệu, tính đúng đắn rồi hiệu quả/tốc độ/hạn mức.
- Master prompt 22/11/2026: tiếp tục dự án hiện có, đối chiếu code/test thực tế với tài liệu; hoàn thiện việc đang dở trước. Kiểm tra tool/skill/MCP có thật, không giả vờ dùng hoặc cài dịch vụ trả phí. Chỉ chia agent khi phần việc độc lập, không cho hai agent sửa cùng file/vùng chức năng. Tính năng hoàn toàn mới phải đề xuất trước.
- Được commit trên máy sau mỗi bước đã kiểm thử (người dùng cho phép 15/12/2026). Không tự push/deploy cho nhiệm vụ mới khi chưa có yêu cầu; các lần cấp phép và thao tác cũ được ghi bên dưới là lịch sử, không suy thành quyền vô hạn. Duy trì tài liệu tiến độ hiện có; báo ngắn việc hoàn thành, công cụ thực dùng, file đổi, kiểm thử, lỗi còn và ưu tiên tiếp theo.
- Ưu tiên hiện hành: kiểm thử Web trước, không chạy Android Emulator. Dùng database/thiết bị QA riêng cho thao tác ghi; không dùng dữ liệu thật hoặc claim trình duyệt chủ để thử.
- Người dùng đã duyệt toàn bộ kế hoạch ngày 15/11/2026 và cho phép tiếp tục các phase không cần hỏi lại. Báo cáo sau phase, cập nhật tài liệu; chỉ yêu cầu người dùng khi thật sự cần thông tin/thao tác ngoài môi trường.
- Không push GitHub, triển khai cloud, thay đổi production hoặc kích hoạt dịch vụ trả phí khi chưa được phép riêng.
- Ngày 17/11/2026, sau khi đăng nhập Cloudflare, người dùng yêu cầu tiếp tục phần còn lại không hỏi duyệt: đã cho tiến hành staging riêng và ký APK trên máy này. Tiếp tục kiểm chứng/cấu hình staging trong phạm vi đó; không suy ra quyền thay production đã có, push GitHub hoặc bật subscription/thanh toán.
- Ngày 18/11/2026, người dùng trả lời “cho phép” cho việc push mã nguồn/workflow backup lên GitHub và cấu hình R2 nếu không cần bật thanh toán. Quyền này không cho bật subscription, thêm phương thức thanh toán hoặc thay production. Chỉ bật lịch backup sau upload/readback/restore đạt.
- Sau đó ngày 18/11 người dùng chốt miễn phí toàn bộ, không chấp nhận R2 checkout/subscription. Không coi kích hoạt R2 là việc chủ còn phải làm. Cấu hình mặc định không R2; ảnh cục bộ, audit giữ trong D1, sao lưu D1 mã hóa về Windows. Không thay bằng dịch vụ cần billing khác. Workers/D1 chỉ Free, chạm hạn mức thì chờ/giữ outbox, không tự nâng gói. Phải nêu giới hạn dung lượng, máy bật/đăng nhập, và bản sao ngoài máy chưa được xác minh.
- Không tự xóa dữ liệu thật. Không secret hoặc mật khẩu hard-code. Tài khoản bootstrap admin lấy mật khẩu từ môi trường.
- Mọi tồn kho qua stock_movements; số dư là cache. Mỗi nghiệp vụ ghi dữ liệu, audit và outbox cùng transaction.
- Chứng từ đã phát hành và audit append-only. Tiền, giá vốn, sản phẩm lưu snapshot. Sửa sai qua chứng từ/sự kiện mới.
- RBAC kiểm tra ở API và local service. Phân tách dữ liệu cửa hàng; quyền và danh tính không tin từ payload client.
- UUID client; mã chứng từ có chi nhánh + thiết bị; bộ đếm cùng transaction. Sync idempotent, cursor, batch, backoff/jitter.
- Không cam kết không âm kho liên thiết bị offline nếu thiếu phân bổ quyền bán. Không dùng LWW cho quyền hoặc sổ cái kho.
- Sao lưu SQLite an toàn; kiểm tra integrity/checksum; restore có backup trước và chặn bán đến khi reconcile.
- Thay đổi phải có kiểm chứng thực tế. Không báo test/build/phase hoàn thành nếu chưa chạy thành công.
- Không tự thêm tính năng. Ghi Đề xuất trong báo cáo nếu có.
- README.md là hướng dẫn hiện hành; docs/phases ghi kết quả và giới hạn từng phase.
