import 'package:material_ui/material_ui.dart';

import '../../core/local_service.dart';
import '../../core/auth/permissions.dart';
import 'personnel_service.dart';
import '../../core/sync/cloud_api.dart';
import 'staff_handoffs_page.dart';
import '../../core/friendly_error.dart';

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
                ? 'Tạo tài khoản nhân viên'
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
                    decoration: const InputDecoration(labelText: 'Tài khoản'),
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
                      labelText: 'Lý do thay đổi (bắt buộc)',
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
          if (name.text.trim().isEmpty ||
              username.text.trim().isEmpty ||
              reason.text.trim().isEmpty) {
            throw ArgumentError('Nhập tài khoản, họ tên và lý do.');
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
              'Yêu cầu bàn giao đã tạo. Mở “Bàn giao quyền” để chờ các máy rồi hoàn tất.',
            );
          }
        }
        if (mounted) setState(reload);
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Nhân viên & phân quyền',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
            if ((widget.api ?? widget.service?.syncEngine?.api) != null)
              IconButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('Bàn giao nhân viên')),
                      body: StaffHandoffsPage(
                        api: widget.api ?? widget.service!.syncEngine!.api,
                        sync: widget.service?.syncEngine?.sync,
                      ),
                    ),
                  ),
                ),
                icon: const Icon(Icons.swap_horiz),
                tooltip: 'Bàn giao quyền',
              ),
            FilledButton.icon(
              onPressed: () => edit(),
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Thêm nhân viên'),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Expanded(
          child: FutureBuilder(
            future: entries,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(friendlyError(snapshot.error!));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return ListView.separated(
                itemCount: snapshot.data!.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final user = snapshot.data![index];
                  return Card(
                    elevation: 0,
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: const CircleAvatar(
                        child: Icon(Icons.person_outline),
                      ),
                      title: Text(user['display_name'] as String),
                      subtitle: Text(
                        '${user['username']} · ${roleLabels[Role.values.byName(user['role'] as String)]} · ${user['active'] == 1 ? 'Đang làm việc' : 'Đã khóa'}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Sửa quyền / khóa tài khoản',
                        onPressed: () => edit(user),
                        icon: const Icon(Icons.manage_accounts_outlined),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
