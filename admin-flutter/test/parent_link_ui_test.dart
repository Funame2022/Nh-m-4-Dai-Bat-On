import 'dart:convert';

import 'package:buscare_admin/screens/people_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('học sinh đã thuộc phụ huynh khác bị khóa khi thêm phụ huynh', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/phu-huynh') {
        return _json([
          {
            'id': 40,
            'ho_ten': 'Phụ Huynh A',
            'email': 'a@example.com',
            'dang_hoat_dong': true,
            'hoc_sinh_ids': [1],
          },
        ]);
      }
      if (request.url.path == '/api/quan-ly/hoc-sinh') {
        return _json([
          {
            'id': 1,
            'ho_ten': 'Học Sinh Của A',
            'ma_hs': 'HS001',
            'ten_lop': '10A1',
            'phu_huynh_id': 40,
            'phu_huynh_ho_ten': 'Phụ Huynh A',
          },
          {
            'id': 2,
            'ho_ten': 'Học Sinh Tự Do',
            'ma_hs': 'HS002',
            'ten_lop': '10A1',
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: PeopleScreen())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.text('Thêm phụ huynh'), findsOneWidget);
      expect(
        find.textContaining('Đã liên kết với Phụ Huynh A'),
        findsOneWidget,
      );
      final lockedTile = tester.widget<CheckboxListTile>(
        find.ancestor(
          of: find.text('Học Sinh Của A'),
          matching: find.byType(CheckboxListTile),
        ),
      );
      expect(lockedTile.enabled, isFalse);
      final freeTile = tester.widget<CheckboxListTile>(
        find.ancestor(
          of: find.text('Học Sinh Tự Do'),
          matching: find.byType(CheckboxListTile),
        ),
      );
      expect(freeTile.enabled, isTrue);
    }, () => client);
  });
}
