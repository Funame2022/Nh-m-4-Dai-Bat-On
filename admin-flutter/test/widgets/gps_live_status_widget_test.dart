import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xe_truong_admin/operations/gps_tracker_service.dart';
import 'package:xe_truong_admin/operations/van_hanh_service.dart';
import 'package:xe_truong_admin/screens/operations/widgets/gps_live_status_widget.dart';

import '../support/fake_token_storage.dart';

class _FakeGpsLocationSource implements GpsLocationSource {
  final StreamController<GpsCoordinates> controller =
      StreamController<GpsCoordinates>.broadcast();

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Stream<GpsCoordinates> get positions => controller.stream;
}

void main() {
  testWidgets(
    'GpsLiveStatusWidget hien thi toa do thoi gian thuc va ho tro tam dung/tiep tuc',
    (tester) async {
      final client = MockClient((_) async => http.Response('{}', 201));
      final storage = FakeTokenStorage('test-token');
      final service = VanHanhService(
        client: client,
        storage: storage,
        baseUrl: 'http://api.test',
      );
      final location = _FakeGpsLocationSource();
      final tracker = GpsTrackerService(
        vanHanhService: service,
        locationSource: location,
      );

      expect(await tracker.batDauTracking(chuyenId: 10), isTrue);
      location.controller.add(
        const GpsCoordinates(
          latitude: 10.7769,
          longitude: 106.7009,
          speedKmh: 30,
        ),
      );
      await tester.pump(const Duration(milliseconds: 10));

      bool daBamGuiNgay = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GpsLiveStatusWidget(
              gpsTracker: tracker,
              onGuiNgay: () => daBamGuiNgay = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('card-gps-live-status')), findsOneWidget);
      expect(find.text('GPS LIVE TRACKING'), findsOneWidget);
      expect(find.textContaining('10.77690° N, 106.70090° E'), findsOneWidget);
      expect(find.textContaining('Tốc độ: 30 km/h'), findsOneWidget);
      expect(find.text('Tạm dừng'), findsOneWidget);

      // Bấm nút Tạm dừng
      await tester.tap(find.byKey(const Key('btn-toggle-gps-tracking')));
      await tester.pumpAndSettle();

      expect(tracker.dangTracking, isFalse);
      expect(find.text('Tiếp tục phát'), findsOneWidget);

      // Bấm nút Gửi vị trí ngay
      expect(find.byKey(const Key('btn-gui-vi-tri-ngay')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn-gui-vi-tri-ngay')));
      await tester.pumpAndSettle();

      expect(daBamGuiNgay, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      final disposed = await tester.runAsync(
        () => tracker
            .dispose()
            .then<bool>((_) => true)
            .timeout(const Duration(seconds: 3), onTimeout: () => false),
      );
      expect(disposed, isTrue, reason: 'GpsTrackerService.dispose timed out');
      await location.controller.close();
    },
  );
}
