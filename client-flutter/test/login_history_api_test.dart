import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_bus_client/services/api_service.dart';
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
}
