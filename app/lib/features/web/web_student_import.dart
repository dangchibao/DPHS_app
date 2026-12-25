import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';

/// Máy chủ nhận tối đa ngần này học sinh trong một lần lưu.
const importBatch = 50;
const maxPasted = 500;

enum _Column { skip, code, name, last, first, parent, phone }

const _headers = {
  _Column.skip: {'stt', 'tt', 'sothutu', 'lop', 'ngaysinh', 'gioitinh'},
  _Column.code: {'ma', 'mahs', 'mahocsinh', 'maso', 'masohocsinh'},
  _Column.name: {
    'hoten',
    'hovaten',
    'tenhocsinh',
    'hotenhocsinh',
    'hovatenhocsinh',
    'hocsinh',
  },
  _Column.last: {'ho', 'hodem', 'hovadem', 'hotendem', 'hovatendem', 'holot'},
  _Column.first: {'ten'},
  _Column.parent: {
    'phuhuynh',
    'tenphuhuynh',
    'hotenphuhuynh',
    'hovatenphuhuynh',
    'chame',
    'bome',
    'hotenchame',
    'nguoigiamho',
  },
  _Column.phone: {
    'sdt',
    'dt',
    'sodt',
    'dienthoai',
    'sodienthoai',
    'sdtphuhuynh',
    'dienthoaiphuhuynh',
    'sodienthoaiphuhuynh',
  },
};

_Column? _columnOf(String header) {
  final key = foldVi(header).replaceAll(RegExp('[^a-z]'), '');
  for (final entry in _headers.entries) {
    if (entry.value.contains(key)) return entry.key;
  }
  return null;
}

/// Bỏ dấu ngăn cách và trả lại số 0 đầu mà Excel hay cắt mất.
String cleanPhone(String text) {
  final digits = text.replaceAll(RegExp(r'[\s.\-()]'), '');
  if (!RegExp(r'^\+?\d+$').hasMatch(digits)) return text;
  if (digits.startsWith('+84')) return '0${digits.substring(3)}';
  return RegExp(r'^[35789]\d{8}$').hasMatch(digits) ? '0$digits' : digits;
}

bool _isPhone(String text) => RegExp(r'^0\d{8,10}$').hasMatch(cleanPhone(text));

class StudentRow {
  const StudentRow({
    required this.source,
    this.code = '',
    this.name = '',
    this.parent = '',
    this.phone = '',
  });

  /// Nguyên dòng đã dán, để giữ lại các dòng chưa lưu.
  final String source;
  final String code, name, parent, phone;
}

/// Đọc danh sách chép từ Excel. Có dòng tiêu đề thì cột đứng thứ tự nào cũng
/// được. Không có thì nhận ra cột số thứ tự và số điện thoại theo nội dung, các
/// cột còn lại theo thứ tự mã, họ tên, phụ huynh.
({String header, List<StudentRow> rows}) parseStudents(String text) {
  final lines = [
    for (final line in text.split(RegExp(r'\r\n?|\n')))
      if (line.trim().isNotEmpty) line,
  ];
  if (lines.isEmpty) return (header: '', rows: const []);
  final separator = lines.any((l) => l.contains('\t'))
      ? '\t'
      : lines.any((l) => l.contains(';'))
      ? ';'
      : ',';
  final table = [
    for (final line in lines)
      [
        for (final cell in line.split(separator))
          cell
              .replaceAll(RegExp(r'^\s*"|"\s*$'), '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim(),
      ],
  ];
  final titles = table.first.map(_columnOf).toList();
  final hasHeader =
      titles.contains(_Column.name) || titles.contains(_Column.first);
  final columns = <_Column, int>{};
  if (hasHeader) {
    for (var i = 0; i < titles.length; i++) {
      if (titles[i] case final column?) columns.putIfAbsent(column, () => i);
    }
    // Chỉ có cột "Tên" thì đó là họ tên đầy đủ.
    if (!columns.containsKey(_Column.last)) {
      final first = columns.remove(_Column.first);
      if (first != null) columns.putIfAbsent(_Column.name, () => first);
    }
  } else {
    final width = table.fold(0, (n, r) => max(n, r.length));
    List<String> filled(int c) => [
      for (final r in table)
        if (c < r.length && r[c].isNotEmpty) r[c],
    ];
    final rest = <int>[];
    for (var c = 0; c < width; c++) {
      final values = filled(c);
      if (values.isEmpty) continue;
      if (values.where(_isPhone).length * 2 > values.length) {
        columns.putIfAbsent(_Column.phone, () => c);
      } else if (width > 1 &&
          c == 0 &&
          [for (var i = 0; i < table.length; i++) table[i][0] == '${i + 1}']
              .every((ok) => ok)) {
        columns[_Column.skip] = c;
      } else {
        rest.add(c);
      }
    }
    final coded =
        rest.length > 2 ||
        rest.length == 2 &&
            filled(rest.first).every((v) => v.contains(RegExp(r'\d')));
    final order = [if (coded) _Column.code, _Column.name, _Column.parent];
    for (var i = 0; i < min(rest.length, order.length); i++) {
      columns[order[i]] = rest[i];
    }
  }
  final rows = <StudentRow>[];
  for (var i = hasHeader ? 1 : 0; i < table.length; i++) {
    String cell(_Column column) {
      final at = columns[column];
      return at == null || at >= table[i].length ? '' : table[i][at];
    }

    final row = StudentRow(
      source: lines[i],
      code: cell(_Column.code),
      name: columns.containsKey(_Column.name)
          ? cell(_Column.name)
          : '${cell(_Column.last)} ${cell(_Column.first)}'.trim(),
      parent: cell(_Column.parent),
      phone: cleanPhone(cell(_Column.phone)),
    );
    if ([row.code, row.name, row.parent, row.phone].any((v) => v.isNotEmpty)) {
      rows.add(row);
    }
  }
  return (header: hasHeader ? lines.first : '', rows: rows);
}

/// Mã tự tạo cho học sinh không có mã, bỏ các chữ dễ đọc nhầm.
String newStudentCode() {
  const letters = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  final random = Random.secure();
  return 'HS-${[for (var i = 0; i < 6; i++) letters[random.nextInt(letters.length)]].join()}';
}

/// Dán danh sách lớp từ Excel để thêm nhiều học sinh cùng lúc.
class StudentImportDialog extends StatefulWidget {
  const StudentImportDialog({
    super.key,
    required this.client,
    required this.classes,
    this.classId,
  });
  final OpsClient client;
  final List<Map<String, Object?>> classes;
  final String? classId;
  @override
  State<StudentImportDialog> createState() => _StudentImportDialogState();
}

class _StudentImportDialogState extends State<StudentImportDialog> {
  final input = TextEditingController();
  final pending = PendingSubmission(WebOperation.schools);
  late String? classId = widget.classes.any((c) => c['id'] == widget.classId)
      ? widget.classId
      : null;
  String header = '', error = '';
  List<StudentRow> rows = const [], sending = const [];
  bool busy = false;
  int added = 0;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void read() => setState(() {
    final parsed = parseStudents(input.text);
    header = parsed.header;
    rows = parsed.rows;
    error = '';
  });

  /// Lỗi đầu tiên trong danh sách, để trống khi gửi được.
  String get problem {
    if (rows.length > maxPasted) {
      return 'Mỗi lần dán tối đa $maxPasted học sinh. Danh sách này có ${rows.length}.';
    }
    final codes = <String>{};
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      if (r.name.isEmpty) return 'Học sinh thứ ${i + 1} thiếu họ tên.';
      if (r.name.length > 140 || r.parent.length > 160 || r.code.length > 60) {
        return 'Học sinh thứ ${i + 1} có ô quá dài. Kiểm tra lại các cột.';
      }
      if (r.code.isNotEmpty && !codes.add(r.code)) {
        return 'Mã ${r.code} bị lặp trong danh sách.';
      }
    }
    return '';
  }

  Map<String, Object?> body(List<StudentRow> batch) => {
    'action': 'import_students',
    'id': const Uuid().v7(),
    'class_id': classId,
    'students': [
      for (final r in batch)
        {
          'student_id': const Uuid().v7(),
          'code': r.code.isEmpty ? newStudentCode() : r.code,
          'name': r.name,
          'parent_name': r.parent.isEmpty ? 'Phụ huynh em ${r.name}' : r.parent,
          'phone': r.phone,
        },
    ],
  };

  /// Gửi từng đợt. Đợt nào đã lưu thì rút khỏi ô dán, nên lỗi giữa chừng chỉ
  /// cần sửa và gửi phần còn lại.
  Future<void> save() async {
    if (busy || pending.conflict) return;
    if (!pending.pending) {
      final wrong = classId == null
          ? 'Chọn lớp trước khi lưu.'
          : rows.isEmpty
          ? 'Dán danh sách học sinh trước khi lưu.'
          : problem;
      if (wrong.isNotEmpty) {
        setState(() => error = wrong);
        return;
      }
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      while (pending.pending || rows.isNotEmpty) {
        if (!pending.pending) sending = rows.take(importBatch).toList();
        await pending.post(
          widget.client,
          pending.pending ? const {} : body(sending),
        );
        if (!mounted) return;
        setState(() {
          added += sending.length;
          rows = rows.sublist(sending.length);
          sending = const [];
          input.text = [
            if (header.isNotEmpty && rows.isNotEmpty) header,
            for (final r in rows) r.source,
          ].join('\n');
        });
      }
      if (mounted) Navigator.pop<Object>(context, added);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = pending.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wrong = problem;
    return OpsDialog(
      title: 'Nhập danh sách lớp',
      width: 680,
      busy: busy,
      error: error,
      unconfirmed: pending.pending,
      retry: pending.conflict ? null : save,
      retryLabel: 'Thử lưu lại',
      actions: [
        TextButton(
          onPressed: busy
              ? null
              : () => Navigator.pop<Object>(
                  context,
                  added > 0 ? added : pending.closed,
                ),
          child: const Text('Đóng'),
        ),
        FilledButton(
          onPressed: busy || rows.isEmpty || wrong.isNotEmpty ? null : save,
          child: Text(
            rows.isEmpty ? 'Thêm học sinh' : 'Thêm ${rows.length} học sinh',
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (added > 0)
            InlineMessage(
              'Đã thêm $added học sinh. Ô bên dưới chỉ còn phần chưa lưu.',
              tone: Tone.success,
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
            onChanged: busy
                ? null
                : (v) => setState(() {
                    classId = v;
                    error = '';
                  }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: input,
            enabled: !busy,
            minLines: 5,
            maxLines: 9,
            onChanged: (_) => read(),
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(
              labelText: 'Dán danh sách từ Excel',
              alignLabelWithHint: true,
              hintText: 'Mã, họ tên, phụ huynh, số điện thoại',
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Trong Excel, chọn các cột mã, họ tên, phụ huynh, số điện thoại rồi chép và dán vào ô trên. Có dòng tiêu đề thì cột đứng thứ tự nào cũng được. Chỉ bắt buộc họ tên, học sinh chưa có mã sẽ được tạo mã.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 12),
            InlineMessage(
              wrong.isNotEmpty
                  ? wrong
                  : 'Đọc được ${rows.length} học sinh. Kiểm tra vài dòng đầu xem đúng cột chưa.',
              tone: wrong.isNotEmpty ? Tone.warning : Tone.info,
            ),
            AppTable(
              columns: const ['Học sinh', 'Mã', 'Phụ huynh', 'SĐT'],
              rows: [
                for (final r in rows.take(5))
                  [
                    r.name,
                    r.code.isEmpty ? 'Tự tạo' : r.code,
                    r.parent.isEmpty ? 'Phụ huynh em ${r.name}' : r.parent,
                    r.phone,
                  ],
              ],
            ),
            if (rows.length > 5)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('và ${rows.length - 5} học sinh nữa'),
              ),
          ],
        ],
      ),
    );
  }
}
