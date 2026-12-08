import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../core/sync/cloud_api.dart';

import '../../core/local_service.dart';
import '../../core/auth/permissions.dart';
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';

class ManagementPage extends StatefulWidget {
  const ManagementPage({super.key, required this.service})
    : api = null,
      deviceId = null;
  const ManagementPage.online({
    super.key,
    required this.api,
    required this.deviceId,
  }) : service = null;
  final LocalService? service;
  final CloudApi? api;
  final String? deviceId;
  @override
  State<ManagementPage> createState() => _ManagementPageState();
}

class _ManagementPageState extends State<ManagementPage> {
  List<Map<String, Object?>> stores = [],
      devices = [],
      users = [],
      assignments = [];
  String? selected, error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<Map<String, Object?>> request([Map<String, Object?>? body]) async {
    widget.service?.require(Permission.configure);
    final api = widget.api ?? widget.service?.syncEngine?.api;
    if (api == null) {
      throw StateError('Cần có mạng và đăng nhập để quản trị hệ thống.');
    }
    return api.send('/management', body: body);
  }

  Future<void> load() async {
    if (mounted) setState(() => busy = true);
    try {
      final result = await request();
      List<Map<String, Object?>> list(String key) => (result[key] as List)
          .map((v) => Map<String, Object?>.from(v as Map))
          .toList();
      if (mounted) {
        setState(() {
          stores = list('stores');
          devices = list('devices');
          users = list('users');
          assignments = list('assignments');
          selected ??= stores.firstOrNull?['id'] as String?;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Map<String, String>?> form(
    String title,
    List<(String, String)> fields,
  ) => showDialog<Map<String, String>>(
    context: context,
    builder: (_) => _ManagementForm(title: title, fields: fields),
  );
  Future<void> mutate(Map<String, Object?> body) async {
    setState(() => busy = true);
    try {
      final result = await request(body);
      if (result['token'] != null && mounted) {
        final token = result['token'] as String;
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Mã đăng ký máy mới'),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Mã chỉ hiện một lần và dùng được trong 1 giờ. Nhập mã trên máy mới, rồi quay lại đây bấm Tải lại để duyệt. Không gửi mã cho người lạ.',
                    ),
                    const SizedBox(height: 16),
                    SelectableText(token),
                    Text(
                      'Địa chỉ máy chủ: ${(widget.api ?? widget.service?.syncEngine?.api)?.baseUrl}',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Clipboard.setData(ClipboardData(text: token)),
                child: const Text('Sao chép mã'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Đã lưu mã'),
              ),
            ],
          ),
        );
      }
      await load();
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> createStore() async {
    final values = await form('Thêm cửa hàng', [
      ('code', 'Mã (NT-CN02)'),
      ('name', 'Tên cửa hàng'),
      ('reason', 'Lý do'),
    ]);
    if (values == null || !mounted) return;
    await mutate({
      'action': 'create_store',
      'id': const Uuid().v7(),
      'assignment_id': const Uuid().v7(),
      ...values,
    });
  }

  Future<void> invite({bool web = false}) async {
    final values = await form('Đăng ký máy tại chi nhánh', [
      ('code', 'Mã máy (không dùng lại)'),
      ('name', 'Tên máy'),
      ('reason', 'Lý do'),
    ]);
    if (values == null || !mounted) return;
    await mutate({
      'action': 'invite_device',
      'kind': web ? 'web' : 'native',
      'id': const Uuid().v7(),
      'enrollment_id': const Uuid().v7(),
      'store_id': selected,
      ...values,
    });
  }

  Future<void> status(Map<String, Object?> d, String status) async {
    final values = await form(
      status == 'approved'
          ? 'Duyệt máy đã đăng ký'
          : 'Thu hồi máy vĩnh viễn (đồng bộ hết giao dịch trước)',
      [('reason', 'Lý do')],
    );
    if (values == null || !mounted) return;
    await mutate({
      'action': 'set_device',
      'id': d['id'],
      'store_id': d['store_id'],
      'status': status,
      ...values,
    });
  }

  Future<void> assign() async {
    final choice = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _AssignmentForm(users: users),
    );
    if (choice == null || !mounted) return;
    await mutate({
      'action': 'assign_staff',
      'id': const Uuid().v7(),
      'store_id': selected,
      ...choice,
    });
  }

  (String, Tone) _deviceState(Map<String, Object?> d) =>
      d['status'] == 'revoked'
      ? ('Đã thu hồi', Tone.danger)
      : d['status'] == 'approved'
      ? ('Đã duyệt', Tone.success)
      : d['claimed'] == 1
      ? ('Chờ duyệt', Tone.warning)
      : ('Chờ nhập mã đăng ký', Tone.neutral);

  @override
  Widget build(BuildContext context) {
    final here = widget.deviceId ?? widget.service?.deviceId;
    final storeDevices = devices.where((d) => d['store_id'] == selected);
    final staff = assignments.where((a) => a['store_id'] == selected);
    return PageBody(
      children: [
        PageHeader(
          title: 'Cửa hàng và máy',
          subtitle: 'Chỉ chủ hệ thống dùng. Máy mới cần mã đăng ký rồi được duyệt. Thu hồi máy sẽ chặn máy đó đăng nhập; hãy đồng bộ hết giao dịch trước khi thu hồi.',
          actions: [
            OutlinedButton(
              onPressed: busy ? null : load,
              child: const Text('Tải lại'),
            ),
            FilledButton(
              onPressed: busy ? null : createStore,
              child: const Text('Thêm cửa hàng'),
            ),
          ],
        ),
        BusyBar(busy),
        if (error != null) ...[
          InlineMessage(error!, tone: Tone.danger),
          const SizedBox(height: Gap.md),
        ],
        if (stores.isNotEmpty)
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selected,
                  decoration: const InputDecoration(labelText: 'Chi nhánh'),
                  items: [
                    for (final s in stores)
                      DropdownMenuItem(
                        value: s['id'] as String,
                        child: Text('${s['code']} · ${s['name']}'),
                      ),
                  ],
                  onChanged: busy ? null : (v) => setState(() => selected = v),
                ),
                if (selected != null) ...[
                  const SizedBox(height: Gap.md),
                  Wrap(
                    spacing: Gap.sm,
                    runSpacing: Gap.sm,
                    children: [
                      FilledButton.icon(
                        onPressed: busy ? null : () => invite(),
                        icon: const Icon(Icons.add),
                        label: const Text('Mời máy mới'),
                      ),
                      OutlinedButton.icon(
                        onPressed: busy ? null : () => invite(web: true),
                        icon: const Icon(Icons.language),
                        label: const Text('Mời trình duyệt web'),
                      ),
                      OutlinedButton(
                        onPressed: busy ? null : assign,
                        child: const Text('Gán nhân viên vào chi nhánh'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        if (selected != null) ...[
          const SizedBox(height: Gap.md),
          _ListCard(
            title: 'Máy tại chi nhánh',
            child: storeDevices.isEmpty
                ? const EmptyState(
                    icon: Icons.devices_other_outlined,
                    title: 'Chưa có máy',
                    message: 'Bấm Mời máy mới để lấy mã đăng ký.',
                  )
                : Column(
                    children: [
                      for (final (i, d) in storeDevices.indexed) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          title: Text(
                            '${d['code']} · ${d['name']}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                StatusPill(
                                  _deviceState(d).$1,
                                  tone: _deviceState(d).$2,
                                ),
                                if (d['id'] == here)
                                  const StatusPill('Máy đang dùng'),
                                if (d['id'] != here && d['status'] != 'revoked')
                                  if (d['status'] == 'pending' &&
                                      d['claimed'] == 1)
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(80, 36),
                                      ),
                                      onPressed: busy
                                          ? null
                                          : () => status(d, 'approved'),
                                      child: const Text('Duyệt máy'),
                                    ),
                                // Quầy trình duyệt là nơi ghi bán hàng/kho của Web: không thu hồi.
                                if (d['id'] != here &&
                                    d['id'] != 'web-counter-${d['store_id']}' &&
                                    d['status'] != 'revoked')
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.danger,
                                      minimumSize: const Size(80, 36),
                                    ),
                                    onPressed: busy
                                        ? null
                                        : () => status(d, 'revoked'),
                                    child: const Text('Thu hồi máy'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: Gap.md),
          _ListCard(
            title: 'Nhân viên tại chi nhánh',
            child: staff.isEmpty
                ? const EmptyState(
                    icon: Icons.group_outlined,
                    title: 'Chưa gán nhân viên',
                  )
                : Column(
                    children: [
                      for (final (i, a) in staff.indexed) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          title: Text(
                            users
                                        .where((u) => u['id'] == a['user_id'])
                                        .firstOrNull?['display_name']
                                    as String? ??
                                a['user_id'] as String,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Wrap(
                              spacing: 8,
                              children: [
                                StatusPill(_roleName(a['role'] as String)),
                                StatusPill(
                                  a['active'] == 1
                                      ? 'Đang phân công'
                                      : 'Đã ngừng',
                                  tone: a['active'] == 1
                                      ? Tone.success
                                      : Tone.neutral,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ],
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => SectionCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        const Divider(),
        child,
      ],
    ),
  );
}

String _roleName(String value) => switch (value) {
  'owner' => 'Chủ hệ thống',
  'manager' => 'Quản lý',
  'cashier' => 'Thu ngân',
  'warehouse' => 'Kho',
  'accountant' => 'Kế toán',
  _ => value,
};

class _ManagementForm extends StatefulWidget {
  const _ManagementForm({required this.title, required this.fields});
  final String title;
  final List<(String, String)> fields;
  @override
  State<_ManagementForm> createState() => _ManagementFormState();
}

class _ManagementFormState extends State<_ManagementForm> {
  late final fields = {
    for (final f in widget.fields) f.$1: TextEditingController(),
  };
  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final f in widget.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextField(
                  controller: fields[f.$1],
                  maxLength: 200,
                  decoration: InputDecoration(labelText: f.$2),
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
      FilledButton(
        onPressed: () => Navigator.pop(context, {
          for (final f in fields.entries) f.key: f.value.text.trim(),
        }),
        child: const Text('Xác nhận'),
      ),
    ],
  );
}

class _AssignmentForm extends StatefulWidget {
  const _AssignmentForm({required this.users});
  final List<Map<String, Object?>> users;
  @override
  State<_AssignmentForm> createState() => _AssignmentFormState();
}

class _AssignmentFormState extends State<_AssignmentForm> {
  String? user;
  String role = 'cashier';
  final reason = TextEditingController();
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Gán nhân viên vào chi nhánh'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              decoration: const InputDecoration(labelText: 'Nhân viên'),
              items: [
                for (final u in widget.users.where((u) => u['active'] == 1))
                  DropdownMenuItem(
                    value: u['id'] as String,
                    child: Text('${u['display_name']} · ${u['username']}'),
                  ),
              ],
              onChanged: (v) => setState(() => user = v),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: role,
              decoration: const InputDecoration(labelText: 'Vai trò'),
              items: [
                for (final r in Role.values)
                  DropdownMenuItem(
                    value: r.name,
                    child: Text(_roleName(r.name)),
                  ),
              ],
              onChanged: (v) => setState(() => role = v!),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: reason,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Lý do'),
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
      FilledButton(
        onPressed: user == null
            ? null
            : () => Navigator.pop(context, {
                'user_id': user,
                'role': role,
                'reason': reason.text.trim(),
              }),
        child: const Text('Gán chi nhánh'),
      ),
    ],
  );
}
