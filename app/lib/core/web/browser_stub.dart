/// Bản native: luôn coi là có mạng, không theo dõi sự kiện trình duyệt.
bool browserOnline() => true;

/// Trả về hàm hủy đăng ký.
void Function() listenConnectivity(void Function(bool online) onChange) =>
    () {};

void reloadPage() {}

void Function() warnBeforeLeave() => () {};

String? readTabValue(String key) => null;
void writeTabValue(String key, String? value) =>
    throw UnsupportedError('Chỉ lưu giỏ trên Web.');

List<String> localKeys(String prefix) => const [];
String? readLocalValue(String name) => null;
void writeLocalValue(String name, String? value) =>
    throw UnsupportedError('Web');
Future<void Function()?> tryBrowserLock(String name) =>
    throw UnsupportedError('Web');
