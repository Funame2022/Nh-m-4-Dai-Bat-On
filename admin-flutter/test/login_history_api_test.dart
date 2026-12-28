import 'dart:convert';

import 'package:buscare_admin/screens/login_history_screen.dart';
import 'package:buscare_admin/services/api_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'test-token'});
  });

  test('lịch sử đăng nhập phân trang và thu hồi mọi thiết bị', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'items': [
              {'id': 'session-1', 'hien_tai': true},
            ],
            'hasMore': true,
            'page': 2,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(
        jsonEncode({'canDangNhapLai': true}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      final history = await ApiService.getLoginSessions(page: 2);
      await ApiService.revokeAllLoginSessions();

      expect(history['hasMore'], isTrue);
      expect(requests, hasLength(2));
      expect(requests.first.method, 'GET');
      expect(requests.first.url.path, '/api/auth/phien-dang-nhap');
      expect(requests.first.url.queryParameters, {'page': '2', 'limit': '20'});
      expect(requests.first.headers['authorization'], 'Bearer test-token');
      expect(requests.last.method, 'POST');
      expect(requests.last.url.path, '/api/auth/dang-xuat-khac');
      expect(requests.last.headers['authorization'], 'Bearer test-token');
    }, () => client);
  });

  testWidgets('đổi mật khẩu ở Admin xóa phiên cục bộ và gọi đăng xuất', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET') {
        return http.Response(
          jsonEncode({'items': [], 'hasMore': false, 'page': 1}),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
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
          home: LoginHistoryScreen(
            onLogout: () async {
              loggedOut = true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final changePassword = find.text('Đổi mật khẩu');
      await tester.ensureVisible(changePassword);
      await tester.pumpAndSettle();
      await tester.tap(changePassword);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'OldPass123!');
      await tester.enterText(find.byType(TextField).at(1), 'NewPass123!');
      await tester.tap(find.widgetWithText(FilledButton, 'Đổi mật khẩu'));
      await tester.pumpAndSettle();

      expect(find.text('Đổi mật khẩu thành công'), findsOneWidget);
      await tester.tap(find.text('Về đăng nhập'));
      await tester.pumpAndSettle();

      expect(loggedOut, isTrue);
      expect(await ApiService.hasToken(), isFalse);
      expect(
        requests.any(
          (request) =>
              request.method == 'PATCH' &&
              request.url.path == '/api/auth/mat-khau',
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
