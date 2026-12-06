import 'package:intl/intl.dart';

/// Thời gian lưu dạng ISO; hiển thị theo giờ Việt Nam (UTC+7).
String formatDateTime(Object? value) {
  final parsed = DateTime.tryParse('${value ?? ''}');
  if (parsed == null) return '${value ?? ''}';
  return DateFormat('dd/MM/yyyy HH:mm')
      .format(parsed.toUtc().add(const Duration(hours: 7)));
}

/// Ngày dạng yyyy-MM-dd thành dd/MM/yyyy; giữ nguyên nếu không đọc được.
String formatDate(Object? value) {
  final parsed = DateTime.tryParse('${value ?? ''}');
  if (parsed == null) return '${value ?? ''}';
  return DateFormat('dd/MM/yyyy').format(parsed);
}
