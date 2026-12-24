import 'dart:async';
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

JSObject get _local => _window['localStorage'] as JSObject;

List<String> localKeys(String prefix) {
  final storage = _local;
  final length = (storage['length'] as JSNumber).toDartInt;
  final result = <String>[];
  for (var i = 0; i < length; i++) {
    final name = storage.callMethod<JSString?>('key'.toJS, i.toJS)?.toDart;
    if (name != null && name.startsWith(prefix)) result.add(name);
  }
  return result;
}

String? readLocalValue(String name) =>
    _local.callMethod<JSString?>('getItem'.toJS, name.toJS)?.toDart;

void writeLocalValue(String name, String? value) {
  if (value == null) {
    _local.callMethod('removeItem'.toJS, name.toJS);
  } else {
    _local.callMethod('setItem'.toJS, name.toJS, value.toJS);
  }
}

/// Không chờ quầy khác. Giữ khóa tới khi trả lại hoặc trình duyệt đóng tab.
Future<void Function()?> tryBrowserLock(String name) {
  final locks = (_window['navigator'] as JSObject)['locks'] as JSObject?;
  if (locks == null) throw UnsupportedError('Không có Web Locks');
  final acquired = Completer<void Function()?>();
  final release = Completer<JSAny?>();
  final onLock = ((JSObject? lock) {
    if (lock == null) {
      acquired.complete(null);
      release.complete(null);
    } else {
      acquired.complete(() => release.complete(null));
    }
    return release.future.toJS;
  }).toJS;
  final request = locks.callMethod<JSPromise<JSAny?>>(
    'request'.toJS,
    name.toJS,
    {'ifAvailable': true}.jsify(),
    onLock,
  );
  unawaited(
    request.toDart.then<void>(
      (_) {},
      onError: (Object e) {
        if (!acquired.isCompleted) acquired.completeError(e);
      },
    ),
  );
  return acquired.future;
}
