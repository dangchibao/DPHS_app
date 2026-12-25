import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

enum Tone { info, success, warning, danger, neutral }

({Color fg, Color bg}) toneColors(Tone tone) => switch (tone) {
  Tone.info => (fg: AppColors.info, bg: AppColors.infoSoft),
  Tone.success => (fg: AppColors.success, bg: AppColors.successSoft),
  Tone.warning => (fg: AppColors.warning, bg: AppColors.warningSoft),
  Tone.danger => (fg: AppColors.danger, bg: AppColors.dangerSoft),
  Tone.neutral => (fg: AppColors.muted, bg: const Color(0xffeef2f7)),
};

/// Trang cuộn có bề rộng tối đa dễ đọc, lề tự co theo màn hình.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 1180});
  final List<Widget> children;
  final double maxWidth;

  /// ListView nhận ra phần tử theo vị trí. Đánh khóa theo loại và thứ tự để khi
  /// một dòng báo phía trên hiện ra hay mất đi, ô đang gõ bên dưới không bị dựng
  /// lại và mất con trỏ.
  List<Widget> get _keyed {
    final seen = <Type, int>{};
    return [
      for (final child in children)
        if (child.key != null)
          child
        else
          KeyedSubtree(
            key: ValueKey((
              child.runtimeType,
              seen.update(child.runtimeType, (n) => n + 1, ifAbsent: () => 0),
            )),
            child: child,
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final pad = width < Breakpoints.phone ? 16.0 : 24.0;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 40),
          children: _keyed,
        ),
      ),
    );
  }
}

/// Tránh lặp tiêu đề trong nội dung khi khung Web đã hiển thị cùng tên.
class WorkspaceTitle extends InheritedWidget {
  const WorkspaceTitle({super.key, required this.title, required super.child});
  final String title;
  @override
  bool updateShouldNotify(WorkspaceTitle oldWidget) => oldWidget.title != title;
}

/// Tiêu đề trang: tên chức năng, một câu giải thích và nút chính bên phải.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final showTitle =
        context.dependOnInheritedWidgetOfExactType<WorkspaceTitle>()?.title !=
        title;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle)
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
        if (subtitle != null) ...[
          if (showTitle) const SizedBox(height: 4),
          Text(
            subtitle!,
            style: const TextStyle(color: AppColors.muted, fontSize: 15),
          ),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: LayoutBuilder(
        // Nhiều nút thì xếp xuống dưới để tiêu đề không bị ép thành nhiều dòng.
        builder: (context, box) =>
            box.maxWidth < Breakpoints.phone ||
                actions.length > 3 && box.maxWidth < 1000
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  text,
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                  ],
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: text),
                  if (actions.isNotEmpty)
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ),
      ),
    );
  }
}

/// Khối nội dung có viền, có thể có tiêu đề.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final String? title;
  final Widget? trailing;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          child,
        ],
      ),
    ),
  );
}

/// Ô số liệu: nhãn ngắn, số lớn, ghi chú nhỏ.
class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.hint,
    this.tone = Tone.info,
  });
  final String label, value;
  final String? hint;
  final IconData icon;
  final Tone tone;
  @override
  Widget build(BuildContext context) {
    final c = toneColors(tone);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: c.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: c.fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (hint != null)
                    Text(
                      hint!,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lưới các ô số liệu tự xuống dòng theo bề rộng.
class KpiGrid extends StatelessWidget {
  const KpiGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 900
          ? 4
          : box.maxWidth >= 560
          ? 2
          : 1;
      final width = (box.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

/// Thông báo ngắn trong trang: thành công, cảnh báo, lỗi hoặc thông tin.
class InlineMessage extends StatelessWidget {
  const InlineMessage(
    this.text, {
    super.key,
    this.tone = Tone.info,
    this.action,
    this.onClose,
  });
  final String text;
  final Tone tone;
  final Widget? action;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) {
    final c = toneColors(tone);
    final icon = switch (tone) {
      Tone.success => Icons.check_circle_outline,
      Tone.warning => Icons.warning_amber_rounded,
      Tone.danger => Icons.error_outline,
      _ => Icons.info_outline,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, color: c.fg, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(color: c.fg, fontSize: 15)),
          ),
          ?action,
          if (onClose != null)
            IconButton(
              tooltip: 'Ẩn',
              onPressed: onClose,
              icon: Icon(Icons.close, color: c.fg, size: 20),
            ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          children: [
            Icon(icon, size: 44, color: AppColors.muted),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    ),
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, this.tone = Tone.neutral});
  final String text;
  final Tone tone;
  @override
  Widget build(BuildContext context) {
    final c = toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: c.fg,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    required this.onChanged,
    this.hint = 'Tìm kiếm',
    this.controller,
    this.onSubmitted,
  });
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final String hint;
  final TextEditingController? controller;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
      isDense: true,
    ),
  );
}

/// Bảng dữ liệu: dạng bảng trên màn rộng, dạng thẻ trên điện thoại.
/// Ô đầu của mỗi dòng là tiêu đề thẻ. [badge] cho phép hiện trạng thái màu.
class AppTable extends StatelessWidget {
  const AppTable({
    super.key,
    required this.columns,
    required this.rows,
    this.rightAligned = const {},
    this.badge,
    this.onRowTap,
  });

  /// Bấm vào một dòng (chỉ số trong [rows]); null thì dòng không bấm được.
  final void Function(int row)? onRowTap;
  final List<String> columns;
  final List<List<String>> rows;
  final Set<int> rightAligned;
  final Widget Function(int column, String value)? badge;

  Widget cell(int c, String v) => badge?.call(c, v) ?? Text(v);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < Breakpoints.phone) {
        return Column(
          children: [
            for (var r = 0; r < rows.length; r++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onRowTap == null ? null : () => onRowTap!(r),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DefaultTextStyle.merge(
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                            child: cell(0, rows[r][0]),
                          ),
                          const SizedBox(height: 6),
                          for (var c = 1; c < columns.length; c++)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 112,
                                    child: Text(
                                      columns[c],
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: cell(c, rows[r][c]),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      }
      return Card(
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth - 2),
            child: DataTable(
              // Bấm dòng để mở, không có chọn nhiều nên ẩn cột ô tích.
              showCheckboxColumn: false,
              dataRowMinHeight: 48,
              // Cao theo nội dung: phiếu nhiều mặt hàng không bị cắt dòng.
              dataRowMaxHeight: double.infinity,
              columnSpacing: 28,
              columns: [
                for (var c = 0; c < columns.length; c++)
                  DataColumn(
                    label: Text(columns[c]),
                    numeric: rightAligned.contains(c),
                  ),
              ],
              rows: [
                for (var r = 0; r < rows.length; r++)
                  DataRow(
                    onSelectChanged: onRowTap == null
                        ? null
                        : (_) => onRowTap!(r),
                    cells: [
                      for (var c = 0; c < rows[r].length; c++)
                        DataCell(
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 300),
                              child: cell(c, rows[r][c]),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Thanh tiến trình mảnh khi đang tải, giữ chỗ để bố cục không nhảy.
class BusyBar extends StatelessWidget {
  const BusyBar(this.busy, {super.key});
  final bool busy;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 4,
    child: busy ? const LinearProgressIndicator() : const SizedBox.shrink(),
  );
}
