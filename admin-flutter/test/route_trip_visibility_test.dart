import 'dart:convert';

import 'package:buscare_admin/screens/routes_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('hien chuyen da tao va chan tao trung cung chieu', (
    tester,
  ) async {
    var daTaiChuyen = 0;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/quan-ly/tuyen/4/diem-dung') {
        return http.Response('[]', 200);
      }
      if (path == '/api/quan-ly/dang-ky-tuyen') {
        return http.Response('[]', 200);
      }
      if (path == '/api/van-hanh/chuyen-hom-nay') {
        daTaiChuyen++;
        return http.Response(
          jsonEncode([
            {
              'id': 31,
              'tuyen_id': 4,
              'ngay': '2026-12-15',
              'chieu': 'DON_SANG',
              'trang_thai': 'HOAN_THANH',
            },
          ]),
          200,
        );
      }
      return http.Response('[]', 200);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: RouteDetailScreen(
            route: {'id': 4, 'ten_tuyen': 'Tuyến thử nghiệm'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chuyến'));
      await tester.pumpAndSettle();

      expect(daTaiChuyen, 1);
      expect(find.textContaining('HOAN_THANH'), findsOneWidget);
      final createButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Tạo chuyến'),
      );
      expect(createButton.onPressed, isNull);
    }, () => client);
  });
}
