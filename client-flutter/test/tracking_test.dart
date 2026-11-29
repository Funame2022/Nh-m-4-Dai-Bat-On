import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/services/parent_realtime_service.dart';
import 'package:school_bus_client/services/parent_tracking_data.dart';

class _FakeConnection implements ParentRealtimeConnection {
  final StreamController<dynamic> _messages =
      StreamController<dynamic>.broadcast();
  bool isClosed = false;

  @override
  Stream<dynamic> get messages => _messages.stream;

  void send(Map<String, Object?> message) => _messages.add(jsonEncode(message));

  void disconnect() => unawaited(_messages.close());

  @override
  Future<void> close() async {
    isClosed = true;
    unawaited(_messages.close());
  }
}

void main() {
  test(
    'GPS realtime chỉ áp dụng cho đúng chuyến và không ghi đè vị trí mới',
    () {
      final current = [_journey(11), _journey(22)];

      final unrelated = applyGpsUpdateToTracking(current, {
        'chuyen_di_id': 33,
        'vi_do': 10.75,
        'kinh_do': 106.65,
        'thoi_diem': '2026-11-29T12:34:56.000Z',
      });
      expect(identical(unrelated, current), isTrue);

      final updated = applyGpsUpdateToTracking(current, {
        'chuyen_di_id': 11,
        'vi_do': 10.75,
        'kinh_do': 106.65,
        'thoi_diem': '2026-11-29T12:34:56.000Z',
      });
      expect(updated[0]['vi_do'], 10.75);
      expect(updated[1]['vi_do'], isNull);

      final stale = applyGpsUpdateToTracking(updated, {
        'chuyen_di_id': 11,
        'vi_do': 10.6,
        'kinh_do': 106.5,
        'thoi_diem': '2026-11-29T12:33:56.000Z',
      });
      expect(identical(stale, updated), isTrue);
      expect(stale[0]['vi_do'], 10.75);
    },
  );

  test(
    'WebSocket dùng Bearer token, chuyển sự kiện hợp lệ và tự kết nối lại',
    () async {
      final connections = <_FakeConnection>[];
      final connectedUris = <Uri>[];
      final sentHeaders = <Map<String, String>>[];
      final service = ParentRealtimeService(
        hocSinhId: 1,
        baseUrl: 'https://api.example.test',
        tokenProvider: () async => 'parent-token',
        retryDelays: const [Duration(milliseconds: 5)],
        connector: (uri, headers) async {
          connectedUris.add(uri);
          sentHeaders.add(headers);
          final connection = _FakeConnection();
          connections.add(connection);
          return connection;
        },
      );
      final received = <ParentRealtimeEvent>[];
      final subscription = service.events.listen(received.add);

      service.connect();
      await Future<void>.delayed(Duration.zero);
      expect(connectedUris.single.path, '/api/phu-huynh/theo-doi/ws');
      expect(connectedUris.single.queryParameters['hocSinhId'], '1');
      expect(connectedUris.single.scheme, 'wss');
      expect(sentHeaders.single['Authorization'], 'Bearer parent-token');

      connections.single.send({'type': 'connected'});
      connections.single.send({
        'type': 'gps_updated',
        'data': {'chuyen_di_id': 11},
      });
      await Future<void>.delayed(Duration.zero);
      expect(received.map((event) => event.type), ['connected', 'gps_updated']);

      connections.single.disconnect();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(connectedUris, hasLength(2));

      await subscription.cancel();
      await service.close();
      expect(connections.last.isClosed, isTrue);
    },
  );
}

Map<String, Object?> _journey(int id) => {
  'chuyen_di_id': id,
  'vi_do': null,
  'kinh_do': null,
  'cap_nhat_luc': null,
};
