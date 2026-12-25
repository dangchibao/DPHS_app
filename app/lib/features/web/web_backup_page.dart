import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/export/report_export.dart' show safeReportFilename;
import '../../core/export/xlsx_export.dart';
import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';

const _labels = {
  'name': 'Tên',
  'phone': 'Điện thoại',
  'kind': 'Loại',
  'debt': 'Công nợ',
  'category': 'Nhóm hàng',
  'school_year': 'Năm học',
  'sku': 'Mã hàng',
  'barcode': 'Mã vạch',
  'size': 'Size',
  'color': 'Màu',
  'unit': 'Đơn vị',
  'cost': 'Giá vốn',
  'price': 'Giá bán',
  'active': 'Đang bán',
  'quantity': 'Số lượng',
  'code': 'Mã phiếu',
  'type': 'Loại phiếu',
  'issued_at': 'Ngày lập',
  'customer': 'Khách hàng',
  'subtotal': 'Tiền hàng',
  'discount': 'Giảm giá',
  'total': 'Tổng cộng',
  'paid': 'Đã thu',
  'cancelled': 'Đã hủy',
  'unit_price': 'Đơn giá',
  'created_at': 'Thời gian',
  'reason': 'Lý do',
  'display_name': 'Người làm',
};

/// Cột Loại trong tệp Excel ghi tên gọi thay cho mã lưu trong dữ liệu.
const _kinds = {
  ...stockMovementNames,
  'parent': 'Phụ huynh',
  'school': 'Trường học',
  'dealer': 'Đại lý',
  'exchange': 'Đổi hàng',
  'tailoring': 'May riêng',
};

const _moneyKeys = {
  'debt',
  'cost',
  'price',
  'subtotal',
  'discount',
  'total',
  'paid',
  'unit_price',
};

/// Sao lưu trên Web: xem tình trạng dữ liệu và tải bản xuất Excel để giữ riêng.
/// Khôi phục không làm trên trình duyệt (xem hướng dẫn trong trang).
class WebBackupPage extends StatefulWidget {
  const WebBackupPage({super.key, required this.api, this.saveFile});
  final Future<void> Function(String name, Uint8List bytes)? saveFile;
  final CloudApi api;
  @override
  State<WebBackupPage> createState() => _WebBackupPageState();
}

class _WebBackupPageState extends State<WebBackupPage> {
  late final client = OpsClient(widget.api);
  Map<String, Object?> health = {};
  bool busy = false;
  String error = '', downloading = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy || downloading.isNotEmpty) return;
    setState(() {
      health = {};
      busy = true;
      error = '';
    });
    try {
      final data = await client.get('/web/backup');
      final counts = data['counts'];
      if (counts is! Map ||
          data['datasets'] is! List ||
          [
            'documents',
            'customers',
            'payments',
            'stock',
            'audit',
            'devices',
          ].any((k) => counts[k] is! int)) {
        throw const FormatException();
      }
      if (mounted) setState(() => health = data);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> download(String key, String title) async {
    if (busy || downloading.isNotEmpty || health.isEmpty) return;
    setState(() {
      downloading = key;
      error = '';
    });
    try {
      final data = await client.post('/web/backup', {
        'id': const Uuid().v7(),
        'dataset': key,
      });
      if (!mounted) return;
      if (data['dataset'] != key ||
          data['rows'] is! List ||
          data['truncated'] is! bool) {
        throw const FormatException();
      }
      final rows = rowsOf(data);
      if (rows.isEmpty) {
        if (mounted) toast(context, 'Bộ dữ liệu này chưa có dòng nào.');
        return;
      }
      final keys = rows.first.keys.toList();
      final bytes = buildXlsx(
        [for (final k in keys) _labels[k] ?? k],
        [
          for (final r in rows)
            [
              for (final k in keys)
                r[k] is num && k == 'cancelled'
                    ? (r[k] == 1 ? 'Có' : '')
                    : k == 'kind'
                    ? _kinds[r[k]] ?? r[k]
                    : r[k],
            ],
        ],
        sheetName: title.length > 30 ? title.substring(0, 30) : title,
        moneyColumns: {
          for (var i = 0; i < keys.length; i++)
            if (_moneyKeys.contains(keys[i])) i,
        },
      );
      final day = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 7))
          .toIso8601String()
          .substring(0, 10);
      final suffix = data['truncated'] == true ? ' - chưa đủ' : '';
      final filename = '${safeReportFilename('$title $day$suffix')}.xlsx';
      if (widget.saveFile != null) {
        await widget.saveFile!(filename, bytes);
      } else {
        await FilePicker.saveFile(
          fileName: filename,
          bytes: bytes,
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          dialogTitle: 'Lưu bản xuất dữ liệu',
        );
      }
      if (mounted) {
        toast(
          context,
          data['truncated'] == true
              ? 'Bản xuất chỉ có ${rows.length} dòng đầu. Vẫn còn dữ liệu chưa xuất.'
              : 'Đã gửi ${rows.length} dòng tới trình duyệt.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => downloading = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = Map<String, Object?>.from(
      (health['counts'] as Map?) ?? const {},
    );
    final sets = rowsOf(health, 'datasets');
    return PageBody(
      children: [
        const PageHeader(
          title: 'Sao lưu & dữ liệu',
          subtitle: 'Xem tình trạng dữ liệu và tải bản xuất Excel để giữ riêng. Mỗi lần tải đều được ghi vào nhật ký.',
        ),
        BusyBar(busy),
        if (error.isNotEmpty) InlineMessage(error, tone: Tone.danger),
        SectionCard(
          title: 'Tình trạng dữ liệu',
          trailing: IconButton(
            tooltip: 'Tải lại',
            onPressed: busy || downloading.isNotEmpty ? null : load,
            icon: const Icon(Icons.refresh),
          ),
          child: health.isEmpty
              ? Text(
                  busy
                      ? 'Đang tải tình trạng dữ liệu…'
                      : 'Chưa tải được số liệu. Bấm Tải lại để kiểm tra.',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KeyValue(
                      'Hóa đơn và phiếu',
                      '${intOf(counts['documents'])}',
                    ),
                    KeyValue('Khách hàng', '${intOf(counts['customers'])}'),
                    KeyValue('Phiếu thu/chi', '${intOf(counts['payments'])}'),
                    KeyValue('Dòng sổ kho', '${intOf(counts['stock'])}'),
                    KeyValue('Dòng nhật ký', '${intOf(counts['audit'])}'),
                    KeyValue(
                      'Máy bán hàng đã duyệt',
                      '${intOf(counts['devices'])}',
                    ),
                    KeyValue(
                      'Thay đổi gần nhất',
                      health['last_change'] == null
                          ? 'Chưa có'
                          : dayText(health['last_change']),
                    ),
                    KeyValue(
                      'Phiên bản dữ liệu',
                      '${health['schema_version'] ?? '—'}',
                    ),
                  ],
                ),
        ),
        const SizedBox(height: Gap.md),
        if (health.isNotEmpty)
          SectionCard(
            title: 'Tải bản xuất (Excel)',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bản xuất chỉ để xem và lưu trữ, không dùng để nhập ngược vào hệ thống. Hãy giữ file ở nơi an toàn vì có thông tin khách hàng và công nợ.',
                ),
                const SizedBox(height: Gap.sm),
                for (final d in sets)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${d['title']}'),
                    trailing: OutlinedButton.icon(
                      onPressed: downloading.isNotEmpty
                          ? null
                          : () => download('${d['key']}', '${d['title']}'),
                      icon: downloading == '${d['key']}'
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_outlined),
                      label: const Text('Tải Excel'),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: Gap.md),
        const SectionCard(
          title: 'Sao lưu tự động và khôi phục',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Nếu đã cấu hình lịch sao lưu, máy Windows của chủ cần bật, đăng nhập và có mạng để tải bản sao mã hóa về máy. Kiểm tra lần chạy gần nhất, dung lượng còn trống và bản sao độc lập ngoài máy. Trang này chỉ hiển thị số liệu hiện tại, không xác nhận đã sao lưu thành công.',
              ),
              SizedBox(height: Gap.sm),
              Text(
                'Khi cần khôi phục, chủ cửa hàng làm trên một cơ sở dữ liệu mới, tách khỏi dữ liệu đang chạy, kiểm tra số liệu rồi mới chuyển sang dùng. Không khôi phục đè lên dữ liệu đang bán hàng. Xem hướng dẫn "cloud-restore" trong tài liệu vận hành.',
              ),
            ],
          ),
        ),
      ],
    );
  }
}
