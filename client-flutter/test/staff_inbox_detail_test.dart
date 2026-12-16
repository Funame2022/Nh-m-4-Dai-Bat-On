import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_bus_client/screens/staff/staff_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _headers = {'content-type': 'application/json; charset=utf-8'};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: _headers);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('mở chi tiết thông báo với id dạng chuỗi và đánh dấu đã đọc', (
    tester,
  ) async {
    String? markedPath;
    final client = MockClient((request) async {
      if (request.url.path == '/api/van-hanh/thong-bao-nhan-vien') {
        return _json([
          {
            'id': '9',
            'tieu_de': 'Bạn được phân công tuyến mới',
            'noi_dung': 'Bạn được phân công vào tuyến Valorant.',
            'tao_luc': '2026-12-16T03:00:00.000Z',
            'da_doc_luc': null,
          },
        ]);
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/van-hanh/thong-bao-nhan-vien/9/doc') {
        markedPath = request.url.path;
        return _json({'id': '9', 'da_doc_luc': '2026-12-16T04:00:00.000Z'});
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: StaffInboxScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bạn được phân công tuyến mới'), findsOneWidget);
      expect(find.byIcon(Icons.circle), findsOneWidget);

      await tester.tap(find.text('Bạn được phân công tuyến mới'));
      await tester.pumpAndSettle();
      expect(markedPath, '/api/van-hanh/thong-bao-nhan-vien/9/doc');
      expect(find.text('Chi tiết thông báo'), findsOneWidget);
      expect(find.text('Bạn được phân công vào tuyến Valorant.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.circle), findsNothing);
    }, () => client);
  });
}
