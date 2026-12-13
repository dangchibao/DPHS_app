import 'package:material_ui/material_ui.dart';

import '../../core/local_service.dart';
import '../../core/auth/permissions.dart';
import 'personnel_service.dart';
import '../../core/sync/cloud_api.dart';
import 'staff_handoffs_page.dart';
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';

class EmployeesPage extends StatefulWidget {
  const EmployeesPage({super.key, required this.service}) : api = null;
  const EmployeesPage.online({super.key, required this.api}) : service = null;
  final LocalService? service;
  final CloudApi? api;
  @override
  State<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends State<EmployeesPage> {
  late Future<List<Map<String, Object?>>> entries;
  @override
  void initState() {
    super.initState();
    reload();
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
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            user == null
                ? 'Tạo tài khoản'
                : 'Phân quyền / vị trí nhân viên',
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
          final response = await widget.api!.saveStaff({
            if (user != null) 'id': user['id'],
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
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(friendlyError(e))));
        }
      }
    }
    username.dispose();
    name.dispose();
    password.dispose();
    reason.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final handoffApi = widget.api ?? widget.service?.syncEngine?.api;
    return FutureBuilder(
      future: entries,
      builder: (context, snapshot) {
        final users = snapshot.data;
        return PageBody(
          children: [
            PageHeader(
              title: 'Nhân viên',
              subtitle: 'Tạo tài khoản cho nhân viên hoặc thêm chủ cửa hàng, chọn vai trò, khóa khi nghỉ việc. Tài khoản mới làm ở cửa hàng đang đăng nhập; giao thêm cửa hàng trong "Cửa hàng và máy".',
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
                      _StaffTile(user: users[i], onEdit: () => edit(users[i])),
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
  const _StaffTile({required this.user, required this.onEdit});
  final Map<String, Object?> user;
  final VoidCallback onEdit;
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
      trailing: IconButton(
        tooltip: 'Sửa quyền / khóa tài khoản',
        onPressed: onEdit,
        icon: const Icon(Icons.manage_accounts_outlined),
      ),
    );
  }
}
