import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ngoc_thanh_pos/core/sync/cloud_api.dart';
import 'package:ngoc_thanh_pos/features/employees/employees_page.dart';

class _Api extends CloudApi {
  _Api() : super('https://fixture.test') {
    currentUserId = 'me';
  }
  final resets = <(String, String)>[];
  final posts = <Map<String, Object?>>[];
  final saved = <Map<String, Object?>>[];
  @override
  Future<Map<String, Object?>> saveStaff(Map<String, Object?> input) async {
    saved.add(input);
    return {'ok': true, 'id': input['id']};
  }

  @override
  Future<Map<String, Object?>> send(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
    String? tokenOverride,
  }) async {
    if (path == '/management') {
      if (body != null) {
        posts.add(body);
        return {'ok': true};
      }
      return {
        'stores': [
          {'id': 's1', 'code': 'NT-CN01', 'name': 'Chi nhánh 1', 'active': 1},
          {'id': 's2', 'code': 'NT-CN02', 'name': 'Chi nhánh 2', 'active': 1},
        ],
      };
    }
    return _staff;
  }

  static const _staff = {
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
      MaterialApp(
        home: Scaffold(body: EmployeesPage.online(api: api)),
      ),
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

  testWidgets('Chủ tạo tài khoản làm ở hai cửa hàng trong một lần', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _Api();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EmployeesPage.online(api: api, storeId: 's1'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm tài khoản'));
    await tester.pumpAndSettle();
    expect(find.text('Làm thêm ở cửa hàng'), findsOneWidget);
    // Cửa hàng đang đăng nhập không nằm trong danh sách chọn thêm.
    expect(find.text('Chi nhánh 1'), findsNothing);
    Finder field(String label) => find.widgetWithText(TextField, label);
    await tester.enterText(
      field('Email hoặc tên đăng nhập'),
      'chu3@example.test',
    );
    await tester.enterText(field('Họ tên'), 'Chủ 3');
    await tester.enterText(
      field('Mật khẩu (tối thiểu 10 ký tự)'),
      'mat-khau-chu-3',
    );
    await tester.tap(find.text('Chi nhánh 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
    await tester.pumpAndSettle();
    expect(api.saved.single['username'], 'chu3@example.test');
    final id = api.saved.single['id'];
    expect(id, isA<String>());
    expect(api.posts.single, containsPair('action', 'assign_staff'));
    expect(api.posts.single, containsPair('store_id', 's2'));
    expect(api.posts.single, containsPair('user_id', id));
    expect(
      find.textContaining('Đã tạo tài khoản chu3@example.test'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 1));
  });
}
