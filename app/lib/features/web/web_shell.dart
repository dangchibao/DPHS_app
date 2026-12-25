import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/permissions.dart';
import '../../core/export/report_export.dart';
import '../../core/export/xlsx_export.dart';
import '../../core/ui/app_theme.dart';
import '../../core/ui/widgets.dart';
import '../audit/cloud_audit_page.dart';
import '../devices/management_page.dart';
import '../employees/employees_page.dart';
import '../employees/personnel_service.dart' show roleLabels;
import '../reports/online_reports_page.dart';
import '../reports/report_service.dart';
import '../settings/cloud_usage_page.dart';
import 'web_catalog_page.dart';
import 'web_customers_page.dart';
import 'web_data.dart';
import 'web_debts_page.dart';
import 'web_invoices_page.dart';
import 'web_labels_page.dart';
import 'web_pos_page.dart';
import 'web_pricing_page.dart';
import 'web_pages.dart';
import 'web_password_page.dart';
import 'web_payroll_page.dart';
import 'web_reservations_page.dart';
import 'web_returns_page.dart';
import 'web_session.dart';
import 'web_shift_page.dart';
import 'web_stock_page.dart';
import 'web_attendance_page.dart';
import 'web_backup_page.dart';
import 'web_bank_page.dart';
import 'web_combos_page.dart';
import 'web_schools_page.dart';
import 'web_sizes_page.dart';
import 'web_store_page.dart';
import 'web_tailoring_page.dart';
import 'web_tailoring_rules_page.dart';
import 'web_transfers_page.dart';

part 'web_quick_help.dart';

enum _Tab {
  home('Tổng quan'),
  sales('Bán hàng'),
  invoices('Hóa đơn'),
  shift('Tiền trong ca'),
  customers('Khách hàng'),
  holds('Giữ hàng'),
  returns('Đổi trả'),
  tailoring('May riêng'),
  inventory('Kho hàng'),
  schools('Trường học'),
  combos('Combo'),
  transfers('Chuyển kho'),
  debt('Công nợ'),
  reports('Báo cáo'),
  catalog('Sản phẩm'),
  employees('Nhân viên'),
  attendance('Chấm công'),
  payroll('Lương'),
  devices('Cửa hàng và máy'),
  audit('Nhật ký hoạt động'),
  usage('Giới hạn sử dụng'),
  prices('Bảng giá & khuyến mãi'),
  sizes('Bảng size'),
  fees('Phụ thu may'),
  store('Thông tin cửa hàng'),
  labels('In tem mã vạch'),
  bank('Tài khoản & QR'),
  backup('Sao lưu & dữ liệu'),
  password('Đổi mật khẩu');

  const _Tab(this.label);
  final String label;
}

List<_Tab> _favorites(Role role) => switch (role) {
  Role.owner => const [_Tab.home, _Tab.reports, _Tab.inventory],
  Role.manager => const [_Tab.home, _Tab.sales, _Tab.inventory],
  Role.cashier => const [_Tab.sales, _Tab.invoices, _Tab.holds],
  Role.warehouse => const [_Tab.inventory, _Tab.transfers, _Tab.holds],
  Role.accountant => const [_Tab.debt, _Tab.reports, _Tab.payroll],
};

class _Page {
  const _Page(this.group, this.icon, this.id, this.hint, this.build);
  final String group, hint;
  final _Tab id;
  String get title => id.label;
  final IconData icon;
  final Widget Function() build;
}

/// Khung làm việc của Web: menu nhóm theo nghiệp vụ và quyền, thanh tài khoản.
class WebWorkspace extends StatefulWidget {
  const WebWorkspace({super.key, required this.session});
  final WebSession session;
  @override
  State<WebWorkspace> createState() => _WebWorkspaceState();
}

class _WebWorkspaceState extends State<WebWorkspace>
    with WidgetsBindingObserver {
  _Tab selected = _Tab.home;
  bool passwordReminderHidden = false;
  late final hub = WebDataHub(
    widget.session.api,
    homeStore: widget.session.storeId,
  );
  final pageCache = <_Tab, Widget>{};
  // Phiếu giữ hàng đang giao ở trang Bán hàng (null: bán lẻ bình thường).
  String? posReservation;
  final retailKey = GlobalKey();
  final deliveryKey = GlobalKey();
  bool retailOpened = false, submitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final first = priorities(buildPages()).firstOrNull;
    selected = widget.session.carts?.hasSaved == true
        ? _Tab.sales
        : first?.id ?? _Tab.home;
    retailOpened = selected == _Tab.sales;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    hub.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.session.verify();
  }

  Future<void> export(String name, ReportTable table, bool pdf) async {
    final s = widget.session, expected = s.api.token;
    if (!s.can(Permission.reports)) {
      throw StateError('Phiên không có quyền báo cáo.');
    }
    final bytes = pdf
        ? await buildReportPdf(name, table.headers, table.pdfRows())
        : buildXlsx(
            table.headers,
            table.excelRows(),
            moneyColumns: table.moneyColumns,
          );
    await s.api.send(
      '/reports/export',
      body: {
        'id': const Uuid().v7(),
        'name': name,
        'format': pdf ? 'PDF' : 'XLSX',
      },
    );
    if (!mounted || !s.active || s.api.token != expected) {
      throw StateError('Phiên đã thay đổi.');
    }
    await FilePicker.saveFile(
      fileName: '${safeReportFilename(name)}.${pdf ? 'pdf' : 'xlsx'}',
      bytes: bytes,
      mimeType: pdf
          ? 'application/pdf'
          : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      dialogTitle: 'Lưu báo cáo',
    );
  }

  List<_Page> priorities(List<_Page> pages) {
    final role = Role.values.byName(widget.session.user!['role'] as String);
    return [
      for (final id in _favorites(role))
        for (final page in pages)
          if (page.id == id) page,
    ];
  }

  List<_Page> buildPages() {
    final s = widget.session;
    return [
      _Page(
        'Tổng quan',
        Icons.dashboard_outlined,
        _Tab.home,
        'Tình hình hôm nay',
        () => DashboardPage(
          hub: hub,
          userName: '${s.user!['name']}',
          hasReports: s.can(Permission.reports),
          shortcuts: [
            for (final p in priorities(buildPages()))
              if (p.id != _Tab.home)
                (
                  icon: p.icon,
                  title: p.title,
                  hint: p.hint,
                  open: () => open(p.id),
                ),
          ],
        ),
      ),
      if (s.can(Permission.sell)) ...[
        _Page(
          'Bán hàng',
          Icons.point_of_sale,
          _Tab.sales,
          'Lập hóa đơn cho khách tại quầy',
          () => WebPosPage(
            api: s.api,
            key: retailKey,
            cache: s.carts,
            onCheckoutState: checkoutState,
          ),
        ),
        _Page(
          'Bán hàng',
          Icons.receipt_outlined,
          _Tab.invoices,
          'Tra cứu, thu nợ, hủy hóa đơn',
          () => WebInvoicesPage(
            api: s.api,
            canCollect: s.can(Permission.collect),
            canReturn: s.can(Permission.returns),
            canVoid: s.can(Permission.voidInvoice),
          ),
        ),
        _Page(
          'Khách hàng',
          Icons.people_outline,
          _Tab.customers,
          'Danh sách khách, đại lý và lịch sử mua',
          () => WebCustomersPage(
            api: s.api,
            canCollect: s.can(Permission.collect),
            canReturn: s.can(Permission.returns),
            canVoid: s.can(Permission.voidInvoice),
            canSetDealer: s.can(Permission.catalog),
          ),
        ),
      ],
      if (s.can(Permission.sell) || s.can(Permission.collect))
        _Page(
          'Bán hàng',
          Icons.payments_outlined,
          _Tab.shift,
          'Tiền đã thu trong ngày, đếm két',
          () => WebShiftPage(
            api: s.api,
            storeId: s.storeId!,
            canViewAll: s.can(Permission.reports),
          ),
        ),
      if (s.can(Permission.reserve))
        _Page(
          'Bán hàng',
          Icons.bookmark_border,
          _Tab.holds,
          'Giữ hàng cho khách đến lấy',
          () => WebReservationsPage(
            api: s.api,
            canSell: s.can(Permission.sell),
            onDeliver: deliver,
          ),
        ),
      if (s.can(Permission.returns))
        _Page(
          'Bán hàng',
          Icons.assignment_return_outlined,
          _Tab.returns,
          'Trả hàng, đổi size, hoàn tiền',
          () => WebReturnsPage(
            api: s.api,
            canVoid: s.can(Permission.voidInvoice),
          ),
        ),
      if (s.can(Permission.tailoring))
        _Page(
          'Bán hàng',
          Icons.content_cut,
          _Tab.tailoring,
          'Đơn may, tiền cọc, hẹn trả',
          () => WebTailoringPage(
            api: s.api,
            canSell: s.can(Permission.sell),
            canCollect: s.can(Permission.collect),
            canCancel: s.can(Permission.voidInvoice),
          ),
        )
      else if (s.can(Permission.reports))
        _Page(
          'Bán hàng',
          Icons.content_cut,
          _Tab.tailoring,
          'Đơn may và hẹn trả',
          () => tailoringPage(hub),
        ),
      if (s.can(Permission.stock))
        _Page(
          'Hàng hóa',
          Icons.inventory_2_outlined,
          _Tab.inventory,
          'Tồn kho, nhập hàng, điều chỉnh',
          () => WebStockPage(api: s.api, canWrite: true),
        )
      else if (s.can(Permission.reports))
        _Page(
          'Hàng hóa',
          Icons.inventory_2_outlined,
          _Tab.inventory,
          'Còn bao nhiêu hàng',
          () => stockPage(hub),
        ),
      if (s.can(Permission.catalog) || s.can(Permission.sell))
        _Page(
          'Khách hàng',
          Icons.school_outlined,
          _Tab.schools,
          'Trường, lớp, học sinh',
          () => WebSchoolsPage(api: s.api, canEdit: s.can(Permission.catalog)),
        ),
      if (s.can(Permission.catalog) || s.can(Permission.sell))
        _Page(
          'Hàng hóa',
          Icons.inventory_outlined,
          _Tab.combos,
          'Bộ đồng phục bán theo một giá',
          () => WebCombosPage(api: s.api, canEdit: s.can(Permission.catalog)),
        ),
      if (s.can(Permission.stock))
        _Page(
          'Hàng hóa',
          Icons.local_shipping_outlined,
          _Tab.transfers,
          'Gửi và nhận hàng giữa cửa hàng',
          () => WebTransfersPage(api: s.api),
        ),
      if (s.can(Permission.collect))
        _Page(
          'Khách hàng',
          Icons.account_balance_wallet_outlined,
          _Tab.debt,
          'Khách còn nợ, thu tiền',
          () => WebDebtsPage(api: s.api),
        )
      else if (s.can(Permission.reports))
        _Page(
          'Khách hàng',
          Icons.receipt_long_outlined,
          _Tab.debt,
          'Khách còn nợ, nợ quá hạn',
          () => debtPage(hub),
        ),
      if (s.can(Permission.reports))
        _Page(
          'Quản lý',
          Icons.bar_chart,
          _Tab.reports,
          'Doanh thu, lãi, xuất Excel/PDF',
          () => OnlineReportsPage(
            api: s.api,
            storeId: s.storeId,
            exportAction: export,
          ),
        ),
      if (s.can(Permission.catalog))
        _Page(
          'Hàng hóa',
          Icons.checkroom,
          _Tab.catalog,
          'Giá, size, màu, ngừng bán',
          () => WebCatalogPage(
            api: s.api,
            storeId: s.storeId!,
            deviceId: s.deviceId!,
            userId: s.user!['id'] as String,
          ),
        ),
      if (s.can(Permission.staff))
        _Page(
          'Quản lý',
          Icons.people_outline,
          _Tab.employees,
          'Tài khoản và quyền',
          () => EmployeesPage.online(api: s.api, storeId: s.storeId),
        ),
      if (s.can(Permission.attendance))
        _Page(
          'Quản lý',
          Icons.how_to_reg_outlined,
          _Tab.attendance,
          'Ghi công từng ngày cho nhân viên',
          () => WebAttendancePage(api: s.api),
        ),
      if (s.can(Permission.payroll))
        _Page(
          'Quản lý',
          Icons.account_balance_wallet_outlined,
          _Tab.payroll,
          'Dự tính và lịch sử lương',
          () => WebPayrollPage(api: s.api),
        ),
      if (s.can(Permission.configure))
        _Page(
          'Cài đặt',
          Icons.store_outlined,
          _Tab.devices,
          'Chi nhánh, trình duyệt, máy bán hàng',
          () => ManagementPage.online(api: s.api, deviceId: s.deviceId),
        ),
      if (s.can(Permission.audit))
        _Page(
          'Cài đặt',
          Icons.manage_search,
          _Tab.audit,
          'Ai đã làm gì, lúc nào',
          () => CloudAuditPage(
            api: s.api,
            storeId: s.storeId!,
            canArchive: s.can(Permission.configure),
          ),
        ),
      if (s.can(Permission.configure))
        _Page(
          'Cài đặt',
          Icons.data_usage,
          _Tab.usage,
          'Mức dùng dịch vụ trong ngày',
          () => CloudUsagePage(api: s.api),
        ),
      if (s.can(Permission.catalog) || s.can(Permission.reports))
        _Page(
          'Cài đặt',
          Icons.sell_outlined,
          _Tab.prices,
          'Giá riêng cho trường, đại lý, ưu đãi',
          () => WebPricingPage(api: s.api, canEdit: s.can(Permission.catalog)),
        ),
      if (s.can(Permission.catalog) ||
          s.can(Permission.sell) ||
          s.can(Permission.stock))
        _Page(
          'Cài đặt',
          Icons.straighten_outlined,
          _Tab.sizes,
          'Gợi ý size theo chiều cao, cân nặng',
          () => WebSizesPage(api: s.api, canEdit: s.can(Permission.catalog)),
        ),
      if (s.can(Permission.catalog))
        _Page(
          'Cài đặt',
          Icons.content_cut_outlined,
          _Tab.fees,
          'Cách tính tiền công may riêng',
          () => WebTailoringRulesPage(api: s.api, canEdit: true),
        ),
      if (s.can(Permission.catalog) || s.can(Permission.stock))
        _Page(
          'Hàng hóa',
          Icons.qr_code_2_outlined,
          _Tab.labels,
          'Tem giá, mã vạch cho một hoặc nhiều size',
          () => WebLabelsPage(api: s.api),
        ),
      if (s.can(Permission.configure))
        _Page(
          'Cài đặt',
          Icons.storefront_outlined,
          _Tab.store,
          'Địa chỉ, lời nhắn trên phiếu, mức giảm giá',
          () => WebStorePage(api: s.api),
        ),
      if (s.can(Permission.configure))
        _Page(
          'Cài đặt',
          Icons.qr_code_2,
          _Tab.bank,
          'Tài khoản ngân hàng, QR chuyển khoản',
          () => WebBankPage(api: s.api),
        ),
      if (s.can(Permission.configure))
        _Page(
          'Cài đặt',
          Icons.cloud_download_outlined,
          _Tab.backup,
          'Tình trạng dữ liệu, tải bản xuất',
          () => WebBackupPage(api: s.api),
        ),
      _Page(
        'Cài đặt',
        Icons.key_outlined,
        _Tab.password,
        'Đổi mật khẩu đăng nhập',
        () => WebPasswordPage(session: s),
      ),
    ];
  }

  void checkoutState({required bool sending, required bool uncertain}) {
    submitting = sending;
    widget.session.checkoutUnconfirmed = uncertain;
  }

  /// Thông báo của trang trước nằm đè nút Thanh toán và nhận mất lượt bấm.
  void clearNotices() => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..removeCurrentSnackBar();

  void open(_Tab id) {
    if (submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    clearNotices();
    setState(() {
      if (id == _Tab.sales) retailOpened = true;
      selected = id;
    });
  }

  void deliver(String reservationId) {
    if (submitting) return;
    if (widget.session.checkoutUnconfirmed) {
      // Cảnh báo ngay trên trang Giữ hàng. Không dùng SnackBar che nút thử lại.
      open(_Tab.sales);
      return;
    }
    if (posReservation != null && posReservation != reservationId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hãy hoàn tất hoặc quay lại phiếu đang giao trước.'),
        ),
      );
      return;
    }
    clearNotices();
    setState(() {
      posReservation = reservationId;
      selected = _Tab.sales;
    });
  }

  String roleLabel(Object? role) {
    final value = Role.values.where((r) => r.name == role);
    return value.isEmpty ? '$role' : roleLabels[value.single]!;
  }

  Future<void> confirmLogout() async {
    if (submitting) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: Text(
          widget.session.checkoutUnconfirmed
              ? 'Hóa đơn chưa được xác nhận. Đăng xuất sẽ mất giỏ và không thể thử lại cùng đơn. Hãy đối chiếu hóa đơn trước khi thu tiền.'
              : 'Đăng xuất sẽ xóa giỏ đang bán và các giỏ tạm của quầy này. Nếu muốn giữ giỏ, hãy đóng tab khi Web đã lưu giỏ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ở lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (accepted == true) await widget.session.logout();
  }

  Widget navList(List<_Page> pages, _Page current, {bool sheet = false}) {
    final pinned = priorities(pages);
    Widget tile(_Page page) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        leading: Icon(page.icon),
        title: Text(page.title),
        selected: page.id == current.id,
        selectedTileColor: AppColors.primarySoft,
        onTap: () {
          open(page.id);
          if (sheet) Navigator.pop(context);
        },
      ),
    );
    final rest = pages.where((p) => !pinned.contains(p)).toList();
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (!sheet) ...[for (final p in pinned) tile(p), const Divider()],
        for (final page in rest.where((p) => p.id == _Tab.home)) tile(page),
        for (final group in [
          'Bán hàng',
          'Hàng hóa',
          'Khách hàng',
          'Quản lý',
          'Cài đặt',
        ])
          if (rest.any((p) => p.group == group))
            ExpansionTile(
              key: PageStorageKey('nav-$sheet-$group'),
              initiallyExpanded: group == current.group || group == 'Bán hàng',
              shape: const Border(),
              title: Text(
                group.toUpperCase(),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
              children: [
                for (final p in rest.where((p) => p.group == group)) tile(p),
              ],
            ),
      ],
    );
  }

  Widget accountMenu(WebSession s) {
    final name = '${s.user!['name']}';
    return PopupMenuButton<String>(
      tooltip: 'Tài khoản',
      offset: const Offset(0, 48),
      onSelected: (value) {
        if (value == 'password') open(_Tab.password);
        if (value == 'logout') confirmLogout();
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              Text(
                roleLabel(s.user!['role']),
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'password',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.key_outlined),
            title: Text('Đổi mật khẩu'),
          ),
        ),
        const PopupMenuItem(
          value: 'logout',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.logout),
            title: Text('Đăng xuất'),
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.primarySoft,
          child: Text(
            name.trim().isEmpty
                ? '?'
                : String.fromCharCode(name.trim().split(' ').last.runes.first)
                      .toUpperCase(),
            style: const TextStyle(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final pages = buildPages();
    final found = pages.indexWhere((p) => p.id == selected);
    final index = found < 0 ? 0 : found;
    final current = pages[index];
    final showReminder =
        s.user!['must_change_password'] == true &&
        !passwordReminderHidden &&
        current.id != _Tab.password;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Giữ đủ chỗ cho cả giỏ và danh sách hàng trên máy tính bảng ngang.
        final wide =
            constraints.maxWidth >= (current.id == _Tab.sales ? 1100 : 900);
        final content = Column(
          children: [
            if (s.checkoutUnconfirmed && current.id != _Tab.sales)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: InlineMessage(
                  current.id == _Tab.holds
                      ? 'Đối chiếu hóa đơn đang chờ trước khi giao phiếu khác.'
                      : 'Hóa đơn chưa xác nhận. Đừng thu tiền lần nữa.',
                  tone: Tone.warning,
                  action: TextButton(
                    onPressed: () => open(_Tab.sales),
                    child: const Text('Về giỏ'),
                  ),
                ),
              )
            else if (showReminder)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: InlineMessage(
                  'Bạn đang dùng mật khẩu ban đầu.',
                  tone: Tone.warning,
                  action: TextButton(
                    onPressed: () => open(_Tab.password),
                    child: const Text('Đổi ngay'),
                  ),
                  onClose: () => setState(() => passwordReminderHidden = true),
                ),
              ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (retailOpened && s.can(Permission.sell))
                    Visibility(
                      visible:
                          current.id == _Tab.sales && posReservation == null,
                      maintainState: true,
                      child: pageCache[_Tab.sales] ??= pages
                          .firstWhere((p) => p.id == _Tab.sales)
                          .build(),
                    ),
                  if (posReservation != null && s.can(Permission.sell))
                    Visibility(
                      visible: current.id == _Tab.sales,
                      maintainState: true,
                      child: WebPosPage(
                        key: deliveryKey,
                        api: s.api,
                        reservationId: posReservation,
                        onCheckoutState: checkoutState,
                        onDelivered: () => setState(() {
                          posReservation = null;
                          retailOpened = true;
                        }),
                      ),
                    ),
                  if (current.id != _Tab.sales)
                    WorkspaceTitle(
                      title: current.title,
                      key: ValueKey(current.id),
                      child: pageCache[current.id] ??= current.build(),
                    ),
                ],
              ),
            ),
          ],
        );
        final appBar = AppBar(
          titleSpacing: wide ? 24 : null,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(current.title, overflow: TextOverflow.ellipsis),
              Text(
                s.storeName ?? 'Quầy · ${s.storeId}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ],
          ),
          actions: [
            if (wide)
              TextButton.icon(
                onPressed: () => _showQuickHelp(context, current, s),
                icon: const Icon(Icons.help_outline, size: 20),
                label: const Text('Hướng dẫn'),
              )
            else
              IconButton(
                tooltip: 'Hướng dẫn nhanh',
                onPressed: () => _showQuickHelp(context, current, s),
                icon: const Icon(Icons.help_outline),
              ),
            accountMenu(s),
            const SizedBox(width: 8),
          ],
        );
        final main = priorities(pages);
        final position = main.indexWhere((page) => page.id == current.id);
        final navIndex = position < 0 ? main.length : position;
        return Scaffold(
          appBar: appBar,
          body: Row(
            children: [
              if (wide) ...[
                SizedBox(
                  width: 264,
                  child: Material(
                    color: Colors.white,
                    child: navList(pages, current),
                  ),
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                key: const ValueKey('workspace-content'),
                child: content,
              ),
            ],
          ),
          bottomNavigationBar:
              wide || MediaQuery.viewInsetsOf(context).bottom > 0
              ? null
              : NavigationBar(
                  height: 68,
                  selectedIndex: navIndex,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  onDestinationSelected: (i) {
                    if (i < main.length) {
                      open(main[i].id);
                    } else {
                      showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        showDragHandle: true,
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
                        ),
                        builder: (context) => SafeArea(
                          child: navList(pages, current, sheet: true),
                        ),
                      );
                    }
                  },
                  destinations: [
                    for (final p in main)
                      NavigationDestination(
                        icon: Icon(p.icon),
                        selectedIcon: Icon(
                          p.icon,
                          color: AppColors.primaryDark,
                        ),
                        label: p.title,
                      ),
                    const NavigationDestination(
                      icon: Icon(Icons.menu),
                      label: 'Menu',
                    ),
                  ],
                ),
        );
      },
    );
  }
}
