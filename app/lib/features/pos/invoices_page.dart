import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../core/local_service.dart';
import '../../core/auth/permissions.dart';
import '../audit/audit_page.dart';
import 'sales_service.dart';
import 'document_pdf.dart';
import '../../core/friendly_error.dart';
import '../../core/format.dart';

class InvoicesPage extends StatefulWidget {
  const InvoicesPage({super.key, required this.service});
  final LocalService service;
  @override
  State<InvoicesPage> createState() => _InvoicesPageState();
}

class _InvoicesPageState extends State<InvoicesPage> {
  late Future<List<Map<String, Object?>>> data;
  String query = '';
  DateTime? day;
  final money = NumberFormat.currency(
    locale: 'vi_VN',
    symbol: '₫',
    decimalDigits: 0,
  );
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() => data = widget.service.invoices(search: query, day: day);

  Future<void> pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: day ?? now,
      firstDate: DateTime(2020),
      lastDate: now,
      helpText: 'Chọn ngày bán',
    );
    if (picked != null && mounted) {
      setState(() {
        day = picked;
        reload();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Hóa đơn bán hàng',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              tooltip: 'Tải lại',
              onPressed: () => setState(reload),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 360,
              child: TextField(
                onChanged: (v) => setState(() {
                  query = v;
                  reload();
                }),
                decoration: const InputDecoration(
                  labelText: 'Tìm theo mã hóa đơn',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            InputChip(
              avatar: const Icon(Icons.event_outlined, size: 18),
              label: Text(
                day == null
                    ? 'Tất cả các ngày'
                    : DateFormat('dd/MM/yyyy').format(day!),
              ),
              onPressed: pickDay,
              onDeleted: day == null
                  ? null
                  : () => setState(() {
                      day = null;
                      reload();
                    }),
              deleteButtonTooltipMessage: 'Bỏ lọc ngày',
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Hiển thị tối đa 300 hóa đơn mới nhất; chọn ngày để xem hóa đơn cũ hơn.',
          style: TextStyle(color: Color(0xff64748b)),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: FutureBuilder(
            future: data,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(friendlyError(snapshot.error!));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.data!.isEmpty) {
                return Center(
                  child: Text(
                    query.trim().isEmpty && day == null
                        ? 'Chưa phát hành hóa đơn.'
                        : 'Không tìm thấy hóa đơn phù hợp.',
                  ),
                );
              }
              return ListView.separated(
                itemCount: snapshot.data!.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final invoice = snapshot.data![index];
                  return Card(
                    elevation: 0,
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: const CircleAvatar(
                        child: Icon(Icons.receipt_long),
                      ),
                      title: Text(
                        '${invoice['code']}${invoice['cancelled'] == 1 ? ' · Đã hủy' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${formatDateTime(invoice['issued_at'])}\n${money.format(invoice['total'])} · Đã thu ${money.format(invoice['paid'])}',
                      ),
                      isThreeLine: true,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.service.session?.can(Permission.audit) ??
                              false)
                            IconButton(
                              tooltip: 'Lịch sử thao tác',
                              icon: const Icon(Icons.history),
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => Scaffold(
                                    appBar: AppBar(
                                      title: Text('Nhật ký ${invoice['code']}'),
                                    ),
                                    body: AuditPage(
                                      service: widget.service,
                                      entityId: invoice['id'] as String,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: 'Xem / lưu PDF',
                            onPressed: () async {
                              try {
                                await showInvoicePdf(
                                  context,
                                  widget.service,
                                  invoice['id'] as String,
                                );
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(friendlyError(e))),
                                  );
                                }
                              }
                            },
                            icon: const Icon(Icons.picture_as_pdf_outlined),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
