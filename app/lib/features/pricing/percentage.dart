/// Đổi phần trăm sang đơn vị 0,01% mà không qua số thực.
int percentBasisPoints(String input) {
  final text = input.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,3}(\.\d{1,2})?$').hasMatch(text)) {
    throw ArgumentError('Phần trăm có tối đa 2 số lẻ.');
  }
  final parts = text.split('.');
  final value =
      int.parse(parts[0]) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
  if (value < 1 || value > 10000) {
    throw ArgumentError('Giảm từ 0,01% đến 100%.');
  }
  return value;
}
