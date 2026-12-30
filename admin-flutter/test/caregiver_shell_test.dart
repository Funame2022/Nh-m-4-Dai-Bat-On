import 'dart:convert';

import 'package:buscare_admin/screens/staff/caregiver_shell.dart';
import 'package:buscare_admin/screens/staff/staff_screens.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: const {'content-type': 'application/json'},
);

final _trip = {
  'id': 51,
  'ten_tuyen': 'Tuyến 02',
  'bien_so': '51A-12345',
  'chieu': 'DON_SANG',
  'trang_thai': 'DANG_CHAY',
};

Map<String, dynamic> _detail() => {
  'chuyenDi': _trip,
  'diemDung': [
    {'id': 3, 'thu_tu': 1, 'ten': 'Cổng trường', 'gio_du_kien': '07:30'},
  ],
  'hocSinh': [
    {
      'id': 8,
      'ho_ten': 'Nguyễn An',
      'ten_lop': 'Lớp 1A',
      'diem_dung_id': 3,
      'da_len_xe': false,
      'da_xuong_xe': false,
      'ly_do_nghi': null,
    },
  ],
  'xacNhanQuetXe': {
    'vaiTroBatBuoc': [
      {'vai_tro': 'BAO_MAU', 'nguoi_dung_id': 20},
    ],
    'daXacNhan': [],
  },
  'banGiao': [],
  'kiemTraXe': null,
};

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('caregiver shell dùng NavigationRail trên tablet', (
    tester,
  ) async {
    var selectedIndex = 0;
    tester.view.physicalSize = const Size(768, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => CaregiverShell(
            selectedIndex: selectedIndex,
            onTabSelected: (index) => setState(() => selectedIndex = index),
            pages: const [
              Text('Hôm nay body'),
              Text('Học sinh body'),
              Text('Tuyến body'),
              Text('Tài khoản body'),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('Học sinh'));
    await tester.pumpAndSettle();
    expect(find.text('Học sinh body'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'caregiver has independent tabs and route tab loads ordered stops lazily',
    (tester) async {
      var tripListRequests = 0;
      var tripDetailRequests = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/van-hanh/chuyen-hom-nay') {
          tripListRequests++;
          return _json([_trip]);
        }
        if (request.url.path == '/api/van-hanh/chuyen/51') {
          tripDetailRequests++;
          return _json(_detail());
        }
        if (request.url.path == '/api/van-hanh/thong-bao-nhan-vien') {
          return _json([]);
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        var selectedThemeMode = ThemeMode.system;
        await tester.pumpWidget(
          MaterialApp(
            home: CaregiverHomeScreen(
              onLogout: () {},
              themeMode: selectedThemeMode,
              onThemeModeChanged: (mode) async => selectedThemeMode = mode,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('BusCare Bảo mẫu'), findsOneWidget);
        expect(find.text('Chăm sóc học sinh'), findsNWidgets(2));
        expect(find.text('Hôm nay'), findsOneWidget);
        expect(find.text('Học sinh'), findsOneWidget);
        expect(find.text('Tuyến'), findsOneWidget);
        expect(find.text('Tài khoản'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('Đang chạy'), findsOneWidget);
        expect(tripListRequests, 1);
        expect(tripDetailRequests, 0);

        await tester.tap(find.text('Tài khoản'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Giao diện'));
        await tester.pumpAndSettle();
        expect(find.text('Chọn chế độ hiển thị'), findsOneWidget);
        await tester.tap(find.text('Tối'));
        await tester.pumpAndSettle();
        expect(selectedThemeMode, ThemeMode.dark);
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Tuyến'));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(ExpansionTile));
        await tester.pumpAndSettle();

        expect(find.text('Cổng trường'), findsOneWidget);
        expect(find.text('Dự kiến 07:30'), findsOneWidget);
        expect(tripDetailRequests, 1);

        await tester.tap(find.text('Học sinh'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tuyến'));
        await tester.pumpAndSettle();
        expect(find.text('Cổng trường'), findsOneWidget);
        expect(tripDetailRequests, 1);

        await tester.tap(find.text('Học sinh'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tuyến 02'));
        await tester.pumpAndSettle();

        expect(find.text('Nguyễn An'), findsOneWidget);
        expect(find.text('Quét QR lên xe'), findsOneWidget);
        expect(find.text('Bắt đầu chuyến'), findsNothing);
        expect(tripListRequests, 1);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets('empty caregiver home points to account tools and retry', (
    tester,
  ) async {
    var tripListRequests = 0;
    final client = MockClient((request) async {
      if (request.url.path == '/api/van-hanh/chuyen-hom-nay') {
        tripListRequests++;
        return _json([]);
      }
      if (request.url.path == '/api/van-hanh/thong-bao-nhan-vien') {
        return _json([]);
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(home: CaregiverHomeScreen(onLogout: () {})),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chưa có ca được phân công'), findsOneWidget);
      await tester.tap(find.text('Tài khoản'));
      await tester.pumpAndSettle();
      expect(find.text('Tài khoản bảo mẫu'), findsOneWidget);
      expect(find.text('Điểm danh khi mất mạng'), findsOneWidget);
      expect(find.text('Đơn nghỉ phép'), findsOneWidget);
      expect(find.text('Chuyến và học sinh'), findsOneWidget);
      expect(find.text('Hướng dẫn QR và bàn giao'), findsOneWidget);
      await tester.tap(find.text('Hướng dẫn QR và bàn giao'));
      await tester.pumpAndSettle();
      expect(find.textContaining('có hiệu lực 2 phút'), findsOneWidget);
      await tester.tap(find.text('Chuyến và học sinh'));
      await tester.pumpAndSettle();
      expect(find.text('Hôm nay'), findsOneWidget);
      expect(tripListRequests, 1);
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
