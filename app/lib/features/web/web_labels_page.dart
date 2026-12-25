import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import '../catalog/barcode_labels.dart' show barcodeSheetPdf;
import 'web_ops_widgets.dart';

class _Label {
  _Label(this.row);
  final Map<String, Object?> row;
  int copies = 1;
  String get barcode => '${row['barcode'] ?? ''}'.trim();
  int get stock => intOf(row['device_quantity']);
}

/// In tem mã vạch (PDF): chọn một hoặc nhiều size, số bản từng size, khổ tem.
class WebLabelsPage extends StatefulWidget {
  const WebLabelsPage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebLabelsPage> createState() => _WebLabelsPageState();
}

class _WebLabelsPageState extends State<WebLabelsPage> {
  static const maxLabels = 500;
  late final client = OpsClient(widget.api);
  final width = TextEditingController(text: '50'),
      height = TextEditingController(text: '30');
  final labels = <_Label>[];
  Uint8List? bytes;

  /// Thư viện tính độ nét theo khổ A4 nên tem nhỏ bị mờ: vẽ mỗi tem rộng 600 điểm ảnh.
  double dpi = 300;
  String error = '';
  bool busy = false;
  int get total => labels.fold(0, (n, l) => n + l.copies);

  @override
  void dispose() {
    width.dispose();
    height.dispose();
    super.dispose();
  }

  /// Tem đầu của từng size trong PDF. Các bản giống nhau nên không dựng lại cả trăm tem.
  List<int> get samplePages {
    var at = 0;
    return [for (final l in labels) (at += l.copies) - l.copies];
  }

  /// Đổi mặt hàng, số bản hoặc khổ tem thì bản xem trước cũ không còn đúng.
  void change(void Function() apply) => setState(() {
    apply();
    bytes = null;
    error = '';
  });

  void pick(Map<String, Object?> row) {
    if (busy || labels.any((l) => l.row['id'] == row['id'])) return;
    change(() => labels.add(_Label(row)));
  }

  Future<void> generate() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      if (labels.isEmpty) throw ArgumentError('Chọn mặt hàng cần in tem.');
      final w = double.tryParse(width.text.replaceAll(',', '.')),
          h = double.tryParse(height.text.replaceAll(',', '.'));
      if (w == null || h == null) throw ArgumentError('Nhập khổ tem hợp lệ.');
      final result = await barcodeSheetPdf(
        [for (final l in labels) (l.row, l.copies)],
        widthMm: w,
        heightMm: h,
      );
      if (mounted) {
        setState(() {
          bytes = result;
          dpi = 600 * 25.4 / w;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          bytes = null;
          error = friendlyError(e);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Bản xem trước và lệnh in phải dùng đúng PDF lúc người bán bấm nút.
    final preview = bytes;
    final noBarcode = labels.any((l) => l.barcode.isEmpty);
    final tooMany = total > maxLabels;
    return PageBody(
      children: [
        const PageHeader(
          title: 'In tem mã vạch',
          subtitle: 'Chọn một hoặc nhiều size, số bản và khổ tem rồi xem trước. In bằng máy in tem hoặc lưu PDF.',
        ),
        SectionCard(
          title: 'Mặt hàng',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProductPicker(
                client: client,
                path: '/web/stock',
                hint: 'Tìm tên, mã hàng hoặc quét mã vạch',
                maxHeight: 240,
                inCart: {for (final l in labels) '${l.row['id']}': 1},
                onPick: pick,
              ),
              if (labels.isNotEmpty) ...[
                const Divider(),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Đã chọn ${labels.length} size · $total tem',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextButton(
                      onPressed: busy || labels.every((l) => l.stock <= 0)
                          ? null
                          : () => change(() {
                              for (final l in labels) {
                                if (l.stock > 0) l.copies = l.stock;
                              }
                            }),
                      child: const Text('Số bản theo tồn quầy'),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => change(labels.clear),
                      child: const Text('Bỏ hết'),
                    ),
                  ],
                ),
                for (final l in labels)
                  OperationRow(
                    key: ObjectKey(l),
                    title: Text(
                      '${l.row['name']} · ${l.row['size']}/${l.row['color']}',
                    ),
                    subtitle: Text(
                      '${vnd(intOf(l.row['price']))} · ${l.barcode.isEmpty ? 'Chưa có mã vạch' : l.barcode}',
                      style: l.barcode.isEmpty
                          ? const TextStyle(color: AppColors.danger)
                          : null,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        QuantityStepper(
                          name:
                              '${l.row['name']} · ${l.row['size']}/${l.row['color']}',
                          value: l.copies,
                          max: maxLabels,
                          onChanged: (v) {
                            if (!busy) change(() => l.copies = v);
                          },
                        ),
                        IconButton(
                          tooltip: 'Bỏ dòng',
                          onPressed: busy
                              ? null
                              : () => change(() => labels.remove(l)),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
              ],
              if (noBarcode)
                const InlineMessage(
                  'Có mặt hàng chưa có mã vạch. Bấm Tạo mã vạch khi sửa hàng ở trang Sản phẩm, hoặc bỏ dòng đó.',
                  tone: Tone.warning,
                ),
              if (tooMany)
                const InlineMessage(
                  'Mỗi lần in tối đa $maxLabels tem. Giảm số bản hoặc in thành nhiều lần.',
                  tone: Tone.warning,
                ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        SectionCard(
          title: 'Khổ tem',
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final e in [(width, 'Rộng (mm)'), (height, 'Cao (mm)')])
                SizedBox(
                  width: 130,
                  child: TextField(
                    controller: e.$1,
                    enabled: !busy,
                    onChanged: (_) => change(() {}),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(labelText: e.$2),
                  ),
                ),
              FilledButton.icon(
                onPressed: busy || labels.isEmpty || noBarcode || tooMany
                    ? null
                    : generate,
                icon: const Icon(Icons.preview_outlined),
                label: Text(busy ? 'Đang tạo…' : 'Xem trước'),
              ),
              if (preview != null) ...[
                OutlinedButton.icon(
                  onPressed: () => Printing.layoutPdf(
                    name: 'tem-ma-vach',
                    onLayout: (_) async => preview,
                  ),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('In'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Printing.sharePdf(
                    bytes: preview,
                    filename: 'tem-ma-vach.pdf',
                  ),
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Lưu PDF'),
                ),
              ],
            ],
          ),
        ),
        if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
        const SizedBox(height: Gap.md),
        if (preview == null)
          const EmptyState(
            icon: Icons.qr_code_2_outlined,
            title: 'Chưa có bản xem trước',
            message: 'Chọn mặt hàng và khổ tem phù hợp rồi bấm Xem trước.',
          )
        else ...[
          if (total > labels.length)
            InlineMessage(
              'Bản xem trước hiện một tem cho mỗi size. Khi in hoặc lưu PDF có đủ $total tem.',
            ),
          SizedBox(
            height: 420,
            child: PdfPreview(
              build: (_) => preview,
              pages: samplePages,
              dpi: dpi,
              // Tem nhỏ, phóng hết chiều ngang thì mỗi lần chỉ thấy một tem.
              maxPageWidth: 300,
              allowPrinting: false,
              allowSharing: false,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
            ),
          ),
        ],
      ],
    );
  }
}
