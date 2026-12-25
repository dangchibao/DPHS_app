import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';
import 'web_slips.dart';

/// Đọc phần trăm 0–100 có tối đa hai số lẻ, nhận cả dấu phẩy.
double? parsePercentInput(String text) {
  final value = text.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,3}(\.\d{1,2})?$').hasMatch(value)) return null;
  final percent = double.parse(value);
  return percent > 100 ? null : percent;
}

String percentText(Object? value) {
  final n = value is num ? value : 0;
  return n == n.round() ? '${n.round()}' : '$n'.replaceAll('.', ',');
}

/// Địa chỉ, điện thoại, lời nhắn in trên phiếu và mức giảm tay của thu ngân.
class WebStorePage extends StatefulWidget {
  const WebStorePage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebStorePage> createState() => _WebStorePageState();
}

class _WebStorePageState extends State<WebStorePage> {
  late final client = OpsClient(widget.api);
  final address = TextEditingController(),
      phone = TextEditingController(),
      note = TextEditingController(),
      percent = TextEditingController();
  String error = '', name = '', requestId = const Uuid().v7();
  String? version;
  bool busy = true, loaded = false, saved = false, stale = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final c in [address, phone, note, percent]) {
      c.dispose();
    }
    super.dispose();
  }

  void changed(String _) => setState(() {
    requestId = const Uuid().v7();
    saved = false;
    // Nơi khác vừa sửa thì giữ dòng báo, vì nút "Tải lại" nằm ở đó.
    if (!stale) error = '';
  });

  void accept(Map<String, Object?> data) {
    if (data['cashier_discount_percent'] is! num) throw const FormatException();
    name = '${data['name'] ?? ''}';
    address.text = '${data['address'] ?? ''}';
    phone.text = '${data['phone'] ?? ''}';
    note.text = '${data['slip_note'] ?? ''}';
    percent.text = percentText(data['cashier_discount_percent']);
    version = data['lww_key'] as String?;
    requestId = const Uuid().v7();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = '';
      saved = false;
    });
    try {
      final data = await client.get('/web/store');
      if (!mounted) return;
      accept(data);
      loaded = true;
      stale = false;
    } catch (e) {
      if (mounted) error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy || !loaded || stale) return;
    final limit = parsePercentInput(percent.text);
    if (limit == null) {
      setState(
        () => error = 'Mức giảm của thu ngân từ 0 đến 100%, tối đa 2 số lẻ.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = '';
      saved = false;
    });
    try {
      final result = await client.post('/web/store', {
        'id': requestId,
        'address': address.text,
        'phone': phone.text,
        'slip_note': note.text,
        'cashier_discount_percent': limit,
        'base_lww': version,
      });
      if (!mounted) return;
      final key = result['lww_key'];
      if (key is! String || key == version) throw const FormatException();
      accept(result);
      saved = true;
    } catch (e) {
      if (mounted) {
        // Mã đã dùng: lần lưu trước đã ghi nhưng mất phản hồi, rồi nơi khác sửa.
        stale =
            e is CloudError &&
            const {'STALE_EDIT', 'IDEMPOTENCY_CONFLICT'}.contains(e.code);
        error = friendlyError(e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> preview() async {
    final bytes = await buildSlip(
      sampleSlip,
      SlipStore(address: address.text, phone: phone.text, note: note.text),
    );
    if (!mounted) return;
    await showSlipPdf(
      context,
      title: 'Phiếu mẫu',
      file: 'phieu-mau',
      bytes: bytes,
    );
  }

  Widget field(
    TextEditingController controller,
    String label,
    int max, {
    String? hint,
    int lines = 1,
    TextInputType? keyboard,
  }) => TextField(
    controller: controller,
    onChanged: changed,
    enabled: !busy,
    maxLength: max,
    minLines: lines,
    maxLines: lines,
    keyboardType: keyboard,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      alignLabelWithHint: lines > 1,
    ),
  );

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      PageHeader(
        title: 'Thông tin cửa hàng',
        subtitle:
            'In trên hóa đơn và các phiếu của ${name.isEmpty ? 'cửa hàng' : name}.',
      ),
      BusyBar(busy),
      if (error.isNotEmpty)
        InlineMessage(
          error,
          tone: Tone.danger,
          action: loaded && !stale
              ? null
              : TextButton(
                  onPressed: busy ? null : load,
                  child: Text(stale ? 'Tải lại' : 'Thử lại'),
                ),
        ),
      if (saved)
        const InlineMessage(
          'Đã lưu. Các phiếu in từ bây giờ dùng thông tin mới.',
          tone: Tone.success,
        ),
      if (loaded) ...[
        SectionCard(
          title: 'In trên phiếu',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field(address, 'Địa chỉ', 200),
              field(phone, 'Số điện thoại', 60, keyboard: TextInputType.phone),
              field(
                note,
                'Lời nhắn cuối phiếu',
                300,
                lines: 3,
                hint: 'Ví dụ: Đổi size trong 7 ngày, giữ phiếu khi đổi hàng.',
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : preview,
                icon: const Icon(Icons.print_outlined, size: 18),
                label: const Text('Xem phiếu mẫu'),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        SectionCard(
          title: 'Quyền giảm giá của thu ngân',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: percent,
                  onChanged: changed,
                  enabled: !busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Giảm tối đa trên tiền hàng',
                    suffixText: '%',
                  ),
                ),
              ),
              const SizedBox(height: Gap.sm),
              const Text(
                'Thu ngân tự giảm giá quá mức này thì đơn không bán được. Quản lý và chủ cửa hàng không bị giới hạn. Nhập 0 nếu thu ngân không được giảm giá.',
                style: TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: busy || stale ? null : save,
            child: const Text('Lưu thông tin'),
          ),
        ),
      ],
    ],
  );
}
