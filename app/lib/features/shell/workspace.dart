import '../audit/cloud_audit_page.dart';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../core/local_service.dart';
import '../../core/auth/permissions.dart';
import '../employees/employees_page.dart';
import '../employees/personnel_service.dart';
import '../catalog/catalog_service.dart';
import '../catalog/product_editor.dart';
import '../pos/pos_page.dart';
import '../pos/invoices_page.dart';
import '../backup/backup_page.dart';
import '../audit/audit_page.dart';
import '../debt/debts_page.dart';
import '../catalog/barcode_labels.dart';
import '../schools/schools_page.dart';
import '../catalog/combo_pages.dart';
import '../pricing/commercial_page.dart';
import '../tailoring/tailoring_page.dart';
import '../returns/returns_page.dart';
import '../reservations/reservations_page.dart';
import '../devices/management_page.dart';
import '../sizes/sizes_page.dart';
import '../transfers/transfers_page.dart';
import '../employees/attendance_page.dart';
import '../employees/payroll_page.dart';
import '../reports/reports_page.dart';
import '../reports/online_reports_page.dart';
import '../../core/export/report_export.dart';
import '../settings/bank_account_page.dart';
import '../../core/media/product_image.dart';
import '../settings/cloud_usage_page.dart';
import '../../core/friendly_error.dart';
import 'workspace_dialogs.dart';

final vnd = NumberFormat.currency(
  locale: 'vi_VN',
  symbol: '₫',
  decimalDigits: 0,
);

class Workspace extends StatefulWidget {
  const Workspace({
    super.key,
    required this.service,
    required this.onLogout,
    this.onReload,
  });
  final LocalService service;
  final VoidCallback onLogout;
  final VoidCallback? onReload;
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  int page = 0;
  String search = '';
  String? error;
  String branchLabel = '';
  bool loading = false;
  bool lowOnly = false;
  bool passwordChanged = false;
  int searchTicket = 0;
  final scaffoldKey = GlobalKey<ScaffoldState>();
  List<Map<String, Object?>> products = [];
  final searchController = TextEditingController();
  @override
  void initState() {
    super.initState();
    if (permissionsByRole[widget.service.session!.role]!.contains(
      Permission.sell,
    )) {
      page = 2;
    }
    refresh();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    // Chỉ nhận kết quả của lần tìm mới nhất khi người dùng gõ nhanh.
    final ticket = ++searchTicket;
    setState(() => loading = true);
    try {
      final rows = await widget.service.catalog(search: search);
      final identity = await widget.service.db.rows(
        'SELECT s.code AS store_code,d.code AS device_code FROM stores s JOIN devices d ON d.store_id=s.id WHERE s.id=? AND d.id=?',
        [widget.service.storeId, widget.service.deviceId],
      );
      if (mounted && ticket == searchTicket) {
        setState(() {
          products = rows;
          branchLabel = identity.isEmpty
              ? ''
              : '${identity.single['store_code']} · Máy ${identity.single['device_code']}';
          error = null;
        });
      }
    } catch (e) {
      if (mounted && ticket == searchTicket) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted && ticket == searchTicket) setState(() => loading = false);
    }
  }

  void message(Object e) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> changePassword() async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ChangePasswordDialog(service: widget.service),
    );
    if (changed == true && mounted) {
      setState(() => passwordChanged = true);
      message('Đã đổi mật khẩu.');
    }
  }

  Future<void> adjust(Map<String, Object?> product) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StockDialog(service: widget.service, product: product),
    );
    if (saved == true && mounted) {
      await refresh();
      message('Đã ghi vào sổ kho.');
    }
  }

  Future<void> addProduct() => editVariant();
  Future<void> editVariant([
    Map<String, Object?>? product,
    bool asNewVariant = false,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => ProductEditor(
        service: widget.service,
        product: product,
        asNewVariant: asNewVariant,
      ),
    );
    if (saved == true) await refresh();
  }

  Future<void> archive(Map<String, Object?> product) async {
    final reason = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Ngừng bán ${product['name']} / ${product['size']}?'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Size / màu này sẽ không còn trong danh sách bán. Lịch sử được giữ lại.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: reason,
                decoration: const InputDecoration(
                  labelText: 'Lý do (bắt buộc)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Đóng'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ngừng bán'),
          ),
        ],
      ),
    );
    if (accepted == true) {
      try {
        await widget.service.archiveVariant(
          product['id'] as String,
          reason.text,
        );
        await refresh();
      } catch (e) {
        message(e);
      }
    }
    reason.dispose();
  }

  void openPage(String title, Widget body) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: body,
        ),
      ),
    );
  }

  Future<void> confirmLogout() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: const Text(
          'Dữ liệu chờ đồng bộ vẫn được giữ trên máy và gửi tiếp khi đăng nhập lại.',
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
    if (accepted == true) widget.onLogout();
  }

  void openCloudReports() {
    final engine = widget.service.syncEngine;
    if (engine == null) {
      message('Cần cấu hình và đăng nhập cloud.');
      return;
    }
    openPage(
      'Báo cáo online',
      OnlineReportsPage(
        api: engine.api,
        storeId: widget.service.storeId,
        clock: widget.service.clock,
        exportAction: (name, table, pdf) async {
          widget.service.require(Permission.reports);
          if (pdf) {
            await saveReportPdf(
              widget.service,
              name,
              table.headers,
              table.pdfRows(),
            );
          } else {
            await saveReportXlsx(
              widget.service,
              name,
              table.headers,
              table.excelRows(),
              moneyColumns: table.moneyColumns,
            );
          }
        },
      ),
    );
  }

  /// Menu chức năng phụ, nhóm theo công việc; chỉ hiện mục đúng quyền.
  List<(String, List<(IconData, String, VoidCallback)>)> menuGroups() {
    final session = widget.service.session!;
    final canCatalog = session.can(Permission.catalog),
        canStock = session.can(Permission.stock),
        canSell = session.can(Permission.sell),
        canConfigure = session.can(Permission.configure);
    final service = widget.service;
    return [
      (
        'Bán hàng & khách',
        [
          if (session.can(Permission.returns))
            (
              Icons.swap_horiz,
              'Đổi size · đổi trả',
              () => openPage(
                'Đổi size · đổi trả · hủy hóa đơn',
                ReturnsPage(service: service),
              ),
            ),
          if (session.can(Permission.collect))
            (
              Icons.payments_outlined,
              'Đặt cọc & công nợ',
              () => openPage('Đặt cọc & công nợ', DebtsPage(service: service)),
            ),
          if (session.can(Permission.reserve))
            (
              Icons.bookmark_outline,
              'Giữ hàng · đặt trước',
              () => openPage(
                'Giữ hàng · đặt trước',
                ReservationsPage(service: service),
              ),
            ),
          if (session.can(Permission.tailoring))
            (
              Icons.straighten,
              'Đơn may riêng',
              () => openPage('Đơn may riêng', TailoringPage(service: service)),
            ),
          if (canSell || canCatalog || session.can(Permission.reports))
            (
              Icons.school_outlined,
              'Trường · lớp · học sinh',
              () => openPage(
                'Trường · lớp · học sinh',
                SchoolsPage(service: service),
              ),
            ),
        ],
      ),
      (
        'Hàng hóa & kho',
        [
          if (canStock)
            (
              Icons.local_shipping_outlined,
              'Chuyển kho cửa hàng',
              () => openPage(
                'Chuyển kho cửa hàng',
                TransfersPage(service: service),
              ),
            ),
          if (canCatalog || canStock || canSell) ...[
            (
              Icons.layers_outlined,
              'Combo đồng phục',
              () => openPage('Combo đồng phục', CombosPage(service: service)),
            ),
            (
              Icons.qr_code_2,
              'Xuất tem mã vạch PDF',
              () =>
                  openPage('Tem mã vạch', BarcodeLabelsPage(service: service)),
            ),
            (
              Icons.height,
              'Bảng quy đổi · gợi ý size',
              () => openPage('Bảng size', SizesPage(service: service)),
            ),
          ],
          if (canCatalog)
            (
              Icons.sell_outlined,
              'Bảng giá · khuyến mãi · đại lý',
              () => openPage(
                'Bảng giá · khuyến mãi · đại lý',
                CommercialPage(service: service),
              ),
            ),
        ],
      ),
      (
        'Nhân sự',
        [
          if (session.can(Permission.attendance))
            (
              Icons.event_available_outlined,
              'Chấm công nhân viên',
              () => openPage('Chấm công', AttendancePage(service: service)),
            ),
          if (session.can(Permission.payroll))
            (
              Icons.account_balance_wallet_outlined,
              'Lương · phiếu lương',
              () => openPage('Lương nhân viên', PayrollPage(service: service)),
            ),
        ],
      ),
      (
        'Báo cáo & nhật ký',
        [
          if (session.can(Permission.reports)) ...[
            (
              Icons.bar_chart,
              'Dashboard · báo cáo',
              () => openPage(
                'Dashboard · báo cáo',
                ReportsPage(service: service),
              ),
            ),
            (
              Icons.cloud_outlined,
              'Báo cáo cloud · nhiều cửa hàng',
              openCloudReports,
            ),
          ],
          if (session.can(Permission.audit)) ...[
            (
              Icons.history,
              'Nhật ký thao tác',
              () => openPage('Nhật ký', AuditPage(service: service)),
            ),
            if (service.syncEngine != null)
              (
                Icons.manage_search,
                'Nhật ký cloud · cửa hàng',
                () => openPage(
                  'Nhật ký cloud',
                  CloudAuditPage(
                    api: service.syncEngine!.api,
                    storeId: service.storeId,
                    canArchive: canConfigure,
                  ),
                ),
              ),
          ],
        ],
      ),
      (
        'Hệ thống',
        [
          if (canConfigure) ...[
            (
              Icons.store_outlined,
              'Cửa hàng · thiết bị',
              () => openPage(
                'Quản trị hệ thống',
                ManagementPage(service: service),
              ),
            ),
            (
              Icons.account_balance_outlined,
              'Tài khoản · QR chuyển khoản',
              () => openPage(
                'QR chuyển khoản',
                BankAccountPage(service: service),
              ),
            ),
            (
              Icons.data_usage,
              'Hạn mức cloud',
              () {
                final api = service.syncEngine?.api;
                if (api == null) {
                  message('Cần đăng nhập cloud để xem hạn mức.');
                  return;
                }
                openPage('Hạn mức cloud', CloudUsagePage(api: api));
              },
            ),
          ],
          if (session.can(Permission.backup))
            (
              Icons.backup_outlined,
              'Sao lưu & khôi phục',
              () => openPage(
                'Sao lưu dữ liệu',
                Builder(
                  builder: (context) => BackupPage(
                    service: service,
                    onReload: () {
                      Navigator.of(context).popUntil((route) => route.isFirst);
                      (widget.onReload ?? widget.onLogout)();
                    },
                  ),
                ),
              ),
            ),
          (Icons.key_outlined, 'Đổi mật khẩu', changePassword),
          (Icons.logout, 'Đăng xuất · ${session.name}', confirmLogout),
        ],
      ),
    ];
  }

  Widget menuDrawer() => Drawer(
    width: 340,
    child: SafeArea(
      child: ListView(
        children: [
          ListTile(
            title: Text(
              widget.service.session!.name,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              '${roleLabels[widget.service.session!.role]} · $branchLabel',
            ),
          ),
          for (final (group, entries) in menuGroups())
            if (entries.isNotEmpty) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Text(
                  group,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              for (final (icon, label, action) in entries)
                ListTile(
                  dense: true,
                  leading: Icon(icon),
                  title: Text(label, style: const TextStyle(fontSize: 15)),
                  onTap: () {
                    scaffoldKey.currentState?.closeEndDrawer();
                    action();
                  },
                ),
            ],
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final role = widget.service.session!.role;
    final canCatalog = permissionsByRole[role]!.contains(Permission.catalog),
        canStock = permissionsByRole[role]!.contains(Permission.stock),
        canStaff = permissionsByRole[role]!.contains(Permission.staff),
        canSell = permissionsByRole[role]!.contains(Permission.sell);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 1000;
        final sections = <(int, IconData, String)>[
          (0, Icons.grid_view, 'Sản phẩm'),
          (1, Icons.inventory_2_outlined, 'Tồn kho'),
          if (canSell) (2, Icons.point_of_sale, 'Bán hàng'),
          if (canSell) (3, Icons.receipt_long, 'Hóa đơn'),
          if (canStaff) (4, Icons.people_outline, 'Nhân viên'),
        ];
        final selected = sections.indexWhere((s) => s.$1 == page);
        void select(int index) => setState(() => page = sections[index].$1);
        final visibleProducts = page == 1 && lowOnly
            ? products.where(isLow).toList()
            : products;
        return Scaffold(
          key: scaffoldKey,
          endDrawer: menuDrawer(),
          appBar: AppBar(
            title: const Text(
              'ĐỒNG PHỤC NGỌC THANH',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            actions: [
              if (wide) Center(child: Text(branchLabel)),
              const SizedBox(width: 16),
              if (wide)
                TextButton.icon(
                  onPressed: () => scaffoldKey.currentState?.openEndDrawer(),
                  icon: const Icon(Icons.menu),
                  label: const Text('Chức năng'),
                )
              else
                IconButton(
                  tooltip: 'Chức năng',
                  onPressed: () => scaffoldKey.currentState?.openEndDrawer(),
                  icon: const Icon(Icons.menu),
                ),
              const SizedBox(width: 8),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: selected < 0 ? 0 : selected,
                  onDestinationSelected: select,
                  destinations: [
                    for (final (_, icon, label) in sections)
                      NavigationDestination(icon: Icon(icon), label: label),
                  ],
                ),
          body: Column(
            children: [
              if (widget.service.session!.mustChangePassword &&
                  !passwordChanged)
                Material(
                  color: const Color(0xfffff4d6),
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber_rounded),
                    title: const Text('Bạn đang dùng mật khẩu ban đầu.'),
                    trailing: TextButton(
                      onPressed: changePassword,
                      child: const Text('Đổi ngay'),
                    ),
                  ),
                ),
              if (widget.service.session!.can(Permission.configure) &&
                  widget.service.syncEngine != null)
                CloudUsagePage(
                  api: widget.service.syncEngine!.api,
                  compact: true,
                ),
              Expanded(
                child: Row(
                  children: [
                    if (wide)
                      NavigationRail(
                        extended: true,
                        selectedIndex: selected < 0 ? 0 : selected,
                        onDestinationSelected: select,
                        destinations: [
                          for (final (_, icon, label) in sections)
                            NavigationRailDestination(
                              icon: Icon(icon),
                              label: Text(label),
                            ),
                        ],
                      ),
                    Expanded(
                      child: page == 2 && canSell
                          ? PosPage(service: widget.service)
                          : page == 3 && canSell
                          ? InvoicesPage(service: widget.service)
                          : page == 4
                          ? EmployeesPage(service: widget.service)
                          : Padding(
                              padding: EdgeInsets.all(wide ? 28 : 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    spacing: 20,
                                    runSpacing: 16,
                                    children: [
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            page == 0
                                                ? 'Danh mục sản phẩm'
                                                : 'Kho hàng chi nhánh',
                                            style: const TextStyle(
                                              fontSize: 28,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            page == 0
                                                ? 'Đồng phục cho từng mùa, từng năm học'
                                                : 'Mọi thay đổi đều được ghi vào sổ cái kho',
                                            style: const TextStyle(
                                              color: Color(0xff64748b),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (canCatalog && page == 0)
                                        FilledButton.icon(
                                          onPressed: addProduct,
                                          icon: const Icon(Icons.add),
                                          label: const Text('Thêm sản phẩm'),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 24),
                                  TextField(
                                    controller: searchController,
                                    onChanged: (value) {
                                      search = value;
                                      refresh();
                                    },
                                    decoration: InputDecoration(
                                      hintText: 'Tìm tên, mã sản phẩm hoặc quét mã vạch…',
                                      prefixIcon: const Icon(Icons.search),
                                      suffixIcon: IconButton(
                                        tooltip: 'Tải lại',
                                        onPressed: refresh,
                                        icon: const Icon(Icons.refresh),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  if (page == 1)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: FilterChip(
                                        label: Text(
                                          'Chỉ hàng sắp hết (${products.where(isLow).length})',
                                        ),
                                        selected: lowOnly,
                                        onSelected: (v) =>
                                            setState(() => lowOnly = v),
                                      ),
                                    ),
                                  if (loading) const LinearProgressIndicator(),
                                  if (error != null)
                                    Text(
                                      error!,
                                      style: const TextStyle(color: Colors.red),
                                    ),
                                  Expanded(
                                    child: visibleProducts.isEmpty && !loading
                                        ? Center(
                                            child: Text(
                                              page == 1 && lowOnly
                                                  ? 'Không có hàng sắp hết.'
                                                  : search.isNotEmpty
                                                  ? 'Không tìm thấy sản phẩm phù hợp.'
                                                  : 'Chưa có sản phẩm.',
                                            ),
                                          )
                                        : page == 1
                                        ? SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: SingleChildScrollView(
                                              child: DataTable(
                                                columns: [
                                                  for (final title in [
                                                    'Sản phẩm',
                                                    'Size',
                                                    'Màu',
                                                    'Mã vạch',
                                                    'Tồn thực',
                                                    'Cảnh báo',
                                                    'Thao tác',
                                                  ])
                                                    DataColumn(
                                                      label: Text(title),
                                                    ),
                                                ],
                                                rows: [
                                                  for (final product
                                                      in visibleProducts)
                                                    DataRow(
                                                      cells: [
                                                        DataCell(
                                                          Text(
                                                            product['name']
                                                                as String,
                                                          ),
                                                        ),
                                                        DataCell(
                                                          Text(
                                                            product['size']
                                                                as String,
                                                          ),
                                                        ),
                                                        DataCell(
                                                          Text(
                                                            product['color']
                                                                as String,
                                                          ),
                                                        ),
                                                        DataCell(
                                                          Text(
                                                            product['barcode']
                                                                    as String? ??
                                                                '',
                                                          ),
                                                        ),
                                                        DataCell(
                                                          Text(
                                                            '${product['stock']}',
                                                          ),
                                                        ),
                                                        DataCell(
                                                          StockStatus(
                                                            low: isLow(product),
                                                          ),
                                                        ),
                                                        DataCell(
                                                          canStock
                                                              ? TextButton(
                                                                  onPressed: () =>
                                                                      adjust(
                                                                        product,
                                                                      ),
                                                                  child:
                                                                      const Text(
                                                                        'Nhập / điều chỉnh',
                                                                      ),
                                                                )
                                                              : const Text('—'),
                                                        ),
                                                      ],
                                                    ),
                                                ],
                                              ),
                                            ),
                                          )
                                        : GridView.builder(
                                            gridDelegate:
                                                SliverGridDelegateWithMaxCrossAxisExtent(
                                                  maxCrossAxisExtent: 270,
                                                  mainAxisExtent: 262,
                                                  crossAxisSpacing: 16,
                                                  mainAxisSpacing: 16,
                                                ),
                                            itemCount: products.length,
                                            itemBuilder: (context, index) {
                                              final product = products[index];
                                              return Card(
                                                elevation: 0,
                                                color: Colors.white,
                                                clipBehavior: Clip.antiAlias,
                                                child: Padding(
                                                  padding: const EdgeInsets.all(
                                                    16,
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      if (canCatalog)
                                                        Align(
                                                          alignment: Alignment
                                                              .centerRight,
                                                          child: PopupMenuButton<String>(
                                                            tooltip: 'Sửa / ngừng bán',
                                                            onSelected: (action) {
                                                              if (action ==
                                                                  'edit') {
                                                                editVariant(
                                                                  product,
                                                                );
                                                              }
                                                              if (action ==
                                                                  'variant') {
                                                                editVariant(
                                                                  product,
                                                                  true,
                                                                );
                                                              }
                                                              if (action ==
                                                                  'archive') {
                                                                archive(
                                                                  product,
                                                                );
                                                              }
                                                            },
                                                            itemBuilder:
                                                                (_) => const [
                                                                  PopupMenuItem(
                                                                    value:
                                                                        'edit',
                                                                    child: Text(
                                                                      'Chỉnh sửa',
                                                                    ),
                                                                  ),
                                                                  PopupMenuItem(
                                                                    value: 'variant',
                                                                    child: Text(
                                                                      'Thêm size / màu',
                                                                    ),
                                                                  ),
                                                                  PopupMenuItem(
                                                                    value: 'archive',
                                                                    child: Text(
                                                                      'Ngừng bán',
                                                                    ),
                                                                  ),
                                                                ],
                                                          ),
                                                        ),
                                                      Expanded(
                                                        child: Container(
                                                          width:
                                                              double.infinity,
                                                          decoration: BoxDecoration(
                                                            color: const Color(
                                                              0xffedf4ff,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  12,
                                                                ),
                                                          ),
                                                          child: ProductImage(
                                                            service:
                                                                widget.service,
                                                            reference:
                                                                product['image_path']
                                                                    as String?,
                                                            fallback: Icon(
                                                              product['category'] ==
                                                                      'Mũ'
                                                                  ? Icons
                                                                        .sports_baseball
                                                                  : product['category'] ==
                                                                        'Giày'
                                                                  ? Icons
                                                                        .sports_soccer
                                                                  : Icons
                                                                        .checkroom,
                                                              size: 52,
                                                              color:
                                                                  const Color(
                                                                    0xff6c95cb,
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(
                                                        height: 12,
                                                      ),
                                                      Text(
                                                        product['name']
                                                            as String,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontSize: 16,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        'Size ${product['size']} · ${product['color']}',
                                                        style: const TextStyle(
                                                          color: Color(
                                                            0xff64748b,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(
                                                        height: 10,
                                                      ),
                                                      Row(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .spaceBetween,
                                                        children: [
                                                          Text(
                                                            vnd.format(
                                                              product['sale_price'],
                                                            ),
                                                            style:
                                                                const TextStyle(
                                                                  color: Color(
                                                                    0xff1763c0,
                                                                  ),
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w800,
                                                                  fontSize: 17,
                                                                ),
                                                          ),
                                                          Text(
                                                            'Còn ${product['stock']}',
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
