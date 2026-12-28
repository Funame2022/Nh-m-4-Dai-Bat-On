import 'dart:convert';

import 'package:buscare_admin/screens/account_detail_screen.dart';
import 'package:buscare_admin/screens/fleet_screen.dart';
import 'package:buscare_admin/screens/people_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('chi tiết tài xế hiện hồ sơ và không hiển thị dữ liệu xác thực', (
    tester,
  ) async {
    await _pump(
      tester,
      const AccountDetailScreen(
        type: AccountType.driver,
        account: {
          'ho_ten': 'Tài xế A',
          'email': 'driver@example.com',
          'sdt': '0900000000',
          'so_gplx': 'GPLX-123',
          'hang_gplx': 'D2',
          'ngay_cap_gplx': '2024-01-01',
          'han_gplx': '2030-01-01',
          'trang_thai_gplx': 'DAT',
          'gplx_lich_su': [
            {
              'trang_thai': 'DAT',
              'hang_gplx': 'D2',
              'tao_luc': '2025-01-01',
              'nguoi_thuc_hien': 'Admin A',
              'ghi_chu': 'Đã đối chiếu giấy phép gốc.',
            },
          ],
          'dang_hoat_dong': true,
          'mat_khau_hash': 'secret-hash',
          'token': 'secret-token',
        },
      ),
    );

    expect(find.text('Tài xế A'), findsOneWidget);
    expect(find.text('GPLX-123'), findsOneWidget);
    expect(find.text('D2'), findsOneWidget);
    expect(find.text('GPLX đã xác minh'), findsOneWidget);
    expect(find.text('2030-01-01'), findsOneWidget);
    expect(find.text('Hoạt động'), findsOneWidget);
    expect(find.text('secret-hash'), findsNothing);
    expect(find.text('secret-token'), findsNothing);
    await tester.tap(find.text('Lịch sử xác minh GPLX'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Thực hiện: Admin A'), findsOneWidget);
    expect(find.textContaining('Đã đối chiếu giấy phép gốc.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chi tiết bảo mẫu hiển thị Chưa cập nhật cho trường rỗng', (
    tester,
  ) async {
    await _pump(
      tester,
      const AccountDetailScreen(
        type: AccountType.caregiver,
        account: {
          'ho_ten': 'Bảo mẫu B',
          'email': '',
          'sdt': null,
          'dang_hoat_dong': false,
        },
      ),
    );

    expect(find.text('Bảo mẫu B'), findsOneWidget);
    expect(find.text('Đã khóa'), findsOneWidget);
    expect(find.text('Chưa cập nhật'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('chi tiết phụ huynh hiển thị các ID học sinh liên kết', (
    tester,
  ) async {
    await _pump(
      tester,
      const AccountDetailScreen(
        type: AccountType.parent,
        account: {
          'ho_ten': 'Phụ huynh C',
          'email': 'parent@example.com',
          'sdt': '0911111111',
          'dang_hoat_dong': true,
          'hoc_sinh_ids': [12, 15],
        },
      ),
    );

    expect(find.text('12, 15'), findsOneWidget);
    expect(find.text('0911111111'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'hai nút tài khoản nằm bên phải cùng hàng; menu sửa không điều hướng',
    (tester) async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/quan-ly/tai-xe') {
          return _json([
            {
              'id': 3,
              'nguoi_dung_id': 11,
              'ho_ten': 'Tên tài xế dài cho kiểm tra co giãn giao diện',
              'email': 'driver@example.com',
              'sdt': '0900000000',
              'dang_hoat_dong': true,
            },
          ]);
        }
        return _json([]);
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await _pump(tester, const FleetScreen());
        await tester.tap(find.text('Tài xế'));
        await tester.pumpAndSettle();

        final menuButton = find.byTooltip('Thao tác tài khoản');
        final detailButton = find.byTooltip('Chi tiết tài khoản');
        final menuRect = tester.getRect(menuButton);
        final detailRect = tester.getRect(detailButton);
        expect(menuRect.right, lessThan(detailRect.left));
        expect(menuRect.center.dy, closeTo(detailRect.center.dy, 2));

        await tester.tap(menuButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sửa thông tin'));
        await tester.pumpAndSettle();
        expect(find.text('Sửa tài xế'), findsOneWidget);
        expect(find.text('Chi tiết Tài xế'), findsNothing);
        await tester.tap(find.text('Hủy'));
        await tester.pumpAndSettle();

        await tester.tap(detailButton);
        await tester.pumpAndSettle();
        expect(find.text('Chi tiết Tài xế'), findsOneWidget);
        expect(find.text('Số GPLX'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byTooltip('Thao tác tài khoản'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets('nút chi tiết phụ huynh mở trang chi tiết tài khoản', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/phu-huynh') {
        return _json([
          {
            'id': 40,
            'nguoi_dung_id': 40,
            'ho_ten': 'Phụ huynh C',
            'email': 'parent@example.com',
            'dang_hoat_dong': true,
            'hoc_sinh_ids': [12],
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const PeopleScreen());
      await tester.tap(find.byTooltip('Chi tiết tài khoản'));
      await tester.pumpAndSettle();

      expect(find.text('Chi tiết Phụ huynh'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byTooltip('Chi tiết tài khoản'), findsOneWidget);
    }, () => client);
  });

  testWidgets('menu sao chép email chỉ chép email tài khoản được chọn', (
    tester,
  ) async {
    String? clipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText =
              (call.arguments as Map<Object?, Object?>)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });

    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([
          {
            'id': 3,
            'nguoi_dung_id': 11,
            'ho_ten': 'Tài xế A',
            'email': 'driver@example.com',
            'dang_hoat_dong': true,
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const FleetScreen());
      await tester.tap(find.text('Tài xế'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sao chép email'));
      await tester.pumpAndSettle();

      expect(clipboardText, 'driver@example.com');
      expect(find.text('Đã sao chép email.'), findsOneWidget);
      expect(find.text('Chi tiết Tài xế'), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
