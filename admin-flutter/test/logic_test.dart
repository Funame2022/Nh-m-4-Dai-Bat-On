import 'dart:async';
import 'dart:convert';

import 'package:buscare_admin/screens/common.dart';
import 'package:buscare_admin/services/api_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('ApiException giữ mã lỗi và thông điệp', () {
    const error = ApiException(
      'Không có quyền',
      statusCode: 403,
      code: 'KHONG_CO_QUYEN',
    );
    expect(error.statusCode, 403);
    expect(error.code, 'KHONG_CO_QUYEN');
    expect(error.message, 'Không có quyền');
    expect(error.toString(), 'Không có quyền');
  });

  test('ApiService tải tài liệu qua backend vào kho riêng tư', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    var uploadRequestSeen = false;
    final client = MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path.endsWith('/ho-so-tai-lieu/upload-object')) {
        uploadRequestSeen = true;
        expect(request.headers['content-type'], 'application/octet-stream');
        expect(request.headers['x-document-type'], 'GPLX_TREN');
        expect(request.headers['x-content-type'], 'image/jpeg');
        expect(request.bodyBytes, [0xff, 0xd8, 0xff, 0x00]);
        return http.Response(
          jsonEncode({'objectKey': 'staff-documents/12/GPLX_TREN/test'}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'POST' &&
          request.url.path.endsWith('/ho-so-tai-lieu')) {
        return http.Response(
          jsonEncode({'id': 99}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('Unexpected request', 500);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      final document = await ApiService.uploadDriverCredential(
        driverId: 12,
        documentType: 'GPLX_TREN',
        fileName: 'license.jpg',
        contentType: 'image/jpeg',
        bytes: [0xff, 0xd8, 0xff, 0x00],
      );
      expect(document['id'], 99);
      expect(uploadRequestSeen, isTrue);
    }, () => client);
  });

  test('ApiService giữ maLoi và thông điệp API trong ApiException', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'maLoi': 'KHONG_CO_QUYEN',
          'loi': 'Bạn không có quyền mở khóa tài khoản.',
        }),
        403,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    addTearDown(client.close);

    await http.runWithClient(() async {
      await expectLater(
        ApiService.request('PATCH', '/api/quan-ly/tai-khoan/8/mo-khoa'),
        throwsA(
          isA<ApiException>()
              .having((error) => error.code, 'code', 'KHONG_CO_QUYEN')
              .having(
                (error) => error.message,
                'message',
                'Bạn không có quyền mở khóa tài khoản.',
              ),
        ),
      );
    }, () => client);
  });

  test('hết phiên chỉ thông báo một lần khi API tiếp tục trả 401', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    var unauthorizedRequests = 0;
    final deleteRequests = <http.Request>[];
    final client = MockClient((request) async {
      if (request.url.path == '/api/auth/dang-nhap') {
        return http.Response(
          jsonEncode({
            'token': 'test-token',
            'nguoiDung': {'id': 1, 'vaiTro': 'QUAN_LY'},
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      unauthorizedRequests++;
      if (request.method == 'DELETE' &&
          request.url.path == '/api/thong-bao/thiet-bi') {
        deleteRequests.add(request);
      }
      return http.Response(
        jsonEncode({'loi': 'Phiên đăng nhập đã hết hạn'}),
        401,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    addTearDown(client.close);
    addTearDown(() => ApiService.onSessionExpired = null);

    var expiredCallbacks = 0;
    final nestedRequestFinished = Completer<void>();
    ApiService.onSessionExpired = () {
      expiredCallbacks++;
      if (expiredCallbacks == 1) {
        unawaited(
          ApiService.removeNotificationDevice('fid-for-test').catchError((_) {
            nestedRequestFinished.complete();
          }),
        );
      }
    };

    await http.runWithClient(() async {
      await ApiService.login('admin@example.com', 'test-password');
      await expectLater(
        ApiService.request('GET', '/api/quan-ly/thong-ke'),
        throwsA(
          isA<ApiException>().having(
            (error) => error.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
      await nestedRequestFinished.future.timeout(const Duration(seconds: 1));

      expect(unauthorizedRequests, 2);
      expect(expiredCallbacks, 1);
      expect(deleteRequests, hasLength(1));
      expect(jsonDecode(deleteRequests.single.body), {
        'fid': 'fid-for-test',
        'ungDung': 'ADMIN',
      });
    }, () => client);
  });

  test('đọc giá trị bản ghi API an toàn', () {
    final item = <String, dynamic>{
      'ho_ten': 'Nguyễn Văn A',
      'so_xe': 3,
      'dang_hoat_dong': false,
    };
    expect(textOf(item, 'ho_ten'), 'Nguyễn Văn A');
    expect(intOf(item, 'so_xe'), 3);
    expect(boolOf(item, 'dang_hoat_dong', true), false);
  });

  test('phản hồi lỗi không phải JSON nêu rõ mã HTTP', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final client = MockClient(
      (_) async => http.Response(
        '<!DOCTYPE html><html><body>Cannot PATCH</body></html>',
        404,
        headers: {'content-type': 'text/html; charset=utf-8'},
      ),
    );
    addTearDown(client.close);

    await http.runWithClient(() async {
      await expectLater(
        ApiService.request('PATCH', '/api/quan-ly/tai-xe/3/mo-khoa'),
        throwsA(
          isA<ApiException>()
              .having((error) => error.code, 'code', 'PHAN_HOI_KHONG_HOP_LE')
              .having((error) => error.message, 'message', contains('404')),
        ),
      );
    }, () => client);
  });
}
