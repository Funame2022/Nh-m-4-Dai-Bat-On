import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_bus_client/screens/login_screen.dart';
import 'package:school_bus_client/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
    'nút đăng nhập giữ nhãn, hiện loading và bị vô hiệu khi đang gửi',
    (tester) async {
      final phanHoi = Completer<http.Response>();
      final client = MockClient((_) => phanHoi.future);
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(home: LoginScreen(onLoginSuccess: () {})),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        await tester.enterText(
          find.byType(TextFormField).at(0),
          'ph@example.com',
        );
        await tester.enterText(find.byType(TextFormField).at(1), '12345678');
        await tester.tap(find.text('ĐĂNG NHẬP'));
        await tester.pump();

        expect(find.text('Đang đăng nhập…'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        final nut = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
        expect(nut.onPressed, isNull);

        phanHoi.complete(
          http.Response(
            jsonEncode({
              'maLoi': 'SAI_THONG_TIN_DANG_NHAP',
              'loi': 'Email hoặc mật khẩu không đúng.',
            }),
            401,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('ĐĂNG NHẬP'), findsOneWidget);
        expect(find.text('Đang đăng nhập…'), findsNothing);
        expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
        expect(
          find.text('HTTP 401 · Mã lỗi: SAI_THONG_TIN_DANG_NHAP'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byType(TextFormField).at(0),
          'updated@example.com',
        );
        await tester.pump();
        expect(find.text('Email hoặc mật khẩu không đúng.'), findsNothing);
      }, () => client);
    },
  );

  testWidgets('lỗi tài khoản bị khóa được giữ trong biểu mẫu', (tester) async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'maLoi': 'TAI_KHOAN_BI_KHOA',
          'loi': 'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.',
        }),
        403,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(onLoginSuccess: () {})),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'ph@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '12345678');
      await tester.tap(find.text('ĐĂNG NHẬP'));
      await tester.pump();
      await tester.pump();

      expect(
        find.text('Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.'),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }, () => client);
  });

  testWidgets('timeout chờ tới 90 giây rồi mở lại nút đăng nhập', (
    tester,
  ) async {
    final phanHoi = Completer<http.Response>();
    final client = MockClient((_) => phanHoi.future);
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(onLoginSuccess: () {})),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'ph@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '12345678');
      await tester.tap(find.text('ĐĂNG NHẬP'));
      await tester.pump();

      await tester.pump(const Duration(seconds: 89));
      expect(find.text('Đang đăng nhập…'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(
        find.text('Máy chủ phản hồi quá lâu. Vui lòng thử lại.'),
        findsOneWidget,
      );
      expect(find.text('ĐĂNG NHẬP'), findsOneWidget);
      expect(find.text('Đang đăng nhập…'), findsNothing);
      phanHoi.complete(http.Response('{}', 500));
    }, () => client);
  });

  test('login không cắt khoảng trắng trong mật khẩu', () async {
    late http.Request yeuCau;
    final client = MockClient((request) async {
      yeuCau = request;
      return http.Response(
        jsonEncode({'loi': 'Email hoặc mật khẩu không đúng.'}),
        401,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);

    await http.runWithClient(
      () => ApiService.login('ph@example.com', '  mat khau  '),
      () => client,
    );

    expect(jsonDecode(yeuCau.body)['matKhau'], '  mat khau  ');
  });
}
