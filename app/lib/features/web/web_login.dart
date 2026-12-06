import 'package:material_ui/material_ui.dart';

import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';

/// Màn đăng nhập Web: chỉ hỏi tài khoản và mật khẩu. Cấu hình kỹ thuật
/// (địa chỉ máy chủ, mã cửa hàng/trình duyệt) nằm ở "Cài đặt kết nối".
class WebLoginView extends StatefulWidget {
  const WebLoginView({
    super.key,
    required this.username,
    required this.password,
    required this.enrollment,
    required this.busy,
    required this.ready,
    required this.registered,
    required this.onLogin,
    required this.onEnroll,
    required this.onSettings,
    this.error,
    this.notice,
    this.sessionMessage,
  });

  final TextEditingController username, password, enrollment;
  final bool busy, ready, registered;
  final VoidCallback onLogin, onEnroll, onSettings;
  final String? error, notice, sessionMessage;

  @override
  State<WebLoginView> createState() => _WebLoginViewState();
}

class _WebLoginViewState extends State<WebLoginView> {
  bool reveal = false;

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
    final registered = widget.registered;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          registered ? 'Đăng nhập' : 'Kết nối trình duyệt này',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 6),
        Text(
          registered ? 'Nhập tài khoản và mật khẩu do cửa hàng cấp.' : 'Lần đầu dùng, nhập mã mời do chủ cửa hàng gửi. Chủ duyệt xong là đăng nhập được.',
          style: const TextStyle(color: AppColors.muted, fontSize: 15),
        ),
        const SizedBox(height: 20),
        if (widget.sessionMessage != null)
          InlineMessage(widget.sessionMessage!, tone: Tone.warning),
        if (widget.notice != null)
          InlineMessage(widget.notice!, tone: Tone.success),
        if (widget.error != null)
          InlineMessage(widget.error!, tone: Tone.danger),
        if (registered) ...[
          TextField(
            controller: widget.username,
            enabled: !widget.busy,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            decoration: const InputDecoration(
              labelText: 'Tài khoản',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: widget.password,
            enabled: !widget.busy,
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
          const SizedBox(height: 20),
          FilledButton(
            onPressed: widget.busy ? null : widget.onLogin,
            child: Text(widget.busy ? 'Đang đăng nhập…' : 'Đăng nhập'),
          ),
        ] else ...[
          TextField(
            controller: widget.enrollment,
            enabled: !widget.busy,
            obscureText: !reveal,
            onSubmitted: (_) {
              if (!widget.busy) widget.onEnroll();
            },
            decoration: InputDecoration(
              labelText: 'Mã mời trình duyệt',
              prefixIcon: const Icon(Icons.vpn_key_outlined),
              suffixIcon: IconButton(
                tooltip: reveal ? 'Ẩn mã' : 'Hiện mã',
                onPressed: () => setState(() => reveal = !reveal),
                icon: Icon(
                  reveal
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: widget.busy ? null : widget.onEnroll,
            child: Text(widget.busy ? 'Đang gửi…' : 'Gửi đăng ký'),
          ),
        ],
        const SizedBox(height: 4),
        BusyBar(widget.busy),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.center,
          child: TextButton.icon(
            onPressed: widget.busy ? null : widget.onSettings,
            icon: const Icon(Icons.settings_outlined, size: 18),
            label: const Text('Cài đặt kết nối'),
          ),
        ),
      ],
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

/// Hộp thoại Cài đặt kết nối: dành cho người cài đặt, không hiện ở đăng nhập.
class ConnectionSettingsDialog extends StatelessWidget {
  const ConnectionSettingsDialog({
    super.key,
    required this.endpoint,
    required this.store,
    required this.device,
    required this.onForget,
  });
  final TextEditingController endpoint, store, device;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Cài đặt kết nối'),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Chỉ thay đổi khi người cài đặt hướng dẫn. Đăng nhập thông thường không cần mục này.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: endpoint,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Địa chỉ máy chủ'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: store,
              decoration: const InputDecoration(labelText: 'Mã cửa hàng'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: device,
              decoration: const InputDecoration(labelText: 'Mã trình duyệt'),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: onForget,
              icon: const Icon(Icons.link_off, color: AppColors.danger),
              label: const Text(
                'Xóa đăng ký trình duyệt này',
                style: TextStyle(color: AppColors.danger),
              ),
            ),
          ],
        ),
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
