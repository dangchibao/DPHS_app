import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/money.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'document_ref.dart';
import 'web_status.dart';

export 'document_ref.dart';

/// Cận trên số tiền (2^52). Không viết `1 << 52`: trên trình duyệt phép dịch bit
/// chỉ có 32 bit nên kết quả là 0 và làm mọi khoản phải thu bằng 0.
const int maxVnd = 4503599627370496;

const _viGroups = {
  'a': 'àáảãạăằắẳẵặâầấẩẫậ',
  'e': 'èéẻẽẹêềếểễệ',
  'i': 'ìíỉĩị',
  'o': 'òóỏõọôồốổỗộơờớởỡợ',
  'u': 'ùúủũụưừứửữự',
  'y': 'ỳýỷỹỵ',
  'd': 'đ',
};
final _viLetters = <String, String>{
  for (final e in _viGroups.entries)
    for (final c in e.value.split('')) c: e.key,
};
final _toneMarks = RegExp(r'[\u0300-\u036f]');

/// Bỏ dấu tiếng Việt, kể cả dấu tổ hợp, để so sánh tên.
String foldVi(String text) => text
    .toLowerCase()
    .replaceAll(_toneMarks, '')
    .split('')
    .map((c) => _viLetters[c] ?? c)
    .join();

/// SQLite sắp chữ có dấu theo mã byte nên "Áo" đứng sau "Váy"; sắp lại theo tên không dấu,
/// giữ nguyên thứ tự size/màu của máy chủ trong cùng một tên.
List<Map<String, Object?>> sortByNameVi(List<Map<String, Object?>> rows) {
  final keyed =
      [
        for (var i = 0; i < rows.length; i++)
          (i, foldVi('${rows[i]['name'] ?? ''}')),
      ]..sort((a, b) {
        final c = a.$2.compareTo(b.$2);
        return c != 0 ? c : a.$1.compareTo(b.$1);
      });
  return [for (final k in keyed) rows[k.$1]];
}

/// Xếp size như máy chủ: XS, S, M, L, XL… rồi tới size số tăng dần, cùng size
/// thì theo màu. Dùng cho danh sách máy chủ trả theo thứ tự tạo.
List<Map<String, Object?>> sortBySize(List<Map<String, Object?>> rows) {
  const letters = ['XXS', 'XS', 'S', 'M', 'L', 'XL', 'XXL', 'XXXL'];
  int letter(String size) {
    final at = letters.indexOf(size.toUpperCase());
    return at < 0 ? letters.length : at;
  }

  int number(String size) =>
      int.tryParse(RegExp(r'^\d+').stringMatch(size) ?? '') ?? 0;
  return [...rows]..sort((a, b) {
    final x = '${a['size'] ?? ''}'.trim(), y = '${b['size'] ?? ''}'.trim();
    return [
      letter(x).compareTo(letter(y)),
      number(x).compareTo(number(y)),
      x.compareTo(y),
      '${a['color'] ?? ''}'.compareTo('${b['color'] ?? ''}'),
      '${a['id'] ?? ''}'.compareTo('${b['id'] ?? ''}'),
    ].firstWhere((c) => c != 0, orElse: () => 0);
  });
}

/// Định dạng tiền VND có dấu chấm ngăn cách, ví dụ 1.250.000 đ.
String vnd(num value) => formatWholeVnd(BigInt.from(value));

/// Đọc số tiền nguyên từ ô nhập; chấp nhận dấu chấm/phẩy ngăn cách.
int parseVnd(String text) =>
    int.tryParse(text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

String dayText(Object? iso) {
  final s = '$iso';
  if (s.length < 10) return s;
  final t = DateTime.tryParse(s)?.toUtc().add(const Duration(hours: 7));
  if (t == null) return s;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
}

/// Chuyển trang kết quả, giữ bộ lọc hiện tại.
class ResultPager extends StatelessWidget {
  const ResultPager({
    super.key,
    required this.page,
    required this.more,
    required this.busy,
    required this.onPage,
  });
  final int page;
  final bool more, busy;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    if (page <= 1 && !more) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerRight,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          IconButton(
            tooltip: 'Trang đầu',
            onPressed: busy || page <= 1 ? null : () => onPage(1),
            icon: const Icon(Icons.first_page),
          ),
          IconButton(
            tooltip: 'Trang trước',
            onPressed: busy || page <= 1 ? null : () => onPage(page - 1),
            icon: const Icon(Icons.chevron_left),
          ),
          Text('Trang $page'),
          IconButton(
            tooltip: 'Trang tiếp',
            onPressed: busy || !more ? null : () => onPage(page + 1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

class OpsClient {
  const OpsClient(this.api);
  final CloudApi api;

  Future<Map<String, Object?>> get(String path, [Map<String, String>? query]) {
    final q = query == null || query.isEmpty
        ? ''
        : '?${Uri(queryParameters: query).query}';
    return api.send('$path$q');
  }

  Future<Map<String, Object?>> post(String path, Map<String, Object?> body) =>
      api.send(path, body: body);
}

List<Map<String, Object?>> rowsOf(
  Map<String, Object?> data, [
  String key = 'rows',
]) => [
  for (final row in (data[key] as List? ?? const []))
    Map<String, Object?>.from(row as Map),
];

int intOf(Object? value) => value is num ? value.toInt() : 0;

String groupedVnd(int amount) => vnd(amount).split(' ').first;

class _VndFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Từ chối giá âm hoặc phần lẻ dán từ bảng tính. Khi gõ từng
    // chữ số, vị trí dấu nhóm của giá trị cũ có thể chưa đúng.
    final raw = newValue.text;
    if (raw.contains(RegExp(r'[-−]'))) return oldValue;
    final selection = oldValue.selection;
    final replaced = selection.isValid ? selection.end - selection.start : 0;
    final inserted = raw.length - oldValue.text.length + replaced;
    if (inserted > 1 &&
        RegExp(
          r'[.,]\d{1,2}\s*(đ|₫|VND)?\s*$',
          caseSensitive: false,
        ).hasMatch(raw)) {
      return oldValue;
    }
    final filtered = FilteringTextInputFormatter.digitsOnly.formatEditUpdate(
      oldValue,
      newValue,
    );
    final digits = filtered.text.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digits.isEmpty) return filtered;
    if (digits.length > 16) return oldValue;
    final zeros = filtered.text.length - digits.length;
    final text = digits.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]}.',
    );
    int cursor(int offset) {
      final i = offset - zeros;
      return i <= 0
          ? 0
          : i + (digits.length - 1) ~/ 3 - (digits.length - i) ~/ 3;
    }

    return TextEditingValue(
      text: text,
      selection: TextSelection(
        baseOffset: cursor(filtered.selection.baseOffset),
        extentOffset: cursor(filtered.selection.extentOffset),
      ),
    );
  }
}

/// Tiền luôn phân nhóm theo VND. Số ngày công và số lượng vẫn là chữ số liền.
class MoneyField extends StatelessWidget {
  const MoneyField({
    super.key,
    required this.controller,
    required this.label,
    this.onChanged,
    this.money = true,
    this.enabled = true,
  });
  final TextEditingController controller;
  final String label;
  final ValueChanged<int>? onChanged;
  final bool money, enabled;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: enabled,
    keyboardType: TextInputType.number,
    inputFormatters: [
      if (money) _VndFormatter() else FilteringTextInputFormatter.digitsOnly,
    ],
    onChanged: (v) => onChanged?.call(parseVnd(v)),
    decoration: InputDecoration(
      labelText: label,
      suffixText: money ? 'đ' : null,
    ),
  );
}

/// Một dòng cho mỗi size khi lập phiếu, bấm nhiều lần để thêm khi bán/giữ.
/// Chuyển kho chỉ chọn một lần và phải còn hàng chưa giữ.
enum SizePickMode { single, count, transfer }

/// Chọn sản phẩm theo tên/mã/mã vạch từ kho của quầy trình duyệt.
class ProductPicker extends StatefulWidget {
  const ProductPicker({
    super.key,
    required this.client,
    required this.onPick,
    this.hint = 'Tìm hoặc quét mã vạch, bấm Enter',
    this.maxHeight = 320,
    this.onScanning,
    this.focusNode,
    this.inCart = const {},
    this.mode = SizePickMode.single,
    this.path = '/web/sell/products',
    this.onScan,
  });
  final OpsClient client;
  final ValueChanged<Map<String, Object?>> onPick;

  /// Quét mã hoặc bấm Enter đúng một mặt hàng. Không đặt thì như [onPick].
  final ValueChanged<Map<String, Object?>>? onScan;
  final String hint, path;
  final double maxHeight;
  final ValueChanged<bool>? onScanning;
  final FocusNode? focusNode;
  final Map<String, int> inCart;
  final SizePickMode mode;
  @override
  State<ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<ProductPicker> {
  final search = TextEditingController();
  Timer? timer;
  List<Map<String, Object?>> rows = [];
  bool busy = false;
  String error = '';
  int ticket = 0, page = 1;
  bool more = false;
  String listedSearch = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> load({int target = 1, String? query}) async {
    final mine = ++ticket, text = query ?? search.text.trim();
    setState(() {
      busy = true;
      rows = [];
      page = target;
      more = false;
      error = '';
    });
    try {
      final data = await widget.client.get(widget.path, {
        'search': text,
        if (target > 1) 'page': '$target',
      });
      if (!mounted || mine != ticket) return;
      setState(() {
        listedSearch = text;
        rows = sortByNameVi(rowsOf(data));
        more = data['has_more'] == true;
      });
    } catch (e) {
      if (mounted && mine == ticket) setState(() => error = friendlyError(e));
    } finally {
      if (mounted && mine == ticket) setState(() => busy = false);
    }
  }

  Widget sizeGroups() {
    final groups = <(Object?, Object?), List<Map<String, Object?>>>{};
    for (final row in rows) {
      final key = (row['product_id'] ?? row['id'], row['color']);
      (groups[key] ??= []).add(row);
    }
    final list = groups.values.toList();
    return ListView.separated(
      key: ValueKey((page, listedSearch)),
      shrinkWrap: true,
      // Danh sách ngắn nhường thao tác vuốt cho trang hoặc hộp thoại bên ngoài.
      primary: false,
      itemCount: list.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final variants = list[i], first = variants.first;
        final samePrice = variants.every((r) => r['price'] == first['price']);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    "${first['name']} · ${first['color']}",
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (samePrice && first['price'] != null)
                    Text(
                      vnd(intOf(first['price'])),
                      style: const TextStyle(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final row in variants)
                    sizeButton(row, showPrice: !samePrice),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget sizeButton(Map<String, Object?> row, {required bool showPrice}) {
    final chosen = widget.inCart[row['id']] ?? 0;
    final counted = widget.mode == SizePickMode.count;
    final left =
        intOf(row['device_quantity']) -
        intOf(row['reserved_quantity']) -
        (counted ? chosen : 0);
    final blocked =
        (!counted && chosen > 0) ||
        (widget.mode != SizePickMode.single && left <= 0);
    final status = !counted && chosen > 0
        ? 'Đã chọn'
        : left > 0
        ? 'Còn $left'
        : chosen > 0
        ? 'Đã chọn hết'
        : 'Hết hàng';
    return Tooltip(
      message: "${row['sku']} · ${row['name']} · ${row['color']}",
      child: OutlinedButton(
        key: ValueKey("size-${row['id']}"),
        onPressed: busy || pending > 0 || blocked
            ? null
            : () => widget.onPick(row),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          minimumSize: const Size(72, 56),
          backgroundColor: chosen > 0
              ? AppColors.primarySoft
              : AppColors.surface,
          disabledBackgroundColor: AppColors.background,
          side: BorderSide(
            color: chosen > 0 ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "${row['size']}",
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            if (showPrice) Text(vnd(intOf(row['price']))),
            Text(
              status,
              style: TextStyle(
                fontSize: 13,
                color: blocked
                    ? AppColors.muted
                    : left <= 5
                    ? AppColors.warning
                    : AppColors.success,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Mỗi Enter là một lần quét riêng. Không để tìm gợi ý hủy lần quét đã nhận.
  Future<void> scans = Future.value();
  int pending = 0;

  void submit(String input) {
    final code = input.trim();
    if (code.isEmpty) return;
    timer?.cancel();
    search.clear();
    final mine = ++ticket;
    if (pending++ == 0) {
      widget.onScanning?.call(true);
      error = '';
    }
    setState(() => busy = false);
    scans = scans.then((_) async {
      if (!mounted) return;
      try {
        final data = await widget.client.get(widget.path, {
          'search': code,
          'scan': '1',
        });
        if (!mounted) return;
        final found = sortByNameVi(rowsOf(data));
        final exact = found.where((row) => row['barcode'] == code).toList();
        final matched = found.length == 1 || exact.length == 1;
        if (mine == ticket && (!matched || rows.isEmpty)) {
          rows = found;
          listedSearch = code;
          page = 1;
          more = data['has_more'] == true;
        }
        if (matched) {
          final row = exact.isEmpty ? found.single : exact.single;
          final free =
              intOf(row['device_quantity']) - intOf(row['reserved_quantity']);
          if (widget.mode != SizePickMode.single && free <= 0) {
            error = "$code · Size ${row['size']} đã hết hàng tại quầy.";
          } else {
            (widget.onScan ?? widget.onPick)(row);
          }
        } else {
          error = found.isEmpty
              ? 'Không tìm thấy mã $code.'
              : 'Mã $code có nhiều kết quả. Chọn đúng size và màu.';
        }
      } catch (e) {
        if (mounted) error = '$code · ${friendlyError(e)}';
      } finally {
        if (mounted) {
          setState(() => pending--);
          if (pending == 0) widget.onScanning?.call(false);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Chặn Enter ngay tại ô quét để trình duyệt không đổi focus khi máy HID
      // gửi mã tiếp theo. Bàn phím ảo vẫn đi qua onSubmitted.
      Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, event) {
          if (event.logicalKey != LogicalKeyboardKey.enter &&
              event.logicalKey != LogicalKeyboardKey.numpadEnter) {
            return KeyEventResult.ignored;
          }
          if (!search.value.composing.isCollapsed) {
            return KeyEventResult.ignored;
          }
          if (event is KeyDownEvent) submit(search.text);
          return KeyEventResult.handled;
        },
        child: TextField(
          focusNode: widget.focusNode,
          autofocus:
              widget.focusNode != null &&
              MediaQuery.sizeOf(context).width >= 1100,
          controller: search,
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.search),
            isDense: true,
          ),
          onChanged: (_) {
            ticket++;
            timer?.cancel();
            setState(() {
              // Giữ trang đang xem trong khi chờ Enter từ máy quét.
              error = '';
              busy = true;
            });
            timer = Timer(const Duration(milliseconds: 350), load);
          },
          onEditingComplete: () {},
          onSubmitted: submit,
        ),
      ),
      BusyBar(busy || pending > 0),
      ResultPager(
        page: page,
        more: more,
        busy: busy || pending > 0,
        onPage: (p) => load(target: p, query: listedSearch),
      ),
      if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: rows.isEmpty && !busy && pending == 0
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Không có sản phẩm phù hợp.',
                  style: TextStyle(color: AppColors.muted),
                ),
              )
            : sizeGroups(),
      ),
    ],
  );
}

/// Bớt, thêm từng cái hoặc bấm vào con số để gõ thẳng số lượng.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.name,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 100000,
  });

  /// Tên hàng hiện trong ô gõ số để không nhập nhầm dòng.
  final String name;
  final int value, min, max;
  final ValueChanged<int> onChanged;

  Future<void> type(BuildContext context) async {
    final next = await showDialog<int>(
      context: context,
      builder: (_) =>
          _QuantityDialog(name: name, value: value, min: min, max: max),
    );
    if (next != null && next != value && context.mounted) onChanged(next);
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'Bớt 1',
        onPressed: value > min ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove_circle_outline),
      ),
      Tooltip(
        message: 'Bấm để nhập số lượng',
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            foregroundColor: AppColors.text,
          ),
          onPressed: () => type(context),
          child: Text(
            '$value',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
        ),
      ),
      IconButton(
        tooltip: 'Thêm 1',
        onPressed: value < max ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );
}

class _QuantityDialog extends StatefulWidget {
  const _QuantityDialog({
    required this.name,
    required this.value,
    required this.min,
    required this.max,
  });
  final String name;
  final int value, min, max;
  @override
  State<_QuantityDialog> createState() => _QuantityDialogState();
}

class _QuantityDialogState extends State<_QuantityDialog> {
  late final input = TextEditingController(text: '${widget.value}')
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: '${widget.value}'.length,
    );
  String? error;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void done() {
    final value = int.tryParse(input.text);
    if (value == null || value < widget.min || value > widget.max) {
      setState(
        () => error = widget.max < widget.min
            ? 'Quầy không còn hàng này.'
            : 'Nhập số từ ${widget.min} đến ${widget.max}.',
      );
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.all(12),
    title: const Text('Số lượng'),
    content: SizedBox(
      width: 320,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.name),
            const SizedBox(height: 12),
            TextField(
              controller: input,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onSubmitted: (_) => done(),
              decoration: InputDecoration(
                labelText: 'Nhập số lượng',
                errorText: error,
                errorMaxLines: 2,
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
      FilledButton(onPressed: done, child: const Text('Đồng ý')),
    ],
  );
}

/// Một khách hàng đã chọn hoặc nhập mới.
class CustomerChoice {
  CustomerChoice({
    this.id,
    this.name = '',
    this.phone = '',
    this.debt = 0,
    this.kind,
  });
  String? id;

  /// `parent`, `dealer` hoặc `school`. Giỏ lưu từ bản cũ chưa có nên là `null`.
  String? kind;
  String name, phone;
  int debt;
  bool get isEmpty => id == null && name.trim().isEmpty;

  /// Có số điện thoại nhưng chưa có tên: chưa đủ để ghi vào hóa đơn.
  bool get phoneOnly => isEmpty && phone.trim().isNotEmpty;
  static const needsName =
      'Đã nhập số điện thoại nhưng chưa có tên khách. Nhập tên hoặc xóa số điện thoại.';
}

/// Chọn khách có sẵn (gõ để tìm) hoặc nhập tên + số điện thoại để tạo mới.
class CustomerPicker extends StatefulWidget {
  const CustomerPicker({
    super.key,
    required this.client,
    required this.choice,
    required this.onChanged,
    this.required = false,
    this.locked = false,
  });
  final OpsClient client;
  final CustomerChoice choice;
  final VoidCallback onChanged;
  final bool required, locked;
  @override
  State<CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<CustomerPicker> {
  late final name = TextEditingController(text: widget.choice.name);
  late final phone = TextEditingController(text: widget.choice.phone);
  Timer? timer;
  List<Map<String, Object?>> found = [];
  int customerTicket = 0, page = 1;
  bool more = false, loading = false, failed = false;
  String keyword = '';

  @override
  void dispose() {
    timer?.cancel();
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  void search(String value, TextEditingController other) {
    timer?.cancel();
    ++customerTicket;
    setState(() {
      keyword = value.trim().isEmpty ? other.text.trim() : value.trim();
      found = [];
      page = 1;
      more = loading = failed = false;
    });
    if (keyword.length < 2 || widget.choice.id != null) return;
    timer = Timer(const Duration(milliseconds: 350), () => lookup(1));
  }

  Future<void> lookup(int target) async {
    final mine = ++customerTicket;
    setState(() {
      page = target;
      found = [];
      more = failed = false;
      loading = true;
    });
    try {
      final data = await widget.client.get('/web/customers', {
        'search': keyword,
        'picker': '1',
        if (target > 1) 'page': '$target',
      });
      if (mounted && mine == customerTicket) {
        setState(() {
          found = rowsOf(data);
          more = data['has_more'] == true;
        });
      }
    } catch (_) {
      if (mounted && mine == customerTicket) setState(() => failed = true);
    } finally {
      if (mounted && mine == customerTicket) setState(() => loading = false);
    }
  }

  void pick(Map<String, Object?> row) {
    timer?.cancel();
    customerTicket++;
    page = 1;
    more = loading = failed = false;
    widget.choice
      ..id = row['id'] as String
      ..name = '${row['name']}'
      ..phone = '${row['phone']}'
      ..debt = intOf(row['debt'])
      ..kind = row['kind'] as String?;
    name.text = widget.choice.name;
    phone.text = widget.choice.phone;
    found = [];
    widget.onChanged();
    setState(() {});
  }

  void clear() {
    widget.choice
      ..id = null
      ..name = ''
      ..phone = ''
      ..debt = 0
      ..kind = null;
    name.clear();
    phone.clear();
    widget.onChanged();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.choice;
    if (c.id != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.person, color: AppColors.primaryDark),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    [
                      if (c.kind == 'dealer') 'Đại lý',
                      if (c.phone.isNotEmpty) c.phone,
                      if (c.debt > 0) 'Đang nợ ${vnd(c.debt)}',
                    ].join(' · '),
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ],
              ),
            ),
            if (!widget.locked)
              TextButton(onPressed: clear, child: const Text('Đổi khách')),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: name,
          onChanged: (v) {
            c.name = v;
            widget.onChanged();
            search(v, phone);
          },
          decoration: InputDecoration(
            labelText: widget.required
                ? 'Tên khách hàng (bắt buộc)'
                : 'Tên khách hàng (tùy chọn)',
            prefixIcon: const Icon(Icons.person_search_outlined),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          onChanged: (v) {
            c.phone = v;
            widget.onChanged();
            search(v, name);
          },
          decoration: const InputDecoration(
            labelText: 'Số điện thoại',
            prefixIcon: Icon(Icons.phone_outlined),
          ),
        ),
        BusyBar(loading),
        if (failed) ...[
          const InlineMessage(
            'Chưa tra được khách cũ. Kiểm tra lại để tránh tạo trùng.',
            tone: Tone.warning,
          ),
          TextButton(
            onPressed: () => lookup(page),
            child: const Text('Tra lại khách'),
          ),
        ],
        ResultPager(page: page, more: more, busy: loading, onPage: lookup),
        for (final row in found)
          ListTile(
            dense: true,
            leading: const Icon(Icons.person_outline),
            title: Text('${row['name']}'),
            subtitle: Text(
              [
                if (row['kind'] == 'dealer') 'Đại lý',
                '${row['phone']}',
                if (intOf(row['debt']) > 0) 'nợ ${vnd(intOf(row['debt']))}',
              ].where((e) => e.isNotEmpty).join(' · '),
            ),
            trailing: const Text('Chọn'),
            onTap: () => pick(row),
          ),
      ],
    );
  }
}

/// Hộp thoại xác nhận có nút nguy hiểm (hủy, trả...).
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirm = 'Xác nhận',
  bool danger = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Quay lại'),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Thông tin một dòng nhãn - giá trị trong hộp thoại/chi tiết.
class KeyValue extends StatelessWidget {
  const KeyValue(this.label, this.value, {super.key, this.bold = false});
  final String label, value;
  final bool bold;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      // Phần trống nằm giữa để số tiền luôn sát mép phải, dễ dò theo cột.
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(label, style: const TextStyle(color: AppColors.muted)),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              fontSize: bold ? 18 : null,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Trạng thái và thao tác xuống dòng khi phần nội dung hẹp.
class OperationRow extends StatelessWidget {
  const OperationRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });
  final Widget title, subtitle, trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final compact = box.maxWidth < 620;
      final details = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DefaultTextStyle.merge(
            style: const TextStyle(fontWeight: FontWeight.w600),
            child: title,
          ),
          const SizedBox(height: 4),
          DefaultTextStyle.merge(
            style: const TextStyle(color: AppColors.muted, fontSize: 14),
            child: subtitle,
          ),
          if (compact) ...[const SizedBox(height: 10), trailing],
        ],
      );
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          // Trên điện thoại dòng phải rộng hết khung, nếu không sẽ dồn vào giữa.
          child: compact
              ? SizedBox(width: double.infinity, child: details)
              : Row(
                  children: [
                    Expanded(child: details),
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: box.maxWidth * 0.55,
                      ),
                      child: trailing,
                    ),
                  ],
                ),
        ),
      );
    },
  );
}

/// Tách các ô số đo thành nhiều dòng khi màn hình không đủ chỗ.
class AdaptiveFormFields extends StatelessWidget {
  const AdaptiveFormFields({
    super.key,
    required this.fields,
    required this.action,
  });
  final List<Widget> fields;
  final Widget action;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      const gap = 10.0;
      final width = box.maxWidth;
      if (width >= fields.length * 138 + 92) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final field in fields) ...[
              Expanded(child: field),
              const SizedBox(width: gap),
            ],
            action,
          ],
        );
      }
      final fieldWidth = width >= 300 ? (width - gap) / 2 : width;
      return Wrap(
        spacing: gap,
        runSpacing: 12,
        children: [
          for (final field in fields) SizedBox(width: fieldWidth, child: field),
          action,
        ],
      );
    },
  );
}

/// Chỉ các thao tác có mã yêu cầu và hỗ trợ gửi lại cùng nội dung.
enum WebOperation {
  attendance('/web/attendance'),
  payroll('/web/payroll'),
  schools('/web/schools'),
  sizes('/web/sizes'),
  combos('/web/combos'),
  pricing('/web/pricing'),
  tailoringRules('/web/tailoring-rules'),
  product('/web/catalog'),
  prices('/web/catalog'),
  customer('/web/customers'),
  sale('/web/sell/checkout'),
  stock('/web/stock'),
  send('/web/transfers'),
  receive('/web/transfers'),
  cancelTransfer('/web/transfers'),
  hold('/web/reservations'),
  release('/web/reservations'),
  advance('/web/tailoring'),
  cancelTailor('/web/tailoring'),
  tailor('/web/tailoring');

  const WebOperation(this.path);
  final String path;

  bool get catalog => switch (this) {
    schools || sizes || combos || pricing || tailoringRules => true,
    _ => false,
  };

  bool confirmed(Map<String, Object?> body, Map<String, Object?> result) {
    if (this == release) {
      return result['released'] == true &&
          result['id'] == body['id'] &&
          body['request_id'] != null &&
          result['request_id'] == body['request_id'];
    }
    if (this == advance) {
      return result['id'] == body['id'] &&
          result['document_id'] == body['document_id'] &&
          result['status'] == body['next_status'];
    }
    if (this == cancelTailor) {
      return result['id'] == body['id'] &&
          result['document_id'] == body['document_id'] &&
          result['cancelled'] == true &&
          result['refund'] == body['refund'];
    }
    if (this == cancelTransfer) {
      return result['id'] == body['id'] &&
          result['document_id'] == body['document_id'] &&
          result['cancelled'] == true;
    }
    final code = result['code'];
    if (this == product) {
      final acknowledged = result['acknowledged'];
      return acknowledged is List && acknowledged.contains(body['id']);
    }
    if (this == prices) {
      return result['ok'] == true &&
          result['id'] == body['id'] &&
          result['count'] == (body['prices'] as List).length;
    }
    if (catalog) {
      final entity = switch (body['action']) {
        'save_student' => body['student_id'],
        'import_students' =>
          ((body['students'] as List).first as Map)['student_id'],
        'save_class' => body['class_id'],
        'save_school' => body['school_id'],
        _ => body['rule_id'] ?? body['combo_id'],
      };
      return result['ok'] == true &&
          entity is String &&
          entity == result['id'] &&
          body['id'] != null &&
          result['request_id'] == body['id'];
    }
    if (this == attendance || this == payroll || this == stock) {
      return result['ok'] == true && result['id'] == body['id'];
    }
    if (this == customer) {
      final id = result['id'];
      return id is String &&
          id.isNotEmpty &&
          result['request_id'] == body['request_id'] &&
          (body['id'] == null || id == body['id']);
    }
    if (code is! String || code.trim().isEmpty) return false;
    if (this == send || this == receive) {
      return result['id'] == body['id'] &&
          (this == receive || result['dispatched'] == true);
    }
    if (result['document_id'] != body['id']) return false;
    if (this == hold) {
      return DateTime.tryParse('${result['expires_at']}') != null;
    }
    final total = body['expected_total'] as int;
    final received = body['received'] as int;
    final paid = received > total ? total : received;
    return result['total'] == total &&
        result['paid'] == paid &&
        result['change'] == received - paid &&
        result['debt'] == total - paid;
  }
}

/// Giữ bản gửi đầu trong RAM, kể cả khi nhận phản hồi thiếu hoặc sai mã.
/// Mỗi biểu mẫu tạo danh sách dòng và bản đồ số lượng mới trước khi gửi.
class PendingSubmission {
  PendingSubmission(this.operation);
  final WebOperation operation;
  Map<String, Object?>? _body;
  bool conflict = false;

  /// Quầy khác đã sửa bản ghi sau khi mở biểu mẫu này.
  bool stale = false;
  bool get pending => _body != null;

  /// Kết quả khi bấm Hủy: `null` để trang tải lại bản mới, `false` là không
  /// có gì thay đổi.
  bool? get closed => stale ? null : false;

  Future<Map<String, Object?>> post(
    OpsClient client,
    Map<String, Object?> body,
  ) async {
    final original = _body ??= Map.unmodifiable(body);
    try {
      final result = await client.post(operation.path, original);
      if (!operation.confirmed(original, result)) throw const FormatException();
      _body = null;
      return result;
    } catch (e) {
      if (e is CloudError &&
          e.status >= 400 &&
          e.status < 500 &&
          e.status != 408 &&
          e.status != 429 &&
          e.code != 'INVALID_RESPONSE') {
        stale = const {
          'STALE_EDIT',
          'STALE_VERSION',
          'DOCUMENT_CHANGED',
          'TAILORING_CHANGED',
        }.contains(e.code);
        conflict = const {
          'RESERVATION_CONFLICT',
          'TAILORING_CONFLICT',
          'STOCK_REQUEST_CONFLICT',
          'TRANSFER_REQUEST_CONFLICT',
          'IDEMPOTENCY_CONFLICT',
        }.contains(e.code);
        if (!conflict) _body = null;
      }
      rethrow;
    }
  }

  String message(Object e) {
    if (!pending) return friendlyError(e);
    if (operation == WebOperation.advance ||
        operation == WebOperation.release ||
        operation == WebOperation.cancelTransfer) {
      return conflict
          ? 'Thông tin không khớp. Đóng và kiểm tra lại trạng thái phiếu.'
          : 'Chưa xác nhận được thay đổi. Giữ cửa sổ này và thử lại cùng nội dung khi có mạng.';
    }
    if (operation == WebOperation.cancelTailor) {
      return conflict
          ? 'Mã phiếu hủy đã dùng. Đóng và mở lại đơn may để kiểm tra.'
          : 'Chưa xác nhận được việc hủy. Khoan trả tiền cho khách. Giữ cửa sổ này và thử lại khi có mạng.';
    }
    if (operation.catalog ||
        operation == WebOperation.product ||
        operation == WebOperation.prices ||
        operation == WebOperation.payroll) {
      return conflict
          ? 'Mã lưu không khớp hoặc dữ liệu đã thay đổi. Đóng và tải lại để đối chiếu.'
          : 'Chưa xác nhận được kết quả. Giữ cửa sổ này và thử lại cùng nội dung khi có mạng.';
    }
    if (operation == WebOperation.attendance) {
      return conflict
          ? 'Mã chấm công không khớp. Đối chiếu lại bảng công trước khi ghi mới.'
          : 'Chưa xác nhận được bản chấm công. Thử lại cùng nội dung khi có mạng.';
    }
    if (operation == WebOperation.customer) {
      return conflict
          ? 'Mã lưu đã dùng. Kiểm tra danh sách khách trước khi thêm lại.'
          : 'Chưa xác nhận được thay đổi. Thử lại để tránh tạo trùng khách hàng.';
    }
    if (conflict) {
      return 'Mã phiếu đã dùng. Đối chiếu chứng từ trước khi tạo phiếu khác.';
    }
    return operation == WebOperation.tailor
        ? 'Chưa xác nhận được đơn may. Đừng thu cọc lần nữa. Thử lại cùng phiếu khi có mạng.'
        : 'Chưa xác nhận được phiếu. Giữ tab này và thử lại cùng phiếu khi có mạng.';
  }
}

/// Ghi lý do cho một bước của phiếu: giải phóng hàng giữ, chuyển bước may hoặc
/// hủy phiếu chuyển kho. Giữ mã và nội dung đến khi nhận đúng xác nhận từ máy chủ.
class OrderEventDialog extends StatefulWidget {
  const OrderEventDialog({
    super.key,
    required this.client,
    required this.operation,
    required this.documentId,
    required this.title,
    this.nextStatus,
    this.initialNote = '',
    this.details,
  });
  final OpsClient client;
  final WebOperation operation;
  final String documentId, title, initialNote;

  /// Bước may tiếp theo, chỉ dùng cho [WebOperation.advance].
  final int? nextStatus;

  /// Nội dung phiếu cần đọc lại trước khi xác nhận.
  final Widget? details;
  @override
  State<OrderEventDialog> createState() => _OrderEventDialogState();
}

class _OrderEventDialogState extends State<OrderEventDialog> {
  late final (String confirm, String retry, String label, String missing) text =
      switch (widget.operation) {
        WebOperation.release => (
          'Giải phóng hàng',
          'Thử giải phóng lại',
          'Lý do (khách không lấy, nhập nhầm...)',
          'Nhập lý do giải phóng.',
        ),
        WebOperation.cancelTransfer => (
          'Hủy phiếu',
          'Thử hủy lại',
          'Lý do hủy (nhầm nơi, nhầm size)',
          'Nhập lý do hủy phiếu.',
        ),
        _ => ('Cập nhật', 'Thử cập nhật lại', 'Ghi chú', ''),
      };
  late final note = TextEditingController(text: widget.initialNote);
  late final submission = PendingSubmission(widget.operation);
  final requestId = const Uuid().v7();
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    final reason = note.text.trim();
    if (reason.isEmpty && text.$4.isNotEmpty) {
      setState(() => error = text.$4);
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await submission.post(widget.client, {
        if (widget.operation == WebOperation.release) ...{
          'action': 'release',
          'id': widget.documentId,
          'request_id': requestId,
        } else ...{
          'action': widget.operation == WebOperation.advance
              ? 'advance'
              : 'cancel',
          'document_id': widget.documentId,
          'id': requestId,
          'next_status': ?widget.nextStatus,
        },
        'reason': reason.isEmpty ? widget.initialNote : reason,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = submission.message(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => OpsDialog(
    title: widget.title,
    width: 420,
    busy: busy,
    error: error,
    unconfirmed: submission.pending,
    retry: submission.conflict ? null : save,
    retryLabel: text.$2,
    actions: [
      TextButton(
        onPressed: busy
            ? null
            : () => Navigator.pop(context, submission.closed),
        child: const Text('Quay lại'),
      ),
      FilledButton(
        style: widget.operation == WebOperation.cancelTransfer
            ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
            : null,
        onPressed: busy || submission.stale ? null : save,
        child: Text(text.$1),
      ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?widget.details,
        TextField(
          controller: note,
          maxLength: 200,
          decoration: InputDecoration(labelText: text.$3),
        ),
      ],
    ),
  );
}

/// Hộp thoại công việc có thanh lỗi, nút chính bị khóa khi đang gửi.
class OpsDialog extends StatelessWidget {
  const OpsDialog({
    super.key,
    required this.title,
    required this.child,
    required this.actions,
    this.error = '',
    this.busy = false,
    this.width = 560,
    this.unconfirmed = false,
    this.retry,
    this.retryLabel = 'Thử lại cùng phiếu',
  });
  final bool unconfirmed;
  final VoidCallback? retry;
  final String retryLabel;
  final String title, error;
  final Widget child;
  final List<Widget> actions;
  final bool busy;
  final double width;
  @override
  Widget build(BuildContext context) => WebWorkGuard(
    active: unconfirmed,
    child: PopScope(
      canPop: !busy && !unconfirmed,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        title: Text(unconfirmed && !busy ? 'Chưa xác nhận · $title' : title),
        content: SizedBox(
          width: width,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                BusyBar(busy),
                if (error.isNotEmpty)
                  InlineMessage(
                    error,
                    tone: unconfirmed ? Tone.warning : Tone.danger,
                  ),
                ExcludeFocus(
                  excluding: unconfirmed,
                  child: AbsorbPointer(absorbing: unconfirmed, child: child),
                ),
              ],
            ),
          ),
        ),
        // Nhiều nút không đủ một hàng trên điện thoại thì xuống dòng, luôn cách
        // nhau để không bấm nhầm.
        actions: [
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: !unconfirmed
                ? actions
                : [
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final close = await confirmAction(
                                context,
                                title: 'Đóng khi chưa có xác nhận?',
                                message: 'Đóng sẽ mất khả năng thử lại cùng mã. Hãy đối chiếu chứng từ trước khi lập phiếu khác hoặc thu thêm tiền.',
                                confirm: 'Vẫn đóng',
                                danger: true,
                              );
                              if (close && context.mounted) {
                                Navigator.pop(context);
                              }
                            },
                      child: const Text('Đóng'),
                    ),
                    if (retry != null)
                      FilledButton(
                        onPressed: busy ? null : retry,
                        child: Text(busy ? 'Đang xác nhận…' : retryLabel),
                      ),
                  ],
          ),
        ],
      ),
    ),
  );
}

/// Tên các lần thay đổi tồn trong thẻ kho và tệp Excel sổ kho.
const stockMovementNames = {
  'receipt': 'Nhập hàng',
  'adjustment': 'Điều chỉnh',
  'sale': 'Bán hàng',
  'return': 'Khách trả',
  'transfer_out': 'Chuyển đi',
  'transfer_in': 'Nhận chuyển',
  'reversal': 'Hủy chuyển',
};

/// Thông báo nhỏ dưới đáy màn hình sau khi một thao tác thành công.
void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Cho phép đối chiếu và sao chép nguyên mã mà không phải đọc nó ở danh sách.
class DocumentIdentity extends StatelessWidget {
  const DocumentIdentity(this.ref, {super.key, this.showTitle = false});
  final DocumentRef ref;
  final bool showTitle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: showTitle
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start,
    children: [
      if (showTitle)
        Text(
          ref.title,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
        ),
      if (ref.recognized) ...[
        Text(ref.context, style: const TextStyle(fontWeight: FontWeight.w600)),
        Row(
          children: [
            Expanded(
              child: Text(
                ref.code,
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ),
            IconButton(
              tooltip: 'Sao chép mã đầy đủ',
              icon: const Icon(Icons.copy_outlined, size: 18),
              onPressed: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: ref.code));
                  if (context.mounted) toast(context, 'Đã sao chép mã đầy đủ.');
                } catch (_) {
                  if (context.mounted) {
                    toast(context, 'Trình duyệt chưa cho phép sao chép.');
                  }
                }
              },
            ),
          ],
        ),
      ],
    ],
  );
}
