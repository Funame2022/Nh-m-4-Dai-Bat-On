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
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('API mặc định trỏ tới backend HTTPS, không trỏ vào emulator', () {
    final apiUrl = Uri.parse(ApiService.baseUrl);

    expect(apiUrl.scheme, 'https');
    expect(apiUrl.host, 'buscare-goong-replica.onrender.com');
  });

  test('login giữ nguyên mã và thông điệp tài khoản bị khóa từ API', () async {
    late http.Request loginRequest;
    final client = MockClient((request) async {
      loginRequest = request;
      return http.Response(
        jsonEncode({
          'maLoi': 'TAI_KHOAN_BI_KHOA',
          'loi': 'Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.',
        }),
        403,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);

    final result = await http.runWithClient(
      () => ApiService.login('staff@example.com', 'password123'),
      () => client,
    );

    expect(result['ok'], isFalse);
    expect(result['maLoi'], 'TAI_KHOAN_BI_KHOA');
    expect(result['loi'], contains('đã bị khóa'));
    expect(jsonDecode(loginRequest.body)['ungDung'], 'CLIENT');
  });

  test(
    'login báo lỗi kết nối riêng, không nhầm thành lỗi thông tin đăng nhập',
    () async {
      final client = MockClient((_) async {
        throw http.ClientException('offline');
      });
      addTearDown(client.close);

      final result = await http.runWithClient(
        () => ApiService.login('staff@example.com', 'password123'),
        () => client,
      );

      expect(result['ok'], isFalse);
      expect(result['maLoi'], 'KHONG_KET_NOI');
      expect(result['loi'], contains('Không thể kết nối'));
    },
  );
}
