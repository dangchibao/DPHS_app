import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/device_identity.dart';
import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import 'web_login.dart';
import 'web_session.dart';
import 'web_shell.dart';

class WebPortal extends StatefulWidget {
  const WebPortal({
    super.key,
    this.apiFactory,
    this.initialEndpoint,
    this.restoreOnStart = kIsWeb,
  });
  final CloudApi Function(String)? apiFactory;
  final String? initialEndpoint;

  /// Tải lại trang (F5) thì xin lại phiên bằng cookie HttpOnly của máy chủ.
  final bool restoreOnStart;
  @override
  State<WebPortal> createState() => _WebPortalState();
}

class _WebPortalState extends State<WebPortal> {
  final endpoint = TextEditingController(
        text: const String.fromEnvironment('API_URL'),
      ),
      username = TextEditingController(),
      password = TextEditingController(),
      store = TextEditingController(),
      device = TextEditingController(),
      enrollment = TextEditingController();
  WebSession? session;
  bool busy = false, ready = false;
  String? error, notice;
  static const storage = FlutterSecureStorage();
  String get endpointUrl =>
      endpoint.text.trim().replaceFirst(RegExp(r'/+$'), '');
  @override
  void initState() {
    super.initState();
    if (widget.initialEndpoint != null) {
      endpoint.text = widget.initialEndpoint!;
    } else if (endpoint.text.isEmpty && kIsWeb) {
      // Máy chủ phục vụ giao diện cũng chính là API, nên người dùng không phải nhập.
      endpoint.text = Uri.base.origin;
    }
    unawaited(
      restoreIdentity(endpointUrl)
          .then((_) => resumeSession())
          .whenComplete(() {
            if (mounted) setState(() => ready = true);
          }),
    );
  }

  Future<void> resumeSession() async {
    if (!widget.restoreOnStart || endpointUrl.isEmpty) return;
    try {
      final s = await connection();
      final response = await s.api.restoreWeb();
      if (!mounted) {
        s.api.token = null;
        return;
      }
      if (response != null) s.accept(response);
    } catch (_) {
      // Không khôi phục được thì hiện màn đăng nhập bình thường.
    }
  }

  Future<void> restoreIdentity(String url) async {
    if (url.isEmpty || store.text.isNotEmpty || device.text.isNotEmpty) return;
    try {
      final name = await storage.read(key: 'web_user:$url');
      if (mounted && name != null && username.text.isEmpty) {
        username.text = name;
      }
      final encoded = await storage.read(key: 'web_identity:$url');
      final saved = encoded == null
          ? {
              'store_id': await storage.read(key: 'web_store:$url'),
              'device_id': await storage.read(key: 'web_device:$url'),
            }
          : jsonDecode(encoded);
      // Loading configuration must not overwrite manual edits or a different
      // endpoint selected while secure storage was being read.
      if (!mounted ||
          endpointUrl != url ||
          store.text.isNotEmpty ||
          device.text.isNotEmpty) {
        return;
      }
      if (saved is Map &&
          saved['store_id'] is String &&
          saved['device_id'] is String &&
          (saved['store_id'] as String).isNotEmpty &&
          (saved['device_id'] as String).isNotEmpty) {
        setState(() {
          store.text = saved['store_id'] as String;
          device.text = saved['device_id'] as String;
        });
      }
    } catch (_) {
      // Corrupt/unavailable local configuration does not prevent entering IDs.
      // Authentication and permissions still come from the online API.
    }
  }

  Future<void> saveIdentity(String url, String storeId, String deviceId) =>
      storage.write(
        key: 'web_identity:$url',
        value: jsonEncode({'store_id': storeId, 'device_id': deviceId}),
      );

  @override
  void dispose() {
    session?.dispose();
    session?.api.close();
    for (final c in [endpoint, username, password, store, device, enrollment]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<WebSession> connection() async {
    final url = endpointUrl;
    cloudEndpoint(url, '/auth/me');
    if (session?.api.baseUrl != url) {
      session?.dispose();
      session?.api.close();
      session = WebSession(widget.apiFactory?.call(url) ?? CloudApi(url));
    }
    await restoreIdentity(url);
    return session!;
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) {
        password.clear();
        setState(() => busy = false);
      }
    }
  }

  Future<void> enroll() => run(() async {
    final s = await connection();
    final response = await s.api.send(
      '/devices/enroll',
      authenticated: false,
      body: {
        'token': enrollment.text.trim(),
        'kind': 'web',
        'installation_id': await installationId(),
      },
    );
    final claimed = Map<String, Object?>.from(response['device'] as Map);
    if (claimed['kind'] != 'web') {
      throw StateError(
        'Mã này dành cho máy bán hàng. Cần chủ mời trình duyệt online.',
      );
    }
    store.text = (response['store'] as Map)['id'] as String;
    device.text = claimed['id'] as String;
    await saveIdentity(s.api.baseUrl, store.text, device.text);
    enrollment.clear();
    notice = claimed['status'] == 'approved'
        ? 'Trình duyệt đã được duyệt. Có thể đăng nhập.'
        : 'Đã đăng ký trình duyệt. Chủ cần duyệt thiết bị trước khi đăng nhập.';
  });
  Future<void> login() => run(() async {
    if (username.text.trim().isEmpty || password.text.isEmpty) {
      throw StateError('Nhập tài khoản và mật khẩu.');
    }
    final s = await connection();
    final response = await s.api.loginWeb(
      username.text.trim(),
      password.text,
      store.text.trim(),
      device.text.trim(),
    );
    if (!mounted) {
      s.api.token = null;
      return;
    }
    try {
      await storage.write(
        key: 'web_user:${s.api.baseUrl}',
        value: username.text.trim(),
      );
    } catch (_) {
      // Chỉ là tiện ích nhớ tên đăng nhập; không ảnh hưởng đăng nhập.
    }
    try {
      // A single record keeps the two IDs together. No password, token,
      // role or offline grant is persisted by the portal.
      await saveIdentity(
        s.api.baseUrl,
        response['store_id'] as String,
        response['device_id'] as String,
      );
    } catch (_) {
      if (mounted) {
        s.invalidate(
          'Không lưu được cấu hình trình duyệt. Kiểm tra quyền lưu trữ rồi đăng nhập lại.',
        );
      } else {
        s.api.token = null;
      }
      rethrow;
    }
    if (!mounted) {
      s.api.token = null;
      return;
    }
    s.accept(response);
  });
  @override
  Widget build(BuildContext context) {
    final s = session;
    if (s != null) {
      return ListenableBuilder(
        listenable: s,
        builder: (context, _) => s.active
            ? Navigator(
                key: ValueKey(s.api.token),
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => WebWorkspace(session: s),
                ),
              )
            : loginForm(s.message),
      );
    }
    return loginForm(null);
  }

  bool get registered =>
      store.text.trim().isNotEmpty && device.text.trim().isNotEmpty;

  Future<void> openSettings() async {
    await showDialog<void>(
      context: context,
      builder: (context) => ConnectionSettingsDialog(
        endpoint: endpoint,
        store: store,
        device: device,
        onForget: () async {
          final url = endpointUrl;
          try {
            await storage.delete(key: 'web_identity:$url');
            await storage.delete(key: 'web_store:$url');
            await storage.delete(key: 'web_device:$url');
          } catch (_) {}
          store.clear();
          device.clear();
          if (context.mounted) Navigator.pop(context);
        },
      ),
    );
    if (!mounted) return;
    setState(() {});
    await restoreIdentity(endpointUrl);
  }

  Widget loginForm(String? message) => WebLoginView(
    username: username,
    password: password,
    enrollment: enrollment,
    busy: busy,
    ready: ready,
    registered: registered,
    error: error,
    notice: notice,
    sessionMessage: message,
    onLogin: login,
    onEnroll: enroll,
    onSettings: openSettings,
  );
}
