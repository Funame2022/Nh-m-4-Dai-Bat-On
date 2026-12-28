import 'dart:async';
import 'dart:convert';

import 'package:buscare_admin/screens/login_screen.dart';
import 'package:material_ui/material_ui.dart';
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

  testWidgets('giữ lỗi sai thông tin trên biểu mẫu và xóa khi sửa email', (
    tester,
  ) async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'maLoi': 'SAI_THONG_TIN_DANG_NHAP',
          'loi': 'Email hoặc mật khẩu không đúng.',
        }),
        401,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );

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
        'wrong-password',
      );
      await tester.tap(find.text('Đăng nhập'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);
      expect(
        find.text('HTTP 401 · Mã lỗi: SAI_THONG_TIN_DANG_NHAP'),
        findsOneWidget,
      );
      expect(find.text('Đang đăng nhập...'), findsNothing);

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'admin2@example.com',
      );
      await tester.pump();
      expect(find.text('Email hoặc mật khẩu không đúng.'), findsNothing);
    }, () => client);
  });

  testWidgets('hiển thị trạng thái tài khoản bị khóa ngay dưới biểu mẫu', (
    tester,
  ) async {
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
        'valid-format-password',
      );
      await tester.tap(find.text('Đăng nhập'));
      await tester.pump();
      await tester.pump();

      expect(
        find.text('Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.'),
        findsOneWidget,
      );
      expect(find.text('Đang đăng nhập...'), findsNothing);
    }, () => client);
  });

  testWidgets('timeout chờ tới 90 giây và chỉ gửi một request đang chờ', (
    tester,
  ) async {
    final phanHoi = Completer<http.Response>();
    var soRequest = 0;
    final client = MockClient((_) {
      soRequest++;
      return phanHoi.future;
    });
    addTearDown(client.close);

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
        'valid-format-password',
      );
      await tester.tap(find.text('Đăng nhập'));
      await tester.pump();
      expect(find.text('Đang đăng nhập...'), findsOneWidget);

      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(soRequest, 1);

      await tester.pump(const Duration(seconds: 89));
      expect(find.text('Đang đăng nhập...'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(
        find.text('Máy chủ phản hồi quá lâu. Vui lòng thử lại.'),
        findsOneWidget,
      );
      expect(find.text('Đăng nhập'), findsOneWidget);
      expect(soRequest, 1);
      phanHoi.complete(http.Response('{}', 500));
    }, () => client);
  });
}
