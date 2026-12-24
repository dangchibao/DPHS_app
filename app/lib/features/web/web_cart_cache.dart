import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import '../../core/web/browser.dart' as browser;

/// Một vị trí duy nhất trong tab. Không ghi khóa hay token vào Web Storage.
class CartTab {
  const CartTab();

  static const _slot = 'dphs.retail.v1';
  String? read() => browser.readTabValue(_slot);
  void write(String? value) => browser.writeTabValue(_slot, value);
}

/// Khóa chỉ sống trong phiên Web. Ghi đồng bộ để F5 ngay sau khi quét
/// hoặc lúc chờ HTTP không thể ghi đè bằng một lần lưu trước đó.
class WebCartCache {
  WebCartCache({
    required this.tab,
    required Object? key,
    required List<String> scope,
    required bool restoring,
  }) : _scope = utf8.encode(jsonEncode(['retail-v1', ...scope])) {
    if (key is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(key)) {
      _key = SecretKeyData([
        for (var i = 0; i < 64; i += 2)
          int.parse(key.substring(i, i + 2), radix: 16),
      ]);
    }
    if (!restoring) {
      _remove();
      return;
    }
    try {
      final raw = tab.read();
      if (raw == null) return;
      final box = SecretBox.fromConcatenation(
        base64Decode(raw),
        nonceLength: _cipher.nonceLength,
        macLength: _cipher.macAlgorithm.macLength,
      );
      final bytes = _cipher.decryptSync(box, secretKeyData: _key!, aad: _scope);
      _initial = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    } catch (_) {
      restoreFailed = true;
      _remove();
    }
  }

  final CartTab tab;
  final _cipher = DartAesGcm.with256bits();
  final List<int> _scope;
  SecretKeyData? _key;
  Map<String, Object?>? _initial;
  bool restoreFailed = false;
  bool _closed = false;
  bool get hasSaved => _initial != null || restoreFailed;

  Map<String, Object?>? takeInitial() {
    final value = _initial;
    _initial = null;
    return value;
  }

  bool _remove() {
    try {
      tab.write(null);
      return true;
    } catch (_) {
      return false;
    }
  }

  bool save(Map<String, Object?>? data) {
    if (_closed) return false;
    if (data == null) return _remove();
    try {
      final key = _key;
      if (key == null) return false;
      final box = _cipher.encryptSync(
        utf8.encode(jsonEncode(data)),
        secretKeyData: key,
        aad: _scope,
      );
      tab.write(base64Encode(box.concatenation()));
      return true;
    } catch (_) {
      // Hết hạn mức hoặc cấm lưu. Không để giỏ cũ sống lại sau khi đã thu.
      _remove();
      return false;
    }
  }

  void close({required bool clear}) {
    if (_closed) return;
    _closed = true;
    if (clear) _remove();
    _initial = null;
    _key?.destroy();
    _key = null;
  }
}
