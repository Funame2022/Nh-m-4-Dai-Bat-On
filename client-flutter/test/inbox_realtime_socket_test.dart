import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/services/api_service.dart';
import 'package:school_bus_client/services/inbox_realtime_socket.dart';

void main() {
  test('nhận inbox_changed từ máy chủ và đồng bộ bù khi kết nối lại', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final headers = <String?>[];
    final connections = <WebSocket>[];
    server.listen((request) async {
      headers.add(request.headers.value('authorization'));
      final socket = await WebSocketTransformer.upgrade(request);
      connections.add(socket);
      socket.add(jsonEncode({'type': 'connected'}));
      if (connections.length == 1) {
        socket.add(jsonEncode({'type': 'inbox_changed'}));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await socket.close();
      }
    });

    var changed = 0;
    final first = Completer<void>();
    final second = Completer<void>();
    final realtime = InboxRealtimeSocket(
      baseUrl: 'http://127.0.0.1:${server.port}',
      readToken: () async => 'token-abc',
      reconnectDelay: const Duration(milliseconds: 50),
      onChanged: () {
        changed++;
        if (changed >= 1 && !first.isCompleted) first.complete();
        if (changed >= 2 && !second.isCompleted) second.complete();
      },
    );
    realtime.start();

    await first.future.timeout(const Duration(seconds: 3));
    await second.future.timeout(const Duration(seconds: 3));
    for (var i = 0; i < 20 && connections.length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }

    expect(headers.first, 'Bearer token-abc');
    expect(connections.length, 2);
    expect(changed, greaterThanOrEqualTo(2));

    await realtime.dispose();
    for (final socket in connections) {
      await socket.close();
    }
    await server.close(force: true);
  });

  test(
    'không kết nối lại và báo phiên hết hạn khi server thu hồi phiên',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var connections = 0;
      server.listen((request) async {
        connections++;
        final socket = await WebSocketTransformer.upgrade(request);
        await socket.close(4001, 'Session revoked');
      });

      final expired = Completer<void>();
      ApiService.onSessionExpired = () {
        if (!expired.isCompleted) expired.complete();
      };
      final realtime = InboxRealtimeSocket(
        baseUrl: 'http://127.0.0.1:${server.port}',
        readToken: () async => 'revoked-token',
        reconnectDelay: const Duration(milliseconds: 25),
        onChanged: () {},
      );

      try {
        realtime.start();
        await expired.future.timeout(const Duration(seconds: 3));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(connections, 1);
      } finally {
        await realtime.dispose();
        await server.close(force: true);
        ApiService.onSessionExpired = null;
      }
    },
  );
}
