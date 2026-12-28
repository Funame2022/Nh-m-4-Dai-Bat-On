import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_bus_client/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _headers = {'content-type': 'application/json; charset=utf-8'};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: _headers);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('getTripNavigation gọi endpoint dẫn đường kèm vị trí và độ chính xác', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/api/van-hanh/chuyen/7/dan-duong') {
        return _json({
          'routeVersion': {'id': 11, 'phienBan': 1, 'loai': 'GOC'},
          'segments': ['abc'],
          'tienDo': {
            'nextStopIndex': 1,
            'progressM': 650,
            'crossTrackM': 8,
            'remainingDistanceMeters': 450,
            'etaSeconds': 60,
            'distanceToNextStopMeters': 430,
          },
          'huongDanKeTiep': {'huongDan': 'Rẽ phải vào đường A', 'khoangCachM': 120},
          'activeAlert': {'id': 9, 'trang_thai': 'CANH_BAO_KHAN_CAP'},
          'yeuCauChoDuyet': null,
        });
      }
      return _json({}, 404);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      final data = await ApiService.getTripNavigation(
        7,
        viDo: 10.006,
        kinhDo: 106.00005,
        doChinhXac: 5,
      );
      expect(data['routeVersion']['id'], 11);
      expect(data['tienDo']['nextStopIndex'], 1);
      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.url.queryParameters['viDo'], '10.006');
      expect(request.url.queryParameters['kinhDo'], '106.00005');
      expect(request.url.queryParameters['doChinhXac'], '5.0');
    }, () => client);
  });

  test('requestDetour gửi lý do, ghi chú và tọa độ GPS hiện tại', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/api/van-hanh/chuyen/7/yeu-cau-lech-tuyen') {
        return _json({
          'yeuCau': {'id': 31, 'trang_thai': 'CHO_DUYET'},
          'deXuat': {'id': 12, 'phien_ban': 2},
        }, 201);
      }
      return _json({}, 404);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      final data = await ApiService.requestDetour(
        7,
        lyDo: 'Kẹt xe / tai nạn',
        ghiChu: 'Kẹt cầu',
        viDo: 10.006,
        kinhDo: 106.0,
        doChinhXac: 4,
      );
      expect(data['yeuCau']['trang_thai'], 'CHO_DUYET');
      final request = requests.single;
      expect(request.method, 'POST');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['lyDo'], 'Kẹt xe / tai nạn');
      expect(body['ghiChu'], 'Kẹt cầu');
      expect(body['viDo'], 10.006);
      expect(body['kinhDo'], 106.0);
      expect(body['doChinhXac'], 4);
    }, () => client);
  });

  test('sendGps gửi thêm tốc độ, hướng, sequence và cờ mock location', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return _json({'id': 42}, 201);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await ApiService.sendGps(
        7,
        viDo: 10.006,
        kinhDo: 106.0,
        doChinhXac: 4.5,
        thoiDiemDo: DateTime.utc(2026, 12, 27, 1, 2, 3),
        tocDo: 36,
        huong: 90,
        clientSeq: 8,
        isMocked: true,
      );
      final request = requests.single;
      expect(request.url.path, '/api/van-hanh/chuyen/7/vi-tri');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['doChinhXac'], 4.5);
      expect(body['tocDo'], 36);
      expect(body['huong'], 90);
      expect(body['clientSeq'], 8);
      expect(body['isMocked'], true);
    }, () => client);
  });

  test('sendHeartbeat gửi trạng thái ứng dụng và dịch vụ vị trí', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return _json({'ok': true});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await ApiService.sendHeartbeat(
        7,
        appState: 'background',
        locationPermission: 'granted',
        locationService: true,
        clientSeq: 3,
      );
      final request = requests.single;
      expect(request.url.path, '/api/van-hanh/chuyen/7/heartbeat');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['appState'], 'background');
      expect(body['locationPermission'], 'granted');
      expect(body['locationService'], true);
      expect(body['clientSeq'], 3);
    }, () => client);
  });
}
