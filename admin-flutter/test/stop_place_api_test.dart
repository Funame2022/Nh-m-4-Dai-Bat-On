import 'dart:convert';

import 'package:buscare_admin/services/api_service.dart';
import 'package:buscare_admin/services/goong_map_config.dart';
import 'package:buscare_admin/widgets/stop_map_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('API mặc định trỏ tới backend HTTPS, không trỏ vào emulator', () {
    final apiUrl = Uri.parse(ApiService.baseUrl);

    expect(apiUrl.scheme, 'https');
    expect(apiUrl.host, 'buscare-goong-replica.onrender.com');
  });

  test('ApiService gọi đúng các endpoint địa điểm và trả dữ liệu', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/api/quan-ly/dia-diem/goi-y') {
        return _json({
          'goiY': [
            {'placeId': 'ChIJp1', 'text': 'Chợ Bến Thành, TP.HCM'},
          ],
        });
      }
      if (request.url.path == '/api/quan-ly/dia-diem/dao-nguoc') {
        return _json({
          'placeId': 'ChIJreverse',
          'diaChi': 'Cổng trường, Quận 10',
          'viDo': 10.772,
          'kinhDo': 106.698,
        });
      }
      if (request.url.path == '/api/quan-ly/dia-diem/ChIJp1') {
        return _json({
          'placeId': 'ChIJp1',
          'diaChi': 'Chợ Bến Thành, Quận 1',
          'viDo': 10.7725,
          'kinhDo': 106.698,
        });
      }
      return _json({}, 404);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      final suggestions = await ApiService.goiYDiaDiem(
        'chợ bến thành',
        sessionToken: 'phien-1',
        viDo: 10.77,
        kinhDo: 106.7,
      );
      expect(suggestions, [
        {'placeId': 'ChIJp1', 'text': 'Chợ Bến Thành, TP.HCM'},
      ]);
      expect(requests[0].url.queryParameters, {
        'q': 'chợ bến thành',
        'sessionToken': 'phien-1',
        'viDo': '10.77',
        'kinhDo': '106.7',
      });

      final detail = await ApiService.layChiTietDiaDiem('ChIJp1');
      expect(detail['placeId'], 'ChIJp1');
      expect(detail['diaChi'], 'Chợ Bến Thành, Quận 1');

      final reverse = await ApiService.daoNguocToaDo(10.772, 106.698);
      expect(reverse['placeId'], 'ChIJreverse');
      expect(requests[2].url.queryParameters, {
        'viDo': '10.772',
        'kinhDo': '106.698',
      });
    }, () => client);
  });

  test('Place Details thiếu Place ID vẫn chọn được bằng địa chỉ và tọa độ', () {
    final selection = StopMapSelection.fromPlaceDetails({
      'placeId': '',
      'diaChi': '88 Đường Tạm, Quận 3',
      'viDo': 10.772,
      'kinhDo': 106.692,
    });

    expect(selection, isNotNull);
    expect(selection!.placeId, isNull);
    expect(selection.address, '88 Đường Tạm, Quận 3');
    expect(selection.position.latitude, 10.772);
    expect(selection.position.longitude, closeTo(106.692, 1e-9));
  });

  test('Place Details chỉ có tọa độ vẫn tạo được lựa chọn', () {
    final selection = StopMapSelection.fromPlaceDetails({
      'placeId': '',
      'diaChi': '',
      'viDo': 10.773,
      'kinhDo': 106.693,
    });

    expect(selection, isNotNull);
    expect(selection!.placeId, isNull);
    expect(selection.address, isNull);
    expect(
      selection.displayText,
      'Vị trí đã chọn trên bản đồ (10.773000, 106.693000)',
    );
  });

  test('GoongMapConfig tạo style URL Goong với Maptiles key', () {
    expect(
      GoongMapConfig.styleUrlFor('maptiles-key-123'),
      'https://tiles.goong.io/assets/goong_map_web.json?api_key=maptiles-key-123',
    );
  });

  test('GoongMapConfig đọc GOONG_MAPTILES_KEY lúc biên dịch', () {
    const key = String.fromEnvironment('GOONG_MAPTILES_KEY');
    final normalized = key.trim();
    expect(GoongMapConfig.isConfigured, normalized.isNotEmpty);
    if (normalized.isNotEmpty) {
      expect(
        GoongMapConfig.styleUrl,
        endsWith(Uri.encodeQueryComponent(normalized)),
      );
    }
  });
}
