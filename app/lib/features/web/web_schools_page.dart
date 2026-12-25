import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';
import 'web_result_list.dart';
import 'web_student_import.dart';

const _levels = ['Mầm non', 'Tiểu học', 'THCS', 'THPT'];

/// Trường, lớp, học sinh: danh bạ phục vụ bán theo trường và theo học sinh.
class WebSchoolsPage extends StatefulWidget {
  const WebSchoolsPage({super.key, required this.api, required this.canEdit});
  final CloudApi api;
  final bool canEdit;
  @override
  State<WebSchoolsPage> createState() => _WebSchoolsPageState();
}

class _WebSchoolsPageState extends State<WebSchoolsPage>
    with WebResultList<WebSchoolsPage> {
  @override
  late final client = OpsClient(widget.api);
  @override
  String get endpoint => '/web/schools';
  List<Map<String, Object?>> schools = [], classes = [];
  List<Map<String, Object?>> get students => rows;
  String? schoolFilter, classFilter;
  @override
  Map<String, String> get filters => {
    'school_id': ?schoolFilter,
    'class_id': ?classFilter,
  };
  @override
  void acceptRows(Map<String, Object?> data) {
    schools = rowsOf(data, 'schools');
    classes = rowsOf(data, 'classes');
    rows = rowsOf(data, 'students');
    if (schoolFilter != null && !schools.any((s) => s['id'] == schoolFilter)) {
      schoolFilter = null;
    }
    if (classFilter != null &&
        !classes.any(
          (c) => c['id'] == classFilter && c['school_id'] == schoolFilter,
        )) {
      classFilter = null;
    }
  }

  List<Map<String, Object?>> get availableClasses {
    final activeSchools = schools
        .where((s) => s['active'] == 1)
        .map((s) => s['id'])
        .toSet();
    return classes
        .where(
          (c) => c['active'] == 1 && activeSchools.contains(c['school_id']),
        )
        .toList();
  }

  Future<void> run(Widget Function() dialog, String done) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => dialog(),
    );
    if (saved == false || !mounted) return;
    if (saved == true) toast(context, done);
    await refreshPage();
  }

  Future<void> importClass(List<Map<String, Object?>> classes) async {
    final done = await showDialog<Object>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StudentImportDialog(
        client: client,
        classes: classes,
        classId: classFilter,
      ),
    );
    if (!mounted || done == false) return;
    if (done is int) toast(context, 'Đã thêm $done học sinh.');
    await refreshPage();
  }

  Future<void> history(Map<String, Object?> student) async {
    try {
      final data = await client.get('/web/schools', {
        'student_id': '${student['id']}',
      });
      if (!mounted) return;
      final rows = rowsOf(data);
      final edit = await showDialog<bool>(
        context: context,
        builder: (_) => OpsDialog(
          title: 'Lịch sử mua · ${student['name']}',
          width: 560,
          actions: [
            if (widget.canEdit)
              OutlinedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sửa thông tin'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng'),
            ),
          ],
          child: rows.isEmpty
              ? const Text('Chưa có hóa đơn nào.')
              : Column(
                  children: [
                    for (final r in rows)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(DocumentRef(r['code']).title),
                        subtitle: Text(
                          [
                            dayText(r['issued_at']),
                            if (DocumentRef(r['code']).recognized)
                              DocumentRef(r['code']).location,
                          ].join(' · '),
                        ),
                        trailing: Text(
                          vnd(intOf(r['total'])),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
        ),
      );
      if (edit == true && mounted) {
        await run(
          () => _StudentDialog(
            client: client,
            classes: availableClasses,
            row: student,
          ),
          'Đã lưu học sinh.',
        );
      }
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final yearClasses = availableClasses;
    final unavailable = busy || error.isNotEmpty;
    return PageBody(
      children: [
        PageHeader(
          title: 'Trường, lớp, học sinh',
          subtitle: 'Danh bạ để bán theo học sinh hoặc bán tập thể cho trường (công nợ ghi vào trường).',
          actions: [
            if (widget.canEdit) ...[
              FilledButton.icon(
                onPressed: unavailable
                    ? null
                    : () => run(
                        () => _SchoolDialog(client: client),
                        'Đã lưu trường.',
                      ),
                icon: const Icon(Icons.add_business_outlined),
                label: const Text('Thêm trường'),
              ),
              OutlinedButton.icon(
                onPressed: unavailable || !schools.any((s) => s['active'] == 1)
                    ? null
                    : () => run(
                        () => _ClassDialog(client: client, schools: schools),
                        'Đã lưu lớp.',
                      ),
                icon: const Icon(Icons.class_outlined),
                label: const Text('Thêm lớp'),
              ),
              OutlinedButton.icon(
                onPressed: unavailable || yearClasses.isEmpty
                    ? null
                    : () => run(
                        () => _StudentDialog(
                          client: client,
                          classes: yearClasses,
                        ),
                        'Đã lưu học sinh.',
                      ),
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Thêm học sinh'),
              ),
              OutlinedButton.icon(
                onPressed: unavailable || yearClasses.isEmpty
                    ? null
                    : () => importClass(yearClasses),
                icon: const Icon(Icons.playlist_add),
                label: const Text('Nhập danh sách lớp'),
              ),
            ],
          ],
        ),
        BusyBar(busy),
        if (error.isNotEmpty) listError,
        if (error.isEmpty) ...[
          SectionCard(
            title: 'Trường (${schools.length})',
            child: schools.isEmpty
                ? const EmptyState(
                    icon: Icons.school_outlined,
                    title: 'Chưa có trường nào',
                  )
                : AppTable(
                    columns: const [
                      'Trường',
                      'Cấp',
                      'Số lớp',
                      'Công nợ',
                      'Trạng thái',
                    ],
                    rightAligned: const {2, 3},
                    onRowTap: !unavailable && widget.canEdit
                        ? (i) => run(
                            () =>
                                _SchoolDialog(client: client, row: schools[i]),
                            'Đã lưu trường.',
                          )
                        : null,
                    rows: [
                      for (final s in schools)
                        [
                          '${s['name']}',
                          '${s['level']}',
                          '${s['class_count']}',
                          vnd(intOf(s['debt'])),
                          s['active'] == 1 ? 'Đang hoạt động' : 'Ngừng',
                        ],
                    ],
                    badge: (c, v) => c == 4
                        ? StatusPill(
                            v,
                            tone: v == 'Ngừng' ? Tone.neutral : Tone.success,
                          )
                        : Text(v),
                  ),
          ),
          const SizedBox(height: Gap.md),
          SectionCard(
            title: 'Lớp (${classes.length})',
            child: classes.isEmpty
                ? const EmptyState(
                    icon: Icons.class_outlined,
                    title: 'Chưa có lớp nào',
                  )
                : AppTable(
                    columns: const ['Lớp', 'Trường', 'Niên khóa', 'Học sinh'],
                    rightAligned: const {3},
                    onRowTap: !unavailable && widget.canEdit
                        ? (i) => run(
                            () => _ClassDialog(
                              client: client,
                              schools: schools,
                              row: classes[i],
                            ),
                            'Đã lưu lớp.',
                          )
                        : null,
                    rows: [
                      for (final c in classes)
                        [
                          '${c['name']}${c['active'] == 1 ? '' : ' (ngừng)'}',
                          '${c['school_name']}',
                          '${c['academic_year']}',
                          '${c['student_count']}',
                        ],
                    ],
                  ),
          ),
          const SizedBox(height: Gap.md),
        ],
        SectionCard(
          title: 'Học sinh',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Gap.md,
                runSpacing: Gap.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 320,
                    child: SearchBox(
                      controller: search,
                      hint: 'Tìm mã, tên học sinh, phụ huynh, SĐT',
                      onChanged: searchChanged,
                      onSubmitted: (_) => load(),
                    ),
                  ),
                  if (error.isEmpty)
                    SizedBox(
                      width: 240,
                      child: DropdownButtonFormField<String?>(
                        key: ValueKey(schoolFilter),
                        initialValue: schoolFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Lọc theo trường',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Tất cả trường'),
                          ),
                          for (final s in schools)
                            DropdownMenuItem<String?>(
                              value: '${s['id']}',
                              child: Text(
                                '${s['name']}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          schoolFilter = v;
                          classFilter = null;
                          load();
                        },
                      ),
                    ),
                  if (error.isEmpty && schoolFilter != null)
                    SizedBox(
                      width: 240,
                      child: DropdownButtonFormField<String?>(
                        key: ValueKey((schoolFilter, classFilter)),
                        initialValue: classFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Lọc theo lớp',
                          isDense: true,
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Tất cả lớp'),
                          ),
                          for (final c in classes)
                            if (c['school_id'] == schoolFilter)
                              DropdownMenuItem<String?>(
                                value: '${c['id']}',
                                child: Text(
                                  '${c['name']} · ${c['academic_year']}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                        ],
                        onChanged: (v) {
                          classFilter = v;
                          load();
                        },
                      ),
                    ),
                  OutlinedButton(
                    onPressed: busy ? null : load,
                    child: const Text('Tìm'),
                  ),
                ],
              ),
              const SizedBox(height: Gap.sm),
              if (error.isEmpty) pager,
              if (students.isEmpty && !busy && error.isEmpty)
                const EmptyState(
                  icon: Icons.person_outline,
                  title: 'Không có học sinh phù hợp',
                )
              else if (students.isNotEmpty)
                AppTable(
                  columns: const ['Mã', 'Học sinh', 'Lớp', 'Phụ huynh', 'SĐT'],
                  onRowTap: (i) => history(students[i]),
                  rows: [
                    for (final s in students)
                      [
                        '${s['student_code']}',
                        '${s['name']}${s['active'] == 1 ? '' : ' (ngừng)'}',
                        '${s['class_name']} · ${s['school_name']}',
                        '${s['parent_name']}',
                        '${s['phone']}',
                      ],
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

mixin _Save<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String error = '';
  final pending = PendingSubmission(WebOperation.schools);
  Future<void> send(OpsClient client, Map<String, Object?> body) async {
    if (busy || pending.conflict) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await pending.post(client, body);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = pending.message(e);
        });
      }
    }
  }
}

class _SchoolDialog extends StatefulWidget {
  const _SchoolDialog({required this.client, this.row});
  final OpsClient client;
  final Map<String, Object?>? row;
  @override
  State<_SchoolDialog> createState() => _SchoolDialogState();
}

class _SchoolDialogState extends State<_SchoolDialog> with _Save {
  late final name = TextEditingController(text: '${widget.row?['name'] ?? ''}');
  late final phone = TextEditingController(
    text: '${widget.row?['phone'] ?? ''}',
  );
  late String level = '${widget.row?['level'] ?? 'Tiểu học'}';
  late bool active = widget.row?['active'] != 0;
  late final schoolId = '${widget.row?['id'] ?? const Uuid().v7()}';
  final requestId = const Uuid().v7();

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.row == null ? 'Thêm trường' : 'Sửa trường',
    width: 480,
    busy: busy,
    error: error,
    unconfirmed: pending.pending,
    retry: pending.conflict ? null : () => send(widget.client, const {}),
    retryLabel: 'Thử lưu lại',
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, pending.closed),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: busy
            ? null
            : () {
                if (name.text.trim().isEmpty) {
                  setState(() => error = 'Nhập tên trường.');
                  return;
                }
                send(widget.client, {
                  'action': 'save_school',
                  'id': requestId,
                  'update': widget.row != null,
                  'school_id': schoolId,
                  'base_lww': widget.row?['lww_key'],
                  'customer_lww': widget.row?['customer_lww'],
                  'name': name.text.trim(),
                  'level': level,
                  'phone': phone.text.trim(),
                  'active': active,
                });
              },
        child: const Text('Lưu trường'),
      ),
    ],
    child: Column(
      children: [
        TextField(
          controller: name,
          maxLength: 160,
          decoration: const InputDecoration(labelText: 'Tên trường'),
        ),
        DropdownButtonFormField<String>(
          initialValue: level,
          decoration: const InputDecoration(labelText: 'Cấp học'),
          items: [
            for (final l in _levels) DropdownMenuItem(value: l, child: Text(l)),
          ],
          onChanged: busy ? null : (v) => setState(() => level = v ?? level),
        ),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Số điện thoại liên hệ'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Đang hoạt động'),
          subtitle: const Text('Trường ngừng hoạt động không bán được nữa.'),
          value: active,
          onChanged: busy ? null : (v) => setState(() => active = v),
        ),
      ],
    ),
  );
}

class _ClassDialog extends StatefulWidget {
  const _ClassDialog({required this.client, required this.schools, this.row});
  final OpsClient client;
  final List<Map<String, Object?>> schools;
  final Map<String, Object?>? row;
  @override
  State<_ClassDialog> createState() => _ClassDialogState();
}

class _ClassDialogState extends State<_ClassDialog> with _Save {
  late final name = TextEditingController(text: '${widget.row?['name'] ?? ''}');
  late final year = TextEditingController(
    text: '${widget.row?['academic_year'] ?? ''}',
  );
  late String? schoolId =
      widget.schools.any(
        (s) => s['active'] == 1 && s['id'] == widget.row?['school_id'],
      )
      ? widget.row!['school_id'] as String
      : null;
  late bool active = widget.row?['active'] != 0;
  late final classId = '${widget.row?['id'] ?? const Uuid().v7()}';
  final requestId = const Uuid().v7();

  @override
  void dispose() {
    name.dispose();
    year.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.row == null ? 'Thêm lớp' : 'Sửa lớp',
    width: 480,
    busy: busy,
    error: error,
    unconfirmed: pending.pending,
    retry: pending.conflict ? null : () => send(widget.client, const {}),
    retryLabel: 'Thử lưu lại',
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, pending.closed),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: busy
            ? null
            : () {
                if (schoolId == null ||
                    name.text.trim().isEmpty ||
                    year.text.trim().isEmpty) {
                  setState(
                    () => error = 'Chọn trường, nhập tên lớp và niên khóa.',
                  );
                  return;
                }
                send(widget.client, {
                  'action': 'save_class',
                  'id': requestId,
                  'update': widget.row != null,
                  'class_id': classId,
                  'base_lww': widget.row?['lww_key'],
                  'school_id': schoolId,
                  'name': name.text.trim(),
                  'year': year.text.trim(),
                  'active': active,
                });
              },
        child: const Text('Lưu lớp'),
      ),
    ],
    child: Column(
      children: [
        if (widget.row != null && schoolId == null)
          const InlineMessage(
            'Trường cũ đã ngừng hoạt động. Chọn trường đang hoạt động trước khi lưu.',
            tone: Tone.warning,
          ),
        DropdownButtonFormField<String>(
          initialValue: schoolId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Trường'),
          items: [
            for (final s in widget.schools)
              if (s['active'] == 1)
                DropdownMenuItem(
                  value: '${s['id']}',
                  child: Text('${s['name']}', overflow: TextOverflow.ellipsis),
                ),
          ],
          onChanged: busy ? null : (v) => setState(() => schoolId = v),
        ),
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Tên lớp (VD: 1A)'),
        ),
        TextField(
          controller: year,
          decoration: const InputDecoration(
            labelText: 'Niên khóa (VD: 2026–2027)',
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Đang hoạt động'),
          value: active,
          onChanged: busy ? null : (v) => setState(() => active = v),
        ),
      ],
    ),
  );
}

class _StudentDialog extends StatefulWidget {
  const _StudentDialog({required this.client, required this.classes, this.row});
  final OpsClient client;
  final List<Map<String, Object?>> classes;
  final Map<String, Object?>? row;
  @override
  State<_StudentDialog> createState() => _StudentDialogState();
}

class _StudentDialogState extends State<_StudentDialog> with _Save {
  late final code = TextEditingController(
    text: '${widget.row?['student_code'] ?? ''}',
  );
  late final name = TextEditingController(text: '${widget.row?['name'] ?? ''}');
  late final parent = TextEditingController(
    text: '${widget.row?['parent_name'] ?? ''}',
  );
  late final phone = TextEditingController(
    text: '${widget.row?['phone'] ?? ''}',
  );
  late String? classId =
      widget.classes.any((c) => c['id'] == widget.row?['class_id'])
      ? widget.row!['class_id'] as String
      : null;
  late bool active = widget.row?['active'] != 0;
  late final studentId = '${widget.row?['id'] ?? const Uuid().v7()}';
  final requestId = const Uuid().v7();

  @override
  void dispose() {
    code.dispose();
    name.dispose();
    parent.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.row == null ? 'Thêm học sinh' : 'Sửa học sinh',
    width: 520,
    busy: busy,
    error: error,
    unconfirmed: pending.pending,
    retry: pending.conflict ? null : () => send(widget.client, const {}),
    retryLabel: 'Thử lưu lại',
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context, pending.closed),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: busy
            ? null
            : () {
                if (classId == null ||
                    [code, name, parent].any((c) => c.text.trim().isEmpty)) {
                  setState(
                    () => error =
                        'Chọn lớp, nhập mã, họ tên học sinh và phụ huynh.',
                  );
                  return;
                }
                send(widget.client, {
                  'action': 'save_student',
                  'id': requestId,
                  'update': widget.row != null,
                  'student_id': studentId,
                  'base_lww': widget.row?['lww_key'],
                  'customer_lww': widget.row?['customer_lww'],
                  'class_id': classId,
                  'code': code.text.trim(),
                  'name': name.text.trim(),
                  'parent_name': parent.text.trim(),
                  'phone': phone.text.trim(),
                  'active': active,
                });
              },
        child: const Text('Lưu học sinh'),
      ),
    ],
    child: Column(
      children: [
        if (widget.row != null && classId == null)
          const InlineMessage(
            'Lớp cũ hoặc trường đã ngừng hoạt động. Chọn lớp đang hoạt động trước khi lưu.',
            tone: Tone.warning,
          ),
        DropdownButtonFormField<String>(
          initialValue: classId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Lớp'),
          items: [
            for (final c in widget.classes)
              DropdownMenuItem(
                value: '${c['id']}',
                child: Text(
                  '${c['name']} · ${c['school_name']} · ${c['academic_year']}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: busy ? null : (v) => setState(() => classId = v),
        ),
        TextField(
          controller: code,
          decoration: const InputDecoration(labelText: 'Mã học sinh'),
        ),
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Họ tên học sinh'),
        ),
        TextField(
          controller: parent,
          decoration: const InputDecoration(labelText: 'Phụ huynh'),
        ),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Số điện thoại'),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Đang học'),
          value: active,
          onChanged: busy ? null : (v) => setState(() => active = v),
        ),
      ],
    ),
  );
}
