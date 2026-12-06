// Tiện ích trình duyệt cho Web PWA; trên Windows/Android dùng bản rỗng.
export 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';
