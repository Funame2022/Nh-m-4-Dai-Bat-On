import 'dart:convert';

import 'package:buscare_admin/screens/admin_notifications_screen.dart';
import 'package:material_ui/material_ui.dart';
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

  testWidgets('header thông báo gọn và không tràn ở màn hình nhỏ', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/thong-bao') {
        return _json({'notifications': [], 'unreadCount': 3});
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/thong-bao/van-hanh') {
        return _json({});
      }
      return _json([]);
    });
    addTearDown(client.close);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(home: AdminNotificationsScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Thông báo'), findsOneWidget);
      expect(find.byTooltip('Tùy chọn thông báo'), findsOneWidget);
      expect(find.byTooltip('Tình trạng gửi push'), findsNothing);
      expect(find.byTooltip('Cài đặt thông báo'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Tùy chọn thông báo'));
      await tester.pumpAndSettle();
      expect(find.text('Tình trạng gửi push'), findsOneWidget);
      expect(find.text('Cài đặt thông báo'), findsOneWidget);

      await tester.tap(find.text('Tình trạng gửi push'));
      await tester.pumpAndSettle();
      expect(find.text('Tổng quan 7 ngày gần nhất'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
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

  testWidgets('deep link tải thông báo cũ không nằm trong 50 mục gần nhất', (
    tester,
  ) async {
    var directRequestCount = 0;
    var markReadCount = 0;
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/thong-bao') {
        return _json({
          'notifications': [
            {
              'id': 51,
              'tieu_de': 'Thông báo gần đây',
              'noi_dung': 'Nội dung mới.',
              'tao_luc': '2026-12-16T03:00:00.000Z',
              'da_doc_luc': '2026-12-16T03:10:00.000Z',
            },
          ],
          'unreadCount': 1,
        });
      }
      if (request.method == 'GET' && request.url.path == '/api/thong-bao/1') {
        directRequestCount++;
        return _json({
          'id': 1,
          'tieu_de': 'Thông báo cũ',
          'noi_dung': 'Nội dung của thông báo cũ.',
          'tao_luc': '2026-12-01T03:00:00.000Z',
          'da_doc_luc': null,
        });
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/thong-bao/1/doc') {
        markReadCount++;
        return _json({'id': 1, 'da_doc_luc': '2026-12-16T03:10:00.000Z'});
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AdminNotificationsScreen(initialNotificationId: 1),
        ),
      );
      await tester.pumpAndSettle();

      expect(directRequestCount, 1);
      expect(markReadCount, 1);
      expect(find.text('Chi tiết thông báo'), findsOneWidget);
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
      expect(find.text('Thông báo'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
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
      expect(find.text('Thông báo'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    }, () => client);
  });
}
