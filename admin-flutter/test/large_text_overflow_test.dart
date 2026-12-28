import 'dart:convert';

import 'package:buscare_admin/screens/admin_shell.dart';
import 'package:buscare_admin/screens/login_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

final _dashboard = {
  'tong_xe': 3,
  'tong_tuyen': 2,
  'tong_hoc_sinh': 120,
  'tong_chuyen_ngay': 4,
  'chuyen_hoan_thanh': 1,
  'so_da_len_xe': 25,
};

final _driver = {
  'id': 3,
  'nguoi_dung_id': 11,
  'ho_ten': 'Trần Văn Tài Xế Có Tên Dài',
  'email': 'taixe@xetruong.vn',
  'sdt': '0901234567',
  'dang_hoat_dong': false,
  'so_gplx': 'GPLX-77',
  'han_gplx': '2030-01-01',
};

final _parent = {
  'id': 40,
  'nguoi_dung_id': 40,
  'ho_ten': 'Phụ Huynh Có Họ Tên Dài',
  'email': 'phuhuynh@xetruong.vn',
  'sdt': '0901111222',
  'dang_hoat_dong': true,
  'hoc_sinh_ids': [1, 2, 3],
};

final _route = {
  'id': 10,
  'ten_tuyen': 'Tuyến Có Tên Khá Dài',
  'bien_so': '51B-246.89',
  'ten_tai_xe': 'Trần Văn Tài Xế',
  'ten_bao_mau': 'Lê Thị Bảo Mẫu',
  'xe_id': 1,
  'tai_xe_id': 3,
  'bao_mau_id': 4,
};

MockClient _client() => MockClient((request) async {
  final path = request.url.path;
  if (path == '/api/quan-ly/thong-ke') return _json(_dashboard);
  if (path == '/api/van-hanh/chuyen-hom-nay' ||
      path == '/api/quan-ly/thong-bao-nhan-vien' ||
      path == '/api/quan-ly/nghi-phep' ||
      path == '/api/quan-ly/bao-nghi' ||
      path == '/api/quan-ly/giam-sat') {
    return _json([]);
  }
  if (path == '/api/quan-ly/tai-xe') return _json([_driver]);
  if (path == '/api/quan-ly/bao-mau') return _json([]);
  if (path == '/api/quan-ly/xe') {
    return _json([
      {
        'id': 1,
        'bien_so': '51B-246.89',
        'suc_chua': 29,
        'han_dang_kiem': '2027-06-29',
      },
    ]);
  }
  if (path == '/api/quan-ly/phu-huynh') return _json([_parent]);
  if (path == '/api/quan-ly/hoc-sinh') return _json([]);
  if (path == '/api/quan-ly/lop') return _json([]);
  if (path == '/api/quan-ly/tuyen') return _json([_route]);
  return _json([]);
});

Future<void> _pumpLargeText(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(360, 800),
  double scale = 1.5,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('đăng nhập không tràn khi chữ phóng 150%', (tester) async {
    await http.runWithClient(() async {
      await _pumpLargeText(
        tester,
        LoginScreen(onLoginSuccess: () {}),
        size: const Size(338, 720),
      );
      expect(tester.takeException(), isNull);
    }, _client);
  });

  testWidgets('tổng quan không tràn khi chữ phóng 150%', (tester) async {
    await http.runWithClient(() async {
      await _pumpLargeText(
        tester,
        AdminShell(
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) async {},
          onLogout: () async {},
        ),
        size: const Size(338, 720),
      );
      expect(tester.takeException(), isNull);
    }, _client);
  });

  testWidgets('thanh điều hướng và các tab không tràn khi chữ phóng 150%', (
    tester,
  ) async {
    await http.runWithClient(() async {
      await _pumpLargeText(
        tester,
        AdminShell(
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) async {},
          onLogout: () async {},
        ),
        size: const Size(338, 720),
      );

      for (final label in ['Đội xe', 'Con người', 'Tuyến', 'Chức năng']) {
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Tràn ở $label');
      }
    }, _client);
  });

  testWidgets('chi tiết tuyến không tràn khi chữ phóng 150%', (tester) async {
    await http.runWithClient(() async {
      await _pumpLargeText(
        tester,
        AdminShell(
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) async {},
          onLogout: () async {},
        ),
        size: const Size(338, 720),
      );
      await tester.tap(find.text('Tuyến').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tuyến Có Tên Khá Dài'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Tràn ở chi tiết tuyến');

      for (final tab in ['Phân công', 'Chuyến']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Tràn ở tab $tab');
      }
    }, _client);
  });

  testWidgets('chi tiết tài khoản không tràn khi chữ phóng 150%', (
    tester,
  ) async {
    await http.runWithClient(() async {
      await _pumpLargeText(
        tester,
        AdminShell(
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) async {},
          onLogout: () async {},
        ),
        size: const Size(338, 720),
      );
      await tester.tap(find.text('Con người').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Chi tiết tài khoản').first);
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Tràn ở chi tiết tài khoản',
      );
    }, _client);
  });

  testWidgets('tổng quan không tràn ở 320px với chữ phóng 150%', (
    tester,
  ) async {
    await http.runWithClient(() async {
      await _pumpLargeText(
        tester,
        AdminShell(
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) async {},
          onLogout: () async {},
        ),
        size: const Size(320, 640),
      );
      expect(tester.takeException(), isNull);
    }, _client);
  });
}
