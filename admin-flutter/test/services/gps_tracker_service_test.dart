import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xe_truong_admin/operations/gps_tracker_service.dart';
import 'package:xe_truong_admin/operations/van_hanh_service.dart';

import '../support/fake_token_storage.dart';

class _FakeGpsLocationSource implements GpsLocationSource {
  _FakeGpsLocationSource({
    this.permission = LocationPermission.whileInUse,
    this.serviceEnabled = true,
  });

  final LocationPermission permission;
  final bool serviceEnabled;
  final StreamController<GpsCoordinates> controller =
      StreamController<GpsCoordinates>.broadcast();

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Stream<GpsCoordinates> get positions => controller.stream;

  @override
  Future<LocationPermission> requestPermission() async => permission;
}

void main() {
  test('không gửi tọa độ khi quyền GPS bị từ chối', () async {
    final location = _FakeGpsLocationSource(
      permission: LocationPermission.deniedForever,
    );
    final sentGps = <Map<String, dynamic>>[];
    final tracker = GpsTrackerService(
      vanHanhService: _vanHanhService(sentGps),
      locationSource: location,
    );

    expect(await tracker.batDauTracking(chuyenId: 10), isFalse);
    expect(tracker.dangTracking, isFalse);
    expect(tracker.viTriHienTai, isNull);
    expect(sentGps, isEmpty);

    await tracker.dispose();
    await location.controller.close();
  });

  test('chỉ gửi tọa độ cảm biến và dừng gửi khi tạm dừng hoặc kết thúc', () async {
    final location = _FakeGpsLocationSource();
    final sentGps = <Map<String, dynamic>>[];
    final tracker = GpsTrackerService(
      vanHanhService: _vanHanhService(sentGps),
      locationSource: location,
    );

    expect(await tracker.batDauTracking(chuyenId: 10), isTrue);
    location.controller.add(
      const GpsCoordinates(
        latitude: 10.7755,
        longitude: 106.695,
        speedKmh: 36,
      ),
    );
    await _flushLocationStream();
    expect(sentGps, [
      {'viDo': 10.7755, 'kinhDo': 106.695},
    ]);
    expect(tracker.viTriHienTai?.tocDo, 36);

    tracker.tamDung();
    location.controller.add(
      const GpsCoordinates(latitude: 10.78, longitude: 106.7),
    );
    await _flushLocationStream();
    expect(sentGps, hasLength(1));

    tracker.tiepTuc();
    location.controller.add(
      const GpsCoordinates(latitude: 10.79, longitude: 106.71),
    );
    await _flushLocationStream();
    expect(sentGps, hasLength(2));
    expect(sentGps.last, {'viDo': 10.79, 'kinhDo': 106.71});

    tracker.dungTracking();
    location.controller.add(
      const GpsCoordinates(latitude: 10.8, longitude: 106.72),
    );
    await _flushLocationStream();
    expect(sentGps, hasLength(2));
    expect(tracker.dangTracking, isFalse);

    await tracker.dispose();
    await location.controller.close();
  });

  test('không gửi tọa độ giả khi dịch vụ vị trí thiết bị tắt', () async {
    final location = _FakeGpsLocationSource(serviceEnabled: false);
    final sentGps = <Map<String, dynamic>>[];
    final tracker = GpsTrackerService(
      vanHanhService: _vanHanhService(sentGps),
      locationSource: location,
    );

    expect(await tracker.batDauTracking(chuyenId: 10), isFalse);
    expect(sentGps, isEmpty);
    await tracker.dispose();
    await location.controller.close();
  });
}

VanHanhService _vanHanhService(List<Map<String, dynamic>> sentGps) {
  final client = MockClient((request) async {
    if (request.url.path.endsWith('/vi-tri')) {
      sentGps.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response('{}', 201);
    }
    return http.Response('Not Found', 404);
  });
  return VanHanhService(
    client: client,
    storage: FakeTokenStorage('test-token'),
    baseUrl: 'http://api.test',
  );
}

Future<void> _flushLocationStream() =>
    Future<void>.delayed(const Duration(milliseconds: 10));
