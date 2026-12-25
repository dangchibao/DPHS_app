import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/local_service.dart';
import 'package:ngoc_thanh_pos/features/reports/report_service.dart';
import 'package:ngoc_thanh_pos/features/tailoring/tailoring_page.dart';
import 'package:ngoc_thanh_pos/features/tailoring/tailoring_service.dart';
import 'package:ngoc_thanh_pos/features/tailoring/tailoring_rule.dart';
import 'package:ngoc_thanh_pos/features/pos/sales_service.dart';
import 'package:ngoc_thanh_pos/features/debt/debt_service.dart';
import 'package:ngoc_thanh_pos/features/schools/school_service.dart';

import 'fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Đơn may chờ transaction qua nửa đêm kiểm lại ngày hẹn và không cấp mã',
    () async {
      final original = await salesFixture();
      addTearDown(original.db.close);
      var clock = DateTime.utc(2026, 11, 15, 16, 59, 59);
      final s = LocalService(original.db, clock: () => clock)
        ..session = original.session;
      final rule = await s.saveTailoringRule(
        name: 'May đo',
        config: TailoringRule.defaults(),
      );
      final entered = Completer<void>(), release = Completer<void>();
      final blocker = s.db.transaction(() async {
        await s.db.rows('SELECT 1');
        entered.complete();
        await release.future;
      });
      await entered.future;
      final job = s.createTailoring(
        items: [const CartItem('v1', 1)],
        ruleId: rule,
        measurements: {
          for (final k in measurementLabels.keys)
            k: k == 'weight' ? 70000 : 1000,
        },
        options: [],
        dueDate: '2026-11-15',
        notes: '',
        customerName: 'Khách',
        phone: '',
        received: 0,
        method: 'cash',
      );
      final assertion = expectLater(job, throwsArgumentError);
      clock = DateTime.utc(2026, 11, 15, 17);
      release.complete();
      await blocker;
      await assertion;
      expect(
        await s.db.rows("SELECT id FROM documents WHERE type='MR'"),
        isEmpty,
      );
      expect(
        await s.db.rows("SELECT * FROM document_counters WHERE type='MR'"),
        isEmpty,
      );
    },
  );
  test(
    'Phiếu may gắn học sinh dùng đúng phụ huynh và giữ lịch sử trường/lớp',
    () async {
      final s = await salesFixture();
      try {
        final school = await s.saveSchool(
              name: 'Trường mẫu',
              level: 'Tiểu học',
            ),
            schoolClass = await s.saveClass(
              schoolId: school,
              name: '2A',
              year: '2026–2027',
            ),
            student = await s.saveStudent(
              classId: schoolClass,
              code: 'HS-MAY',
              name: 'An',
              parentName: 'Phụ huynh An',
            );
        final rule = await s.saveTailoringRule(
          name: 'May theo số đo',
          config: TailoringRule.defaults(),
        );
        final before = (await s.db.rows('SELECT * FROM customers')).length;
        await s.createTailoring(
          items: [const CartItem('v1', 1)],
          ruleId: rule,
          measurements: {
            for (final k in measurementLabels.keys)
              k: k == 'weight' ? 70000 : 1000,
          },
          options: [],
          dueDate: '2026-11-20',
          notes: '',
          customerName: '',
          phone: '',
          received: 0,
          method: 'cash',
          studentId: student,
        );
        expect((await s.db.rows('SELECT * FROM customers')).length, before);
        expect(
          (await s.studentHistory(student)).single['code'],
          startsWith('MR-'),
        );
        expect((await s.debts()).single['name'], 'Phụ huynh An');
      } finally {
        await s.db.close();
      }
    },
  );
  test('Đơn may snapshot phụ thu, không trừ hàng sẵn; đặt cọc và trạng thái append-only', () async {
    final s = await salesFixture();
    final measurements = {
      for (final key in measurementLabels.keys)
        key: key == 'weight' ? 70000 : 1000,
    };
    try {
      final rule = await s.saveTailoringRule(
        name: 'May theo số đo',
        config: {
          ...TailoringRule.defaults(),
          'base_fee': 20000,
          'options': {
            'rush': {'label': 'May gấp', 'amount': 5000},
          },
        },
      );
      Future<SaleResult> create() => s.createTailoring(
        items: [const CartItem('v1', 2)],
        ruleId: rule,
        measurements: measurements,
        options: ['rush'],
        dueDate: '2026-11-20',
        notes: 'Rộng hơn ở vai',
        customerName: 'Phụ huynh may',
        phone: '0900000000',
        received: 50000,
        method: 'cash',
        commandId: 'mr-test',
        expectedTotal: 250000,
      );
      final doc = await create();
      expect(doc.code, 'MR-CN01-A2-20261115-001');
      expect(doc.total, 250000);
      expect(
        (await s.db.rows('SELECT quantity FROM stock_balances'))
            .single['quantity'],
        10,
      );
      expect(
        (await s.db.rows("SELECT * FROM stock_movements WHERE document_id=?", [
          doc.id,
        ])),
        isEmpty,
      );
      expect((await s.debts()).single['balance'], 200000);
      await s.saveTailoringRule(
        id: rule,
        name: 'Bảng mới',
        config: {...TailoringRule.defaults(), 'base_fee': 30000},
      );
      expect((await create()).code, doc.code);
      await expectLater(
        s.advanceTailoring(
          documentId: doc.id,
          nextStatus: 2,
          reason: 'Sai thứ tự',
        ),
        throwsStateError,
      );
      final event = await s.advanceTailoring(
        documentId: doc.id,
        nextStatus: 1,
        reason: 'Chuyển thợ',
        commandId: 'step1',
      );
      expect(
        await s.advanceTailoring(
          documentId: doc.id,
          nextStatus: 1,
          reason: 'Chuyển thợ',
          commandId: 'step1',
        ),
        event,
      );
      await s.advanceTailoring(
        documentId: doc.id,
        nextStatus: 2,
        reason: 'Kiểm tra xong',
      );
      await s.collectDebt(
        documentId: doc.id,
        amount: 200000,
        method: 'bank',
        note: 'Tất toán may',
      );
      await s.advanceTailoring(
        documentId: doc.id,
        nextStatus: 3,
        reason: 'Phụ huynh đã nhận',
      );
      expect((await s.tailoringOrders()).single['status'], 3);
      expect((await s.tailoringOrders()).single['debt'], 0);
      expect((await s.db.rows('SELECT * FROM document_events')).length, 3);
      await expectLater(
        s.advanceTailoring(
          documentId: doc.id,
          nextStatus: 2,
          reason: 'Lùi trạng thái',
        ),
        throwsStateError,
      );
    } finally {
      await s.db.close();
    }
  });

  /// Ghi các dòng của phiếu hủy như khi máy đồng bộ kéo về từ quầy Web.
  Future<void> cancelFromWeb(LocalService s, String order) async {
    final line = (await s.db.rows(
      'SELECT id,quantity FROM invoice_lines WHERE document_id=?',
      [order],
    )).single;
    final source = (await s.db.rows('SELECT * FROM documents WHERE id=?', [
      order,
    ])).single;
    const at = '2026-11-15T06:00:00.000Z';
    await s.db.transaction(() async {
      await s.db.execute(
        "INSERT INTO documents(id,store_id,device_id,type,kind,code,issued_at,user_id,customer_id,original_id,subtotal,discount,total,school_year,metadata_json) VALUES('dt',?,?,'DT','return','DT-CN01-WEB-20261115-001',?,?,?,?,20000,0,20000,?,'{\"void_original\":true,\"deposit_kept\":30000}')",
        [
          source['store_id'],
          source['device_id'],
          at,
          source['user_id'],
          source['customer_id'],
          order,
          source['school_year'],
        ],
      );
      await s.db.execute(
        "INSERT INTO return_lines VALUES('rl',?,'dt',?,?,170000,0)",
        [source['store_id'], line['id'], line['quantity']],
      );
      await s.db.execute(
        "INSERT INTO receivable_adjustments VALUES('ra',?,?,?,'dt',-150000,?)",
        [source['store_id'], source['customer_id'], order, at],
      );
      await s.db.execute(
        "INSERT INTO document_events VALUES('void',?,?,'CANCELLED','dt','Khách đổi ý',?,?)",
        [source['store_id'], order, source['user_id'], at],
      );
    });
  }

  Future<String> orderOf(LocalService s) async {
    final rule = await s.saveTailoringRule(
      name: 'May theo số đo',
      config: TailoringRule.defaults(),
    );
    final order = await s.createTailoring(
      items: [const CartItem('v1', 2)],
      ruleId: rule,
      measurements: {
        for (final k in measurementLabels.keys) k: k == 'weight' ? 70000 : 1000,
      },
      options: [],
      dueDate: '2026-11-15',
      notes: '',
      customerName: 'Phụ huynh may',
      phone: '0900000000',
      received: 50000,
      method: 'cash',
    );
    return order.id;
  }

  test(
    'Đơn may bị hủy ở quầy Web: máy hiện đã hủy, hết nợ, không chuyển bước',
    () async {
      final s = await salesFixture();
      try {
        final order = await orderOf(s);
        await s.advanceTailoring(
          documentId: order,
          nextStatus: 1,
          reason: 'Chuyển thợ',
        );
        await cancelFromWeb(s, order);
        final row = (await s.tailoringOrders()).single;
        expect([row['cancelled'], row['status'], row['debt']], [1, 1, 0]);
        expect(await s.debts(), isEmpty);
        await expectLater(
          s.advanceTailoring(
            documentId: order,
            nextStatus: 2,
            reason: 'Kiểm tra xong',
          ),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'lý do',
              contains('hủy'),
            ),
          ),
        );
        // Cơ sở dữ liệu cũng tự chặn, không chỉ dựa vào mã ứng dụng.
        await expectLater(
          s.db.execute(
            "INSERT INTO document_events SELECT 'late',store_id,document_id,'TAILOR_READY',NULL,'Xong',user_id,created_at FROM document_events WHERE id='void'",
          ),
          throwsA(predicate((e) => '$e'.contains('TAILOR_CANCELLED'))),
        );
        final report = await s.localReport(
          ReportRange('2026-11-15', '2026-11-15'),
        );
        expect(report.tables['Đơn may riêng']!.rows.single[3], 'Đã hủy');
        expect(report.totals['revenue'], BigInt.from(30000));
        expect(report.totals['cost'], BigInt.zero);
      } finally {
        await s.db.close();
      }
    },
  );

  test(
    'Đơn may đã giao khách thì phiếu hủy từ nơi khác không ghi được',
    () async {
      final s = await salesFixture();
      try {
        final order = await orderOf(s);
        for (var step = 1; step <= 3; step++) {
          await s.advanceTailoring(
            documentId: order,
            nextStatus: step,
            reason: 'Bước $step',
          );
        }
        await expectLater(
          cancelFromWeb(s, order),
          throwsA(predicate((e) => '$e'.contains('TAILOR_HANDED_OVER'))),
        );
        expect(
          await s.db.rows("SELECT id FROM documents WHERE id='dt'"),
          isEmpty,
        );
        expect((await s.tailoringOrders()).single['cancelled'], 0);
      } finally {
        await s.db.close();
      }
    },
  );

  testWidgets('Danh sách đơn may trên máy ghi Đã hủy và bỏ nút chuyển bước', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    // Lập đơn có chờ thật, đồng hồ giả của testWidgets không tự chạy tới.
    final s = (await t.runAsync(() async {
      final s = await salesFixture();
      await cancelFromWeb(s, await orderOf(s));
      return s;
    }))!;
    addTearDown(s.db.close);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TailoringPage(service: s)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('· Đã hủy'), findsOneWidget);
    expect(find.textContaining('Sang: '), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
