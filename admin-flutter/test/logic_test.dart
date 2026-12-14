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
              .having(
                (error) => error.code,
                'code',
                'PHAN_HOI_KHONG_HOP_LE',
              )
              .having((error) => error.message, 'message', contains('404')),
        ),
      );
    }, () => client);
  });
}
