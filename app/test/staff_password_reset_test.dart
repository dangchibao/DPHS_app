import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/employees/employees_page.dart';

class _Api extends CloudApi {
  _Api() : super('https://fixture.test') {
    currentUserId = 'me';
  }
  final resets = <(String, String)>[];
  @override
  Future<Map<String, Object?>> send(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async => {
    'users': [
      {
        'id': 'me',
        'username': 'chu@example.test',
        'display_name': 'Chủ',
        'active': 1,
        'role': 'owner',
      },
      {
        'id': 'u2',
        'username': 'thungan',
        'display_name': 'Thu ngân Lan',
        'active': 1,
        'role': 'cashier',
      },
    ],
  };
  @override
  Future<Map<String, Object?>> resetStaffPassword(
    String userId,
    String password,
  ) async {
    resets.add((userId, password));
    return {'ok': true};
  }
}

void main() {
  testWidgets('Chủ đặt lại mật khẩu nhân viên, không có nút cho chính mình', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _Api();
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: EmployeesPage.online(api: api))),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Đặt lại mật khẩu'), findsOneWidget);
    await tester.tap(find.byTooltip('Đặt lại mật khẩu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Thu ngân Lan'), findsWidgets);
    Finder field(String label) => find.widgetWithText(TextField, label);
    await tester.enterText(field('Mật khẩu mới (tối thiểu 10 ký tự)'), 'ngan');
    await tester.tap(find.widgetWithText(FilledButton, 'Đặt lại'));
    await tester.pumpAndSettle();
    expect(find.text('Mật khẩu mới tối thiểu 10 ký tự.'), findsOneWidget);
    await tester.enterText(
      field('Mật khẩu mới (tối thiểu 10 ký tự)'),
      'mat-khau-moi-01',
    );
    await tester.enterText(field('Nhập lại mật khẩu mới'), 'mat-khau-moi-02');
    await tester.tap(find.widgetWithText(FilledButton, 'Đặt lại'));
    await tester.pumpAndSettle();
    expect(find.text('Hai lần nhập chưa trùng nhau.'), findsOneWidget);
    expect(api.resets, isEmpty);
    await tester.enterText(field('Nhập lại mật khẩu mới'), 'mat-khau-moi-01');
    await tester.tap(find.widgetWithText(FilledButton, 'Đặt lại'));
    await tester.pumpAndSettle();
    expect(api.resets, [('u2', 'mat-khau-moi-01')]);
    expect(find.text('Đã đặt lại mật khẩu'), findsOneWidget);
  });
}
