import 'dart:convert';

import 'package:buscare_admin/screens/staff/driver_shell.dart';
import 'package:buscare_admin/screens/staff/staff_screens.dart';
import 'package:buscare_admin/services/driver_location_access.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: const {'content-type': 'application/json'},
);

class _CounterPage extends StatefulWidget {
  const _CounterPage();

  @override
  State<_CounterPage> createState() => _CounterPageState();
}

class _CounterPageState extends State<_CounterPage> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Đếm: $_count'),
        TextButton(
          onPressed: () => setState(() => _count++),
          child: const Text('Tăng'),
        ),
      ],
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('driver shell giữ trạng thái trang khi chuyển tab', (
    tester,
  ) async {
    var selectedIndex = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => DriverShell(
            selectedIndex: selectedIndex,
            onTabSelected: (index) => setState(() => selectedIndex = index),
            pages: const [
              _CounterPage(),
              _CounterPage(),
              _CounterPage(),
              _CounterPage(),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Tăng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chuyến').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hôm nay'));
    await tester.pumpAndSettle();

    expect(find.text('Đếm: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('driver shell dùng NavigationRail trên tablet', (tester) async {
    var selectedIndex = 0;
    tester.view.physicalSize = const Size(768, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => DriverShell(
            selectedIndex: selectedIndex,
            onTabSelected: (index) => setState(() => selectedIndex = index),
            pages: const [
              Text('Hôm nay body'),
              Text('Chuyến body'),
              Text('Dẫn đường body'),
              Text('Tài khoản body'),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('Dẫn đường'));
    await tester.pumpAndSettle();
    expect(find.text('Dẫn đường body'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'driver shell shows four tabs, useful empty states, and reuses trips data',
    (tester) async {
      var tripRequests = 0;
      var selectedThemeMode = ThemeMode.system;
      final client = MockClient((request) async {
        if (request.url.path == '/api/van-hanh/chuyen-hom-nay') {
          tripRequests++;
        }
        return _json([]);
      });
      addTearDown(client.close);

      final locationAccess = DriverLocationAccess(
        checkPermission: () async => LocationPermission.whileInUse,
        isLocationServiceEnabled: () async => true,
        getLocationAccuracy: () async => LocationAccuracyStatus.precise,
      );

      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: DriverHomeScreen(
              onLogout: () {},
              locationAccess: locationAccess,
              themeMode: selectedThemeMode,
              onThemeModeChanged: (mode) async => selectedThemeMode = mode,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('BusCare Tài xế'), findsOneWidget);
        expect(
          find.text('Hôm nay chưa có chuyến được phân công'),
          findsOneWidget,
        );
        expect(find.text('Hôm nay'), findsOneWidget);
        expect(find.text('Chuyến'), findsOneWidget);
        expect(find.text('Dẫn đường'), findsOneWidget);
        expect(find.text('Tài khoản'), findsOneWidget);
        expect(tripRequests, 1);

        await tester.tap(find.text('Dẫn đường'));
        await tester.pumpAndSettle();
        expect(find.text('Chưa có chuyến đang chạy'), findsOneWidget);

        await tester.tap(find.text('Xem chuyến'));
        await tester.pumpAndSettle();
        expect(find.text('Chuyến hôm nay'), findsOneWidget);
        expect(tripRequests, 1);

        await tester.tap(find.text('Tài khoản'));
        await tester.pumpAndSettle();
        expect(find.text('Tài khoản tài xế'), findsOneWidget);
        expect(find.text('Ca và chuyến được phân công'), findsOneWidget);
        await tester.tap(find.text('Khi bảo mẫu vắng mặt'));
        await tester.pumpAndSettle();
        expect(find.textContaining('đơn nghỉ đang chờ duyệt'), findsOneWidget);
        await tester.tap(find.text('Mở danh sách chuyến'));
        await tester.pumpAndSettle();
        expect(find.text('Chuyến hôm nay'), findsOneWidget);
        expect(tripRequests, 1);

        await tester.tap(find.text('Tài khoản'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -360));
        await tester.pumpAndSettle();
        expect(find.text('Đơn nghỉ phép'), findsOneWidget);
        await tester.tap(find.text('Giao diện'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tối'));
        await tester.pumpAndSettle();
        expect(selectedThemeMode, ThemeMode.dark);
        await tester.pageBack();
        await tester.pumpAndSettle();

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(tripRequests, 2);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets(
    'navigation tab opens the existing map from the running trip detail',
    (tester) async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/van-hanh/chuyen-hom-nay') {
          return _json([
            {
              'id': 31,
              'ten_tuyen': 'Tuyến 1',
              'bien_so': '51A-12345',
              'chieu': 'DON_SANG',
              'trang_thai': 'DANG_CHAY',
            },
          ]);
        }
        if (request.url.path == '/api/van-hanh/chuyen/31') {
          return _json({
            'chuyenDi': {
              'id': 31,
              'ten_tuyen': 'Tuyến 1',
              'bien_so': '51A-12345',
              'trang_thai': 'DANG_CHAY',
            },
            'hocSinh': [],
            'diemDung': [],
            'xacNhanQuetXe': {'vaiTroBatBuoc': [], 'daXacNhan': []},
            'banGiao': [],
          });
        }
        return _json([]);
      });
      addTearDown(client.close);

      final locationAccess = DriverLocationAccess(
        checkPermission: () async => LocationPermission.whileInUse,
        isLocationServiceEnabled: () async => true,
        getLocationAccuracy: () async => LocationAccuracyStatus.precise,
      );

      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: DriverHomeScreen(
              onLogout: () {},
              locationAccess: locationAccess,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dẫn đường'));
        await tester.pumpAndSettle();

        expect(find.text('Tuyến 1'), findsOneWidget);
        await tester.tap(find.text('Mở bản đồ và dẫn đường'));
        await tester.pumpAndSettle();

        expect(find.byTooltip('Ẩn bản đồ'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Ẩn bản đồ'));
        await tester.pumpAndSettle();
      }, () => client);
    },
  );
}
