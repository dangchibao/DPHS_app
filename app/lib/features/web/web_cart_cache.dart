import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:uuid/uuid.dart';

import '../../core/web/browser.dart' as browser;

/// Một vị trí duy nhất trong tab. Không ghi khóa hay token vào Web Storage.
class CartTab {
  const CartTab();

  static const _slot = 'dphs.retail.v1';
  String? read() => browser.readTabValue(_slot);
  void write(String? value) => browser.writeTabValue(_slot, value);
}

/// Bộ nhớ dùng chung giữa các tab của cùng một hồ sơ trình duyệt.
class CartDisk {
  const CartDisk();
  List<String> keys(String prefix) => browser.localKeys(prefix);
  String? read(String slot) => browser.readLocalValue(slot);
  void write(String slot, String? data) => browser.writeLocalValue(slot, data);
  String? preferred(String prefix) => browser.readTabValue(prefix);
  void remember(String prefix, String slot) =>
      browser.writeTabValue(prefix, slot);
  Future<void Function()?> acquire(String slot) => browser.tryBrowserLock(slot);
}

typedef SavedCounter = ({
  String slot,
  int saved,
  int units,
  int drafts,
  bool pending,
});

/// Mỗi tab có một bản lưu độc lập. sessionStorage chỉ nhớ tên quầy
/// để F5 trở lại đúng quầy. Không bao giờ nhận quầy có tab khác đang sửa.
class _DiskTab implements CartTab {
  _DiskTab(this.disk, this.prefix, this.slot, this.release);
  final CartDisk disk;
  final String prefix;
  String slot;
  void Function() release;
  @override
  String? read() => disk.read(slot);
  @override
  void write(String? value) => disk.write(slot, value);

  void remember() {
    try {
      disk.remember(prefix, slot);
    } catch (_) {
      // Nếu tab không lưu được tên, lần sau chọn quầy còn trống gần nhất.
    }
  }
}

/// Khóa chỉ sống trong phiên Web. Ghi đồng bộ để F5 ngay sau khi quét
/// hoặc lúc chờ HTTP không thể ghi đè bằng một lần lưu trước đó.
class WebCartCache {
  WebCartCache({
    required this.tab,
    required Object? key,
    required List<String> scope,
    required bool restoring,
  }) : _scope = utf8.encode(
         jsonEncode([tab is _DiskTab ? 'retail-v2' : 'retail-v1', ...scope]),
       ) {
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
      if (raw != null) _initial = _decode(raw);
    } catch (_) {
      restoreFailed = true;
      _remove();
    }
  }

  // Một tên ẩn danh trên mỗi phạm vi đã xác thực. Mỗi quầy có khóa ghi riêng.
  static Future<WebCartCache> open({
    required CartDisk disk,
    required WebCartCache legacy,
    required String key,
    required List<String> scope,
  }) async {
    final prefix =
        'dphs.retail.v2.${sha256.convert(utf8.encode(jsonEncode(scope)))}.';
    _DiskTab? attached;
    try {
      String? previous;
      try {
        previous = disk.preferred(prefix);
      } catch (_) {
        // localStorage có thể còn hoạt động dù sessionStorage bị chặn.
      }
      final fresh = '$prefix${const Uuid().v4()}';
      final unlock = await disk.acquire(fresh);
      if (unlock == null) return legacy;
      attached = _DiskTab(disk, prefix, fresh, unlock);
      final cache = WebCartCache(
        tab: attached,
        key: key,
        scope: scope,
        restoring: true,
      );
      // Nâng cấp giỏ đang mở từ bản chỉ hỗ trợ F5. Chỉ xóa bản cũ sau khi ghi xong.
      if (legacy._initial != null) {
        if (!cache.save(legacy._initial)) {
          cache.close(clear: true);
          return legacy;
        }
        cache._initial = legacy.takeInitial();
        legacy.close(clear: true);
      } else {
        // Thử ghi ngay cả khi chưa có giỏ để nhận biết trình duyệt cấm lưu.
        disk.write(fresh, null);
        final options = cache.otherCounters();
        options.sort((a, b) {
          if (a.slot == b.slot) return 0;
          if (a.slot == previous) return -1;
          if (b.slot == previous) return 1;
          if (a.pending != b.pending) return a.pending ? -1 : 1;
          return b.saved.compareTo(a.saved);
        });
        for (final option in options) {
          if (await cache.selectCounter(option.slot)) break;
        }
        cache.restoreFailed =
            (cache.restoreFailed || legacy.restoreFailed) &&
            cache._initial == null;
        legacy.close(clear: false);
      }
      attached.remember();
      return cache;
    } catch (_) {
      attached?.release();
      return legacy;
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
  bool get persistent => tab is _DiskTab;

  List<int> _aad([String? slot]) {
    final store = tab;
    if (store is! _DiskTab) return _scope;
    return [..._scope, ...utf8.encode(slot ?? store.slot)];
  }

  Map<String, Object?> _decode(String raw, [String? slot]) {
    final box = SecretBox.fromConcatenation(
      base64Decode(raw),
      nonceLength: _cipher.nonceLength,
      macLength: _cipher.macAlgorithm.macLength,
    );
    final bytes = _cipher.decryptSync(
      box,
      secretKeyData: _key!,
      aad: _aad(slot),
    );
    return jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
  }

  List<String> _others() {
    final store = tab;
    if (store is! _DiskTab || _closed) return [];
    return store.disk.keys(store.prefix).where((s) => s != store.slot).toList();
  }

  bool get hasOthers {
    try {
      return _others().isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  List<SavedCounter> otherCounters() {
    final store = tab;
    if (store is! _DiskTab || _closed) return [];
    final results = <SavedCounter>[];
    for (final slot in _others()) {
      try {
        final raw = store.disk.read(slot);
        if (raw == null) continue;
        final data = _decode(raw, slot);
        final current = data['current'] as Map?;
        final lines = current?['lines'] as List? ?? [];
        results.add((
          slot: slot,
          saved: data['saved'] as int,
          units: lines.fold<int>(0, (n, line) => n + (line['quantity'] as int)),
          drafts: (data['drafts'] as List).length,
          pending: data['pending'] != null,
        ));
      } catch (_) {
        // Không ghi đè bản hỏng, cũng không để nó che các giỏ còn đọc được.
        restoreFailed = true;
      }
    }
    results.sort((a, b) => b.saved.compareTo(a.saved));
    return results;
  }

  /// Đọc lại sau khi đã lấy khóa. Một tab khác có thể vừa thu tiền.
  Future<bool> selectCounter(String slot) async {
    final store = tab;
    if (_closed ||
        store is! _DiskTab ||
        slot == store.slot ||
        !slot.startsWith(store.prefix)) {
      return false;
    }
    final unlock = await store.disk.acquire(slot);
    if (unlock == null) return false;
    var accepted = false;
    try {
      if (_closed) return false;
      final raw = store.disk.read(slot);
      if (raw == null) return false;
      final data = _decode(raw, slot);
      store.release();
      store.slot = slot;
      store.release = unlock;
      accepted = true;
      store.remember();
      _initial = data;
      restoreFailed = false;
      return true;
    } finally {
      if (!accepted) unlock();
    }
  }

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

  void _write(Map<String, Object?> data) {
    final box = _cipher.encryptSync(
      utf8.encode(
        jsonEncode(
          persistent
              ? {...data, 'saved': DateTime.now().millisecondsSinceEpoch}
              : data,
        ),
      ),
      secretKeyData: _key!,
      aad: _aad(),
    );
    tab.write(base64Encode(box.concatenation()));
  }

  // Không cho bản cũ của một giỏ đã mở hoặc đã thu tiền xuất hiện lại.
  // Khi hết dung lượng, thử giữ các giỏ vẫn đang cất, báo thiếu ở lần mở sau.
  bool _keepParked(Map<String, Object?> data) {
    final parked = data['drafts'];
    if (!persistent || parked is! List) return false;
    try {
      final raw = tab.read();
      final previous = raw == null ? null : _decode(raw);
      if (previous?['pending'] != null &&
          jsonEncode(previous!['pending']) == jsonEncode(data['pending'])) {
        return true;
      }
      void writePartial(List rows) => _write({
        'number': data['number'],
        'drafts': rows,
        'incomplete': true,
      });
      if (parked.isNotEmpty ||
          data['current'] != null ||
          data['pending'] != null) {
        try {
          writePartial(parked);
          return true;
        } catch (_) {
          // Có thể chính giỏ vừa cất đã vượt hạn mức.
        }
      }
      final old = previous?['drafts'];
      if (old is! List || old.isEmpty) return false;
      final stillParked = parked.map(jsonEncode).toSet();
      final safe = old
          .where((row) => stillParked.contains(jsonEncode(row)))
          .toList();
      if (safe.isEmpty) return false;
      if (safe.length == old.length &&
          previous!['current'] == null &&
          previous['pending'] == null) {
        // Bản trước còn nguyên, kể cả khi không đủ chỗ thêm cờ cảnh báo.
        return true;
      }
      writePartial(safe);
      return true;
    } catch (_) {
      return false;
    }
  }

  bool save(Map<String, Object?>? data) {
    if (_closed) return false;
    if (data == null) return _remove();
    if (_key == null) return false;
    try {
      _write(data);
      return true;
    } catch (_) {
      if (!_keepParked(data)) _remove();
      return false;
    }
  }

  void close({required bool clear}) {
    if (_closed) return;
    _closed = true;
    if (clear) _remove();
    final store = tab;
    if (store is _DiskTab) store.release();
    _initial = null;
    _key?.destroy();
    _key = null;
  }
}
