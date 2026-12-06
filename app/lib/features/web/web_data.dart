import 'package:flutter/foundation.dart';

import '../../core/friendly_error.dart';
import '../../core/sync/cloud_api.dart';
import '../reports/cloud_reports.dart';
import '../reports/report_service.dart';

enum RangePreset { today, week, month }

extension RangePresetLabel on RangePreset {
  String get label => switch (this) {
    RangePreset.today => 'Hôm nay',
    RangePreset.week => '7 ngày qua',
    RangePreset.month => 'Tháng này',
  };
}

/// Giữ một bản báo cáo dùng chung cho Tổng quan, Kho hàng, Công nợ, May riêng
/// để chuyển trang không phải tải lại và mọi trang cùng một cửa hàng/khoảng ngày.
class WebDataHub extends ChangeNotifier {
  WebDataHub(this.api, {this.homeStore, DateTime Function()? clock})
    : clock = clock ?? DateTime.now,
      client = CloudReports(api);

  final CloudApi api;
  final CloudReports client;
  final String? homeStore;
  final DateTime Function() clock;

  List<Map<String, Object?>> stores = [];
  bool canAll = false, loading = false, _disposed = false;
  String? store, error;
  RangePreset preset = RangePreset.month;
  ReportData? data;
  DateTime? loadedAt;
  int _ticket = 0;

  String get today => clock()
      .toUtc()
      .add(const Duration(hours: 7))
      .toIso8601String()
      .substring(0, 10);

  ReportRange get range {
    final end = DateTime.parse('${today}T00:00:00Z');
    final start = switch (preset) {
      RangePreset.today => end,
      RangePreset.week => end.subtract(const Duration(days: 6)),
      RangePreset.month => DateTime.utc(end.year, end.month, 1),
    };
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    return ReportRange(day(start), day(end));
  }

  Future<void> load({RangePreset? usePreset, String? useStore}) async {
    if (_disposed) return;
    if (usePreset != null) preset = usePreset;
    if (useStore != null) store = useStore;
    final ticket = ++_ticket;
    loading = true;
    error = null;
    notifyListeners();
    try {
      if (stores.isEmpty) {
        final options = await client.options();
        stores = [
          for (final row in options['stores'] as List)
            Map<String, Object?>.from(row as Map),
        ];
        canAll = options['can_all_stores'] == true;
      }
      if (store == null ||
          (store != 'all' && !stores.any((s) => s['id'] == store))) {
        store = stores.any((s) => s['id'] == homeStore)
            ? homeStore
            : stores.firstOrNull?['id'] as String?;
      }
      if (store == null) throw StateError('Chưa có cửa hàng để xem số liệu.');
      final value = await client.read(
        range,
        store!,
        isCancelled: () => _disposed || ticket != _ticket,
      );
      if (_disposed || ticket != _ticket) return;
      data = value;
      loadedAt = clock();
    } catch (e) {
      if (_disposed || ticket != _ticket) return;
      data = null;
      error = friendlyError(e);
    } finally {
      if (!_disposed && ticket == _ticket) {
        loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
