import 'dart:convert';

import 'package:buscare_admin/main.dart';
import 'package:buscare_admin/screens/admin_shell.dart';
import 'package:buscare_admin/screens/approvals_screen.dart';
import 'package:buscare_admin/screens/fleet_screen.dart';
import 'package:buscare_admin/screens/login_screen.dart';
import 'package:buscare_admin/screens/monitor_screen.dart';
import 'package:buscare_admin/screens/people_screen.dart';
import 'package:buscare_admin/screens/routes_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Map<String, String> _jsonHeaders = {
  'content-type': 'application/json; charset=utf-8',
};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: _jsonHeaders);

const Map<String, dynamic> _vehicle = {
  'id': 1,
  'bien_so': '51A-12345',
  'suc_chua': 29,
  'han_dang_kiem': '2027-01-01',
};

const Map<String, dynamic> _inactiveDriver = {
  'id': 2,
  'ho_ten': 'Tài Xế Cũ',
  'email': 'taixecu@example.com',
  'dang_hoat_dong': false,
  'sdt': '0901234567',
  'so_gplx': 'GPLX-77',
  'han_gplx': '2030-01-01',
};

const Map<String, dynamic> _inactiveCaregiver = {
  'id': 3,
  'ho_ten': 'Bảo Mẫu Cũ',
  'email': 'baomaucu@example.com',
  'dang_hoat_dong': false,
  'sdt': '0902222333',
};

const Map<String, dynamic> _route = {
  'id': 10,
  'ten_tuyen': 'Tuyến Cũ',
  'bien_so': '51A-12345',
  'ten_tai_xe': 'Tài Xế Cũ',
  'ten_bao_mau': 'Bảo Mẫu Cũ',
  'xe_id': 1,
  'tai_xe_id': 2,
  'bao_mau_id': 3,
};

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(800, 1200),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

MockClient _routeClient(List<http.Request> calls) {
  return MockClient((request) async {
    calls.add(request);
    if (request.url.path == '/api/quan-ly/tuyen') return _json([_route]);
    if (request.url.path == '/api/quan-ly/xe') return _json([_vehicle]);
    if (request.url.path == '/api/quan-ly/tai-xe') {
      return _json([_inactiveDriver]);
    }
    if (request.url.path == '/api/quan-ly/bao-mau') {
      return _json([_inactiveCaregiver]);
    }
    return _json([]);
  });
}

MockClient _shellClient() {
  return MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/quan-ly/thong-ke') {
      return _json({
        'tong_xe': 1,
        'tong_tuyen': 1,
        'tong_hoc_sinh': 1,
        'tong_chuyen_ngay': 0,
        'chuyen_hoan_thanh': 0,
        'so_da_len_xe': 0,
      });
    }
    return _json([]);
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('sửa tuyến có tài xế và bảo mẫu đã khóa không crash dropdown', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final client = _routeClient(calls);
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: RoutesScreen()));
      expect(find.text('Tuyến Cũ'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Sửa tuyến'), findsOneWidget);
      expect(find.text('Tài Xế Cũ (đã khóa)'), findsOneWidget);
      expect(find.text('Bảo Mẫu Cũ (đã khóa)'), findsOneWidget);
    }, () => client);
  });

  testWidgets('mở form tuyến không crash khi API trả id xe bị trùng', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/tuyen') return _json([_route]);
      if (request.url.path == '/api/quan-ly/xe') {
        return _json([
          _vehicle,
          {..._vehicle, 'bien_so': '51B-54321'},
        ]);
      }
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([_inactiveDriver]);
      }
      if (request.url.path == '/api/quan-ly/bao-mau') {
        return _json([_inactiveCaregiver]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: RoutesScreen()));
      await tester.tap(find.byTooltip('Sửa tuyến'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Sửa tuyến'), findsOneWidget);
    }, () => client);
  });

  testWidgets('form tạo tuyến chặn tài xế không đủ điều kiện với xe', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (request.url.path == '/api/quan-ly/tuyen') return _json([]);
      if (request.url.path == '/api/quan-ly/xe') return _json([_vehicle]);
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([
          {'id': 7, 'ho_ten': 'Tài Xế Thiếu', 'dang_hoat_dong': true},
        ]);
      }
      if (request.url.path == '/api/quan-ly/tai-xe/dieu-kien-phan-cong') {
        return _json([
          {
            'id': 7,
            'ho_ten': 'Tài Xế Thiếu',
            'dang_hoat_dong': true,
            'du_dieu_kien': false,
            'ly_do': ['Hồ sơ tài xế chưa được duyệt và kích hoạt.'],
          },
        ]);
      }
      if (request.url.path == '/api/quan-ly/bao-mau') return _json([]);
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: RoutesScreen()));
      await tester.tap(find.byIcon(Icons.add_road));
      await tester.pumpAndSettle();

      expect(find.text('Thêm tuyến'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Tuyến mới');
      await tester.tap(find.byType(DropdownButtonFormField<int>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('51A-12345').last);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Không có tài xế đủ điều kiện cho xe này.'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Tài Xế Thiếu: Hồ sơ tài xế chưa được duyệt và kích hoạt.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      expect(
        calls.where(
          (request) =>
              request.method == 'POST' &&
              request.url.path == '/api/quan-ly/tuyen',
        ),
        isEmpty,
      );
    }, () => client);
  });

  testWidgets('form tuyến giải thích 404 khi backend chưa có API điều kiện', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/tuyen') return _json([]);
      if (request.url.path == '/api/quan-ly/xe') return _json([_vehicle]);
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([
          {'id': 7, 'ho_ten': 'Tài Xế Mẫu', 'dang_hoat_dong': true},
        ]);
      }
      if (request.url.path == '/api/quan-ly/tai-xe/dieu-kien-phan-cong') {
        return _json({
          'maLoi': 'KHONG_TIM_THAY',
          'loi': 'Không tìm thấy API được yêu cầu.',
        }, 404);
      }
      if (request.url.path == '/api/quan-ly/bao-mau') return _json([]);
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: RoutesScreen()));
      await tester.tap(find.byIcon(Icons.add_road));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('51A-12345').last);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Backend chưa có API kiểm tra điều kiện tài xế.'),
        findsOneWidget,
      );
      expect(find.text('Thử kiểm tra lại'), findsOneWidget);
    }, () => client);
  });

  testWidgets(
    'mở phân công tuyến không crash khi API trả id điểm dừng bị trùng',
    (tester) async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/quan-ly/tuyen') return _json([_route]);
        if (request.url.path == '/api/quan-ly/tuyen/10/diem-dung') {
          return _json([
            {'id': 1, 'thu_tu': 1, 'ten': 'Điểm A'},
            {'id': 1, 'thu_tu': 2, 'ten': 'Điểm A trùng'},
          ]);
        }
        if (request.url.path == '/api/quan-ly/dang-ky-tuyen') return _json([]);
        if (request.url.path == '/api/quan-ly/hoc-sinh') {
          return _json([
            {'id': 4, 'ho_ten': 'Học sinh A', 'ma_hs': 'HS004'},
          ]);
        }
        return _json([]);
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await _pump(tester, const Scaffold(body: RoutesScreen()));
        await tester.tap(find.text('Tuyến Cũ'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Phân công'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chọn học sinh và điểm dừng để phân công'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Phân công học sinh'), findsOneWidget);
      }, () => client);
    },
  );

  testWidgets(
    'mở form sửa tuyến không crash nếu xe hiện tại không có trong danh sách',
    (tester) async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/quan-ly/tuyen') return _json([_route]);
        if (request.url.path == '/api/quan-ly/xe') {
          return _json([
            {..._vehicle, 'id': 2},
          ]);
        }
        if (request.url.path == '/api/quan-ly/tai-xe') {
          return _json([_inactiveDriver]);
        }
        if (request.url.path == '/api/quan-ly/bao-mau') {
          return _json([_inactiveCaregiver]);
        }
        return _json([]);
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await _pump(tester, const Scaffold(body: RoutesScreen()));
        await tester.tap(find.byTooltip('Sửa tuyến'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Sửa tuyến'), findsOneWidget);
      }, () => client);
    },
  );

  testWidgets('thanh điều hướng 6 tab không tràn ở màn hình 360x800', (
    tester,
  ) async {
    final client = _shellClient();
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(
        tester,
        const AdminShell(
          themeMode: ThemeMode.system,
          onThemeModeChanged: _noopTheme,
          onLogout: _noopAsync,
        ),
        size: const Size(360, 800),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Tổng quan'), findsWidgets);
    }, () => client);
  });

  testWidgets('tab Giám sát hiển thị tọa độ GPS mới nhất của chuyến', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (request.url.path == '/api/quan-ly/giam-sat') {
        return _json([
          {
            'id': 1,
            'ten_tuyen': 'Tuyến A',
            'bien_so': '51A-12345',
            'chieu': 'DON_SANG',
            'trang_thai': 'DANG_CHAY',
            'vi_do': 10.7625,
            'kinh_do': 106.6602,
            'vi_tri_cap_nhat_luc': '2026-12-13T06:45:00Z',
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(
        tester,
        const Scaffold(body: MonitorScreen()),
        size: const Size(360, 800),
      );
      expect(
        calls.where((r) => r.url.path == '/api/quan-ly/giam-sat'),
        hasLength(1),
      );
      expect(find.textContaining('10.7625'), findsOneWidget);
      expect(find.textContaining('106.6602'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('form sửa tuyến không tràn với tên xe/tài xế dài ở 360px', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/tuyen') {
        return _json([
          {
            ..._route,
            'bien_so': '51A-12345-XE-DUA-DON-HOC-SINH',
            'ten_tai_xe': 'Nguyễn Văn Tài Xế Có Tên Rất Dài',
            'ten_bao_mau': 'Trần Thị Bảo Mẫu Có Tên Rất Dài',
          },
        ]);
      }
      if (request.url.path == '/api/quan-ly/xe') {
        return _json([
          {..._vehicle, 'bien_so': '51A-12345-XE-DUA-DON-HOC-SINH'},
        ]);
      }
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([
          {
            ..._inactiveDriver,
            'dang_hoat_dong': true,
            'ho_ten': 'Nguyễn Văn Tài Xế Có Tên Rất Dài',
          },
        ]);
      }
      if (request.url.path == '/api/quan-ly/bao-mau') {
        return _json([
          {
            ..._inactiveCaregiver,
            'dang_hoat_dong': true,
            'ho_ten': 'Trần Thị Bảo Mẫu Có Tên Rất Dài',
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(
        tester,
        const Scaffold(body: RoutesScreen()),
        size: const Size(360, 800),
      );
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Sửa tuyến'), findsOneWidget);
    }, () => client);
  });

  testWidgets('token hết hạn giữa phiên đưa về màn hình đăng nhập', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'nguoiDung': jsonEncode({
        'id': 1,
        'email': 'admin@xetruong.vn',
        'hoTen': 'Quản lý',
        'vaiTro': 'QUAN_LY',
      }),
    });
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'expired-token'});
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/api/auth/toi') {
        return _json({
          'id': 1,
          'email': 'admin@xetruong.vn',
          'ho_ten': 'Quản lý',
          'sdt': '0900000000',
          'vai_tro': 'QUAN_LY',
        });
      }
      if (request.url.path == '/api/quan-ly/thong-ke') {
        return _json({'loi': 'Phiên đăng nhập đã hết hạn'}, 401);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(const BusCareAdminApp());
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(
        requests.where(
          (request) =>
              request.method == 'DELETE' &&
              request.url.path == '/api/thong-bao/thiet-bi',
        ),
        isEmpty,
      );
    }, () => client);
  });

  testWidgets('ba tab Đội xe không tràn với dữ liệu dài ở 360px', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/xe') {
        return _json([
          {
            ..._vehicle,
            'bien_so': '51A-12345-XE-DUA-DON-HOC-SINH-TRUONG',
            'han_dang_kiem': '2027-12-31',
          },
        ]);
      }
      if (request.url.path == '/api/quan-ly/tai-xe') {
        return _json([
          {
            ..._inactiveDriver,
            'dang_hoat_dong': true,
            'ho_ten': 'Nguyễn Văn Tài Xế Có Họ Tên Rất Dài',
            'email': 'tai xe co email rat dai@example.com',
          },
        ]);
      }
      if (request.url.path == '/api/quan-ly/bao-mau') {
        return _json([
          {
            ..._inactiveCaregiver,
            'dang_hoat_dong': true,
            'ho_ten': 'Trần Thị Bảo Mẫu Có Họ Tên Rất Dài',
            'email': 'bao mau co email rat dai@example.com',
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(
        tester,
        const Scaffold(body: FleetScreen()),
        size: const Size(360, 800),
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Tài xế'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Bảo mẫu'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('sửa xe gửi PUT đúng id và dữ liệu đã nhập', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (request.url.path == '/api/quan-ly/xe') return _json([_vehicle]);
      if (request.method == 'PUT' && request.url.path == '/api/quan-ly/xe/1') {
        return _json(_vehicle);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: FleetScreen()));
      await tester.tap(find.byTooltip('Thao tác xe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sửa xe'));
      await tester.pumpAndSettle();
      expect(find.text('Sửa xe'), findsOneWidget);

      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), '51A-99999');
      await tester.enterText(fields.at(1), '45');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final puts = calls
          .where((r) => r.method == 'PUT' && r.url.path == '/api/quan-ly/xe/1')
          .toList();
      expect(puts, hasLength(1));
      expect(jsonDecode(puts.single.body), {
        'bienSo': '51A-99999',
        'sucChua': 45,
        'hanDangKiem': '2027-01-01',
        'hangGplxYeuCau': null,
      });
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets(
    'tab Phụ huynh không tràn với email và danh sách HS dài ở 360px',
    (tester) async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/quan-ly/phu-huynh') {
          return _json([
            {
              'id': 5,
              'ho_ten': 'Phụ Huynh Có Họ Tên Rất Dài Để Kiểm Tra Bố Cục',
              'email': 'phu.huynh.co.email.rat.dai@example.com',
              'dang_hoat_dong': true,
              'sdt': '0901111222',
              'hoc_sinh_ids': List.generate(12, (i) => i + 1),
            },
          ]);
        }
        return _json([]);
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await _pump(
          tester,
          const Scaffold(body: PeopleScreen()),
          size: const Size(360, 800),
        );
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Phụ Huynh Có Họ Tên'), findsOneWidget);
      }, () => client);
    },
  );

  testWidgets('tab Duyệt nghỉ phép không tràn với lý do dài ở 360px', (
    tester,
  ) async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/nghi-phep') {
        return _json([
          {
            'id': 7,
            'ho_ten': 'Nguyễn Văn Tài Xế Có Họ Tên Rất Dài',
            'vai_tro': 'TAI_XE',
            'tu_ngay': '2026-12-20',
            'den_ngay': '2026-12-21',
            'ly_do': 'Lý do nghỉ phép rất dài để kiểm tra khả năng xuống dòng trên màn hình hẹp.',
          },
        ]);
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(
        tester,
        const Scaffold(body: ApprovalsScreen()),
        size: const Size(360, 800),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Duyệt'), findsOneWidget);
    }, () => client);
  });
}

Future<void> _noopAsync() async {}

Future<void> _noopTheme(ThemeMode mode) async {}
