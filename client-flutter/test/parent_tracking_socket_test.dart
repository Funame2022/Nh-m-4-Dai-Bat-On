import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/services/parent_tracking_socket.dart';

void main() {
  test('connects with the parent token and receives GPS updates', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final connected = Completer<void>();
    final received = Completer<Map<String, dynamic>>();
    final requests = <HttpRequest>[];
    server.listen((request) async {
      requests.add(request);
      final socket = await WebSocketTransformer.upgrade(request);
      connected.complete();
      socket.add(jsonEncode({
        'type': 'gps_updated',
        'data': {
          'chuyen_di_id': 7,
          'vi_do': 10.77,
          'kinh_do': 106.7,
          'thoi_diem': '2026-12-15T07:00:00Z',
        },
      }));
    });
    final client = ParentTrackingSocket(
      hocSinhId: 9,
      baseUrl: 'http://127.0.0.1:${server.port}',
      readToken: () async => 'parent-token',
      onMessage: received.complete,
    );

    addTearDown(() async {
      await client.dispose();
      await server.close(force: true);
    });

    client.start();
    await connected.future.timeout(const Duration(seconds: 3));
    final message = await received.future.timeout(const Duration(seconds: 3));

    expect(message['type'], 'gps_updated');
    expect(requests.single.uri.path, '/api/phu-huynh/theo-doi/ws');
    expect(requests.single.uri.queryParameters['hocSinhId'], '9');
    expect(
      requests.single.headers.value(HttpHeaders.authorizationHeader),
      'Bearer parent-token',
    );
  });

  test('merges only valid GPS for an assigned trip', () {
    final current = [
      {
        'chuyen_di_id': 7,
        'vi_do': 10.7,
        'kinh_do': 106.6,
        'cap_nhat_luc': 'old',
      },
    ];

    final updated = mergeGpsUpdate(current, {
      'chuyen_di_id': 7,
      'vi_do': 10.77,
      'kinh_do': 106.7,
      'thoi_diem': 'new',
    });
    final ignored = mergeGpsUpdate(current, {
      'chuyen_di_id': 99,
      'vi_do': 10.77,
      'kinh_do': 106.7,
    });
    final afterDrop = mergeGpsUpdate([
      {...current.single, 'da_xuong_xe': true},
    ], {
      'chuyen_di_id': 7,
      'vi_do': 10.78,
      'kinh_do': 106.71,
    });

    expect(updated.single['vi_do'], 10.77);
    expect(updated.single['cap_nhat_luc'], 'new');
    expect(identical(ignored, current), isTrue);
    expect(afterDrop.single['vi_do'], 10.7);
    expect(afterDrop.single['da_xuong_xe'], true);
    expect(
      identical(
        mergeGpsUpdate(current, {
          'chuyen_di_id': 7,
          'vi_do': 91,
          'kinh_do': 106.7,
        }),
        current,
      ),
      isTrue,
    );
  });
}
