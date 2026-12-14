import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/local_service.dart';
import '../../core/auth/permissions.dart';
import 'personnel_service.dart';
import '../../core/sync/cloud_api.dart';
import 'staff_handoffs_page.dart';
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';

class EmployeesPage extends StatefulWidget {
  const EmployeesPage({super.key, required this.service})
    : api = null,
      storeId = null;
  const EmployeesPage.online({super.key, required this.api, this.storeId})
    : service = null;
  final LocalService? service;
  final CloudApi? api;

  /// Cửa hàng đang đăng nhập (Web): tài khoản mới luôn làm ở đây.
  final String? storeId;
  @override
  State<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends State<EmployeesPage> {
  late Future<List<Map<String, Object?>>> entries;

  /// Các cửa hàng chủ quản lý (chỉ chủ đọc được); dùng để giao thêm cửa hàng
  /// ngay khi tạo tài khoản.
  List<Map<String, Object?>> stores = [];
  @override
  void initState() {
    super.initState();
    reload();
    if (widget.api != null && widget.storeId != null) loadStores();
  }

  Future<void> loadStores() async {
    try {
      final result = await widget.api!.send('/management');
      if (!mounted) return;
      setState(
        () => stores = [
          for (final s in result['stores'] as List)
            if ((s as Map)['active'] == 1) Map<String, Object?>.from(s),
        ],
      );
    } catch (_) {
      // Quản lý không có quyền xem danh sách cửa hàng: chỉ tạo ở cửa hàng này.
    }
  }

  void reload() {
    entries = widget.service?.employees() ?? onlineEmployees();
  }

  Future<List<Map<String, Object?>>> onlineEmployees() async {
    final result = await widget.api!.send('/staff');
    return [
      for (final row in result['users'] as List)
        Map<String, Object?>.from(row as Map),
    ];
  }

  Future<void> edit([Map<String, Object?>? user]) async {
    final username = TextEditingController(
          text: user?['username'] as String? ?? '',
        ),
        name = TextEditingController(
          text: user?['display_name'] as String? ?? '',
        ),
        password = TextEditingController(),
        reason = TextEditingController();
    var role = Role.values.byName(user?['role'] as String? ?? 'cashier');
    var active = user?['active'] != 0;
    final otherStores = user == null
        ? stores.where((s) => s['id'] != widget.storeId).toList()
        : const <Map<String, Object?>>[];
    final extraStores = <String>{};
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            user == null ? 'Tạo tài khoản' : 'Phân quyền / vị trí nhân viên',
          ),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: username,
                    enabled: user == null,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Email hoặc tên đăng nhập',
                      helperText: 'Nhân viên dùng để đăng nhập',
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Họ tên'),
                  ),
                  const SizedBox(height: 14),
                  if (user == null) ...[
                    TextField(
                      controller: password,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Mật khẩu (tối thiểu 10 ký tự)',
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  DropdownButtonFormField<Role>(
                    initialValue: role,
                    decoration: const InputDecoration(
                      labelText: 'Vai trò / vị trí',
                    ),
                    items: [
                      for (final r in Role.values)
                        DropdownMenuItem(value: r, child: Text(roleLabels[r]!)),
                    ],
                    onChanged: (value) => role = value!,
                  ),
                  if (otherStores.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Làm thêm ở cửa hàng',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    for (final s in otherStores)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text('${s['name']}'),
                        subtitle: Text('${s['code']}'),
                        value: extraStores.contains(s['id']),
                        onChanged: (on) => setDialogState(
                          () => on == true
                              ? extraStores.add(s['id'] as String)
                              : extraStores.remove(s['id']),
                        ),
                      ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Đang làm việc'),
                    subtitle: const Text('Tắt để khóa tài khoản, giữ lịch sử'),
                    value: active,
                    onChanged: (value) => setDialogState(() => active = value),
                  ),
                  TextField(
                    controller: reason,
                    decoration: const InputDecoration(
                      labelText: 'Ghi chú (không bắt buộc)',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Đóng'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true) {
      if (reason.text.trim().isEmpty) {
        reason.text = user == null
            ? 'Tạo tài khoản ${username.text.trim()}'
            : 'Cập nhật nhân viên ${username.text.trim()}';
      }
      try {
        if (widget.service != null) {
          await widget.service!.saveEmployee(
            id: user?['id'] as String?,
            username: username.text,
            name: name.text,
            role: role,
            password: password.text,
            reason: reason.text,
            active: active,
          );
        } else {
          if (name.text.trim().isEmpty || username.text.trim().isEmpty) {
            throw ArgumentError('Nhập tài khoản và họ tên.');
          }
          if (user == null && password.text.length < 10) {
            throw ArgumentError('Mật khẩu tối thiểu 10 ký tự.');
          }
          final id = user?['id'] as String? ?? const Uuid().v7();
          final response = await widget.api!.saveStaff({
            'id': id,
            'username': username.text.trim(),
            'display_name': name.text.trim(),
            'role': role.name,
            'active': active,
            'reason': reason.text.trim(),
            if (user == null) 'password': password.text,
          });
          if (response['handoff_required'] == true) {
            throw StateError(
              'Đã tạo yêu cầu bàn giao. Mở “Bàn giao quyền” để hoàn tất sau khi các máy cập nhật.',
            );
          }
          for (final store in extraStores) {
            final s = otherStores.firstWhere((s) => s['id'] == store);
            try {
              await widget.api!.send(
                '/management',
                body: {
                  'action': 'assign_staff',
                  'id': const Uuid().v7(),
                  'store_id': store,
                  'user_id': id,
                  'role': role.name,
                  'reason': reason.text.trim(),
                },
              );
            } catch (e) {
              throw StateError(
                'Đã tạo tài khoản nhưng chưa giao được cửa hàng ${s['name']}: ${friendlyError(e)} Giao lại trong "Cửa hàng và máy".',
              );
            }
          }
        }
        if (mounted) {
          setState(reload);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                user == null
                    ? 'Đã tạo tài khoản ${username.text.trim()}. Gửi tài khoản và mật khẩu cho người dùng để đăng nhập.'
                    : 'Đã lưu thay đổi.',
              ),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          // Có thể đã tạo xong một phần (tài khoản có, cửa hàng thêm lỗi).
          setState(reload);
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(friendlyError(e))));
        }
      }
    }
    // Chờ hiệu ứng đóng hộp thoại xong mới giải phóng ô nhập; giải phóng
    // ngay khi lưu xong quá nhanh sẽ lỗi "used after being disposed".
    Future<void>.delayed(const Duration(seconds: 1), () {
      username.dispose();
      name.dispose();
      password.dispose();
      reason.dispose();
    });
  }

  Future<void> resetPassword(Map<String, Object?> user) async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => _ResetPasswordDialog(
        name: '${user['display_name']} (${user['username']})',
      ),
    );
    if (password == null || !mounted) return;
    try {
      await widget.api!.resetStaffPassword(user['id'] as String, password);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Đã đặt lại mật khẩu'),
          content: Text(
            'Báo cho ${user['display_name']} mật khẩu mới. Lần đăng nhập tới sẽ được nhắc đổi sang mật khẩu riêng. Các phiên đang mở của tài khoản này đã bị đăng xuất.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đã hiểu'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final handoffApi = widget.api ?? widget.service?.syncEngine?.api;
    final me = widget.api?.currentUserId;
    return FutureBuilder(
      future: entries,
      builder: (context, snapshot) {
        final users = snapshot.data;
        return PageBody(
          children: [
            PageHeader(
              title: 'Nhân viên',
              subtitle: 'Tạo tài khoản cho nhân viên hoặc thêm chủ cửa hàng, chọn vai trò, khóa khi nghỉ việc. Tài khoản mới làm ở cửa hàng đang đăng nhập; chủ có nhiều cửa hàng chọn thêm cửa hàng ngay khi tạo.',
              actions: [
                if (handoffApi != null)
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(
                            title: const Text('Bàn giao nhân viên'),
                          ),
                          body: StaffHandoffsPage(
                            api: handoffApi,
                            sync: widget.service?.syncEngine?.sync,
                          ),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Bàn giao quyền'),
                  ),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.person_add_outlined),
                  label: const Text('Thêm tài khoản'),
                ),
              ],
            ),
            if (snapshot.hasError)
              InlineMessage(friendlyError(snapshot.error!), tone: Tone.danger)
            else if (users == null)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(Gap.xl),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (users.isEmpty)
              const EmptyState(
                icon: Icons.group_outlined,
                title: 'Chưa có nhân viên',
                message: 'Bấm Thêm nhân viên để tạo tài khoản đầu tiên.',
              )
            else
              SectionCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < users.length; i++) ...[
                      if (i > 0) const Divider(),
                      _StaffTile(
                        user: users[i],
                        onEdit: () => edit(users[i]),
                        // Đặt lại mật khẩu chỉ có khi online; tự đổi của mình
                        // dùng mục Đổi mật khẩu.
                        onResetPassword:
                            widget.api == null || users[i]['id'] == me
                            ? null
                            : () => resetPassword(users[i]),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StaffTile extends StatelessWidget {
  const _StaffTile({
    required this.user,
    required this.onEdit,
    this.onResetPassword,
  });
  final Map<String, Object?> user;
  final VoidCallback onEdit;
  final VoidCallback? onResetPassword;
  @override
  Widget build(BuildContext context) {
    final working = user['active'] == 1;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      onTap: onEdit,
      leading: CircleAvatar(
        backgroundColor: AppColors.primarySoft,
        foregroundColor: AppColors.primaryDark,
        child: Text(
          ((user['display_name'] as String?) ?? '?').characters.firstOrNull
                  ?.toUpperCase() ??
              '?',
        ),
      ),
      title: Text(
        user['display_name'] as String,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('${user['username']}'),
            StatusPill(roleLabels[Role.values.byName(user['role'] as String)]!),
            StatusPill(
              working ? 'Đang làm việc' : 'Đã khóa',
              tone: working ? Tone.success : Tone.danger,
            ),
          ],
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onResetPassword != null)
            IconButton(
              tooltip: 'Đặt lại mật khẩu',
              onPressed: onResetPassword,
              icon: const Icon(Icons.lock_reset),
            ),
          IconButton(
            tooltip: 'Sửa quyền / khóa tài khoản',
            onPressed: onEdit,
            icon: const Icon(Icons.manage_accounts_outlined),
          ),
        ],
      ),
    );
  }
}

/// Nhập mật khẩu mới hai lần cho nhân viên quên mật khẩu.
class _ResetPasswordDialog extends StatefulWidget {
  const _ResetPasswordDialog({required this.name});
  final String name;
  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  final password = TextEditingController(), confirm = TextEditingController();
  bool reveal = false;
  String? error;

  @override
  void dispose() {
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  void submit() {
    if (password.text.length < 10) {
      setState(() => error = 'Mật khẩu mới tối thiểu 10 ký tự.');
    } else if (password.text != confirm.text) {
      setState(() => error = 'Hai lần nhập chưa trùng nhau.');
    } else {
      Navigator.pop(context, password.text);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Đặt lại mật khẩu'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cho ${widget.name}. Người này phải đổi lại mật khẩu riêng khi đăng nhập.',
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 16),
            if (error != null) ...[
              InlineMessage(error!, tone: Tone.danger),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: password,
              obscureText: !reveal,
              autofocus: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: 'Mật khẩu mới (tối thiểu 10 ký tự)',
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
            const SizedBox(height: 14),
            TextField(
              controller: confirm,
              obscureText: !reveal,
              onSubmitted: (_) => submit(),
              decoration: const InputDecoration(
                labelText: 'Nhập lại mật khẩu mới',
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Quay lại'),
      ),
      FilledButton(onPressed: submit, child: const Text('Đặt lại')),
    ],
  );
}
