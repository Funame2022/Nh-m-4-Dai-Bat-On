import 'dart:convert';

import 'package:buscare_admin/screens/dashboard_screen.dart';
import 'package:buscare_admin/screens/login_screen.dart';
import 'package:buscare_admin/screens/people_screen.dart';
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

const Map<String, dynamic> _parent = {
  'id': 5,
  'ho_ten': 'Phụ Huynh Cũ',
  'email': 'phuhuynh@example.com',
  'dang_hoat_dong': true,
  'sdt': '0901111222',
  'hoc_sinh_ids': [1],
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Phụ huynh: vô hiệu hóa hủy trước rồi xác nhận DELETE', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (request.url.path == '/api/quan-ly/phu-huynh') {
        if (request.method == 'GET') return _json([_parent]);
        return _json({});
      }
      if (request.method == 'DELETE' &&
          request.url.path == '/api/quan-ly/phu-huynh/5') {
        return _json({});
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: PeopleScreen())),
      );
      await tester.pumpAndSettle();
      expect(find.text('Phụ Huynh Cũ'), findsOneWidget);

      // Hủy lần đầu: chưa được gửi DELETE.
      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Khóa tài khoản'));
      await tester.pumpAndSettle();
      expect(find.text('Khóa tài khoản'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(calls.where((r) => r.method == 'DELETE'), isEmpty);

      // Xác nhận: đúng một DELETE và tải lại danh sách.
      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Khóa tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Khóa'));
      await tester.pumpAndSettle();
      final deletes = calls
          .where(
            (r) =>
                r.method == 'DELETE' &&
                r.url.path == '/api/quan-ly/phu-huynh/5',
          )
          .toList();
      expect(deletes, hasLength(1));
      expect(
        calls
            .where(
              (r) =>
                  r.method == 'GET' && r.url.path == '/api/quan-ly/phu-huynh',
            )
            .length,
        2,
        reason: 'Sau khi vô hiệu hóa phải tải lại danh sách phụ huynh',
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Đăng nhập: đăng nhập thành công gọi callback, không lỗi', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (request.method == 'POST' &&
          request.url.path == '/api/auth/dang-nhap') {
        return _json({
          'token': 'token-kiem-thu',
          'nguoiDung': {
            'id': 1,
            'email': 'admin@example.com',
            'hoTen': 'Quản Lý Kiểm Thử',
            'sdt': '0900000000',
            'vaiTro': 'QUAN_LY',
          },
        });
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      var loggedIn = false;
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(onLoginSuccess: () => loggedIn = true)),
      );

      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), 'admin@example.com');
      await tester.enterText(fields.at(1), 'MatKhau123');
      await tester.tap(find.text('Đăng nhập'));
      await tester.pumpAndSettle();

      expect(
        loggedIn,
        isTrue,
        reason: 'Đăng nhập thành công phải gọi callback',
      );
      final posts = calls
          .where(
            (r) => r.method == 'POST' && r.url.path == '/api/auth/dang-nhap',
          )
          .toList();
      expect(posts, hasLength(1));
      expect(jsonDecode(posts.single.body), {
        'email': 'admin@example.com',
        'matKhau': 'MatKhau123',
        'ungDung': 'ADMIN',
        'nenTang': 'android',
      });
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Tổng quan: bấm Thử lại sau lỗi 500 tải lại thành công', (
    tester,
  ) async {
    final calls = <http.Request>[];
    var thongKeGets = 0;
    final client = MockClient((request) async {
      calls.add(request);
      final path = request.url.path;
      if (path == '/api/quan-ly/thong-ke') {
        thongKeGets += 1;
        if (thongKeGets == 1) {
          return _json({'loi': 'thử lại'}, 500);
        }
        return _json({
          'tong_xe': 2,
          'tong_tuyen': 1,
          'tong_hoc_sinh': 10,
          'tong_chuyen_ngay': 3,
          'chuyen_hoan_thanh': 1,
          'so_da_len_xe': 5,
        });
      }
      if (path == '/api/van-hanh/chuyen-hom-nay') return _json([]);
      if (path == '/api/quan-ly/thong-bao-nhan-vien') return _json([]);
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: DashboardScreen())),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('thử lại'),
        findsOneWidget,
        reason: 'Lỗi máy chủ phải hiển thị trong ErrorState',
      );
      expect(find.text('Thử lại'), findsOneWidget);

      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();

      expect(thongKeGets, 2, reason: 'Bấm Thử lại phải gọi lại API');
      expect(
        find.text('Thử lại'),
        findsNothing,
        reason: 'Sau khi tải lại thành công ErrorState phải biến mất',
      );
      expect(find.text('Tổng quan hôm nay'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
