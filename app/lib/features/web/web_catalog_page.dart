import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/sync/cloud_api.dart';
import '../../core/money.dart';
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart' show MoneyField, groupedVnd;

class WebCatalogPage extends StatefulWidget {
  const WebCatalogPage({
    super.key,
    required this.api,
    required this.storeId,
    required this.deviceId,
    required this.userId,
  });
  final CloudApi api;
  final String storeId, deviceId, userId;
  @override
  State<WebCatalogPage> createState() => _WebCatalogPageState();
}

class _WebCatalogPageState extends State<WebCatalogPage> {
  final search = TextEditingController();
  List<Map<String, dynamic>> rows = [];
  String cursor = '', error = '', loadedSearch = '';
  bool busy = false, more = false, inactive = false, loadedInactive = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool next = false}) async {
    if (busy) return;
    final requestedSearch = search.text.trim(), requestedInactive = inactive;
    final continuePage =
        next &&
        requestedSearch == loadedSearch &&
        requestedInactive == loadedInactive;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final query = Uri(
        queryParameters: {
          'search': requestedSearch,
          'inactive': requestedInactive ? '1' : '0',
          if (continuePage) 'cursor': cursor,
        },
      ).query;
      final result = await widget.api.send('/web/catalog?$query');
      if (mounted) {
        setState(() {
          rows = (result['rows'] as List).cast<Map<String, dynamic>>();
          cursor = result['cursor'] as String;
          more = result['has_more'] == true;
          loadedSearch = requestedSearch;
          loadedInactive = requestedInactive;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([
    Map<String, dynamic>? row,
    bool newVariant = false,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CatalogEditor(
        api: widget.api,
        storeId: widget.storeId,
        deviceId: widget.deviceId,
        userId: widget.userId,
        row: row,
        newVariant: newVariant,
      ),
    );
    if (saved == true && mounted) await load();
  }

  @override
  Widget build(BuildContext context) => PageBody(
    key: ValueKey((loadedSearch, loadedInactive, cursor)),
    children: [
      PageHeader(
        title: 'Sản phẩm',
        subtitle: 'Danh mục dùng chung cho mọi cửa hàng. Tồn kho và mức báo sắp hết tính riêng từng cửa hàng.',
        actions: [
          FilledButton.icon(
            onPressed: busy ? null : () => edit(),
            icon: const Icon(Icons.add),
            label: const Text('Thêm sản phẩm'),
          ),
        ],
      ),
      SectionCard(
        child: Wrap(
          spacing: Gap.md,
          runSpacing: Gap.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 360,
              child: SearchBox(
                controller: search,
                hint: 'Tìm theo tên, mã, mã vạch, size, màu',
                onChanged: (_) {},
                onSubmitted: (_) => load(),
              ),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => load(),
              child: const Text('Tìm'),
            ),
            FilterChip(
              label: const Text('Gồm hàng ngừng bán'),
              selected: inactive,
              onSelected: busy
                  ? null
                  : (v) {
                      setState(() => inactive = v);
                      load();
                    },
            ),
          ],
        ),
      ),
      const SizedBox(height: Gap.md),
      BusyBar(busy),
      if (error.isNotEmpty) ...[
        InlineMessage(error, tone: Tone.danger),
        const SizedBox(height: Gap.md),
      ],
      if (rows.isEmpty && !busy && error.isEmpty)
        const EmptyState(
          icon: Icons.checkroom_outlined,
          title: 'Chưa có sản phẩm',
          message: 'Đổi từ khóa tìm kiếm hoặc thêm sản phẩm mới.',
        )
      else if (rows.isNotEmpty)
        SectionCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(),
                _VariantTile(
                  row: rows[i],
                  onEdit: () => edit(rows[i]),
                  onAdd: () => edit(rows[i], true),
                ),
              ],
            ],
          ),
        ),
      const SizedBox(height: Gap.md),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: more && !busy ? () => load(next: true) : null,
          child: const Text('Trang tiếp'),
        ),
      ),
      const SizedBox(height: Gap.sm),
      const Text(
        'Thay đổi chỉ lưu khi có mạng. Nếu tìm chưa thấy, bấm Trang tiếp để xem tiếp.',
        style: TextStyle(color: AppColors.muted, fontSize: 13),
      ),
    ],
  );
}

class _VariantTile extends StatelessWidget {
  const _VariantTile({
    required this.row,
    required this.onEdit,
    required this.onAdd,
  });
  final Map<String, dynamic> row;
  final VoidCallback onEdit, onAdd;
  @override
  Widget build(BuildContext context) {
    final qty = (row['quantity'] as num?)?.toInt() ?? 0;
    final low = (row['low_stock_threshold'] as num?)?.toInt() ?? 0;
    final off = row['active'] == 0;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      onTap: onEdit,
      title: Text(
        '${row['name']} · ${row['size']} · ${row['color']}',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${row['sku']} · ${formatWholeVnd(BigInt.from(row['price'] as int))}',
            ),
            Text('Tồn $qty · Báo khi còn $low trở xuống'),
            if (off)
              const StatusPill('Ngừng bán')
            else if (qty <= 0)
              const StatusPill('Hết hàng', tone: Tone.danger)
            else if (qty <= low)
              const StatusPill('Sắp hết', tone: Tone.warning),
          ],
        ),
      ),
      trailing: MediaQuery.sizeOf(context).width < 780
          ? PopupMenuButton<String>(
              tooltip: 'Thao tác sản phẩm',
              onSelected: (value) => value == 'edit' ? onEdit() : onAdd(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Sửa')),
                PopupMenuItem(value: 'add', child: Text('Thêm size/màu')),
              ],
            )
          : Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(onPressed: onEdit, child: const Text('Sửa')),
                TextButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm size/màu'),
                ),
              ],
            ),
    );
  }
}

class _CatalogEditor extends StatefulWidget {
  const _CatalogEditor({
    required this.api,
    required this.storeId,
    required this.deviceId,
    required this.userId,
    this.row,
    this.newVariant = false,
  });
  final CloudApi api;
  final String storeId, deviceId, userId;
  final Map<String, dynamic>? row;
  final bool newVariant;
  @override
  State<_CatalogEditor> createState() => _CatalogEditorState();
}

class _CatalogEditorState extends State<_CatalogEditor> {
  final fields = <String, TextEditingController>{};
  late final String productId =
          widget.row?['product_id'] as String? ?? const Uuid().v7(),
      variantId = widget.newVariant
          ? const Uuid().v7()
          : widget.row?['id'] as String? ?? const Uuid().v7();
  late bool active = widget.newVariant || widget.row?['active'] != 0;
  bool busy = false;
  String? error;
  Map<String, Object?>? pending;
  String? fingerprint;
  static const _prices = {'cost', 'price'};
  static const labels = {
    'name': 'Tên sản phẩm',
    'category': 'Loại đồ',
    'gender': 'Giới tính',
    'school_level': 'Cấp học',
    'school_year': 'Năm học',
    'size': 'Size',
    'color': 'Màu',
    'unit': 'Đơn vị',
    'sku': 'SKU',
    'barcode': 'Mã vạch',
    'price': 'Giá bán (VND)',
    'cost': 'Giá vốn (VND)',
    'low_stock_threshold': 'Báo sắp hết khi tồn kho còn (số lượng)',
    'reason': 'Lý do thay đổi',
  };
  @override
  void initState() {
    super.initState();
    final defaults = {
      'category': 'Áo sơ mi',
      'gender': 'Unisex',
      'school_level': 'Tiểu học',
      'school_year': '2026–2027',
      'unit': 'cái',
      'price': '0',
      'cost': '0',
      'low_stock_threshold': '5',
    };
    for (final key in labels.keys) {
      final clear =
          widget.newVariant &&
          ['size', 'color', 'sku', 'barcode'].contains(key);
      final raw = clear
          ? ''
          : widget.row?[key]?.toString() ?? defaults[key] ?? '';
      fields[key] = TextEditingController(
        text: _prices.contains(key) && int.tryParse(raw) != null
            ? groupedVnd(int.parse(raw))
            : raw,
      );
    }
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    try {
      final input = fields.map((k, v) => MapEntry(k, v.text.trim()));
      for (final key in labels.keys.where((k) => k != 'barcode')) {
        if (input[key]!.isEmpty) {
          throw ArgumentError('Cần nhập ${labels[key]}.');
        }
      }
      final numbers = <String, int>{};
      for (final key in ['price', 'cost', 'low_stock_threshold']) {
        final raw = input[key]!;
        final value = int.tryParse(
          _prices.contains(key) ? raw.replaceAll('.', '') : raw,
        );
        if (value == null || value < 0 || value > 9007199254740991) {
          throw ArgumentError('${labels[key]} phải là số nguyên không âm.');
        }
        numbers[key] = value;
      }
      final currentFingerprint = jsonEncode({...input, 'active': active});
      if (pending == null || fingerprint != currentFingerprint) {
        final id = const Uuid().v7(),
            stamp = DateTime.now().toUtc().toIso8601String(),
            thresholdId = const Uuid().v7();
        final key = '$stamp|${widget.deviceId}|$id';
        final p = <String, Object?>{
          'id': productId,
          for (final key in [
            'name',
            'category',
            'gender',
            'school_level',
            'school_year',
          ])
            key: input[key],
          'image_path': widget.row?['image_path'],
          'active': widget.row?['product_active'] ?? 1,
          'updated_at': stamp,
          'version': (widget.row?['product_version'] as int? ?? 0) + 1,
          'lww_key': key,
        };
        final v = <String, Object?>{
          'id': variantId,
          'product_id': productId,
          for (final key in ['sku', 'size', 'color', 'unit']) key: input[key],
          'barcode': input['barcode']!.isEmpty ? null : input['barcode'],
          'cost': numbers['cost'],
          'price': numbers['price'],
          'active': active ? 1 : 0,
          'updated_at': stamp,
          'version': widget.newVariant
              ? 1
              : (widget.row?['version'] as int? ?? 0) + 1,
          'lww_key': key,
        };
        pending = {
          'id': id,
          'reason': input['reason'],
          'records': [
            {'table': 'products', 'row': p},
            {'table': 'product_variants', 'row': v},
            {
              'table': 'stock_threshold_rules',
              'row': {
                'id': thresholdId,
                'store_id': widget.storeId,
                'device_id': widget.deviceId,
                'user_id': widget.userId,
                'variant_id': variantId,
                'threshold': numbers['low_stock_threshold'],
                'version_key':
                    '${DateTime.fromMillisecondsSinceEpoch(DateTime.parse(stamp).millisecondsSinceEpoch, isUtc: true).toIso8601String()}|${widget.deviceId}|$thresholdId',
                'created_at': stamp,
              },
            },
          ],
        };
        fingerprint = currentFingerprint;
      }
      setState(() {
        busy = true;
        error = null;
      });
      final ack = await widget.api.send('/web/catalog', body: pending);
      if ((ack['acknowledged'] as List?)?.contains(pending!['id']) != true) {
        throw StateError(
          'Máy chủ chưa xác nhận thay đổi. Bấm Lưu sản phẩm để thử lại.',
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(String key) {
    if (_prices.contains(key)) {
      return MoneyField(
        controller: fields[key]!,
        label: labels[key]!,
        enabled: !busy,
      );
    }
    return TextField(
      controller: fields[key],
      enabled: !busy,
      keyboardType: key == 'low_stock_threshold'
          ? TextInputType.number
          : TextInputType.text,
      decoration: InputDecoration(labelText: labels[key]),
    );
  }

  Widget _group(String title, List<List<String>> lines, bool wide) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 4),
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.primaryDark,
          ),
        ),
      ),
      for (final line in lines)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: wide && line.length > 1
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < line.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(child: _field(line[i])),
                    ],
                  ],
                )
              : Column(
                  children: [
                    for (var i = 0; i < line.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _field(line[i]),
                    ],
                  ],
                ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= Breakpoints.phone;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: Text(
          widget.newVariant
              ? 'Thêm biến thể'
              : widget.row == null
              ? 'Thêm sản phẩm'
              : 'Sửa sản phẩm',
        ),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tên, loại đồ, cấp học và năm học dùng chung cho mọi biến thể của sản phẩm ở mọi cửa hàng.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                _group('Sản phẩm', const [
                  ['name'],
                  ['category', 'gender'],
                  ['school_level', 'school_year'],
                ], wide),
                _group('Size, màu và mã', const [
                  ['size', 'color'],
                  ['sku', 'barcode'],
                  ['unit'],
                ], wide),
                _group('Giá và cảnh báo', const [
                  ['price', 'cost'],
                  ['low_stock_threshold'],
                ], wide),
                _group('Ghi chú thay đổi', const [
                  ['reason'],
                ], wide),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Đang bán biến thể này'),
                  value: active,
                  onChanged: busy ? null : (v) => setState(() => active = v),
                ),
                if (error != null) InlineMessage(error!, tone: Tone.danger),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context, false),
            child: const Text('Đóng'),
          ),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(busy ? 'Đang lưu…' : 'Lưu sản phẩm'),
          ),
        ],
      ),
    );
  }
}
