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

  test(
    'ghi chú offline được giữ lại và tự đồng bộ khi máy chủ hoạt động',
    () async {
      final offlineClient = MockClient((_) async {
        throw http.ClientException('offline');
      });
      final saved = await http.runWithClient(
        () => ApiService.addNoteForChild(7, 'Đón ở cổng phụ', 'Bảo mẫu'),
        () => offlineClient,
      );
      offlineClient.close();

      expect(saved, isFalse);
      final prefs = await SharedPreferences.getInstance();
      final local = (jsonDecode(prefs.getString('notes_hs_7')!) as List).single;
      final requestId = local['maYeuCau'] as String;
      expect(local['synced'], 'false');

      var postCount = 0;
      final onlineClient = MockClient((request) async {
        if (request.method == 'POST') {
          postCount += 1;
          expect(jsonDecode(request.body)['maYeuCau'], requestId);
          return http.Response(
            jsonEncode({'id': 71, 'ma_yeu_cau': requestId}),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode([
            {
              'id': 71,
              'ma_yeu_cau': requestId,
              'noi_dung': 'Đón ở cổng phụ',
              'nguoi_nhan': 'Bảo mẫu B',
              'tao_luc': '2026-12-20T06:00:00.000Z',
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final notes = await http.runWithClient(
        () => ApiService.getNotesForChild(7),
        () => onlineClient,
      );
      onlineClient.close();

      expect(postCount, 1);
      expect(notes.single['serverId'], '71');
      expect(notes.single['synced'], 'true');
      expect(notes.single['nguoiNhan'], 'Bảo mẫu B');
    },
  );

  test('đọc ghi chú ngoại tuyến không làm mất hàng đợi chưa đồng bộ', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'notes_hs_7',
      jsonEncode([
        {
          'maYeuCau': 'request-1',
          'noiDung': 'Nhắc bé uống nước',
          'nguoiNhan': 'Bảo mẫu',
          'thoiGian': '2026-12-20T06:00:00.000Z',
          'synced': 'false',
          'syncError': 'Chưa có mạng',
        },
      ]),
    );
    final client = MockClient((_) async {
      throw http.ClientException('offline');
    });

    final notes = await http.runWithClient(
      () => ApiService.getNotesForChild(7),
      () => client,
    );
    client.close();

    expect(notes.single['maYeuCau'], 'request-1');
    expect(notes.single['synced'], 'false');
    final stored = jsonDecode(prefs.getString('notes_hs_7')!) as List;
    expect(stored, hasLength(1));
  });
}
