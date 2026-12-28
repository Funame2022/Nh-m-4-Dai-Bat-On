import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_bus_client/screens/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
    'lỗi tải học sinh không mở thao tác nhanh như thể danh sách rỗng',
    (tester) async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/phu-huynh/thong-bao') {
          return http.Response(
            jsonEncode({'notifications': [], 'unreadCount': 0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/phu-huynh/con-cua-toi') {
          return http.Response(
            jsonEncode({'loi': 'Không tải được danh sách học sinh.'}),
            503,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: HomeScreen(
              isDark: false,
              onToggleTheme: () async {},
              onLogout: () {},
            ),
          ),
        );
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }

        await tester.tap(find.byType(FloatingActionButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.byKey(const ValueKey('app-error-notice')), findsOneWidget);
        expect(find.text('Không tải được danh sách học sinh.'), findsOneWidget);
        expect(find.text('Thao tác nhanh'), findsNothing);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );
}
