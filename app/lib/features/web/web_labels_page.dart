import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import '../catalog/barcode_labels.dart' show barcodeLabelsPdf;
import 'web_ops_widgets.dart';

/// In tem mã vạch (PDF) cho một mặt hàng: chọn hàng, khổ tem, số bản.
class WebLabelsPage extends StatefulWidget {
  const WebLabelsPage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebLabelsPage> createState() => _WebLabelsPageState();
}

class _WebLabelsPageState extends State<WebLabelsPage> {
  late final client = OpsClient(widget.api);
  final width = TextEditingController(text: '50'),
      height = TextEditingController(text: '30'),
      copies = TextEditingController(text: '1');
  Map<String, Object?>? selected;
  Uint8List? bytes;
  String error = '';
  bool busy = false;

  @override
  void dispose() {
    width.dispose();
    height.dispose();
    copies.dispose();
    super.dispose();
  }

  Future<void> generate() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final item = selected;
      if (item == null) throw ArgumentError('Chọn mặt hàng cần in tem.');
      final w = double.tryParse(width.text.replaceAll(',', '.')),
          h = double.tryParse(height.text.replaceAll(',', '.')),
          n = int.tryParse(copies.text);
      if (w == null || h == null || n == null) {
        throw ArgumentError('Nhập khổ tem và số bản hợp lệ.');
      }
      final result = await barcodeLabelsPdf(
        item,
        widthMm: w,
        heightMm: h,
        copies: n,
      );
      if (mounted) setState(() => bytes = result);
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
    final item = selected;
    // Bản xem trước và lệnh in phải dùng đúng PDF lúc người bán bấm nút.
    final preview = bytes;
    final noBarcode = item != null && '${item['barcode'] ?? ''}'.trim().isEmpty;
    return PageBody(
      children: [
        const PageHeader(
          title: 'In tem mã vạch',
          subtitle: 'Chọn mặt hàng, khổ tem rồi xem trước. In bằng máy in tem hoặc lưu PDF.',
        ),
        SectionCard(
          title: 'Mặt hàng',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item == null)
                ProductPicker(
                  client: client,
                  path: '/web/stock',
                  hint: 'Tìm tên, mã hàng hoặc quét mã vạch',
                  maxHeight: 240,
                  onPick: (p) => setState(() {
                    selected = p;
                    bytes = null;
                    error = '';
                  }),
                )
              else
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${item['name']}'),
                  subtitle: Text(
                    'Size ${item['size']} · ${item['color']} · ${vnd(intOf(item['price']))} · ${noBarcode ? 'Chưa có mã vạch' : item['barcode']}',
                  ),
                  trailing: TextButton(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            selected = null;
                            bytes = null;
                            error = '';
                          }),
                    child: const Text('Đổi mặt hàng'),
                  ),
                ),
              if (noBarcode)
                const InlineMessage(
                  'Mặt hàng này chưa có mã vạch. Nhập mã vạch ở trang Sản phẩm rồi quay lại in tem.',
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
              for (final e in [
                (width, 'Rộng (mm)'),
                (height, 'Cao (mm)'),
                (copies, 'Số bản'),
              ])
                SizedBox(
                  width: 130,
                  child: TextField(
                    controller: e.$1,
                    enabled: !busy,
                    onChanged: (_) => setState(() {
                      bytes = null;
                      error = '';
                    }),
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: e.$1 != copies,
                    ),
                    decoration: InputDecoration(labelText: e.$2),
                  ),
                ),
              FilledButton.icon(
                onPressed: busy || item == null || noBarcode ? null : generate,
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
        else
          SizedBox(
            height: 420,
            child: PdfPreview(
              build: (_) => preview,
              allowPrinting: false,
              allowSharing: false,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
            ),
          ),
      ],
    );
  }
}
