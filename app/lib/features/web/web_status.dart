import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../core/web/browser.dart' as browser;

/// Đọc phiên bản đang phát hành (version.json, không dùng cache).
Future<String?> loadDeployedVersion() async {
  final uri = Uri.base
      .resolve('version.json')
      .replace(
        queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'},
      );
  final response = await http
      .get(uri, headers: {'Cache-Control': 'no-cache'})
      .timeout(const Duration(seconds: 10));
  if (response.statusCode != 200) return null;
  final data = jsonDecode(response.body);
  if (data is! Map) return null;
  return '${data['version']}+${data['build_number']}';
}

/// Khung Web PWA: báo mất mạng và báo có phiên bản mới, không chặn thao tác.
class WebStatusFrame extends StatefulWidget {
  const WebStatusFrame({
    super.key,
    required this.child,
    this.versionLoader,
    this.initialOnline,
    this.connectivity,
    this.onReload,
    this.checkEvery = const Duration(minutes: 10),
  });

  final Widget child;
  final Future<String?> Function()? versionLoader;
  final bool? initialOnline;
  final void Function() Function(void Function(bool online))? connectivity;
  final VoidCallback? onReload;
  final Duration checkEvery;

  @override
  State<WebStatusFrame> createState() => _WebStatusFrameState();
}

class _WebStatusFrameState extends State<WebStatusFrame>
    with WidgetsBindingObserver {
  late bool online = widget.initialOnline ?? browser.browserOnline();
  String? runningVersion;
  bool updateAvailable = false;
  void Function()? stopListening;
  Timer? timer;

  Future<String?> Function()? get loader =>
      widget.versionLoader ?? (kIsWeb ? loadDeployedVersion : null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    stopListening = (widget.connectivity ?? browser.listenConnectivity)((
      value,
    ) {
      if (!mounted || value == online) return;
      setState(() => online = value);
      if (value) unawaited(checkVersion());
    });
    unawaited(checkVersion());
    if (loader != null) {
      timer = Timer.periodic(widget.checkEvery, (_) => checkVersion());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stopListening?.call();
    timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(checkVersion());
  }

  Future<void> checkVersion() async {
    final load = loader;
    if (load == null || updateAvailable) return;
    try {
      final version = await load();
      if (!mounted || version == null) return;
      if (runningVersion == null) {
        runningVersion = version;
      } else if (version != runningVersion) {
        setState(() => updateAvailable = true);
      }
    } catch (_) {
      // Mất mạng hoặc máy chủ bận: thử lại ở lần kiểm sau.
    }
  }

  Widget banner({
    required Color color,
    required IconData icon,
    required String text,
    Widget? action,
  }) => Material(
    color: color,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
            ?action,
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Overlay.wrap(
    child: Column(
      children: [
        if (!online)
          banner(
            color: const Color(0xffffe4e6),
            icon: Icons.wifi_off,
            text: 'Mất kết nối mạng. Web cần Internet; chờ có mạng rồi thao tác lại.',
          ),
        if (updateAvailable)
          banner(
            color: const Color(0xffdbeafe),
            icon: Icons.system_update_alt,
            text: 'Đã có phiên bản mới. Tải lại để dùng (cần đăng nhập lại).',
            action: TextButton(
              onPressed: widget.onReload ?? browser.reloadPage,
              child: const Text('Tải lại'),
            ),
          ),
        Expanded(child: widget.child),
      ],
    ),
  );
}
