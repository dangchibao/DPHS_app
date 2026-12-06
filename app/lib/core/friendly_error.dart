/// Chuyển lỗi kỹ thuật thành câu ngắn cho người dùng, bỏ tiền tố Dart.
String friendlyError(Object error) {
  if (error is FormatException) {
    return 'Giá trị nhập không hợp lệ. Vui lòng kiểm tra lại số liệu.';
  }
  var text = error.toString();
  for (final prefix in const [
    'Bad state: ',
    'Invalid argument(s): ',
    'Invalid argument: ',
    'Exception: ',
  ]) {
    if (text.startsWith(prefix)) {
      text = text.substring(prefix.length);
      break;
    }
  }
  return text.trim().isEmpty ? 'Có lỗi xảy ra. Vui lòng thử lại.' : text;
}
