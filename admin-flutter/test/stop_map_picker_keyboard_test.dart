import 'dart:convert';

import 'package:buscare_admin/widgets/stop_map_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('không tràn khi mở bàn phím và hiển thị gợi ý địa điểm', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/api/quan-ly/dia-diem/goi-y') {
        return http.Response(
          jsonEncode({
            'goiY': [
              {
                'placeId': 'place-1',
                'text': 'Quốc lộ 50, Bình Hưng, Hồ Chí Minh',
              },
              {
                'placeId': 'place-2',
                'text': 'Quốc lộ 50, Bình Hưng, Hồ Chí Minh',
              },
              {
                'placeId': 'place-3',
                'text': 'Quốc lộ 50, Hưng Long, Hồ Chí Minh',
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 200);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.25)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showStopMapPicker(context),
                  child: const Text('Mở chọn vị trí'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở chọn vị trí'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'quốc lộ 50');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 100));

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(requests, hasLength(1));
      expect(find.textContaining('Quốc lộ 50'), findsWidgets);
      expect(find.text('Dùng vị trí này'), findsNothing);
      expect(tester.takeException(), isNull);

      tester.view.resetViewInsets();
      await tester.pump();
      expect(find.text('Dùng vị trí này'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
