import 'dart:convert';

import 'package:buscare_admin/screens/routes_screen.dart';
import 'package:buscare_admin/widgets/route_stops_map_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Map<String, String> _jsonHeaders = {
  'content-type': 'application/json; charset=utf-8',
};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: _jsonHeaders);

const List<Map<String, dynamic>> _stops = [
  {'id': 1, 'thu_tu': 3, 'ten': 'Điểm Ba', 'vi_do': 10.78, 'kinh_do': 106.71},
  {'id': 2, 'thu_tu': 1, 'ten': 'Điểm Một', 'vi_do': 10.77, 'kinh_do': 106.70},
  {
    'id': 3,
    'thu_tu': 2,
    'ten': 'Điểm Hai',
    'vi_do': 10.775,
    'kinh_do': 106.705,
  },
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
    'mở bản đồ toàn màn hình, dùng lại stops, cache đường đi, back và đóng',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var stopRequests = 0;
      var directionRequests = 0;
      var monitorRequests = 0;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/quan-ly/tuyen/4/diem-dung') {
          stopRequests += 1;
          return _json(_stops);
        }
        if (path == '/api/quan-ly/dang-ky-tuyen') return _json([]);
        if (path == '/api/van-hanh/chuyen-hom-nay') {
          return _json([
            {
              'id': 31,
              'tuyen_id': 4,
              'ngay': '2026-12-27',
              'chieu': 'DON_SANG',
              'trang_thai': 'DANG_CHAY',
              'ten_tuyen': 'Tuyến Test',
              'bien_so': '51A-12345',
            },
          ]);
        }
        if (path == '/api/quan-ly/tuyen/4/duong-di') {
          directionRequests += 1;
          return _json({
            'segments': [],
            'legs': [],
            'distanceMeters': 1200,
            'durationSeconds': 300,
          });
        }
        if (path == '/api/quan-ly/giam-sat') {
          monitorRequests += 1;
          return _json([
            {
              'id': 31,
              'tuyen_id': 4,
              'chieu': 'DON_SANG',
              'trang_thai': 'DANG_CHAY',
              'ten_tuyen': 'Tuyến Test',
              'bien_so': '51A-12345',
              'vi_do': 10.76,
              'kinh_do': 106.69,
              'vi_tri_cap_nhat_luc': '2026-12-27T01:02:03Z',
            },
          ]);
        }
        return _json([]);
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(
            home: RouteDetailScreen(
              route: {'id': 4, 'ten_tuyen': 'Tuyến Test'},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(stopRequests, 1);

        await tester.tap(find.byTooltip('Bản đồ tuyến'));
        await tester.pumpAndSettle();

        expect(find.byType(RouteStopsMapScreen), findsOneWidget);
        expect(find.byTooltip('Đóng bản đồ'), findsOneWidget);
        expect(
          tester.getSize(find.byType(RouteStopsMapScreen)),
          const Size(360, 720),
        );
        final controlsSize = tester.getSize(
          find.byKey(const ValueKey('route-map-controls')),
        );
        expect(controlsSize.width, lessThanOrEqualTo(100));
        expect(controlsSize.height, lessThanOrEqualTo(48));
        expect(find.textContaining('1.2 km'), findsOneWidget);
        expect(find.textContaining('3 điểm dừng'), findsOneWidget);
        expect(find.textContaining('Đang chạy'), findsWidgets);
        expect(find.textContaining('GPS'), findsOneWidget);
        expect(stopRequests, 1);
        expect(directionRequests, 1);
        expect(monitorRequests, 1);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(RouteStopsMapScreen), findsNothing);
        expect(find.byTooltip('Bản đồ tuyến'), findsOneWidget);

        await tester.tap(find.byTooltip('Bản đồ tuyến'));
        await tester.pumpAndSettle();
        expect(find.byType(RouteStopsMapScreen), findsOneWidget);
        expect(stopRequests, 1);
        expect(directionRequests, 1);
        expect(monitorRequests, 2);

        await tester.tap(find.byTooltip('Đóng bản đồ'));
        await tester.pumpAndSettle();
        expect(find.byType(RouteStopsMapScreen), findsNothing);
        expect(find.byTooltip('Bản đồ tuyến'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets('bản đồ xử lý lỗi đường đi, cho thử lại mà không tải lại stops', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var stopRequests = 0;
    var directionRequests = 0;
    var failDirection = true;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/quan-ly/tuyen/4/diem-dung') {
        stopRequests += 1;
        return _json(_stops);
      }
      if (path == '/api/quan-ly/dang-ky-tuyen') return _json([]);
      if (path == '/api/van-hanh/chuyen-hom-nay') return _json([]);
      if (path == '/api/quan-ly/tuyen/4/duong-di') {
        directionRequests += 1;
        if (failDirection) {
          return _json({'loi': 'Không tải được đường đi'}, 500);
        }
        return _json({
          'segments': [],
          'legs': [],
          'distanceMeters': 1200,
          'durationSeconds': 300,
        });
      }
      if (path == '/api/quan-ly/giam-sat') return _json([]);
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: RouteDetailScreen(route: {'id': 4, 'ten_tuyen': 'Tuyến Test'}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Bản đồ tuyến'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Không tải được đường đi'), findsOneWidget);
      expect(find.text('Thử lại đường đi'), findsOneWidget);
      expect(stopRequests, 1);

      failDirection = false;
      await tester.tap(find.text('Thử lại đường đi'));
      await tester.pumpAndSettle();

      expect(directionRequests, 2);
      expect(stopRequests, 1);
      expect(find.textContaining('Không tải được đường đi'), findsNothing);
      expect(find.textContaining('3 điểm dừng'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('màn hình toàn màn hình không tràn ở dọc và ngang', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/giam-sat') return _json([]);
      return _json([]);
    });
    addTearDown(client.close);

    Future<void> pumpAt(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(
        top: 24,
        bottom: 24,
        left: 0,
        right: 0,
      );
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      await tester.pumpWidget(
        MaterialApp(
          home: RouteStopsMapScreen(
            routeId: 4,
            routeName: 'Tuyến Test',
            stopsFuture: Future.value(_stops),
            loadDirections: ({bool force = false}) async => {
              'segments': [],
              'distanceMeters': 1200,
              'durationSeconds': 300,
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Đóng bản đồ'), findsOneWidget);
      expect(
        find.textContaining('Chưa cấu hình Goong Maptiles Key'),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.byTooltip('Đóng bản đồ')).dy,
        greaterThanOrEqualTo(24),
      );
      expect(tester.getSize(find.byType(RouteStopsMapScreen)), size);
      expect(tester.takeException(), isNull);
    }

    await http.runWithClient(() async {
      await pumpAt(const Size(360, 720));
      await pumpAt(const Size(720, 360));
    }, () => client);
  });
}
