import 'dart:js_interop';
import 'dart:js_interop_unsafe';

JSObject get _window => globalContext;

bool browserOnline() {
  final navigator = _window['navigator'] as JSObject?;
  final online = navigator?['onLine'];
  return online == null || (online as JSBoolean).toDart;
}

/// Nghe sự kiện online/offline của trình duyệt; trả về hàm hủy đăng ký.
void Function() listenConnectivity(void Function(bool online) onChange) {
  final onOnline = ((JSAny? _) => onChange(true)).toJS;
  final onOffline = ((JSAny? _) => onChange(false)).toJS;
  _window.callMethod('addEventListener'.toJS, 'online'.toJS, onOnline);
  _window.callMethod('addEventListener'.toJS, 'offline'.toJS, onOffline);
  return () {
    _window.callMethod('removeEventListener'.toJS, 'online'.toJS, onOnline);
    _window.callMethod('removeEventListener'.toJS, 'offline'.toJS, onOffline);
  };
}

void reloadPage() {
  final location = _window['location'] as JSObject;
  location.callMethod('reload'.toJS);
}

/// Chỉ đăng ký khi tab có giao dịch hoặc giỏ chưa xong. Trình duyệt tự
/// quyết định khi nào có thể hiện hộp thoại xác nhận rời trang.
void Function() warnBeforeLeave() {
  final listener = ((JSObject event) {
    event.callMethod('preventDefault'.toJS);
    event['returnValue'] = true.toJS;
  }).toJS;
  _window.callMethod('addEventListener'.toJS, 'beforeunload'.toJS, listener);
  return () {
    _window.callMethod(
      'removeEventListener'.toJS,
      'beforeunload'.toJS,
      listener,
    );
  };
}

String? readTabValue(String key) {
  final tab = _window['sessionStorage'] as JSObject;
  return tab.callMethod<JSString?>('getItem'.toJS, key.toJS)?.toDart;
}

void writeTabValue(String key, String? value) {
  final tab = _window['sessionStorage'] as JSObject;
  if (value == null) {
    tab.callMethod('removeItem'.toJS, key.toJS);
  } else {
    tab.callMethod('setItem'.toJS, key.toJS, value.toJS);
  }
}
