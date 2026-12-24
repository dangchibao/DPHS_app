import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../core/app_version.dart';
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
  return deployedWebVersion(jsonDecode(response.body));
}

@visibleForTesting
String? deployedWebVersion(Object? data) {
  if (data is! Map || data['app_name'] != 'ngoc_thanh_pos') return null;
  final version = data['version'];
  final build = data['build_number'];
  if (version is! String || !RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version)) {
    return null;
  }
  if (!RegExp(r'^\d+$').hasMatch('$build')) return null;
  return '$version+$build';
}

/// Mỗi giỏ và hộp thoại tự đăng ký riêng, kể cả giỏ đang ẩn trong phiên.
/// Chỉ theo dõi trạng thái, không lưu nội dung giao dịch vào trình duyệt.
class WebWorkGuard extends StatefulWidget {
  const WebWorkGuard({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<WebWorkGuard> createState() => _WebWorkGuardState();
}

class _WebWorkGuardState extends State<WebWorkGuard> {
  _WebStatusFrameState? frame;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.findAncestorStateOfType<_WebStatusFrameState>();
    if (next != frame) {
      frame?.protect(this, false);
      frame = next;
      frame?.protect(this, widget.active);
    }
  }

  @override
  void didUpdateWidget(WebWorkGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) frame?.protect(this, widget.active);
  }

  @override
  void dispose() {
    frame?.protect(this, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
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
    this.warnBeforeLeave,
    this.checkEvery = const Duration(minutes: 10),
  });

  final Widget child;
  final Future<String?> Function()? versionLoader;
  final bool? initialOnline;
  final void Function() Function(void Function(bool online))? connectivity;
  final VoidCallback? onReload;
  final VoidCallback Function()? warnBeforeLeave;
  final Duration checkEvery;

  @override
  State<WebStatusFrame> createState() => _WebStatusFrameState();
}

class _WebStatusFrameState extends State<WebStatusFrame>
    with WidgetsBindingObserver {
  late bool online = widget.initialOnline ?? browser.browserOnline();
  bool updateAvailable = false;
  void Function()? stopListening;
  Timer? timer;
  final protected = <_WebWorkGuardState>{};
  VoidCallback? stopWarning;

  void protect(_WebWorkGuardState guard, bool active) {
    final wasEmpty = protected.isEmpty;
    if (active) {
      protected.add(guard);
    } else {
      protected.remove(guard);
    }
    if (protected.isEmpty == wasEmpty) return;
    if (protected.isEmpty) {
      stopWarning?.call();
      stopWarning = null;
    } else {
      stopWarning = (widget.warnBeforeLeave ?? browser.warnBeforeLeave)();
    }
    if (updateAvailable) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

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
    stopWarning?.call();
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
      // Tệp JavaScript có thể cũ ngay lần mở đầu hoặc sau khi có mạng lại.
      if (version != appVersion) setState(() => updateAvailable = true);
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
            text: 'Mất kết nối mạng. Giữ tab này. Nếu vừa thu tiền, chờ xác nhận trước khi bán tiếp.',
          ),
        if (online && updateAvailable)
          banner(
            color: const Color(0xffdbeafe),
            icon: Icons.system_update_alt,
            text: protected.isEmpty
                ? 'Đã có phiên bản mới. Lưu công việc trước khi tải lại.'
                : 'Đã có phiên bản mới. Hoàn tất giao dịch và các giỏ trước khi tải lại.',
            action: protected.isNotEmpty
                ? null
                : TextButton(
                    onPressed: () {
                      if (protected.isEmpty && online) {
                        (widget.onReload ?? browser.reloadPage)();
                      }
                    },
                    child: const Text('Tải lại'),
                  ),
          ),
        Expanded(child: widget.child),
      ],
    ),
  );
}
