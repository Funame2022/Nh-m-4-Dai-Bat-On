import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_bus_client/screens/profile_screen.dart';
import 'package:school_bus_client/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'nguoiDung': jsonEncode({
        'id': 4,
        'email': 'parent@example.com',
        'hoTen': 'Phụ huynh',
        'vaiTro': 'PHU_HUYNH',
      }),
    });
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'test-token'});
  });

  testWidgets('phụ huynh đổi mật khẩu xong bị đăng xuất khỏi phiên hiện tại', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response(
        jsonEncode({'thongBao': 'Đã đổi mật khẩu.', 'canDangNhapLai': true}),
        200,
        headers: const {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    var loggedOut = false;
    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(
            isDark: false,
            onToggleTheme: () async {},
            onLogout: () => loggedOut = true,
            onSessionExpired: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final changePassword = find.text('Đổi mật khẩu');
      await tester.ensureVisible(changePassword);
      await tester.pumpAndSettle();
      await tester.tap(changePassword);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), 'OldPass123!');
      await tester.enterText(find.byType(TextFormField).at(1), 'NewPass123!');
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();

      expect(find.text('Đổi mật khẩu thành công'), findsOneWidget);
      await tester.tap(find.text('Về đăng nhập'));
      await tester.pumpAndSettle();

      expect(loggedOut, isTrue);
      expect(await ApiService.hasToken(), isFalse);
      expect(requests.single.method, 'PATCH');
      expect(requests.single.url.path, '/api/auth/mat-khau');
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
