import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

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
      password = TextEditingController();
  WebSession? session;
  bool inWorkspace = false;
  bool busy = false, ready = false;
  String? error, notice;

  /// Cửa hàng đã chọn lần trước của tài khoản đang nhập: {id, code, name}.
  Map<String, Object?>? storeChoice;
  int _choiceRead = 0;
  static const storage = FlutterSecureStorage();
  String get endpointUrl =>
      endpoint.text.trim().replaceFirst(RegExp(r'/+$'), '');
  String storeKey(String url, String user) =>
      'web_last_store:$url:${user.trim().toLowerCase()}';

  @override
  void initState() {
    super.initState();
    if (widget.initialEndpoint != null) {
      endpoint.text = widget.initialEndpoint!;
    } else if (endpoint.text.isEmpty && kIsWeb) {
      // Máy chủ phục vụ giao diện cũng chính là API, nên người dùng không phải nhập.
      endpoint.text = Uri.base.origin;
    }
    username.addListener(loadStoreChoice);
    unawaited(
      rememberUser(endpointUrl).then((_) => resumeSession()).whenComplete(() {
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
      if (response != null) await s.start(response, restoring: true);
    } catch (_) {
      // Không khôi phục được thì hiện màn đăng nhập bình thường.
    }
  }

  /// Điền sẵn tài khoản đăng nhập lần trước (không bao giờ lưu mật khẩu).
  Future<void> rememberUser(String url) async {
    if (url.isEmpty) return;
    try {
      final name = await storage.read(key: 'web_user:$url');
      if (mounted && name != null && username.text.isEmpty) {
        username.text = name;
      }
    } catch (_) {
      // Bộ nhớ trình duyệt lỗi thì người dùng tự nhập tài khoản.
    }
  }

  Future<void> loadStoreChoice() async {
    final ticket = ++_choiceRead, url = endpointUrl, user = username.text;
    Map<String, Object?>? choice;
    if (url.isNotEmpty && user.trim().isNotEmpty) {
      try {
        final raw = await storage.read(key: storeKey(url, user));
        if (raw != null) choice = Map<String, Object?>.from(jsonDecode(raw));
      } catch (_) {}
    }
    if (!mounted || ticket != _choiceRead) return;
    if (choice?['id'] != storeChoice?['id']) {
      setState(() => storeChoice = choice);
    }
  }

  Future<void> forgetStoreChoice() async {
    try {
      await storage.delete(key: storeKey(endpointUrl, username.text));
    } catch (_) {}
    _choiceRead++;
    if (mounted) {
      setState(() {
        storeChoice = null;
        notice = 'Lần đăng nhập này sẽ hỏi chọn cửa hàng.';
      });
    }
  }

  @override
  void dispose() {
    username.removeListener(loadStoreChoice);
    session?.dispose();
    session?.api.close();
    for (final c in [endpoint, username, password]) {
      c.dispose();
    }
    super.dispose();
  }

  // showDialog mặc định mở trên Navigator gốc. Bỏ Navigator của quầy
  // khi hết phiên chưa đủ để đóng các biểu mẫu và thông báo bên trên nó.
  void sessionChanged() {
    final wasActive = inWorkspace;
    inWorkspace = session?.active == true;
    if (!mounted || inWorkspace || !wasActive) return;
    final portal = ModalRoute.of(context);
    if (portal != null && portal.isActive) {
      Navigator.of(context)
          .popUntil((route) => route == portal || route.isFirst);
    }
    ScaffoldMessenger.maybeOf(context)
      ?..clearSnackBars()
      ..removeCurrentSnackBar();
  }

  Future<WebSession> connection() async {
    final url = endpointUrl;
    cloudEndpoint(url, '/auth/me');
    if (session?.api.baseUrl != url) {
      session?.dispose();
      session?.api.close();
      session = WebSession(widget.apiFactory?.call(url) ?? CloudApi(url))
        ..addListener(sessionChanged);
    }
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

  Future<void> login() => run(() async {
    final name = username.text.trim();
    if (name.isEmpty || password.text.isEmpty) {
      throw StateError('Nhập tài khoản và mật khẩu.');
    }
    final s = await connection();
    var response = await s.api.loginWeb(
      name,
      password.text,
      storeChoice?['id'] as String?,
      null,
    );
    if (response['choose_store'] case final List stores when mounted) {
      final picked = await pickStore(context, [
        for (final store in stores) Map<String, Object?>.from(store as Map),
      ]);
      if (picked == null || !mounted) return;
      response = await s.api.loginWeb(
        name,
        password.text,
        picked['id'] as String,
        null,
      );
    }
    if (!mounted || response['token'] == null) {
      s.api.token = null;
      if (mounted) throw StateError('Chưa chọn được cửa hàng. Thử lại.');
      return;
    }
    try {
      // Chỉ nhớ tên đăng nhập và cửa hàng đã chọn; không lưu mật khẩu/token.
      await storage.write(key: 'web_user:${s.api.baseUrl}', value: name);
      final store = response['store'];
      if (store is Map) {
        await storage.write(
          key: storeKey(s.api.baseUrl, name),
          value: jsonEncode(store),
        );
        storeChoice = Map<String, Object?>.from(store);
      }
    } catch (_) {
      // Chỉ là tiện ích ghi nhớ; không ảnh hưởng đăng nhập.
    }
    if (!mounted) {
      s.api.token = null;
      return;
    }
    await s.start(response);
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

  Future<void> openSettings() async {
    await showDialog<void>(
      context: context,
      builder: (context) => ConnectionSettingsDialog(endpoint: endpoint),
    );
    if (!mounted) return;
    setState(() {});
    await loadStoreChoice();
  }

  Widget loginForm(String? message) => WebLoginView(
    username: username,
    password: password,
    busy: busy,
    ready: ready,
    store: storeChoice == null
        ? null
        : 'Cửa hàng: ${storeChoice!['name'] ?? storeChoice!['code']}',
    onChangeStore: forgetStoreChoice,
    error: error,
    notice: notice,
    sessionMessage: message,
    onLogin: login,
    onSettings: openSettings,
  );
}
