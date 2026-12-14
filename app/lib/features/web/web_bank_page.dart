import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/friendly_error.dart';
import '../../core/media/image_encoder.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import '../settings/bank_account.dart';
import 'web_ops_widgets.dart';

/// Tài khoản và ảnh QR chuyển khoản của cửa hàng, hiện ở màn Bán hàng khi khách chuyển khoản.
class WebBankPage extends StatefulWidget {
  const WebBankPage({super.key, required this.api});
  final CloudApi api;
  @override
  State<WebBankPage> createState() => _WebBankPageState();
}

class _WebBankPageState extends State<WebBankPage> {
  late final client = OpsClient(widget.api);
  final bank = TextEditingController(),
      number = TextEditingController(),
      holder = TextEditingController(),
      reason = TextEditingController();
  Uint8List? qr;
  String error = '', updatedAt = '';
  bool busy = true, saved = false;
  String requestId = const Uuid().v7();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    for (final c in [bank, number, holder, reason]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    try {
      final data = await client.get('/web/bank');
      if (data['configured'] == true && mounted) {
        bank.text = '${data['bank_name']}';
        number.text = '${data['account_number']}';
        holder.text = '${data['account_holder']}';
        final png = '${data['qr_png'] ?? ''}';
        updatedAt = '${data['updated_at'] ?? ''}';
        setState(() => qr = png.isEmpty ? null : base64Decode(png));
      }
    } catch (e) {
      error = friendlyError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pick() async {
    setState(() {
      busy = true;
      error = '';
      saved = false;
    });
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg'],
      );
      if (file == null) return;
      final data = BytesBuilder(copy: false);
      await for (final part in file.readAsByteStream()) {
        if (data.length + part.length > 8 * 1024 * 1024) {
          throw ArgumentError('Chọn ảnh tối đa 8MB.');
        }
        data.add(part);
      }
      final result = await prepareImage(data.takeBytes(), qr: true);
      if (mounted) {
        setState(() {
          qr = result;
          requestId = const Uuid().v7();
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    final account = BankAccount(
      bank: bank.text,
      number: number.text,
      holder: holder.text,
      qr: qr,
    );
    try {
      account.validate();
      if (reason.text.trim().isEmpty) {
        throw ArgumentError('Nhập lý do thay đổi.');
      }
    } catch (e) {
      setState(() => error = friendlyError(e));
      return;
    }
    setState(() {
      busy = true;
      error = '';
      saved = false;
    });
    try {
      await client.post('/web/bank', {
        'id': requestId,
        ...account.toJson(),
        'reason': reason.text.trim(),
      });
      requestId = const Uuid().v7();
      reason.clear();
      if (mounted) setState(() => saved = true);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      const PageHeader(
        title: 'Tài khoản & QR chuyển khoản',
        subtitle: 'Hiện cho thu ngân khi khách chọn Chuyển khoản. Ảnh QR tĩnh không tự điền số tiền và không xác nhận đã nhận tiền; kiểm tra giao dịch ngân hàng trước khi ghi thanh toán.',
      ),
      BusyBar(busy),
      if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
      if (saved)
        const InlineMessage(
          'Đã lưu. Màn Bán hàng sẽ hiện tài khoản này khi chọn Chuyển khoản.',
          tone: Tone.success,
        ),
      SectionCard(
        title: 'Thông tin nhận tiền',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: bank,
              enabled: !busy,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Ngân hàng'),
            ),
            TextField(
              controller: number,
              enabled: !busy,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'Số tài khoản'),
            ),
            TextField(
              controller: holder,
              enabled: !busy,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Chủ tài khoản'),
            ),
            if (qr != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Image.memory(
                  qr!,
                  height: 240,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      const Text('Không đọc được ảnh QR. Chọn ảnh khác.'),
                ),
              ),
            Wrap(
              spacing: 12,
              children: [
                OutlinedButton.icon(
                  onPressed: busy ? null : pick,
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Chọn ảnh QR (PNG/JPEG)'),
                ),
                if (qr != null)
                  TextButton(
                    onPressed: busy ? null : () => setState(() => qr = null),
                    child: const Text('Bỏ ảnh QR'),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: Gap.md),
      SectionCard(
        title: 'Lưu thay đổi',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: reason,
              enabled: !busy,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Lý do thay đổi (bắt buộc, ghi vào nhật ký)',
              ),
            ),
            const SizedBox(height: Gap.sm),
            FilledButton(
              onPressed: busy ? null : save,
              child: const Text('Lưu tài khoản'),
            ),
          ],
        ),
      ),
    ],
  );
}
