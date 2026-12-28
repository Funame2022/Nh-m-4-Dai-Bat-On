import 'dart:convert';

import 'package:buscare_admin/main.dart';
import 'package:buscare_admin/screens/staff/staff_screens.dart';
import 'package:buscare_admin/services/api_service.dart';
import 'package:buscare_admin/services/driver_location_access.dart';
import 'package:buscare_admin/services/staff_session.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _jsonHeaders = {'content-type': 'application/json'};

http.Response _json(Object data) =>
    http.Response(jsonEncode(data), 200, headers: _jsonHeaders);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'Admin staff login registers its push device through staff inbox channel',
    () async {
      String role = 'TAI_XE';
      final registeredApps = <String>[];
      final removedApps = <String>[];
      final client = MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path == '/api/auth/dang-nhap') {
          return _json({
            'token': 'staff-token',
            'nguoiDung': {
              'id': 7,
              'email': 'staff@example.com',
              'vaiTro': role,
            },
          });
        }
        if (request.url.path == '/api/thong-bao/thiet-bi') {
          final app = (jsonDecode(request.body) as Map)['ungDung'] as String;
          if (request.method == 'POST') {
            registeredApps.add(app);
          } else if (request.method == 'DELETE') {
            removedApps.add(app);
          }
          return _json({'ok': true});
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await ApiService.login('staff@example.com', 'password');
        await ApiService.registerNotificationDevice('fid-driver');
        await ApiService.removeNotificationDevice('fid-driver');
        await ApiService.logout();

        role = 'QUAN_LY';
        await ApiService.login('manager@example.com', 'password');
        await ApiService.registerNotificationDevice('fid-manager');

        expect(registeredApps, ['CLIENT', 'ADMIN']);
        expect(removedApps, ['CLIENT']);
      }, () => client);
    },
  );

  testWidgets(
    'Admin app restores a caregiver into the staff home, not admin shell',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({'auth_token': 'staff-token'});
      SharedPreferences.setMockInitialValues({
        'nguoiDung': jsonEncode({'id': 7, 'vaiTro': 'BAO_MAU'}),
      });
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/toi') {
          return _json({
            'id': 7,
            'email': 'staff@example.com',
            'ho_ten': 'Bảo mẫu',
            'vai_tro': 'BAO_MAU',
          });
        }
        if (request.url.path == '/api/van-hanh/chuyen-hom-nay') {
          return _json([]);
        }
        if (request.url.path == '/api/van-hanh/thong-bao-nhan-vien') {
          return _json([]);
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(const BusCareAdminApp());
        await tester.pumpAndSettle();

        expect(find.text('BusCare Bảo mẫu'), findsOneWidget);
        expect(find.text('Tổng quan'), findsNothing);
        expect(find.text('Chưa có ca được phân công'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets('expired staff session returns to login on app restore', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'staff-token'});
    SharedPreferences.setMockInitialValues({
      'nguoiDung': jsonEncode({'id': 7, 'vaiTro': 'TAI_XE'}),
      'staff_last_active_at': DateTime.now()
          .toUtc()
          .subtract(const Duration(minutes: 11))
          .millisecondsSinceEpoch,
    });
    final client = MockClient((request) async => _json({}));
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(const BusCareAdminApp());
      await tester.pumpAndSettle();

      expect(find.text('Đăng nhập'), findsOneWidget);
      expect(await ApiService.hasToken(), isFalse);
      expect(await StaffSession.lastActive(), isNull);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('driver home requests precise location before showing trips', (
    tester,
  ) async {
    final client = MockClient((request) async => _json([]));
    addTearDown(client.close);
    final access = DriverLocationAccess(
      checkPermission: () async => LocationPermission.denied,
      requestPermission: () async => LocationPermission.whileInUse,
      isLocationServiceEnabled: () async => true,
      getLocationAccuracy: () async => LocationAccuracyStatus.precise,
    );

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: DriverHomeScreen(onLogout: () {}, locationAccess: access),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BusCare Tài xế'), findsOneWidget);
      expect(
        find.text('Hôm nay chưa có chuyến được phân công'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
