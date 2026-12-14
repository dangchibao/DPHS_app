{{flutter_js}}
{{flutter_build_config}}

// Không dùng service worker cũ của Flutter (đã ngừng hỗ trợ, tự gỡ và tải lại
// trang). PWA dùng sw.js riêng chỉ để hiện trang báo mất kết nối.
_flutter.loader.load();
