import 'dart:convert';

import 'package:buscare_admin/services/api_service.dart';
import 'package:buscare_admin/services/notification_device_unregistration.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.onSessionExpired = null;
  });

  tearDown(() {
    ApiService.onSessionExpired = null;
  });

  test(
    'failed DELETE does not retry the same FID on a later cleanup call',
    () async {
      final deletes = <http.Request>[];
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/dang-nhap') {
          return http.Response(
            jsonEncode({
              'token': 'unit-test-token',
              'nguoiDung': {'id': 1, 'vaiTro': 'QUAN_LY'},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'DELETE' &&
            request.url.path == '/api/thong-bao/thiet-bi') {
          deletes.add(request);
          return http.Response(
            jsonEncode({'loi': 'Phiên đăng nhập đã hết hạn'}),
            401,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });
      addTearDown(client.close);

      final unregistration = NotificationDeviceUnregistration()
        ..updateFid('fid-for-test');
      var reportedErrors = 0;
      Future<void> send(String fid) => ApiService.removeNotificationDevice(fid);
      void onError(Object _) => reportedErrors++;

      await http.runWithClient(() async {
        await ApiService.login('admin@example.com', 'test-password');
        await unregistration.unregister(send: send, onError: onError);
        await unregistration.unregister(send: send, onError: onError);

        expect(deletes, hasLength(1));
        expect(jsonDecode(deletes.single.body), {
          'fid': 'fid-for-test',
          'ungDung': 'ADMIN',
        });
        expect(reportedErrors, 1);
      }, () => client);
    },
  );

  test(
    'concurrent cleanup requests share one DELETE and report failure once',
    () async {
      final deletes = <http.Request>[];
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/dang-nhap') {
          return http.Response(
            jsonEncode({
              'token': 'unit-test-token',
              'nguoiDung': {'id': 1, 'vaiTro': 'QUAN_LY'},
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (request.method == 'DELETE' &&
            request.url.path == '/api/thong-bao/thiet-bi') {
          deletes.add(request);
          return http.Response(
            jsonEncode({'loi': 'Phiên đăng nhập đã hết hạn'}),
            401,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response('{}', 404);
      });
      addTearDown(client.close);

      final unregistration = NotificationDeviceUnregistration()
        ..updateFid('fid-for-test');
      var reportedErrors = 0;
      Future<void> send(String fid) => ApiService.removeNotificationDevice(fid);
      void onError(Object _) => reportedErrors++;

      await http.runWithClient(() async {
        await ApiService.login('admin@example.com', 'test-password');
        await Future.wait([
          unregistration.unregister(send: send, onError: onError),
          unregistration.unregister(send: send, onError: onError),
        ]);

        expect(deletes, hasLength(1));
        expect(reportedErrors, 1);
      }, () => client);
    },
  );

  test('successful cleanup sends one DELETE for the current FID', () async {
    final deletes = <http.Request>[];
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/dang-nhap') {
        return http.Response(
          jsonEncode({
            'token': 'unit-test-token',
            'nguoiDung': {'id': 1, 'vaiTro': 'QUAN_LY'},
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'DELETE' &&
          request.url.path == '/api/thong-bao/thiet-bi') {
        deletes.add(request);
        return http.Response('{"ok":true}', 200);
      }
      return http.Response('{}', 404);
    });
    addTearDown(client.close);

    final unregistration = NotificationDeviceUnregistration()
      ..updateFid('fid-for-test');

    await http.runWithClient(() async {
      await ApiService.login('admin@example.com', 'test-password');
      await unregistration.unregister(
        send: ApiService.removeNotificationDevice,
        onError: (_) => fail('A successful DELETE must not report an error.'),
      );
      await unregistration.unregister(
        send: ApiService.removeNotificationDevice,
        onError: (_) => fail('A completed cleanup must not be retried.'),
      );

      expect(deletes, hasLength(1));
    }, () => client);
  });
}
