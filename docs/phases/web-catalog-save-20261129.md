# Danh mục Web: giữ hộp thoại khi đang lưu — 29/11/2026

LEVEL 3: vòng đời thao tác ghi và xác nhận idempotent. Rà WebCatalogPage/editor và các kiểm thử có sẵn, không mở tính năng mới.

## Lỗi và sửa

Nút Đóng và các trường đã bị khóa khi chờ API, nhưng route dialog vẫn có thể bị pop bằng chạm ngoài hoặc quay lại của Navigator. Nếu đóng trong lúc POST chưa trả, Future showDialog trả null, trang không tải lại sau ACK đến muộn. Người dùng không thấy kết quả mới, dễ hiểu nhầm chưa lưu; pending UUID trong editor cũng không còn để retry cùng ngữ cảnh.

Bọc editor bằng PopScope(canPop: !busy). Khi đang gửi/chờ ACK, các thao tác pop qua route bị chặn. Khi ACK đúng, Navigator.pop(true) của luồng lưu vẫn đóng được và trang gọi load; khi không bận, chạm ngoài/Đóng vẫn hoạt động như trước. Không thay validation, payload, UUID/fingerprint, API RBAC, sổ cái hoặc logic sản phẩm.

## Kiểm chứng

Hai widget regression mobile390×844, mỗi case giữ phản hồi POST bằng Completer:

- Chạm ngoài dialog trong lúc chờ.
- Quay lại qua binding/Navigator trong lúc chờ.

Trên code cũ, cả hai tái hiện lỗi GET danh mục chỉ1 thay vì2 sau ACK (không refresh). Sau sửa, editor giữ trong lúc lưu, chỉ có1 POST; khi ACK đúng thì dialog đóng và GET danh mục tăng1→2. Mở dialog mới không lưu rồi chạm ngoài vẫn đóng, không trap người dùng ở trạng thái rảnh.

Lượt tích hợp web_catalog_test.dart8 case + cloud_api_session_test.dart10 case: **18/18 đạt**. Bao gồm retry503 giữ nguyên UUID/payload, chỉ gửi products/product_variants/stock_threshold_rules (không ghi ledger), tìm kiếm/cursor/cuộn/mobile VND và thu hồi đúng token. Format/analyze2 file sạch; lệnh analyze ban đầu chạy sai cwd nên không tìm thấy file, đã chạy lại đúng app và nhận No issues found.

Logs artifacts/web-catalog-save-20261129-red.log, -tests.log, -analyze.log. Chạy lại từ app: `flutter test --no-pub test/web_catalog_test.dart test/cloud_api_session_test.dart --reporter expanded`.

## Bàn giao

Snapshot516 file SHA256 `fc9ed55bc3f2805b35bed2a436b83f727a8de881067e5a056eef5bf3ded1ae95`, CRC/manifest/hash/cây giải nén đạt; proof artifacts/source-snapshot-web-catalog-save-20261129.json. Bao gồm sửa runtime/test và các sửa Web trước, không dữ liệu/secret. Vẫn cùng máy, chưa thay bản sao ngoài máy. Snapshot trước báo cáo kết quả lượt này.

Web release build **67,6 giây/exit0** từ snapshot riêng tại artifacts/w29-71c5681b, API_URL staging HTTPS. [Gói Web mới](../../artifacts/releases/ngoc-thanh-web-0.7.0-staging-candidate-20261129T102734Z.zip),15.567.692 bytes, SHA256 `057e731e32f9f8c179a377d123827f835b18b6759aef5bde6961d8a489bdd2f3`. Manifest78 file/CRC/hash từng file/cây giải nén thật đạt, compiledJS có API staging và không endpoint/password QA. Bao gồm cả sửa báo cáo và phiên Web trước. Gói staging cũ/rootQA build và candidate101435Z giữ nguyên. Proof artifacts/web-catalog-save-candidate-20261129-proof.json, log web-catalog-save-package-20261129.log. Không deploy.

## File và giới hạn

Sửa app/lib/features/web/web_catalog_page.dart (thêm PopScope và format indent), thêm test trong web_catalog_test.dart, cập nhật README/backlog/progress và báo cáo này. Công cụ Flutter/Dart, PowerShell/Git/apply_patch, Python snapshot/packager; áp dụng Ponytail, giữ cấu trúc widget test hiện có; không agent hoặc dependency mới.

Chặn pop route nội bộ lúc busy, **không chặn đóng tab/reload/trình duyệt điều hướng khỏi trang**; không biến Web thành offline-first hoặc lưu outbox cục bộ. Kiểm lỗi bằng WidgetTester/HTTP giả lập, chưa thử trực tiếp dialog trên Safari hoặc browser/server thật. Không sửa dữ liệu thật, commit/push/deploy, emulator hoặc phí. Native không dùng editor Web này; gói native trước vẫn chưa chứa các sửa CloudApi/báo cáo online mới. Đề xuất: không thêm tính năng.

Lượt tiếp theo đã [kiểm dialog/retry trên browser](web-catalog-browser-20261129.md): chạm ngoài/Escape bị chặn lúc busy,503 giữ form, retry cùngpayload vàACK đóng/refresh đúng; idle vẫn đóng. Cập nhật phần “chưa browser” ở trên, nhưng vẫn chưa Safari hoặc Workers/D1 thật.
