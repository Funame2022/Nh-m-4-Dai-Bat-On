import 'dart:convert';

import 'package:buscare_admin/screens/fleet_screen.dart';
import 'package:buscare_admin/screens/people_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(800, 1200);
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

  testWidgets('mở khóa tài xế theo ID hồ sơ khi thiếu nguoi_dung_id', (
    tester,
  ) async {
    final calls = <http.Request>[];
    var driverGets = 0;
    final client = MockClient((request) async {
      calls.add(request);
      if (request.url.path == '/api/quan-ly/tai-xe') {
        driverGets += 1;
        return _json([
          {
            'id': 3,
            'ho_ten': 'Tài xế khóa',
            'email': 'driver@example.com',
            'dang_hoat_dong': driverGets > 1,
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
      await tester.tap(find.text('Mở khóa tài khoản'));
      await tester.pumpAndSettle();
      expect(find.text('Mở khóa tài khoản'), findsOneWidget);
      await tester.tap(find.text('Mở khóa'));
      await tester.pumpAndSettle();

      expect(
        calls.where(
          (r) =>
              r.method == 'PATCH' &&
              r.url.path == '/api/quan-ly/tai-xe/3/mo-khoa',
        ),
        hasLength(1),
      );
      expect(driverGets, 2);
      expect(find.textContaining('Hoạt động'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('mở khóa bảo mẫu theo ID hồ sơ khi thiếu nguoi_dung_id', (
    tester,
  ) async {
    final calls = <http.Request>[];
    var caregiverGets = 0;
    final client = MockClient((request) async {
      calls.add(request);
      if (request.url.path == '/api/quan-ly/bao-mau') {
        caregiverGets += 1;
        return _json([
          {
            'id': 5,
            'ho_ten': 'Bảo mẫu khóa',
            'email': 'caregiver@example.com',
            'dang_hoat_dong': caregiverGets > 1,
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const FleetScreen());
      await tester.tap(find.text('Bảo mẫu'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở khóa tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở khóa'));
      await tester.pumpAndSettle();

      expect(
        calls.where(
          (r) =>
              r.method == 'PATCH' &&
              r.url.path == '/api/quan-ly/bao-mau/5/mo-khoa',
        ),
        hasLength(1),
      );
      expect(caregiverGets, 2);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('mở khóa phụ huynh dùng id khi thiếu nguoi_dung_id', (
    tester,
  ) async {
    final calls = <http.Request>[];
    var parentGets = 0;
    final client = MockClient((request) async {
      calls.add(request);
      if (request.url.path == '/api/quan-ly/phu-huynh') {
        parentGets += 1;
        return _json([
          {
            'id': 40,
            'ho_ten': 'Phụ huynh khóa',
            'email': 'parent@example.com',
            'dang_hoat_dong': parentGets > 1,
            'hoc_sinh_ids': [],
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const PeopleScreen());
      expect(find.textContaining('Đã khóa'), findsOneWidget);
      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở khóa tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mở khóa'));
      await tester.pumpAndSettle();

      expect(
        calls.where(
          (r) =>
              r.method == 'PATCH' &&
              r.url.path == '/api/quan-ly/tai-khoan/40/mo-khoa',
        ),
        hasLength(1),
      );
      expect(parentGets, 2);
      expect(find.textContaining('Hoạt động'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('đặt lại mật khẩu sinh một lần, không đổi trạng thái khóa', (
    tester,
  ) async {
    const temporaryPassword = 'AbCdEf0123456789_-ab3456';
    final calls = <http.Request>[];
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
      calls.add(request);
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([
          {
            'id': 3,
            'nguoi_dung_id': 11,
            'ho_ten': 'Tài xế khóa',
            'email': 'driver@example.com',
            'dang_hoat_dong': false,
          },
        ]);
      }
      if (request.url.path == '/api/quan-ly/tai-khoan/11/dat-lai-mat-khau') {
        return _json({
          'matKhauTam': temporaryPassword,
          'taiKhoan': {'dang_hoat_dong': false},
        });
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
      await tester.tap(find.text('Đặt lại mật khẩu'));
      await tester.pumpAndSettle();

      expect(find.textContaining('vẫn bị khóa'), findsOneWidget);
      await tester.tap(find.text('Tạo mật khẩu tạm'));
      await tester.pumpAndSettle();

      final resetRequests = calls.where(
        (request) =>
            request.method == 'PATCH' &&
            request.url.path == '/api/quan-ly/tai-khoan/11/dat-lai-mat-khau',
      );
      expect(resetRequests, hasLength(1));
      expect(find.byKey(const Key('temporary-password')), findsOneWidget);
      expect(find.text(temporaryPassword), findsOneWidget);
      expect(clipboardText, isNull);

      await tester.tap(find.text('Sao chép'));
      await tester.pumpAndSettle();
      expect(clipboardText, temporaryPassword);

      await tester.tap(find.text('Đóng'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('temporary-password')), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('hủy đặt lại mật khẩu không gửi PATCH', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([
          {
            'id': 3,
            'nguoi_dung_id': 11,
            'ho_ten': 'Tài xế',
            'email': 'driver@example.com',
            'dang_hoat_dong': true,
          },
        ]);
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const FleetScreen());
      await tester.tap(find.text('Tài xế'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đặt lại mật khẩu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();

      expect(calls.where((request) => request.method == 'PATCH'), isEmpty);
      expect(find.byKey(const Key('temporary-password')), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('lỗi đặt lại mật khẩu không hiển thị mật khẩu tạm', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([
          {
            'id': 3,
            'nguoi_dung_id': 11,
            'ho_ten': 'Tài xế',
            'email': 'driver@example.com',
            'dang_hoat_dong': true,
          },
        ]);
      }
      if (request.url.path == '/api/quan-ly/tai-khoan/11/dat-lai-mat-khau') {
        return _json({
          'maLoi': 'LOI_HE_THONG',
          'loi': 'Không thể đặt lại mật khẩu lúc này.',
        }, 500);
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
      await tester.tap(find.text('Đặt lại mật khẩu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tạo mật khẩu tạm'));
      await tester.pumpAndSettle();

      expect(find.text('Không thể đặt lại mật khẩu lúc này.'), findsOneWidget);
      expect(find.byKey(const Key('temporary-password')), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('thiếu nguoi_dung_id thì không gửi yêu cầu đặt lại', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([
          {
            'id': 3,
            'ho_ten': 'Tài xế cũ',
            'email': 'driver@example.com',
            'dang_hoat_dong': false,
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
      await tester.tap(find.text('Đặt lại mật khẩu'));
      await tester.pumpAndSettle();

      expect(
        find.text('Không xác định được tài khoản cần đặt lại mật khẩu.'),
        findsOneWidget,
      );
      expect(calls.where((request) => request.method == 'PATCH'), isEmpty);
      expect(find.text('Tạo mật khẩu tạm'), findsNothing);
    }, () => client);
  });
}
