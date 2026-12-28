import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_bus_client/screens/notifications_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _headers = {'content-type': 'application/json; charset=utf-8'};

http.Response _json(Object body) =>
    http.Response(jsonEncode(body), 200, headers: _headers);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('mở tab và refresh không đánh dấu thông báo là đã đọc', (
    tester,
  ) async {
    var listRequests = 0;
    var markAllRequests = 0;
    var markOneRequests = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/thong-bao') {
        listRequests++;
        return _json({
          'notifications': [
            {
              'id': 41,
              'hoc_sinh_id': 5,
              'loai_su_kien': 'STUDENT_DROPPED_OFF',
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
          request.url.path == '/api/phu-huynh/thong-bao/doc-tat-ca') {
        markAllRequests++;
        return _json({'updatedCount': 1});
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/phu-huynh/thong-bao/41/doc') {
        markOneRequests++;
        return _json({'id': 41, 'da_doc_luc': '2026-12-16T03:10:00.000Z'});
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/con-cua-toi') {
        return _json([]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            isActive: true,
            onSessionExpired: () async {},
          ),
        ),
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
    }, () => client);
  });

  testWidgets('chỉ bấm mở một thông báo mới gửi yêu cầu đánh dấu đã đọc', (
    tester,
  ) async {
    var markOneRequests = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/thong-bao') {
        return _json({
          'notifications': [
            {
              'id': 41,
              'hoc_sinh_id': 5,
              'loai_su_kien': 'STUDENT_DROPPED_OFF',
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
          request.url.path == '/api/phu-huynh/thong-bao/41/doc') {
        markOneRequests++;
        return _json({'id': 41, 'da_doc_luc': '2026-12-16T03:10:00.000Z'});
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/con-cua-toi') {
        return _json([]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            isActive: true,
            onSessionExpired: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Học sinh đã xuống xe'));
      await tester.pumpAndSettle();

      expect(markOneRequests, 1);
      expect(find.byIcon(Icons.circle), findsNothing);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('deep link tải thông báo cũ không nằm trong 50 mục gần nhất', (
    tester,
  ) async {
    var directRequestCount = 0;
    var markReadCount = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/thong-bao') {
        return _json({
          'notifications': [
            {
              'id': 51,
              'hoc_sinh_id': 5,
              'loai_su_kien': 'STUDENT_DROPPED_OFF',
              'tieu_de': 'Thông báo gần đây',
              'noi_dung': 'Nội dung mới.',
              'tao_luc': '2026-12-16T03:00:00.000Z',
              'da_doc_luc': '2026-12-16T03:10:00.000Z',
            },
          ],
          'unreadCount': 1,
        });
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/thong-bao/1') {
        directRequestCount++;
        return _json({
          'id': 1,
          'hoc_sinh_id': 5,
          'loai_su_kien': 'STUDENT_DROPPED_OFF',
          'tieu_de': 'Thông báo cũ',
          'noi_dung': 'Bé đã xuống xe tại điểm dừng.',
          'tao_luc': '2026-12-01T03:00:00.000Z',
          'da_doc_luc': null,
        });
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/phu-huynh/thong-bao/1/doc') {
        markReadCount++;
        return _json({'id': 1, 'da_doc_luc': '2026-12-16T03:10:00.000Z'});
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/con-cua-toi') {
        return _json([]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            isActive: true,
            initialNotificationId: 1,
            onSessionExpired: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(directRequestCount, 1);
      expect(markReadCount, 1);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('danh sách tự cập nhật khi có thông báo mới, không refresh tay', (
    tester,
  ) async {
    var listRequests = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/thong-bao') {
        listRequests++;
        return _json({
          'notifications': listRequests == 1
              ? []
              : [
                  {
                    'id': 63,
                    'hoc_sinh_id': 5,
                    'loai_su_kien': 'STUDENT_DROPPED_OFF',
                    'tieu_de': 'Con đã xuống xe',
                    'noi_dung': 'Xe đã tới điểm dừng.',
                    'tao_luc': '2026-12-20T03:00:00.000Z',
                    'da_doc_luc': null,
                  },
                ],
          'unreadCount': listRequests == 1 ? 0 : 1,
        });
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/con-cua-toi') {
        return _json([]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            isActive: true,
            onSessionExpired: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(listRequests, 1);
      expect(find.text('Con đã xuống xe'), findsNothing);

      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();

      expect(listRequests, greaterThanOrEqualTo(2));
      expect(find.text('Con đã xuống xe'), findsOneWidget);
      expect(find.text('Thông báo (1)'), findsOneWidget);
    }, () => client);
  });

  testWidgets('đồng bộ hộp thư ngay khi ứng dụng quay lại foreground', (
    tester,
  ) async {
    var listRequests = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '/api/phu-huynh/thong-bao') {
        listRequests++;
        return _json({
          'notifications': listRequests == 1
              ? []
              : [
                  {
                    'id': 64,
                    'hoc_sinh_id': 5,
                    'loai_su_kien': 'STUDENT_DROPPED_OFF',
                    'tieu_de': 'Con đã xuống xe',
                    'noi_dung': 'Xe đã tới điểm dừng.',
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
        MaterialApp(
          home: NotificationsScreen(
            isActive: true,
            onSessionExpired: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(listRequests, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(listRequests, 2);
      expect(find.text('Con đã xuống xe'), findsOneWidget);
      expect(find.text('Thông báo (1)'), findsOneWidget);
    }, () => client);
  });
}
