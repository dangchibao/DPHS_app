# Báo cáo Web: kiểm lỗi và phục hồi qua browser — 29/11/2026

LEVEL 2, hoàn tất kiểm trình duyệt cho bản sửa web-report-reload-20261129.md. Không sửa runtime thêm, không thêm tính năng nghiệp vụ.

## Đã kiểm

Thêm app/test/browser/report_reload_probe.dart: entrypoint QA riêng dùng OnlineReportsPage/CloudApi/CloudReports thật, HTTP MockClient trả dữ liệu tiền nguyên và lỗi503 ở lần tải thứ hai. Token/danh tính là fixture, không gọi fixture.test thật hoặc cloud. Callback xuất chỉ tăng bộ đếm trên banner QA, không tạo file thật.

Chạy Flutter Web release và thao tác bằng CUA IAB tab riêng:

1. Lần đầu thấy doanh thu200.000đ, lãi gộp120.000đ và bảng dữ liệu; bấm Excel, callback tăng0→1.
2. Bấm Xem báo cáo online: lỗi503 hiện thông báo QA, **không còn số liệu/bảng và nút Excel/PDF**, bộ đếm giữ1.
3. Bấm tải lại: doanh thu mới330.000đ/lãi gộp250.000đ xuất hiện, thông báo lỗi cũ biến mất; bấm PDF, callback1→2.
4. Nhập bad-date vào trường Từ ngày rồi tải: thông báo ngày không hợp lệ, bảng/số liệu và nút xuất tiếp tục bị bỏ, bộ đếm giữ2.
5. Nhập lại2026-11-01, tải: dữ liệu330.000đ và các nút trở lại; bấm Excel, callback2→3. Không ghi nhận console error tại lần đọc cuối.

Đây là kiểm UI/report client đã biên dịch trong browser với **HTTP giả lập**, không phải dữ liệu Workers/D1 hay kiểm nội dung file Excel/PDF. Các lượt kiểm tải file thật trước được ghi riêng, không lấy callback QA thay cho bằng chứng tải file.

## Build và bằng chứng

Lượt đầu fixture có phản hồi tiếng Việt nhưng thiếu header JSON UTF-8, browser báo lỗi mã hóa trước khi tải được báo cáo. Đã sửa header fixture; không sửa client/API vì đây là lỗi chuẩn bị QA. Lượt build cuối **46,8 giây/exit0**, format/analyze entrypoint sạch. Cờ pwa-strategy=none chỉ dùng cho build QA; Flutter cảnh báo cờ deprecated, không đổi cấu hình PWA sản phẩm. Dùng origin loopback mới8086 tránh cache fixture cũ8085.

Artifacts: web-report-browser-20261129-build.log, -analyze.log, -proof.json, -error.jpg và -recovered.jpg. Có ảnh lúc lỗi/báo cáo được ẩn và ảnh sau phục hồi. Một thao tác click gặp node semantics vừa đổi; đã đọc lại AX rồi thao tác đúng node mới, không sửa DOM hoặc state ứng dụng.

Tab và cả hai static server QA8085/8086 đã đóng, cổng không còn nghe. Candidate Web101435Z đối chiếu SHA giữ nguyên: không rebuild gói sản phẩm vì chỉ thêm entrypoint QA. Runtime source/số liệu thật không bị sửa. Không chạy lại11 test VM của lượt trước vì runtime không đổi; không cộng số bước browser thành test suite mới.

## Chạy lại và giới hạn

Từ app:

```powershell
flutter build web --release --no-pub --no-wasm-dry-run --target=test/browser/report_reload_probe.dart --output=build/web-report-reload-probe --pwa-strategy=none
```

Serve duy nhất build/web-report-reload-probe bằng static server loopback/cổng QA trống, mở tab riêng. Trang tự tải lần đầu; lần bấm Xem báo cáo tiếp theo có lỗi503 cố ý, lần nữa phục hồi. Khi muốn thử ngày sai, dùng ô Từ ngày; không nhập thông tin cửa hàng thật. File QA không được import từ lib/main.dart hoặc đóng kèm gói sản phẩm.

File đổi: entrypoint QA mới, README/backlog/progress và hồ sơ này; bổ sung link vào báo cáo sửa lỗi trước. Công cụ Flutter/Dart, Python static server, PowerShell/Git/apply_patch và CUA IAB; áp dụng Ponytail, không agent hoặc dependency mới.

Chưa thử Safari/iPhone, mất mạng tới server thật trong kịch bản này hoặc deploy. Native candidate trước chưa chứa sửa báo cáo/CloudApi. Backup ngoài máy/khóa độc lập chưa xác minh. Không commit/push/deploy, dữ liệu thật, emulator hoặc phí. Đề xuất: không thêm tính năng.
