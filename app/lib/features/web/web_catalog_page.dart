import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/sync/cloud_api.dart';
import '../../core/money.dart';
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';
import 'web_price_dialog.dart';

/// Máy chủ nhận tối đa ngần này size trong một lần lưu.
const maxNewSizes = 15;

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
  late final client = OpsClient(widget.api);
  final search = TextEditingController();
  List<Map<String, Object?>> rows = [];

  /// Con trỏ mở từng trang đã xem, phần tử cuối là trang đang hiện.
  List<String> pages = const [''];
  String next = '', error = '', loadedSearch = '';
  bool busy = false, more = false, inactive = false, loadedInactive = false;
  Timer? timer;
  int revision = 0;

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

  Future<void> load([List<String>? target]) async {
    timer?.cancel();
    final current = ++revision;
    final requestedSearch = search.text.trim(), requestedInactive = inactive;
    final sameList =
        requestedSearch == loadedSearch && requestedInactive == loadedInactive;
    final wanted = sameList && target != null ? target : const [''];
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/catalog', {
        'search': requestedSearch,
        'inactive': requestedInactive ? '1' : '0',
        if (wanted.last.isNotEmpty) 'cursor': wanted.last,
      });
      if (!mounted || current != revision) return;
      setState(() {
        rows = sortByNameVi(sortBySize(rowsOf(data)));
        next = data['cursor'] as String;
        more = data['has_more'] == true;
        pages = wanted;
        loadedSearch = requestedSearch;
        loadedInactive = requestedInactive;
      });
    } catch (e) {
      if (mounted && current == revision) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted && current == revision) setState(() => busy = false);
    }
  }

  Future<void> edit([
    Map<String, Object?>? row,
    bool newVariant = false,
  ]) async {
    var created = '';
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CatalogEditor(
        client: client,
        storeId: widget.storeId,
        deviceId: widget.deviceId,
        userId: widget.userId,
        row: row,
        newVariant: newVariant,
        onSaved: (name) => created = name,
      ),
    );
    if (saved == false || !mounted) return;
    if (saved == true) toast(context, 'Đã lưu sản phẩm.');
    // Hàng mới nằm cuối danh mục: tìm theo tên để hiện ngay đủ các size.
    if (created.isNotEmpty && (row == null || newVariant)) {
      search.text = created;
      await load();
    } else {
      await load(pages);
    }
  }

  Future<void> prices(Map<String, Object?> row) async {
    final done = await showDialog<Object>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PriceDialog(
        client: client,
        productId: '${row['product_id']}',
        name: '${row['name']}',
      ),
    );
    if (!mounted || done == false) return;
    if (done is int) toast(context, 'Đã đổi giá $done size.');
    await load(pages);
  }

  @override
  Widget build(BuildContext context) => PageBody(
    key: ValueKey((loadedSearch, loadedInactive, pages.last)),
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
                onChanged: (_) {
                  timer?.cancel();
                  timer = Timer(const Duration(milliseconds: 350), load);
                },
                onSubmitted: (_) => load(),
              ),
            ),
            OutlinedButton(
              onPressed: busy ? null : load,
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
        InlineMessage(
          error,
          tone: Tone.danger,
          action: TextButton(
            onPressed: () => load(pages),
            child: const Text('Thử lại'),
          ),
        ),
        const SizedBox(height: Gap.md),
      ],
      if (rows.isEmpty && !busy && error.isEmpty)
        EmptyState(
          icon: Icons.checkroom_outlined,
          title: loadedSearch.isEmpty && pages.length == 1
              ? 'Chưa có sản phẩm'
              : 'Không có sản phẩm phù hợp',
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
                  onPrices: () => prices(rows[i]),
                ),
              ],
            ],
          ),
        ),
      const SizedBox(height: Gap.md),
      Wrap(
        spacing: Gap.sm,
        runSpacing: Gap.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (pages.length > 1)
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => load(pages.sublist(0, pages.length - 1)),
              child: const Text('Trang trước'),
            ),
          OutlinedButton(
            onPressed: more && !busy ? () => load([...pages, next]) : null,
            child: const Text('Trang tiếp'),
          ),
          if (pages.length > 1 || more) Text('Trang ${pages.length}'),
        ],
      ),
      const SizedBox(height: Gap.sm),
      const Text(
        'Thay đổi chỉ lưu khi có mạng.',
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
    required this.onPrices,
  });
  final Map<String, Object?> row;
  final VoidCallback onEdit, onAdd, onPrices;
  @override
  Widget build(BuildContext context) {
    final qty = intOf(row['quantity']);
    final low = intOf(row['low_stock_threshold']);
    final off = row['active'] == 0 || row['product_active'] == 0;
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
      trailing: MediaQuery.sizeOf(context).width < 1000
          ? PopupMenuButton<VoidCallback>(
              tooltip: 'Thao tác sản phẩm',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(value: onEdit, child: const Text('Sửa')),
                PopupMenuItem(
                  value: onPrices,
                  child: const Text('Đổi giá mọi size'),
                ),
                PopupMenuItem(value: onAdd, child: const Text('Thêm size/màu')),
              ],
            )
          : Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(onPressed: onEdit, child: const Text('Sửa')),
                TextButton(onPressed: onPrices, child: const Text('Đổi giá')),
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

/// Giờ lưu luôn sau các phiên bản đang có, kể cả khi đồng hồ máy này chậm.
String nextVersionTime(Iterable<Object?> versions) {
  var next = DateTime.now().millisecondsSinceEpoch;
  for (final version in versions) {
    final before = DateTime.tryParse('$version'.split('|').first);
    if (before != null && before.millisecondsSinceEpoch >= next) {
      next = before.millisecondsSinceEpoch + 1;
    }
  }
  return DateTime.fromMillisecondsSinceEpoch(
    next,
    isUtc: true,
  ).toIso8601String();
}

/// Tách "S, M, L" thành từng size; giữ nguyên size có dấu cách hoặc gạch chéo.
List<String> sizesOf(String text) => [
  for (final part in text.split(RegExp(r'[,;\n]')))
    if (part.trim().isNotEmpty) part.trim(),
];

/// Mã hàng của một size khi thêm nhiều size cùng lúc: mã gốc, gạch, size.
String sizeSku(String base, String size) {
  final suffix = foldVi(size)
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9]+'), '');
  return '${base.replaceFirst(RegExp(r'[-\s]+$'), '')}-$suffix';
}

/// Mã vạch nội bộ 13 số có số kiểm tra, đầu 2 dành cho cửa hàng tự dùng. Chỉ
/// gồm chữ số nên bộ gõ tiếng Việt không làm sai khi quét.
String internalBarcode() {
  final random = Random.secure();
  final digits = [2, for (var i = 0; i < 11; i++) random.nextInt(10)];
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    sum += digits[i] * (i.isEven ? 1 : 3);
  }
  return '${digits.join()}${(10 - sum % 10) % 10}';
}

class _CatalogEditor extends StatefulWidget {
  const _CatalogEditor({
    required this.client,
    required this.storeId,
    required this.deviceId,
    required this.userId,
    required this.onSaved,
    this.row,
    this.newVariant = false,
  });
  final OpsClient client;
  final String storeId, deviceId, userId;
  final ValueChanged<String> onSaved;
  final Map<String, Object?>? row;
  final bool newVariant;
  @override
  State<_CatalogEditor> createState() => _CatalogEditorState();
}

class _CatalogEditorState extends State<_CatalogEditor> {
  final fields = <String, TextEditingController>{};
  final pending = PendingSubmission(WebOperation.product);
  final requestId = const Uuid().v7();
  late final productId =
      widget.row?['product_id'] as String? ?? const Uuid().v7();
  late final creating = widget.row == null || widget.newVariant;
  late bool active = creating || widget.row?['active'] != 0;
  bool busy = false, makeBarcodes = true;
  String error = '';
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

  List<String> get sizes =>
      creating ? sizesOf(fields['size']!.text) : [fields['size']!.text.trim()];
  bool get many => sizes.length > 1;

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
      if (creating) 'reason': widget.newVariant ? 'Thêm size' : 'Hàng mới',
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
    if (widget.newVariant) fields['color']!.text = '${widget.row!['color']}';
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Dựng một giao dịch: một sản phẩm cùng các size, mỗi size một mức báo hết.
  Map<String, Object?> transaction() {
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
    final all = sizes;
    if (all.isEmpty) throw ArgumentError('Cần nhập Size.');
    if (all.length > maxNewSizes) {
      throw ArgumentError('Mỗi lần thêm tối đa $maxNewSizes size.');
    }
    final skus = <String>{};
    for (final size in all) {
      final sku = many ? sizeSku(input['sku']!, size) : input['sku']!;
      if (!skus.add(sku) || sku.endsWith('-') && many) {
        throw ArgumentError(
          'Size $size bị trùng hoặc không tạo được mã riêng. Thêm size này riêng.',
        );
      }
    }
    final row = widget.row;
    final stamp = nextVersionTime([
      row?['product_lww_key'],
      row?['lww_key'],
      row?['threshold_version'],
      row?['product_updated_at'],
      row?['updated_at'],
    ]);
    final key = '$stamp|${widget.deviceId}|$requestId';
    final variants = [
      for (var i = 0; i < all.length; i++)
        (
          id: creating ? const Uuid().v7() : '${row!['id']}',
          size: all[i],
          sku: skus.elementAt(i),
        ),
    ];
    return {
      'id': requestId,
      'reason': input['reason'],
      'base': {
        'products': row?['product_lww_key'],
        'product_variants': creating ? null : row!['lww_key'],
        'stock_threshold_rules': creating ? null : row!['threshold_version'],
      },
      'records': [
        {
          'table': 'products',
          'row': {
            'id': productId,
            for (final key in [
              'name',
              'category',
              'gender',
              'school_level',
              'school_year',
            ])
              key: input[key],
            'image_path': row?['image_path'],
            'active': active ? 1 : row?['product_active'] ?? 1,
            'updated_at': stamp,
            'version': intOf(row?['product_version']) + 1,
            'lww_key': key,
          },
        },
        for (final v in variants)
          {
            'table': 'product_variants',
            'row': {
              'id': v.id,
              'product_id': productId,
              'sku': v.sku,
              'size': v.size,
              for (final key in ['color', 'unit']) key: input[key],
              'barcode': many
                  ? (makeBarcodes ? internalBarcode() : null)
                  : input['barcode']!.isEmpty
                  ? null
                  : input['barcode'],
              'cost': numbers['cost'],
              'price': numbers['price'],
              'active': active ? 1 : 0,
              'updated_at': stamp,
              'version': creating ? 1 : intOf(row?['version']) + 1,
              'lww_key': key,
            },
          },
        for (final v in variants) threshold(v.id, numbers, stamp),
      ],
    };
  }

  Map<String, Object?> threshold(
    String variantId,
    Map<String, int> numbers,
    String stamp,
  ) {
    final id = const Uuid().v7();
    return {
      'table': 'stock_threshold_rules',
      'row': {
        'id': id,
        'store_id': widget.storeId,
        'device_id': widget.deviceId,
        'user_id': widget.userId,
        'variant_id': variantId,
        'threshold': numbers['low_stock_threshold'],
        'version_key': '$stamp|${widget.deviceId}|$id',
        'created_at': stamp,
      },
    };
  }

  Future<void> save() async {
    if (busy || pending.conflict) return;
    final Map<String, Object?> body;
    try {
      // Thử lại khi chưa có xác nhận luôn gửi đúng nội dung lần đầu.
      body = pending.pending ? const {} : transaction();
    } catch (e) {
      setState(() => error = friendlyError(e));
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await pending.post(widget.client, body);
      if (!mounted) return;
      widget.onSaved(fields['name']!.text.trim());
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = pending.message(e);
        });
      }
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
      enabled: !busy && !(key == 'barcode' && many),
      keyboardType: key == 'low_stock_threshold'
          ? TextInputType.number
          : TextInputType.text,
      onChanged: creating && (key == 'size' || key == 'sku') || key == 'barcode'
          ? (_) => setState(() {})
          : null,
      decoration: InputDecoration(
        labelText: labels[key],
        // Chỉ gợi ý khi còn trống để không thay mã đã in trên tem.
        suffixIcon: key == 'barcode' && !many && fields[key]!.text.isEmpty
            ? IconButton(
                tooltip: 'Tạo mã vạch',
                icon: const Icon(Icons.qr_code_2),
                onPressed: busy
                    ? null
                    : () =>
                          setState(() => fields[key]!.text = internalBarcode()),
              )
            : null,
        helperMaxLines: 2,
        helperText: switch (key) {
          'size' when creating => 'Nhiều size cách nhau bằng dấu phẩy: S, M, L',
          'sku' when widget.newVariant => 'Mã đang có: ${widget.row!['sku']}',
          'sku' when creating => 'Mã hàng riêng, in trên tem',
          'barcode' when many =>
            makeBarcodes
                ? 'Mỗi size có một mã riêng'
                : 'Thêm mã vạch cho từng size sau khi lưu',
          _ => null,
        },
      ),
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
    final sku = fields['sku']!.text.trim();
    return OpsDialog(
      title: widget.newVariant
          ? 'Thêm size/màu · ${widget.row!['name']}'
          : widget.row == null
          ? 'Thêm sản phẩm'
          : 'Sửa sản phẩm',
      busy: busy,
      error: error,
      unconfirmed: pending.pending,
      retry: pending.conflict ? null : save,
      retryLabel: 'Thử lưu lại',
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, pending.closed),
          child: const Text('Đóng'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(many ? 'Lưu ${sizes.length} size' : 'Lưu sản phẩm'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tên, loại đồ, cấp học và năm học dùng chung cho mọi size của sản phẩm ở mọi cửa hàng.',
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
          if (many && sku.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: InlineMessage(
                'Sẽ tạo ${sizes.length} size cùng giá: ${[for (final s in sizes) '$s (${sizeSku(sku, s)})'].join(', ')}.',
              ),
            ),
          if (many)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tự tạo mã vạch cho từng size'),
              subtitle: const Text('Để in tem ngay sau khi lưu'),
              value: makeBarcodes,
              onChanged: busy ? null : (v) => setState(() => makeBarcodes = v),
            ),
          _group('Giá và cảnh báo', const [
            ['price', 'cost'],
            ['low_stock_threshold'],
          ], wide),
          _group('Ghi chú thay đổi', const [
            ['reason'],
          ], wide),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              creating ? 'Bán ngay sau khi lưu' : 'Đang bán size này',
            ),
            value: active,
            onChanged: busy ? null : (v) => setState(() => active = v),
          ),
        ],
      ),
    );
  }
}
