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
import '../settings/bank_account_page.dart' show BankTransferDetails;
import 'web_ops_widgets.dart';

Future<BankAccount?> _readAccount(OpsClient client) async =>
    (await _readVersion(client)).$1;

/// Tài khoản kèm phiên bản, để máy khác vừa đổi thì không ghi đè.
Future<(BankAccount?, String?)> _readVersion(OpsClient client) async {
  final data = await client.get('/web/bank');
  if (data['configured'] == false) return (null, null);
  if (data['configured'] != true) throw const FormatException();
  final account = BankAccount.fromJson({
    ...data,
    'qr_png': data['qr_png'] ?? '',
  });
  account.validate();
  return (account, data['lww_key'] as String?);
}

/// Quầy được giữ khi đổi trang. Bỏ thông tin nhận tiền cũ khi ẩn quầy.
class WebTransferAccount extends StatefulWidget {
  const WebTransferAccount({super.key, required this.client});
  final OpsClient client;
  @override
  State<WebTransferAccount> createState() => _WebTransferAccountState();
}

class _WebTransferAccountState extends State<WebTransferAccount> {
  Future<BankAccount?>? request;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled) {
      request ??= _readAccount(widget.client);
    } else {
      request = null;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<BankAccount?>(
    future: request,
    builder: (context, result) {
      if (result.connectionState != ConnectionState.done) {
        return BusyBar(request != null);
      }
      if (result.hasError) {
        return InlineMessage(
          'Chưa tải được tài khoản nhận tiền. Kiểm tra lại trước khi khách chuyển khoản.',
          tone: Tone.warning,
          action: TextButton(
            onPressed: () {
              final next = _readAccount(widget.client);
              setState(() {
                request = next;
              });
            },
            child: const Text('Thử lại'),
          ),
        );
      }
      return BankTransferDetails(account: result.data);
    },
  );
}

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
  String error = '';
  bool busy = true, saved = false, loaded = false, stale = false;
  String? version;
  (String, String)? qrFor;

  (String, String) get destination => (bank.text.trim(), number.text.trim());
  bool get oldQr => qr != null && qrFor != null && qrFor != destination;

  void changed(String _) => setState(() {
    if (qr != null &&
        bank.text.trim().isNotEmpty &&
        number.text.trim().isNotEmpty) {
      qrFor ??= destination;
    }
    requestId = const Uuid().v7();
    saved = false;
    error = '';
  });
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
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final (account, current) = await _readVersion(client);
      if (!mounted) return;
      version = current;
      stale = false;
      bank.text = account?.bank ?? '';
      number.text = account?.number ?? '';
      holder.text = account?.holder ?? '';
      qr = account?.qr;
      qrFor = qr == null ? null : destination;
      loaded = true;
    } catch (_) {
      if (mounted) {
        error = 'Chưa tải được thông tin nhận tiền. Hãy thử lại trước khi sửa.';
      }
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
          qrFor = bank.text.trim().isEmpty || number.text.trim().isEmpty
              ? null
              : destination;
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
    if (busy || !loaded || oldQr) return;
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
      final result = await client.post('/web/bank', {
        'id': requestId,
        ...account.toJson(),
        'reason': reason.text.trim(),
        'base_lww': version,
      });
      if (!mounted) return;
      if (result['ok'] != true || result['id'] != requestId) {
        throw StateError(
          'Chưa xác nhận được việc lưu tài khoản. Kiểm tra lại trước khi nhận tiền.',
        );
      }
      requestId = const Uuid().v7();
      version = result['lww_key'] as String? ?? version;
      qrFor = qr == null ? null : destination;
      reason.clear();
      setState(() => saved = true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = friendlyError(e);
          stale = e is CloudError && e.code == 'STALE_EDIT';
        });
      }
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
      if (loaded) ...[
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
                onChanged: changed,
                enabled: !busy,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Ngân hàng'),
              ),
              TextField(
                controller: number,
                onChanged: changed,
                enabled: !busy,
                maxLength: 40,
                decoration: const InputDecoration(labelText: 'Số tài khoản'),
              ),
              TextField(
                controller: holder,
                onChanged: changed,
                enabled: !busy,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Chủ tài khoản'),
              ),
              if (oldQr)
                const InlineMessage(
                  'Ngân hàng hoặc số tài khoản đã đổi. Chọn ảnh QR mới hoặc bỏ ảnh cũ trước khi lưu.',
                  tone: Tone.warning,
                )
              else if (qr != null)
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
                      onPressed: busy
                          ? null
                          : () {
                              qr = null;
                              qrFor = null;
                              changed('');
                            },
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
                onChanged: changed,
                enabled: !busy,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Lý do thay đổi (bắt buộc, ghi vào nhật ký)',
                ),
              ),
              const SizedBox(height: Gap.sm),
              FilledButton(
                onPressed: busy || oldQr ? null : save,
                child: const Text('Lưu tài khoản'),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}
