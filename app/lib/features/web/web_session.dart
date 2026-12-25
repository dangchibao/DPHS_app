import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/sync/cloud_api.dart';
import '../../core/auth/permissions.dart';
import 'web_cart_cache.dart';

/// Không mở SQLite, không lưu token/lease hoặc tự đăng nhập lại khi mất mạng.
class WebSession extends ChangeNotifier {
  WebSession(
    this.api, {
    DateTime Function()? clock,
    this.cartTab,
    this.cartDisk,
  }) : clock = clock ?? DateTime.now {
    api.onUnauthorized = () =>
        invalidate('Phiên online hết hạn hoặc đã bị thu hồi.');
  }
  final CloudApi api;
  final CartTab? cartTab;
  final CartDisk? cartDisk;
  int _generation = 0;
  WebCartCache? carts;
  final DateTime Function() clock;
  Map<String, Object?>? user;
  String? storeId, storeName, deviceId, message;
  DateTime? expiresAt;
  Timer? _timer;
  bool _checking = false;
  bool checkoutUnconfirmed = false;
  int _networkFailures = 0;

  /// Số lần kiểm tra liên tiếp (30 giây/lần) không liên lạc được máy chủ
  /// mới đóng phiên: một lần chớp mạng không bắt đăng nhập lại.
  static const networkFailureLimit = 3;
  bool get active =>
      user != null && expiresAt?.isAfter(clock()) == true && api.token != null;
  bool can(Permission permission) =>
      active &&
      permissionsByRole[Role.values.byName(user!['role'] as String)]!.contains(
        permission,
      );

  /// Không mở quầy cho tới khi đã giành được quyền ghi bản lưu của quầy đó.
  Future<void> start(
    Map<String, Object?> response, {
    bool restoring = false,
  }) async {
    final generation = ++_generation;
    final key = response['cart_storage_key'];
    final actor = response['user'] as Map;
    final role = actor['role'] as String;
    WebCartCache? cache;
    if ((kIsWeb || cartDisk != null) &&
        key is String &&
        RegExp(r'^[a-f0-9]{64}$').hasMatch(key) &&
        permissionsByRole[Role.values.byName(role)]!.contains(
          Permission.sell,
        )) {
      final scope = [
        api.baseUrl,
        response['store_id'] as String,
        response['device_id'] as String,
        actor['id'] as String,
        role,
      ];
      final expiry = DateTime.parse(response['expires_at'] as String).toUtc();
      final legacy = WebCartCache(
        tab: cartTab ?? const CartTab(),
        key: response['cart_key'],
        scope: [...scope, expiry.toIso8601String()],
        restoring: restoring,
      );
      cache = await WebCartCache.open(
        disk: cartDisk ?? const CartDisk(),
        legacy: legacy,
        key: key,
        scope: scope,
      );
      if (generation != _generation ||
          !expiry.isAfter(clock()) ||
          api.token == null) {
        cache.close(clear: false);
        return;
      }
    }
    accept(response, restoring: restoring, prepared: cache);
  }

  void accept(
    Map<String, Object?> response, {
    bool restoring = false,
    WebCartCache? prepared,
  }) {
    _generation++;
    _networkFailures = 0;
    user = Map<String, Object?>.from(response['user'] as Map);
    storeId = response['store_id'] as String;
    final store = response['store'];
    storeName = store is Map ? store['name'] as String? : null;
    deviceId = response['device_id'] as String;
    expiresAt = DateTime.parse(response['expires_at'] as String);
    carts?.close(clear: false);
    carts = prepared;
    if (prepared == null && (kIsWeb || cartTab != null)) {
      final tab = cartTab ?? const CartTab();
      if (can(Permission.sell)) {
        carts = WebCartCache(
          tab: tab,
          key: response['cart_key'],
          scope: [
            api.baseUrl,
            storeId!,
            deviceId!,
            user!['id'] as String,
            user!['role'] as String,
            expiresAt!.toUtc().toIso8601String(),
          ],
          restoring: restoring,
        );
      } else {
        try {
          tab.write(null);
        } catch (_) {
          // Trình duyệt có thể chặn bộ nhớ.
        }
      }
    }
    message = null;
    checkoutUnconfirmed = false;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => verify());
    notifyListeners();
  }

  Future<void> verify() async {
    if (_checking || user == null) return;
    if (!active) {
      invalidate('Phiên online đã hết hạn.');
      return;
    }
    _checking = true;
    final expected = api.token;
    try {
      final actor = await api.send('/auth/me');
      if (api.token != expected) return;
      _networkFailures = 0;
      if (actor['device_kind'] != 'web' ||
          actor['user_id'] != user!['id'] ||
          actor['role'] != user!['role'] ||
          actor['store_id'] != storeId ||
          actor['device_id'] != deviceId) {
        invalidate('Quyền truy cập đã thay đổi. Vui lòng đăng nhập lại.');
      }
    } catch (error) {
      if (api.token == expected) {
        // Máy chủ bận, chạm hạn mức hay lỗi tạm thời cũng giống mất mạng: chỉ
        // đóng phiên khi lặp lại đủ số lần. Bị từ chối quyền thì đóng ngay.
        if (error is CloudError &&
            error.status >= 400 &&
            error.status < 500 &&
            error.status != 408 &&
            error.status != 429 &&
            error.code != 'INVALID_RESPONSE') {
          invalidate('Quyền truy cập đã thay đổi. Vui lòng đăng nhập lại.');
          return;
        }
        if (++_networkFailures < networkFailureLimit) return;
        invalidate(
          'Mất kết nối quá lâu nên phiên đã đóng. Kết nối mạng rồi đăng nhập lại.',
        );
      }
    } finally {
      _checking = false;
    }
  }

  void invalidate(String reason, {bool signOut = false}) {
    _generation++;
    final saved = carts?.persistent == true;
    carts?.close(clear: signOut || !saved);
    carts = null;
    _timer?.cancel();
    api.token = null;
    api.currentUserId = null;
    api.currentUsername = null;
    user = null;
    expiresAt = null;
    message = checkoutUnconfirmed
        ? '$reason Có hóa đơn chưa rõ kết quả. Sau khi đăng nhập, kiểm tra Hóa đơn trước khi thu tiền lần nữa.'
        : reason;
    checkoutUnconfirmed = false;
    notifyListeners();
  }

  Future<void> logout() async {
    final token = api.token;
    invalidate('Đã đăng xuất.', signOut: true);
    if (token != null) {
      try {
        await api.send('/auth/logout', body: {}, tokenOverride: token);
      } catch (_) {
        /* Token RAM đã xóa; phiên server có thời hạn. */
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    carts?.close(clear: false);
    _timer?.cancel();
    api.onUnauthorized = null;
    super.dispose();
  }
}
