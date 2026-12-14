import 'package:buscare_admin/screens/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('hiển thị lỗi kết nối khi máy chủ từ chối kết nối', (
    tester,
  ) async {
    final client = MockClient((request) async {
      throw http.ClientException('Connection refused', request.url);
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(onLoginSuccess: () {})),
      );

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'admin@example.com',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'MatKhauThuNghiem123!',
      );

      await tester.tap(find.text('Đăng nhập'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.textContaining('Không thể kết nối máy chủ'), findsOneWidget);
    }, () => client);
  });
}
