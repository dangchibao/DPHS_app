import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/friendly_error.dart';
import '../../core/ui/widgets.dart';
import 'web_ops_widgets.dart';

/// Danh sách có bộ lọc trên máy chủ. Một lần gõ mới vô hiệu hóa ngay
/// cả kết quả thành công lẫn lỗi của truy vấn trước, kể cả lúc chờ gõ tiếp.
mixin WebResultList<T extends StatefulWidget> on State<T> {
  final search = TextEditingController();
  List<Map<String, Object?>> rows = [];
  bool busy = false, hasMore = false;
  String error = '';
  Timer? _timer;
  int _revision = 0, page = 1;

  OpsClient get client;
  String get endpoint;
  Map<String, String> get filters => const {};

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    search.dispose();
    super.dispose();
  }

  void _start(int target) {
    _timer?.cancel();
    ++_revision;
    setState(() {
      page = target;
      rows = [];
      busy = true;
      hasMore = false;
      error = '';
    });
  }

  void searchChanged(String _) {
    _start(1);
    _timer = Timer(const Duration(milliseconds: 350), load);
  }

  void acceptRows(Map<String, Object?> data) {
    rows = rowsOf(data);
  }

  Future<void> load({int target = 1, bool backIfEmpty = false}) async {
    _start(target);
    final revision = _revision;
    try {
      final data = await client.get(endpoint, {
        if (search.text.trim().isNotEmpty) 'search': search.text.trim(),
        ...filters,
        if (target > 1) 'page': '$target',
      });
      if (!mounted || revision != _revision) return;
      setState(() {
        acceptRows(data);
        hasMore = data['has_more'] == true;
      });
    } catch (e) {
      if (mounted && revision == _revision) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted && revision == _revision) setState(() => busy = false);
    }
    if (backIfEmpty &&
        mounted &&
        revision == _revision &&
        target > 1 &&
        rows.isEmpty &&
        error.isEmpty) {
      await load(target: target - 1);
    }
  }

  Future<void> refreshPage() => load(target: page, backIfEmpty: true);

  Widget get listError => InlineMessage(
    error,
    tone: Tone.danger,
    action: TextButton(onPressed: refreshPage, child: const Text('Thử lại')),
  );

  Widget get pager => ResultPager(
    page: page,
    more: hasMore,
    busy: busy,
    onPage: (p) => load(target: p),
  );
}
