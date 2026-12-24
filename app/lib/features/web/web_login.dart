import 'package:material_ui/material_ui.dart';

import '../../core/app_version.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';

/// Màn đăng nhập Web: chỉ hỏi tài khoản (email hoặc tên đăng nhập) và mật
/// khẩu. Máy chủ tự nhận trình duyệt và cửa hàng; làm ở nhiều cửa hàng thì
/// hỏi chọn một lần rồi nhớ cho lần sau.
class WebLoginView extends StatefulWidget {
  const WebLoginView({
    super.key,
    required this.username,
    required this.password,
    required this.busy,
    required this.ready,
    required this.onLogin,
    required this.onSettings,
    this.store,
    this.onChangeStore,
    this.error,
    this.notice,
    this.sessionMessage,
  });

  final TextEditingController username, password;
  final bool busy, ready;
  final VoidCallback onLogin, onSettings;

  /// Cửa hàng đã chọn lần trước cho tài khoản đang nhập (nếu có).
  final String? store;
  final VoidCallback? onChangeStore;
  final String? error, notice, sessionMessage;

  @override
  State<WebLoginView> createState() => _WebLoginViewState();
}

class _WebLoginViewState extends State<WebLoginView> {
  bool reveal = false, support = false;

  Widget brand({required bool compact}) => Column(
    crossAxisAlignment: compact
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: compact ? 56 : 72,
        height: compact ? 56 : 72,
        decoration: BoxDecoration(
          color: compact ? AppColors.primarySoft : Colors.white24,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Icon(
          Icons.school_outlined,
          size: compact ? 32 : 40,
          color: compact ? AppColors.primary : Colors.white,
        ),
      ),
      SizedBox(height: compact ? 12 : 24),
      Text(
        'Đồng phục Ngọc Thanh',
        textAlign: compact ? TextAlign.center : TextAlign.start,
        style: TextStyle(
          fontSize: compact ? 24 : 32,
          fontWeight: FontWeight.w800,
          color: compact ? AppColors.text : Colors.white,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Quản lý cửa hàng trên trình duyệt',
        style: TextStyle(
          fontSize: 16,
          color: compact ? AppColors.muted : Colors.white70,
        ),
      ),
      if (!compact) ...[
        const SizedBox(height: 32),
        for (final line in const [
          (Icons.bar_chart, 'Xem doanh thu, tồn kho, công nợ mọi lúc'),
          (Icons.groups_outlined, 'Quản lý nhân viên, chấm công và lương'),
          (Icons.devices_outlined, 'Dùng được trên máy tính và điện thoại'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(line.$1, color: Colors.white, size: 22),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    line.$2,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
      ],
    ],
  );

  Widget form(BuildContext context) {
    if (!widget.ready) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Đăng nhập', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          const Text(
            'Dùng tài khoản do chủ cửa hàng cấp.',
            style: TextStyle(color: AppColors.muted, fontSize: 15),
          ),
          const SizedBox(height: 20),
          if (widget.sessionMessage != null)
            InlineMessage(widget.sessionMessage!, tone: Tone.warning),
          if (widget.notice != null)
            InlineMessage(widget.notice!, tone: Tone.success),
          if (widget.error != null)
            InlineMessage(widget.error!, tone: Tone.danger),
          TextField(
            controller: widget.username,
            enabled: !widget.busy,
            autofocus: widget.username.text.isEmpty,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            autofillHints: const [AutofillHints.username, AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Email hoặc tên đăng nhập',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: widget.password,
            enabled: !widget.busy,
            autofocus: widget.username.text.isNotEmpty,
            obscureText: !reveal,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) {
              if (!widget.busy) widget.onLogin();
            },
            decoration: InputDecoration(
              labelText: 'Mật khẩu',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: reveal ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
                onPressed: () => setState(() => reveal = !reveal),
                icon: Icon(
                  reveal
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
          ),
          if (widget.store != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.storefront_outlined,
                  size: 18,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.store!,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ),
                TextButton(
                  onPressed: widget.busy ? null : widget.onChangeStore,
                  child: const Text('Đổi cửa hàng'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: widget.busy ? null : widget.onLogin,
            child: Text(widget.busy ? 'Đang đăng nhập…' : 'Đăng nhập'),
          ),
          const SizedBox(height: 4),
          BusyBar(widget.busy),
          const SizedBox(height: 8),
          const Text(
            'Nếu quên mật khẩu hoặc chưa có tài khoản, hãy nhờ chủ cửa hàng hỗ trợ.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          TextButton.icon(
            onPressed: widget.busy
                ? null
                : () => setState(() => support = !support),
            icon: Icon(support ? Icons.expand_less : Icons.expand_more),
            label: const Text('Hỗ trợ nâng cao'),
          ),
          if (support) ...[
            const Text(
              'Phiên bản Web $appVersion',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            Align(
              alignment: Alignment.center,
              child: TextButton.icon(
                onPressed: widget.busy ? null : widget.onSettings,
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: const Text('Cài đặt kết nối'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900;
        final card = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(wide ? 32 : 20),
              child: form(context),
            ),
          ),
        );
        if (wide) {
          return Row(
            children: [
              Expanded(
                flex: 5,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.primary, AppColors.primaryDark],
                    ),
                  ),
                  padding: const EdgeInsets.all(56),
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: brand(compact: false),
                  ),
                ),
              ),
              Expanded(
                flex: 6,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: card,
                  ),
                ),
              ),
            ],
          );
        }
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                brand(compact: true),
                const SizedBox(height: 20),
                card,
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Chọn cửa hàng khi một tài khoản làm ở nhiều nơi.
Future<Map<String, Object?>?> pickStore(
  BuildContext context,
  List<Map<String, Object?>> stores,
) => showDialog<Map<String, Object?>>(
  context: context,
  builder: (context) => SimpleDialog(
    title: const Text('Chọn cửa hàng làm việc'),
    children: [
      for (final s in stores)
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context, s),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          child: Row(
            children: [
              const Icon(Icons.storefront_outlined, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${s['name']}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${s['code']}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  ),
);

/// Cài đặt kết nối: chỉ cần khi giao diện và máy chủ ở hai địa chỉ khác nhau.
class ConnectionSettingsDialog extends StatelessWidget {
  const ConnectionSettingsDialog({super.key, required this.endpoint});
  final TextEditingController endpoint;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Cài đặt kết nối'),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Thường không cần đổi. Chỉ sửa khi người cài đặt hướng dẫn.',
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: endpoint,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Địa chỉ máy chủ'),
          ),
        ],
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Xong'),
      ),
    ],
  );
}
