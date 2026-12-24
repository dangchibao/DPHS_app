/// Bản native: luôn coi là có mạng, không theo dõi sự kiện trình duyệt.
bool browserOnline() => true;

/// Trả về hàm hủy đăng ký.
void Function() listenConnectivity(void Function(bool online) onChange) =>
    () {};

void reloadPage() {}

void Function() warnBeforeLeave() => () {};
