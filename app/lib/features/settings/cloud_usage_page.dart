import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/sync/cloud_api.dart';
import '../../core/friendly_error.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';

class CloudUsagePage extends StatefulWidget {
  const CloudUsagePage({super.key, required this.api, this.compact = false});
  final CloudApi api;
  final bool compact;
  @override
  State<CloudUsagePage> createState() => _CloudUsagePageState();
}

class _CloudUsagePageState extends State<CloudUsagePage> {
  Map<String, Object?>? data;
  String? error;
  bool busy = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    load();
    if (widget.compact) {
      timer = Timer.periodic(const Duration(minutes: 5), (_) => load());
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final result = await widget.api.send('/usage');
      if (mounted) {
        setState(() {
          data = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static String number(Object? value) {
    if (value == null) return 'Chưa có số đo';
    return value.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = data,
        meters = [
          for (final row in (value?['meters'] as List? ?? []))
            Map<String, Object?>.from(row as Map),
        ];
    final warning = meters
        .where((m) => ['warning', 'limit'].contains(m['level']))
        .toList();
    if (widget.compact) {
      if (error != null || value == null) return const SizedBox.shrink();
      if (warning.isEmpty &&
          value['state'] == 'analytics' &&
          meters.every((m) => m['used'] != null)) {
        return const SizedBox.shrink();
      }
      return Card(
        color: const Color(0xfffff4df),
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber),
          title: Text(
            warning.isEmpty
                ? 'Chưa có số đo hạn mức máy chủ đầy đủ'
                : warning
                      .map((m) => '${m['label']}: ${m['percent']}%')
                      .join(' · '),
          ),
          subtitle: Text(
            'Ngày UTC ${value['day_utc']} · Reset 07:00 Việt Nam. Máy bán hàng vẫn bán bình thường khi máy chủ bị giới hạn.',
          ),
          trailing: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Giới hạn sử dụng')),
                  body: CloudUsagePage(api: widget.api),
                ),
              ),
            ),
            child: const Text('Chi tiết'),
          ),
        ),
      );
    }
    return PageBody(
      children: [
        PageHeader(
          title: 'Giới hạn sử dụng',
          subtitle: 'Theo dõi mức dùng dịch vụ máy chủ trong ngày (gói miễn phí). Chỉ chủ xem. Hệ thống không tự nâng gói hay bật thanh toán.',
          actions: [
            FilledButton.icon(
              onPressed: busy ? null : load,
              icon: const Icon(Icons.refresh),
              label: const Text('Cập nhật số đo'),
            ),
          ],
        ),
        BusyBar(busy),
        if (error != null) ...[
          InlineMessage(error!, tone: Tone.danger),
          const SizedBox(height: Gap.md),
        ],
        if (value != null) ...[
          if (value['state'] != 'analytics') ...[
            const InlineMessage(
              'Chưa đo được đầy đủ: cần cấu hình token đọc số liệu ở máy chủ hoặc kiểm tra trên Cloudflare Dashboard. Phần chưa đo không có nghĩa là đã dùng 0.',
              tone: Tone.warning,
            ),
            const SizedBox(height: Gap.md),
          ],
          for (final meter in meters)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.md),
              child: SectionCard(
                title: meter['label'] as String,
                trailing: meter['level'] == 'limit'
                    ? const StatusPill('Đã chạm giới hạn', tone: Tone.danger)
                    : meter['level'] == 'warning'
                    ? const StatusPill('Gần giới hạn', tone: Tone.warning)
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${number(meter['used'])} / ${number(meter['limit'])}${meter['percent'] == null ? '' : ' · ${meter['percent']}%'}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (meter['percent'] != null) ...[
                      const SizedBox(height: Gap.sm),
                      LinearProgressIndicator(
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                        value: ((meter['percent'] as num) / 100).clamp(
                          0.0,
                          1.0,
                        ),
                        color: meter['level'] == 'limit'
                            ? AppColors.danger
                            : meter['level'] == 'warning'
                            ? AppColors.warning
                            : AppColors.primary,
                        backgroundColor: AppColors.border,
                      ),
                    ],
                    if (meter['level'] == 'warning' ||
                        meter['level'] == 'limit') ...[
                      const SizedBox(height: Gap.sm),
                      const Text(
                        'Gần hoặc vượt mức cho phép. Kiểm tra trên Cloudflare, hạn chế tải ảnh và báo cáo lớn; dữ liệu trên máy vẫn được giữ.',
                        style: TextStyle(color: AppColors.muted, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          Text(
            'Ngày (giờ UTC): ${value['day_utc']} · Đọc lúc: ${value['generated_at']}. Hạn mức ngày được đặt lại lúc 07:00 giờ Việt Nam; số đo được lưu tạm tối thiểu 60 giây.',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: Gap.md),
          SectionCard(
            padding: EdgeInsets.zero,
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              title: const Text(
                'Thông tin kỹ thuật',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CPU tối đa theo cấu hình: ${value['cpu_limit_ms']} ms/request. Chưa đo CPU từng request trong màn này.',
                ),
                const SizedBox(height: Gap.sm),
                Text(
                  'Dung lượng toàn account D1 theo cấu hình: ${number(value['account_storage_limit_bytes'])} byte. Cần kiểm tra các database/bucket khác.',
                ),
                const SizedBox(height: Gap.sm),
                Text(value['note'] as String),
                const SizedBox(height: Gap.sm),
                const Text(
                  'Ước tính mô phỏng: 900 hóa đơn/ngày, 3 cửa hàng, 10 máy, 4 dòng/hóa đơn ≈ 96,5 nghìn lượt ghi. Chưa gồm mọi nghiệp vụ, ảnh và gửi lại; không coi đây là mức tải an toàn của gói miễn phí.',
                ),
                const SizedBox(height: Gap.sm),
                const Text(
                  'Khi chạm giới hạn: ứng dụng Windows/Android vẫn lưu giao dịch và hàng chờ, không xóa dữ liệu. Web cần mạng. Cách nâng gói thủ công: docs/operations/cloud-usage.md.',
                ),
                for (final url in value['sources'] as List)
                  SelectableText(url as String),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
