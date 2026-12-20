import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_bus_client/screens/staff/staff_screens.dart';
import 'package:school_bus_client/services/driver_location_access.dart';
import 'package:school_bus_client/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _headers = {'content-type': 'application/json; charset=utf-8'};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: _headers);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('tài xế phải cấp quyền định vị trước khi vào danh sách chuyến', (
    tester,
  ) async {
    var permission = LocationPermission.denied;
    var requests = 0;
    final access = DriverLocationAccess(
      checkPermission: () async => permission,
      requestPermission: () async {
        requests += 1;
        return permission;
      },
      isLocationServiceEnabled: () async => true,
      getLocationAccuracy: () async => LocationAccuracyStatus.precise,
    );
    final client = MockClient((request) async {
      if (request.url.path == '/api/van-hanh/chuyen-hom-nay') {
        return _json([]);
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: DriverHomeScreen(onLogout: () {}, locationAccess: access),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cần quyền truy cập vị trí'), findsOneWidget);
      expect(requests, 1);

      permission = LocationPermission.whileInUse;
      await tester.tap(find.text('Cấp quyền định vị'));
      await tester.pumpAndSettle();
      expect(find.text('Cấp quyền định vị'), findsNothing);
      expect(
        find.text('Hôm nay chưa có chuyến được phân công'),
        findsOneWidget,
      );
    }, () => client);
  });

  testWidgets(
    'tài xế không chấp nhận vị trí gần đúng và hướng dẫn chọn vị trí chính xác',
    (tester) async {
      var openedSettings = false;
      final access = DriverLocationAccess(
        checkPermission: () async => LocationPermission.whileInUse,
        requestPermission: () async => LocationPermission.whileInUse,
        isLocationServiceEnabled: () async => true,
        getLocationAccuracy: () async => LocationAccuracyStatus.reduced,
        openAppSettings: () async {
          openedSettings = true;
          return true;
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DriverHomeScreen(onLogout: () {}, locationAccess: access),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cần vị trí chính xác'), findsOneWidget);

      await tester.tap(find.text('Chọn vị trí chính xác'));
      await tester.pumpAndSettle();
      expect(openedSettings, isTrue);
    },
  );

  testWidgets(
    'chi tiết chuyến có nút bản đồ nhỏ hơn nằm bên phải nút bắt đầu',
    (tester) async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/van-hanh/chuyen/5' &&
            request.method == 'GET') {
          return _json({
            'chuyenDi': {
              'id': 5,
              'ten_tuyen': 'Tuyến 10',
              'bien_so': '51A-12345',
              'chieu': 'DON_SANG',
              'trang_thai': 'CHUA_CHAY',
            },
            'diemDung': [],
            'hocSinh': [],
          });
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(
            home: StaffTripDetailScreen(tripId: 5, role: 'TAI_XE'),
          ),
        );
        await tester.pumpAndSettle();

        final start = find.widgetWithText(FilledButton, 'Bắt đầu chuyến');
        final mapButton = find.byTooltip('Mở bản đồ');
        expect(start, findsOneWidget);
        expect(mapButton, findsOneWidget);
        expect(
          tester.getSize(mapButton).width,
          lessThan(tester.getSize(start).width),
        );
        expect(
          tester.getCenter(mapButton).dx,
          greaterThan(tester.getCenter(start).dx),
        );
      }, () => client);
    },
  );

  testWidgets(
    'bắt đầu chuyến tự mở bản đồ dẫn đường và mũi tên quay lại ẩn bản đồ',
    (tester) async {
      var started = false;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/van-hanh/chuyen/5' && request.method == 'GET') {
          return _json({
            'chuyenDi': {
              'id': 5,
              'ten_tuyen': 'Tuyến 10',
              'bien_so': '51A-12345',
              'chieu': 'DON_SANG',
              'trang_thai': started ? 'DANG_CHAY' : 'CHUA_CHAY',
            },
            'diemDung': [],
            'hocSinh': [],
          });
        }
        if (path == '/api/van-hanh/chuyen/5/bat-dau' &&
            request.method == 'POST') {
          started = true;
          return _json({});
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(
            home: StaffTripDetailScreen(tripId: 5, role: 'TAI_XE'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Bắt đầu chuyến'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        expect(started, isTrue);
        expect(find.byTooltip('Ẩn bản đồ'), findsOneWidget);
        expect(find.text('Điểm đến kế tiếp'), findsOneWidget);

        await tester.tap(find.byTooltip('Ẩn bản đồ'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Ẩn bản đồ'), findsNothing);
        expect(
          find.widgetWithText(FilledButton, 'Kết thúc chuyến'),
          findsOneWidget,
        );
        expect(find.byTooltip('Mở bản đồ'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }, () => client);
    },
  );

  testWidgets(
    'mở chi tiết và kết thúc chuyến không phát sinh lỗi setState Future',
    (tester) async {
      var finished = false;
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/api/van-hanh/chuyen/5' && request.method == 'GET') {
          return _json({
            'chuyenDi': {
              'id': 5,
              'ten_tuyen': 'Tuyến 10',
              'bien_so': '51A-12345',
              'chieu': 'TRA_CHIEU',
              'trang_thai': finished ? 'HOAN_THANH' : 'DANG_CHAY',
            },
            'diemDung': [],
            'hocSinh': [],
          });
        }
        if (path == '/api/van-hanh/chuyen/5/ket-thuc' &&
            request.method == 'POST') {
          finished = true;
          return _json({});
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(
            home: StaffTripDetailScreen(tripId: 5, role: 'TAI_XE'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.widgetWithText(FilledButton, 'Kết thúc chuyến'),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Kết thúc chuyến'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(finished, isTrue);
        expect(find.text('Đã kết thúc chuyến'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Kết thúc chuyến'),
          findsNothing,
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }, () => client);
    },
  );

  testWidgets(
    'sự kiện hộp thư realtime làm mới danh sách chuyến dù không có thông báo mới',
    (tester) async {
      var tripRequests = 0;
      var coChuyen = false;
      final access = DriverLocationAccess(
        checkPermission: () async => LocationPermission.whileInUse,
        requestPermission: () async => LocationPermission.whileInUse,
        isLocationServiceEnabled: () async => true,
        getLocationAccuracy: () async => LocationAccuracyStatus.precise,
      );
      final client = MockClient((request) async {
        if (request.url.path == '/api/van-hanh/chuyen-hom-nay') {
          tripRequests++;
          return _json(
            coChuyen
                ? [
                    {
                      'id': 9,
                      'tuyen_id': 3,
                      'ten_tuyen': 'Tuyến mới',
                      'bien_so': '51A-99999',
                      'chieu': 'DON_SANG',
                      'trang_thai': 'CHUA_CHAY',
                    },
                  ]
                : [],
          );
        }
        if (request.url.path == '/api/van-hanh/thong-bao-nhan-vien') {
          return _json([]);
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: DriverHomeScreen(onLogout: () {}, locationAccess: access),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Hôm nay chưa có chuyến được phân công'),
          findsOneWidget,
        );
        final truoc = tripRequests;

        coChuyen = true;
        NotificationService.instance.notifyInboxChanged();
        await tester.pumpAndSettle();

        expect(tripRequests, greaterThan(truoc));
        expect(find.text('Tuyến mới'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }, () => client);
    },
  );
}
