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

  testWidgets('nút đăng nhập giữ nhãn, hiện loading và bị vô hiệu khi đang gửi', (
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

      expect(find.text('Đang đăng nhập…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final nut = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(nut.onPressed, isNull);

      phanHoi.complete(
        http.Response(
          jsonEncode({'loi': 'Email hoặc mật khẩu không đúng.'}),
          401,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('ĐĂNG NHẬP'), findsOneWidget);
      expect(find.text('Đang đăng nhập…'), findsNothing);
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
