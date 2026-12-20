import 'dart:convert';

import 'package:buscare_admin/screens/admin_notifications_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _headers = {'content-type': 'application/json; charset=utf-8'};

http.Response _json(Object body) =>
    http.Response(jsonEncode(body), 200, headers: _headers);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('refresh giữ chấm đỏ, mở thông báo mới đánh dấu đúng một mục', (
    tester,
  ) async {
    var listRequests = 0;
    var markAllRequests = 0;
    var markOneRequests = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/thong-bao') {
        listRequests++;
        return _json({
          'notifications': [
            {
              'id': 41,
              'tieu_de': 'Học sinh đã xuống xe',
              'noi_dung': 'Bé đã xuống xe tại điểm dừng.',
              'tao_luc': '2026-12-16T03:00:00.000Z',
              'da_doc_luc': null,
            },
          ],
          'unreadCount': 1,
        });
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/thong-bao/doc-tat-ca') {
        markAllRequests++;
        return _json({'updatedCount': 1});
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/thong-bao/41/doc') {
        markOneRequests++;
        return _json({'id': 41, 'da_doc_luc': '2026-12-16T03:10:00.000Z'});
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminNotificationsScreen()),
      );
      await tester.pumpAndSettle();

      expect(listRequests, 1);
      expect(markAllRequests, 0);
      expect(markOneRequests, 0);
      expect(find.byIcon(Icons.circle), findsOneWidget);
      expect(find.byTooltip('Đọc tất cả'), findsNothing);

      await tester.tap(find.byTooltip('Làm mới'));
      await tester.pumpAndSettle();
      expect(listRequests, 2);
      expect(markAllRequests, 0);
      expect(markOneRequests, 0);
      expect(find.byIcon(Icons.circle), findsOneWidget);

      await tester.tap(find.text('Học sinh đã xuống xe'));
      await tester.pumpAndSettle();
      expect(markOneRequests, 1);
      expect(find.text('Chi tiết thông báo'), findsOneWidget);
      expect(find.byIcon(Icons.circle), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('danh sách tự cập nhật thông báo mới khi không nhấn refresh', (
    tester,
  ) async {
    var listRequests = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/thong-bao') {
        listRequests++;
        return _json({
          'notifications': listRequests == 1
              ? []
              : [
                  {
                    'id': 52,
                    'tieu_de': 'Có đơn báo nghỉ mới',
                    'noi_dung': 'Phụ huynh vừa gửi đơn báo nghỉ.',
                    'tao_luc': '2026-12-20T03:00:00.000Z',
                    'da_doc_luc': null,
                  },
                ],
          'unreadCount': listRequests == 1 ? 0 : 1,
        });
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminNotificationsScreen()),
      );
      await tester.pumpAndSettle();
      expect(listRequests, 1);
      expect(find.text('Có đơn báo nghỉ mới'), findsNothing);

      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();

      expect(listRequests, greaterThanOrEqualTo(2));
      expect(find.text('Có đơn báo nghỉ mới'), findsOneWidget);
      expect(find.text('Thông báo (1)'), findsOneWidget);
    }, () => client);
  });

  testWidgets('đồng bộ thông báo ngay khi ứng dụng quay lại foreground', (
    tester,
  ) async {
    var listRequests = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/thong-bao') {
        listRequests++;
        return _json({
          'notifications': listRequests == 1
              ? []
              : [
                  {
                    'id': 53,
                    'tieu_de': 'Có đơn báo nghỉ mới',
                    'noi_dung': 'Phụ huynh vừa gửi báo nghỉ.',
                    'tao_luc': '2026-12-20T03:00:00.000Z',
                    'da_doc_luc': null,
                  },
                ],
          'unreadCount': listRequests == 1 ? 0 : 1,
        });
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminNotificationsScreen()),
      );
      await tester.pumpAndSettle();
      expect(listRequests, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(listRequests, 2);
      expect(find.text('Có đơn báo nghỉ mới'), findsOneWidget);
      expect(find.text('Thông báo (1)'), findsOneWidget);
    }, () => client);
  });
}
