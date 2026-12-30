import 'dart:convert';

import 'package:buscare_admin/screens/approvals_screen.dart';
import 'package:buscare_admin/screens/fleet_screen.dart';
import 'package:buscare_admin/screens/routes_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Map<String, String> _jsonHeaders = {
  'content-type': 'application/json; charset=utf-8',
};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: _jsonHeaders);

const Map<String, dynamic> _vehicle = {
  'id': 1,
  'bien_so': '51A-12345',
  'suc_chua': 29,
  'han_dang_kiem': '2027-01-01',
};

const Map<String, dynamic> _driver = {
  'id': 2,
  'ho_ten': 'Tài xế Một',
  'email': 'taixe1@example.com',
  'dang_hoat_dong': true,
};

const Map<String, dynamic> _caregiver = {
  'id': 3,
  'ho_ten': 'Bảo mẫu Một',
  'email': 'baomau1@example.com',
  'dang_hoat_dong': true,
};

const Map<String, dynamic> _leave = {
  'id': 7,
  'ho_ten': 'Tài xế Một',
  'vai_tro': 'TAI_XE',
  'tu_ngay': '2026-12-20',
  'den_ngay': '2026-12-21',
  'ly_do': 'Việc gia đình',
};

const Map<String, dynamic> _createdRoute = {
  'id': 10,
  'ten_tuyen': 'Tuyến Số Một',
  'bien_so': '51A-12345',
  'ten_tai_xe': 'Tài xế Một',
  'ten_bao_mau': null,
};

Future<void> _drainSnackBars(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
    'FleetScreen Xe: sửa biển số gửi PUT và không lỗi controller bị dispose',
    (tester) async {
      final calls = <http.Request>[];
      final client = MockClient((request) async {
        calls.add(request);
        final path = request.url.path;
        if (path == '/api/quan-ly/xe' && request.method == 'GET') {
          return _json([_vehicle]);
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: FleetScreen())),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('51A-12345'),
          findsOneWidget,
          reason: 'Danh sách xe phải tải từ GET /api/quan-ly/xe',
        );

        await tester.tap(find.byTooltip('Thao tác xe'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sửa xe'));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Mở dialog Sửa xe không được ném FlutterError',
        );

        final fields = find.byType(TextField);
        expect(
          fields,
          findsNWidgets(3),
          reason: 'Dialog Sửa xe có biển số, sức chứa, hạn đăng kiểm',
        );
        await tester.enterText(fields.at(0), '51A-99999');

        await tester.tap(find.text('Lưu'));
        await tester.pumpAndSettle();

        expect(
          tester.takeException(),
          isNull,
          reason:
              'Đóng dialog sau khi controller bị dispose không được ném '
              '"A TextEditingController was used after being disposed"',
        );

        final puts = calls.where((r) => r.method == 'PUT').toList();
        expect(
          puts,
          hasLength(1),
          reason: 'Lưu xe phải gửi đúng một PUT /api/quan-ly/xe/:id',
        );
        expect(puts.single.url.path, '/api/quan-ly/xe/1');
        expect(jsonDecode(puts.single.body)['bienSo'], '51A-99999');
      }, () => client);
    },
  );

  testWidgets(
    'FleetScreen Bảo mẫu: vô hiệu hóa gửi DELETE, tải lại, không lỗi setState',
    (tester) async {
      var caregiverGets = 0;
      var deletes = 0;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/quan-ly/bao-mau' && request.method == 'GET') {
          caregiverGets += 1;
          return _json(caregiverGets == 1 ? [_caregiver] : []);
        }
        if (path == '/api/quan-ly/bao-mau/3' && request.method == 'DELETE') {
          deletes += 1;
          return _json({});
        }
        return _json([]);
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: FleetScreen())),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Bảo mẫu'));
        await tester.pumpAndSettle();
        expect(find.text('Bảo mẫu Một'), findsOneWidget);

        await tester.tap(find.byTooltip('Thao tác tài khoản'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Khóa tài khoản'));
        await tester.pumpAndSettle();
        expect(find.text('Khóa tài khoản'), findsOneWidget);

        await tester.tap(find.text('Khóa'));
        await tester.pumpAndSettle();

        expect(
          tester.takeException(),
          isNull,
          reason:
              'Callback setState sau khi xóa không được trả về Future/'
              'ném FlutterError',
        );
        expect(
          deletes,
          1,
          reason: 'Vô hiệu hóa phải gửi DELETE /api/quan-ly/bao-mau/:id',
        );
        expect(
          caregiverGets,
          2,
          reason: 'Sau DELETE phải tải lại danh sách bảo mẫu',
        );
        expect(
          find.textContaining('setState() callback argument returned a Future'),
          findsNothing,
          reason:
              'Reload bảo mẫu không được để lỗi setState trả về Future '
              'hiện lên màn hình',
        );
        expect(
          find.text('Chưa có bảo mẫu'),
          findsOneWidget,
          reason: 'Sau khi vô hiệu hóa, danh sách phải được tải lại và rỗng',
        );
      }, () => client);
    },
  );

  testWidgets('RoutesScreen: tạo tuyến gửi POST và không lỗi controller', (
    tester,
  ) async {
    final calls = <http.Request>[];
    var routeGets = 0;
    final client = MockClient((request) async {
      calls.add(request);
      final path = request.url.path;
      switch (path) {
        case '/api/quan-ly/tuyen':
          if (request.method == 'POST') return _json({}, 201);
          routeGets += 1;
          return _json(routeGets == 1 ? [] : [_createdRoute]);
        case '/api/quan-ly/xe':
          return _json([_vehicle]);
        case '/api/quan-ly/tai-xe':
          return _json([_driver]);
        case '/api/quan-ly/bao-mau':
          return _json([_caregiver]);
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: RoutesScreen())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chưa có tuyến'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add_road));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Mở dialog Thêm tuyến không được ném FlutterError',
      );
      expect(find.text('Thêm tuyến'), findsOneWidget);

      final nameField = find.byType(TextField).first;
      await tester.enterText(nameField, 'Tuyến Số Một');

      final dropdowns = find.byType(DropdownButtonFormField<int>);
      expect(dropdowns, findsNWidgets(2));

      await tester.tap(dropdowns.at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('51A-12345').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<int>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tài xế Một').last);
      await tester.pumpAndSettle();

      // Giữ focus ở ô tên tuyến để dialog đóng khi controller đã bị dispose.
      await tester.tap(nameField);
      await tester.pump();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final posts = calls
          .where(
            (r) => r.method == 'POST' && r.url.path == '/api/quan-ly/tuyen',
          )
          .toList();
      expect(
        posts,
        hasLength(1),
        reason: 'Tạo tuyến phải gửi POST /api/quan-ly/tuyen',
      );
      final body = jsonDecode(posts.single.body) as Map<String, dynamic>;
      expect(body['tenTuyen'], 'Tuyến Số Một');
      expect(body['xeId'], 1);
      expect(body['taiXeId'], 2);

      expect(
        tester.takeException(),
        isNull,
        reason:
            'Đóng dialog tuyến sau khi controller bị dispose không được '
            'ném FlutterError',
      );

      await _drainSnackBars(tester);
      expect(
        find.textContaining('setState() callback argument returned a Future'),
        findsNothing,
        reason:
            'Reload tuyến không được để lỗi setState trả về Future '
            'hiện lên màn hình',
      );
      expect(
        routeGets,
        2,
        reason: 'Sau khi tạo, danh sách tuyến phải được tải lại',
      );
      expect(
        find.text('Tuyến Số Một'),
        findsOneWidget,
        reason: 'Tuyến vừa tạo phải xuất hiện sau khi tải lại',
      );
    }, () => client);
  });

  testWidgets('ApprovalsScreen: duyệt nghỉ phép gửi PATCH và không lỗi', (
    tester,
  ) async {
    final calls = <http.Request>[];
    var getCount = 0;
    final client = MockClient((request) async {
      calls.add(request);
      final path = request.url.path;
      if (path == '/api/quan-ly/nghi-phep' && request.method == 'GET') {
        getCount += 1;
        return _json(getCount == 1 ? [_leave] : []);
      }
      if (path == '/api/quan-ly/nghi-phep/7/duyet' &&
          request.method == 'PATCH') {
        return _json({});
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ApprovalsScreen())),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Tài xế Một'), findsOneWidget);

      await tester.tap(find.text('Duyệt'));
      await tester.pumpAndSettle();

      expect(
        tester.takeException(),
        isNull,
        reason: 'Duyệt nghỉ phép rồi tải lại không được ném FlutterError',
      );

      final patches = calls
          .where(
            (r) =>
                r.method == 'PATCH' &&
                r.url.path == '/api/quan-ly/nghi-phep/7/duyet',
          )
          .toList();
      expect(
        patches,
        hasLength(1),
        reason: 'Duyệt phải gửi PATCH /api/quan-ly/nghi-phep/:id/duyet',
      );
      expect(jsonDecode(patches.single.body)['trangThai'], 'APPROVED');
      await _drainSnackBars(tester);
      expect(
        find.textContaining('setState() callback argument returned a Future'),
        findsNothing,
        reason:
            'Reload nghỉ phép không được để lỗi setState trả về Future '
            'hiện lên màn hình',
      );
      expect(getCount, 2, reason: 'Sau duyệt phải tải lại danh sách');
      expect(
        find.textContaining('Tài xế Một'),
        findsNothing,
        reason: 'Sau khi duyệt, danh sách chờ duyệt phải được tải lại',
      );
    }, () => client);
  });
}
