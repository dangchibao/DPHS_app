import 'package:material_ui/material_ui.dart';

import 'web_session.dart';
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';

class WebPasswordPage extends StatefulWidget {
  const WebPasswordPage({super.key, required this.session});
  final WebSession session;
  @override
  State<WebPasswordPage> createState() => _WebPasswordPageState();
}

class _WebPasswordPageState extends State<WebPasswordPage> {
  final oldPassword = TextEditingController(),
      newPassword = TextEditingController(),
      confirmation = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    oldPassword.dispose();
    newPassword.dispose();
    confirmation.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    if (oldPassword.text.isEmpty ||
        newPassword.text.length < 10 ||
        newPassword.text != confirmation.text) {
      setState(
        () => error = 'Nhập mật khẩu cũ, mật khẩu mới ít nhất 10 ký tự và xác nhận trùng khớp.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.api.changePassword(
        oldPassword.text,
        newPassword.text,
      );
      oldPassword.clear();
      newPassword.clear();
      confirmation.clear();
      await widget.session.logout();
      widget.session.invalidate(
        'Đã đổi mật khẩu. Đăng nhập lại bằng mật khẩu mới.',
      );
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(
    maxWidth: 560,
    children: [
      const PageHeader(
        title: 'Đổi mật khẩu',
        subtitle: 'Sau khi đổi, bạn sẽ được đăng xuất và đăng nhập lại bằng mật khẩu mới.',
      ),
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final item in [
              (oldPassword, 'Mật khẩu cũ'),
              (newPassword, 'Mật khẩu mới (ít nhất 10 ký tự)'),
              (confirmation, 'Nhập lại mật khẩu mới'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.md),
                child: TextField(
                  controller: item.$1,
                  obscureText: true,
                  enabled: !busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(labelText: item.$2),
                ),
              ),
            if (error != null) ...[
              InlineMessage(error!, tone: Tone.danger),
              const SizedBox(height: Gap.md),
            ],
            FilledButton(
              onPressed: busy ? null : submit,
              child: Text(
                busy ? 'Đang đổi mật khẩu…' : 'Đổi mật khẩu và đăng xuất',
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
