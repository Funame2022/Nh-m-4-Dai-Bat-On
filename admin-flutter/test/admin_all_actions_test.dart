import 'dart:convert';

import 'package:buscare_admin/screens/admin_shell.dart';
import 'package:buscare_admin/screens/approvals_screen.dart';
import 'package:buscare_admin/screens/fleet_screen.dart';
import 'package:buscare_admin/screens/people_screen.dart';
import 'package:buscare_admin/screens/routes_screen.dart';
import 'package:buscare_admin/widgets/stop_map_picker.dart';
import 'package:buscare_admin/widgets/trip_date_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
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

const Map<String, dynamic> _driver = {
  'id': 2,
  'ho_ten': 'Tài Xế Một',
  'email': 'taixe1@example.com',
  'dang_hoat_dong': true,
  'sdt': '0901234567',
  'so_gplx': 'GPLX-77',
  'han_gplx': '2030-01-01',
};

const Map<String, dynamic> _caregiver = {
  'id': 3,
  'ho_ten': 'Bảo Mẫu Một',
  'email': 'baomau1@example.com',
  'dang_hoat_dong': true,
  'sdt': '0902222333',
};

const Map<String, dynamic> _parent = {
  'id': 5,
  'ho_ten': 'Phụ Huynh Cũ',
  'email': 'phuhuynh@example.com',
  'dang_hoat_dong': true,
  'sdt': '0901111222',
  'hoc_sinh_ids': [1],
};

const Map<String, dynamic> _studentA = {
  'id': 1,
  'ho_ten': 'Học Sinh A',
  'ma_hs': 'HS001',
  'ten_lop': '10A1',
  'ten_truong': 'THPT A',
};

const Map<String, dynamic> _studentB = {
  'id': 2,
  'ho_ten': 'Học Sinh B',
  'ma_hs': 'HS002',
  'ten_lop': '10A1',
  'ten_truong': 'THPT A',
};

const Map<String, dynamic> _class = {
  'id': 1,
  'ten_lop': '10A1',
  'ten_truong': 'THPT A',
};

const Map<String, dynamic> _route = {
  'id': 10,
  'ten_tuyen': 'Tuyến Cũ',
  'bien_so': '51A-12345',
  'ten_tai_xe': 'Tài Xế Một',
  'ten_bao_mau': 'Bảo Mẫu Một',
  'xe_id': 1,
  'tai_xe_id': 2,
  'bao_mau_id': 3,
};

const Map<String, dynamic> _stop = {
  'id': 21,
  'thu_tu': 1,
  'ten': 'Điểm A',
  'vi_do': 10.5,
  'kinh_do': 106.7,
  'gio_du_kien': '06:30',
};

const Map<String, dynamic> _roster = {
  'hoc_sinh_id': 1,
  'ho_ten': 'Học Sinh A',
  'ten_diem_dung': 'Điểm A',
  'chieu': 'DON_SANG',
};

const Map<String, dynamic> _leave = {
  'id': 7,
  'ho_ten': 'Tài Xế Một',
  'vai_tro': 'TAI_XE',
  'tu_ngay': '2026-12-20',
  'den_ngay': '2026-12-21',
  'ly_do': 'Việc gia đình',
};

const Map<String, dynamic> _absence1 = {
  'id': 8,
  'ho_ten': 'Học Sinh A',
  'ten_lop': '10A1',
  'ngay': '2026-12-20',
  'ly_do': 'Ốm',
  'da_chap_nhan': false,
};

const Map<String, dynamic> _absence2 = {
  'id': 9,
  'ho_ten': 'Học Sinh B',
  'ten_lop': '10A1',
  'ngay': '2026-12-21',
  'ly_do': 'Khám bệnh',
  'da_chap_nhan': false,
};

const Map<String, dynamic> _absenceRejected = {
  'id': 10,
  'ho_ten': 'Học Sinh C',
  'ten_lop': '10A1',
  'ngay': '2026-12-22',
  'ly_do': 'Việc nhà',
  'da_chap_nhan': false,
  'trang_thai': 'REJECTED',
};

bool _hit(http.Request r, String method, String path) =>
    r.method == method && r.url.path == path;

Map<String, dynamic> _bodyOf(http.Request r) =>
    jsonDecode(r.body) as Map<String, dynamic>;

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

Finder _dialogFields() => find.descendant(
  of: find.byType(AlertDialog),
  matching: find.byType(TextField),
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Xe: tạo POST, xóa có hủy trước rồi mới DELETE', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (_hit(request, 'GET', '/api/quan-ly/xe')) return _json([_vehicle]);
      if (_hit(request, 'POST', '/api/quan-ly/xe')) return _json({}, 201);
      if (request.method == 'DELETE' &&
          request.url.path.startsWith('/api/quan-ly/xe/')) {
        return _json({});
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: FleetScreen()));
      expect(find.text('51A-12345'), findsOneWidget);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Thêm xe'), findsOneWidget);
      final fields = _dialogFields();
      expect(fields, findsNWidgets(3));
      await tester.enterText(fields.at(0), '51A-88888');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final posts = calls
          .where((r) => _hit(r, 'POST', '/api/quan-ly/xe'))
          .toList();
      expect(posts, hasLength(1));
      expect(_bodyOf(posts.single), {
        'bienSo': '51A-88888',
        'sucChua': 29,
        'hanDangKiem': null,
        'hangGplxYeuCau': null,
      });

      // Hủy lần đầu: không được có DELETE.
      await tester.tap(find.byTooltip('Thao tác xe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa xe'));
      await tester.pumpAndSettle();
      expect(find.text('Xóa xe'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(calls.where((r) => r.method == 'DELETE'), isEmpty);

      // Xác nhận: đúng một DELETE.
      await tester.tap(find.byTooltip('Thao tác xe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa xe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đồng ý'));
      await tester.pumpAndSettle();
      final deletes = calls
          .where((r) => _hit(r, 'DELETE', '/api/quan-ly/xe/1'))
          .toList();
      expect(deletes, hasLength(1));
      expect(
        calls.where((r) => _hit(r, 'GET', '/api/quan-ly/xe')).length,
        3,
        reason: 'Tải ban đầu, sau tạo và sau xóa đều phải GET danh sách xe',
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Tài xế: tạo POST, sửa PUT, vô hiệu hóa DELETE', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (_hit(request, 'GET', '/api/quan-ly/tai-xe')) return _json([_driver]);
      if (_hit(request, 'POST', '/api/quan-ly/tai-xe')) return _json({}, 201);
      if (_hit(request, 'PUT', '/api/quan-ly/tai-xe/2')) return _json({});
      if (_hit(request, 'DELETE', '/api/quan-ly/tai-xe/2')) return _json({});
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: FleetScreen()));
      await tester.tap(find.text('Tài xế'));
      await tester.pumpAndSettle();
      expect(find.text('Tài Xế Một'), findsOneWidget);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Thêm tài xế'), findsOneWidget);
      final fields = _dialogFields();
      expect(fields, findsNWidgets(7));
      await tester.enterText(fields.at(0), 'taixe2@example.com');
      await tester.enterText(fields.at(1), 'MatKhau123');
      await tester.enterText(fields.at(2), 'Tài Xế Hai');
      await tester.enterText(fields.at(3), '0909999888');
      await tester.enterText(fields.at(4), 'GPLX-99');
      await tester.enterText(fields.at(6), '2031-05-06');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final posts = calls
          .where((r) => _hit(r, 'POST', '/api/quan-ly/tai-xe'))
          .toList();
      expect(posts, hasLength(1));
      expect(_bodyOf(posts.single), {
        'email': 'taixe2@example.com',
        'matKhau': 'MatKhau123',
        'hoTen': 'Tài Xế Hai',
        'sdt': '0909999888',
        'soGplx': 'GPLX-99',
        'hanGplx': '2031-05-06',
        'hangGplx': null,
        'ngayCapGplx': null,
      });

      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sửa thông tin'));
      await tester.pumpAndSettle();
      expect(find.text('Sửa tài xế'), findsOneWidget);
      final editFields = _dialogFields();
      expect(editFields, findsNWidgets(5));
      await tester.enterText(editFields.at(0), 'Tài Xế Hai Sửa');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final puts = calls
          .where((r) => _hit(r, 'PUT', '/api/quan-ly/tai-xe/2'))
          .toList();
      expect(puts, hasLength(1));
      expect(_bodyOf(puts.single), {
        'hoTen': 'Tài Xế Hai Sửa',
        'sdt': '0901234567',
        'soGplx': 'GPLX-77',
        'hanGplx': '2030-01-01',
        'hangGplx': null,
        'ngayCapGplx': null,
      });

      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Khóa tài khoản'));
      await tester.pumpAndSettle();
      expect(find.text('Khóa tài khoản'), findsOneWidget);
      await tester.tap(find.text('Khóa'));
      await tester.pumpAndSettle();
      expect(
        calls.where((r) => _hit(r, 'DELETE', '/api/quan-ly/tai-xe/2')).length,
        1,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Tài xế: xác minh GPLX cần xác nhận rõ ràng', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (_hit(request, 'GET', '/api/quan-ly/tai-xe')) return _json([_driver]);
      if (_hit(request, 'POST', '/api/quan-ly/tai-xe/2/xac-minh-gplx')) {
        return _json({});
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: FleetScreen()));
      await tester.tap(find.text('Tài xế'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác minh đạt'));
      await tester.pumpAndSettle();

      expect(find.text('Xác minh GPLX'), findsOneWidget);
      await tester.tap(find.text('Đồng ý'));
      await tester.pumpAndSettle();

      final request = calls.singleWhere(
        (request) =>
            _hit(request, 'POST', '/api/quan-ly/tai-xe/2/xac-minh-gplx'),
      );
      expect(jsonDecode(request.body), {
        'trangThai': 'DAT',
        'ghiChu': 'Đã đối chiếu với giấy tờ gốc hoặc nguồn xác minh hợp lệ.',
      });
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Bảo mẫu: tạo POST và sửa PUT', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (_hit(request, 'GET', '/api/quan-ly/bao-mau')) {
        return _json([_caregiver]);
      }
      if (_hit(request, 'POST', '/api/quan-ly/bao-mau')) return _json({}, 201);
      if (_hit(request, 'PUT', '/api/quan-ly/bao-mau/3')) return _json({});
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: FleetScreen()));
      await tester.tap(find.text('Bảo mẫu'));
      await tester.pumpAndSettle();
      expect(find.text('Bảo Mẫu Một'), findsOneWidget);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Thêm bảo mẫu'), findsOneWidget);
      final fields = _dialogFields();
      expect(fields, findsNWidgets(4));
      await tester.enterText(fields.at(0), 'baomau2@example.com');
      await tester.enterText(fields.at(1), 'MatKhau123');
      await tester.enterText(fields.at(2), 'Bảo Mẫu Hai');
      await tester.enterText(fields.at(3), '0907777666');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final posts = calls
          .where((r) => _hit(r, 'POST', '/api/quan-ly/bao-mau'))
          .toList();
      expect(posts, hasLength(1));
      expect(_bodyOf(posts.single), {
        'email': 'baomau2@example.com',
        'matKhau': 'MatKhau123',
        'hoTen': 'Bảo Mẫu Hai',
        'sdt': '0907777666',
      });

      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sửa thông tin'));
      await tester.pumpAndSettle();
      expect(find.text('Sửa bảo mẫu'), findsOneWidget);
      final editFields = _dialogFields();
      expect(editFields, findsNWidgets(2));
      await tester.enterText(editFields.at(0), 'Bảo Mẫu Sửa');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final puts = calls
          .where((r) => _hit(r, 'PUT', '/api/quan-ly/bao-mau/3'))
          .toList();
      expect(puts, hasLength(1));
      expect(_bodyOf(puts.single), {
        'hoTen': 'Bảo Mẫu Sửa',
        'sdt': '0902222333',
      });
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Phụ huynh: tạo POST, sửa PUT với chọn học sinh, tìm kiếm', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      final path = request.url.path;
      if (path == '/api/quan-ly/phu-huynh') {
        if (request.method == 'POST') return _json({}, 201);
        if (request.method == 'PUT') return _json({});
        return _json([_parent]);
      }
      if (_hit(request, 'GET', '/api/quan-ly/hoc-sinh')) {
        return _json([_studentA, _studentB]);
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: PeopleScreen()));
      expect(find.text('Phụ Huynh Cũ'), findsOneWidget);

      // Tạo phụ huynh + chọn 1 học sinh.
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Thêm phụ huynh'), findsOneWidget);
      final fields = _dialogFields();
      expect(fields, findsNWidgets(4));
      await tester.enterText(fields.at(0), 'phuhuynh@example.com');
      await tester.enterText(fields.at(1), 'MatKhau123');
      await tester.enterText(fields.at(2), 'Phụ Huynh Mới');
      await tester.enterText(fields.at(3), '0901111222');
      await tester.tap(find.text('Học Sinh A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final posts = calls
          .where((r) => _hit(r, 'POST', '/api/quan-ly/phu-huynh'))
          .toList();
      expect(posts, hasLength(1));
      expect(_bodyOf(posts.single), {
        'email': 'phuhuynh@example.com',
        'matKhau': 'MatKhau123',
        'hoTen': 'Phụ Huynh Mới',
        'sdt': '0901111222',
        'hocSinhIds': [1],
      });

      // Sửa phụ huynh: học sinh A đã chọn sẵn, thêm học sinh B.
      await tester.tap(find.byTooltip('Thao tác tài khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sửa thông tin'));
      await tester.pumpAndSettle();
      expect(find.text('Sửa phụ huynh'), findsOneWidget);
      final editFields = _dialogFields();
      expect(editFields, findsNWidgets(2));
      await tester.enterText(editFields.at(0), 'Phụ Huynh Sửa');
      await tester.tap(find.text('Học Sinh B'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final puts = calls
          .where((r) => _hit(r, 'PUT', '/api/quan-ly/phu-huynh/5'))
          .toList();
      expect(puts, hasLength(1));
      expect(_bodyOf(puts.single), {
        'hoTen': 'Phụ Huynh Sửa',
        'sdt': '0901111222',
        'hocSinhIds': [1, 2],
      });

      // Tìm kiếm: gõ rồi bấm nút làm mới -> GET kèm q.
      final searchField = find.byType(TextField).first;
      await tester.enterText(searchField, 'an');
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      final searches = calls
          .where(
            (r) =>
                _hit(r, 'GET', '/api/quan-ly/phu-huynh') &&
                r.url.queryParameters['q'] == 'an',
          )
          .toList();
      expect(searches, hasLength(1));
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Học sinh: validation trống và hiển thị lỗi máy chủ', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (_hit(request, 'GET', '/api/quan-ly/hoc-sinh')) {
        return _json([_studentA]);
      }
      if (_hit(request, 'GET', '/api/quan-ly/lop')) return _json([_class]);
      if (_hit(request, 'POST', '/api/quan-ly/hoc-sinh')) {
        return _json({'loi': 'Mã học sinh đã tồn tại'}, 409);
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: PeopleScreen()));
      await tester.tap(find.text('Học sinh'));
      await tester.pumpAndSettle();
      expect(find.text('Học Sinh A'), findsOneWidget);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Thêm học sinh'), findsOneWidget);

      // Lưu khi trống -> hiển thị lỗi ngay trong các trường chưa hợp lệ.
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Nhập mã học sinh.'), findsOneWidget);
      expect(find.text('Nhập họ tên.'), findsOneWidget);
      expect(
        calls.where((r) => _hit(r, 'POST', '/api/quan-ly/hoc-sinh')),
        isEmpty,
      );

      final fields = _dialogFields();
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.at(0), 'HS999');
      await tester.enterText(fields.at(1), 'Học Sinh Mới');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      expect(
        calls.where((r) => _hit(r, 'POST', '/api/quan-ly/hoc-sinh')).length,
        1,
      );
      expect(
        find.text('Mã học sinh đã tồn tại'),
        findsOneWidget,
        reason: 'Lỗi từ máy chủ phải hiển thị cho người dùng',
      );
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Tuyến: sửa tuyến gửi PUT đúng dữ liệu', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      final path = request.url.path;
      if (_hit(request, 'GET', '/api/quan-ly/tuyen')) return _json([_route]);
      if (_hit(request, 'PUT', '/api/quan-ly/tuyen/10')) return _json({});
      if (path == '/api/quan-ly/xe') return _json([_vehicle]);
      if (path == '/api/quan-ly/tai-xe') return _json([_driver]);
      if (path == '/api/quan-ly/bao-mau') return _json([_caregiver]);
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: RoutesScreen()));
      expect(find.text('Tuyến Cũ'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Sửa tuyến'), findsOneWidget);
      final nameField = _dialogFields().first;
      await tester.enterText(nameField, 'Tuyến Mới');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final puts = calls
          .where((r) => _hit(r, 'PUT', '/api/quan-ly/tuyen/10'))
          .toList();
      expect(puts, hasLength(1));
      expect(_bodyOf(puts.single), {
        'tenTuyen': 'Tuyến Mới',
        'xeId': 1,
        'taiXeId': 2,
        'baoMauId': 3,
      });
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Chi tiết tuyến: thêm và xóa điểm dừng', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      final path = request.url.path;
      if (_hit(request, 'GET', '/api/quan-ly/tuyen')) return _json([_route]);
      if (path == '/api/quan-ly/tuyen/10/diem-dung') {
        if (request.method == 'POST') return _json({}, 201);
        return _json([_stop]);
      }
      if (_hit(request, 'DELETE', '/api/quan-ly/tuyen/10/diem-dung/21')) {
        return _json({});
      }
      if (path == '/api/quan-ly/dang-ky-tuyen') return _json([]);
      if (path == '/api/van-hanh/chuyen-hom-nay') return _json([]);
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(
        tester,
        Scaffold(
          body: RouteDetailScreen(
            route: _route,
            stopMapPicker:
                (context, {double? initialLat, double? initialLng}) async {
                  return const StopMapSelection(
                    position: LatLng(10.7769, 106.7009),
                    placeId: 'ChIJstopmoi',
                    address: '123 Đường Ví Dụ, Quận 1',
                  );
                },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Điểm dừng'), findsOneWidget);
      expect(find.text('Điểm A'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add_location_alt));
      await tester.pumpAndSettle();
      expect(find.text('Thêm điểm dừng mới'), findsOneWidget);
      expect(find.text('Giờ đón sáng (HH:mm)'), findsOneWidget);
      expect(find.text('Giờ trả chiều (HH:mm)'), findsOneWidget);
      final fields = _dialogFields();
      expect(fields, findsNWidgets(3));
      expect(find.text('Vĩ độ'), findsNothing);
      expect(find.text('Kinh độ'), findsNothing);
      expect(find.text('Chưa chọn vị trí trên bản đồ'), findsOneWidget);
      await tester.enterText(fields.at(0), 'Điểm Mới');
      await tester.enterText(fields.at(1), '0715');
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng chọn vị trí trên bản đồ.'), findsOneWidget);
      expect(find.byKey(const ValueKey('app-error-notice')), findsNothing);
      expect(find.byType(SnackBar), findsNothing);

      await tester.tap(find.text('Chọn trên bản đồ'));
      await tester.pumpAndSettle();
      expect(find.text('123 Đường Ví Dụ, Quận 1'), findsOneWidget);
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();

      final posts = calls
          .where((r) => _hit(r, 'POST', '/api/quan-ly/tuyen/10/diem-dung'))
          .toList();
      expect(posts, hasLength(1));
      expect(_bodyOf(posts.single), {
        'ten': 'Điểm Mới',
        'viDo': 10.7769,
        'kinhDo': 106.7009,
        'placeId': 'ChIJstopmoi',
        'diaChi': '123 Đường Ví Dụ, Quận 1',
        'gioDuKienDonSang': '07:15',
        'gioDuKienTraChieu': null,
        'chieu': 'DON_SANG',
      });

      // Hủy trước: chưa được xóa.
      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      expect(find.text('Xóa điểm dừng'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(calls.where((r) => r.method == 'DELETE'), isEmpty);

      await tester.tap(find.byIcon(Icons.delete_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đồng ý'));
      await tester.pumpAndSettle();
      expect(
        calls
            .where(
              (r) => _hit(r, 'DELETE', '/api/quan-ly/tuyen/10/diem-dung/21'),
            )
            .length,
        1,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets(
    'Chi tiết tuyến: vị trí chạm bản đồ không có Place ID vẫn lưu tọa độ',
    (tester) async {
      final calls = <http.Request>[];
      final client = MockClient((request) async {
        calls.add(request);
        final path = request.url.path;
        if (path == '/api/quan-ly/tuyen/10/diem-dung') {
          if (request.method == 'POST') return _json({}, 201);
          return _json([]);
        }
        if (path == '/api/quan-ly/dang-ky-tuyen') return _json([]);
        if (path == '/api/van-hanh/chuyen-hom-nay') return _json([]);
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await _pump(
          tester,
          Scaffold(
            body: RouteDetailScreen(
              route: _route,
              stopMapPicker:
                  (context, {double? initialLat, double? initialLng}) async {
                    return const StopMapSelection(
                      position: LatLng(10.771, 106.691),
                    );
                  },
            ),
          ),
        );
        await tester.tap(find.byIcon(Icons.add_location_alt));
        await tester.pumpAndSettle();
        final fields = _dialogFields();
        await tester.enterText(fields.at(0), 'Điểm Tọa Độ');
        await tester.enterText(fields.at(1), '0730');
        await tester.tap(find.text('Chọn trên bản đồ'));
        await tester.pumpAndSettle();
        expect(
          find.text('Vị trí đã chọn trên bản đồ (10.771000, 106.691000)'),
          findsOneWidget,
        );
        await tester.tap(find.text('Lưu'));
        await tester.pumpAndSettle();

        final posts = calls
            .where((r) => _hit(r, 'POST', '/api/quan-ly/tuyen/10/diem-dung'))
            .toList();
        expect(posts, hasLength(1));
        expect(_bodyOf(posts.single), {
          'ten': 'Điểm Tọa Độ',
          'viDo': 10.771,
          'kinhDo': 106.691,
          'gioDuKienDonSang': '07:30',
          'gioDuKienTraChieu': null,
          'chieu': 'DON_SANG',
        });
        expect(_bodyOf(posts.single).containsKey('placeId'), isFalse);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets(
    'Chi tiết tuyến: hiển thị địa chỉ tạm dù reverse geocoding thiếu Place ID',
    (tester) async {
      final calls = <http.Request>[];
      final client = MockClient((request) async {
        calls.add(request);
        final path = request.url.path;
        if (path == '/api/quan-ly/tuyen/10/diem-dung') {
          if (request.method == 'POST') return _json({}, 201);
          return _json([]);
        }
        if (path == '/api/quan-ly/dang-ky-tuyen') return _json([]);
        if (path == '/api/van-hanh/chuyen-hom-nay') return _json([]);
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await _pump(
          tester,
          Scaffold(
            body: RouteDetailScreen(
              route: _route,
              stopMapPicker:
                  (context, {double? initialLat, double? initialLng}) async {
                    return const StopMapSelection(
                      position: LatLng(10.772, 106.692),
                      address: '88 Đường Tạm, Quận 3',
                    );
                  },
            ),
          ),
        );
        await tester.tap(find.byIcon(Icons.add_location_alt));
        await tester.pumpAndSettle();
        final fields = _dialogFields();
        await tester.enterText(fields.at(0), '3');
        await tester.enterText(fields.at(1), 'Điểm Có Địa Chỉ Tạm');
        await tester.tap(find.text('Chọn trên bản đồ'));
        await tester.pumpAndSettle();
        expect(find.text('88 Đường Tạm, Quận 3'), findsOneWidget);
        await tester.tap(find.text('Lưu'));
        await tester.pumpAndSettle();

        final posts = calls
            .where((r) => _hit(r, 'POST', '/api/quan-ly/tuyen/10/diem-dung'))
            .toList();
        expect(posts, hasLength(1));
        final body = _bodyOf(posts.single);
        expect(body['viDo'], 10.772);
        expect(body['kinhDo'], 106.692);
        expect(body['diaChi'], '88 Đường Tạm, Quận 3');
        expect(body.containsKey('placeId'), isFalse);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets('Chi tiết tuyến: phân công và bỏ phân công học sinh', (
    tester,
  ) async {
    final calls = <http.Request>[];
    var rosterPosts = 0;
    final client = MockClient((request) async {
      calls.add(request);
      final path = request.url.path;
      if (_hit(request, 'GET', '/api/quan-ly/tuyen')) return _json([_route]);
      if (_hit(request, 'GET', '/api/quan-ly/tuyen/10/diem-dung')) {
        return _json([_stop]);
      }
      if (path == '/api/quan-ly/dang-ky-tuyen') {
        if (request.method == 'POST') {
          rosterPosts += 1;
          return _json({}, 201);
        }
        return _json(rosterPosts > 0 ? [_roster] : []);
      }
      if (_hit(request, 'DELETE', '/api/quan-ly/dang-ky-tuyen/1/10/DON_SANG')) {
        return _json({});
      }
      if (_hit(request, 'GET', '/api/quan-ly/hoc-sinh')) {
        return _json([_studentA]);
      }
      if (path == '/api/van-hanh/chuyen-hom-nay') return _json([]);
      return _json({});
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
      expect(find.text('Phân công học sinh'), findsOneWidget);

      final assignButton = find.widgetWithText(FilledButton, 'Phân công');

      // Chưa chọn học sinh -> validation, chưa POST.
      await tester.tap(assignButton);
      await tester.pumpAndSettle();
      expect(find.text('Chọn học sinh và điểm dừng.'), findsOneWidget);
      expect(
        calls.where((r) => _hit(r, 'POST', '/api/quan-ly/dang-ky-tuyen')),
        isEmpty,
      );

      await tester.tap(find.byType(DropdownButtonFormField<int>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Học Sinh A (HS001)').last);
      await tester.pumpAndSettle();
      await tester.tap(assignButton);
      await tester.pumpAndSettle();

      final posts = calls
          .where((r) => _hit(r, 'POST', '/api/quan-ly/dang-ky-tuyen'))
          .toList();
      expect(posts, hasLength(1));
      expect(_bodyOf(posts.single), {
        'hocSinhId': 1,
        'tuyenId': 10,
        'diemDungId': 21,
        'chieu': 'DON_SANG',
      });

      // Hủy trước rồi mới xác nhận bỏ phân công.
      await tester.tap(find.byIcon(Icons.person_remove_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Bỏ phân công'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(calls.where((r) => r.method == 'DELETE'), isEmpty);

      await tester.tap(find.byIcon(Icons.person_remove_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đồng ý'));
      await tester.pumpAndSettle();
      expect(
        calls
            .where(
              (r) =>
                  _hit(r, 'DELETE', '/api/quan-ly/dang-ky-tuyen/1/10/DON_SANG'),
            )
            .length,
        1,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Chi tiết tuyến: dialog phân công không overflow ở 360x800', (
    tester,
  ) async {
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/quan-ly/tuyen') return _json([_route]);
      if (path == '/api/quan-ly/tuyen/10/diem-dung') return _json([_stop]);
      if (path == '/api/quan-ly/dang-ky-tuyen') return _json([]);
      if (path == '/api/quan-ly/hoc-sinh') return _json([_studentA]);
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(
        tester,
        const Scaffold(body: RoutesScreen()),
        size: const Size(360, 800),
      );
      await tester.tap(find.text('Tuyến Cũ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Phân công'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Chọn học sinh và điểm dừng để phân công'));
      await tester.pumpAndSettle();
      expect(find.text('Phân công học sinh'), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason: 'Dialog phân công không được overflow ở màn hình 360px',
      );

      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Chi tiết tuyến: tạo chuyến gửi POST', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (_hit(request, 'GET', '/api/quan-ly/tuyen')) return _json([_route]);
      if (_hit(request, 'GET', '/api/quan-ly/tuyen/10/diem-dung')) {
        return _json([_stop]);
      }
      if (request.url.path == '/api/quan-ly/dang-ky-tuyen') return _json([]);
      if (_hit(request, 'POST', '/api/quan-ly/chuyen-di')) {
        return _json({}, 201);
      }
      if (request.url.path == '/api/van-hanh/chuyen-hom-nay') {
        return _json([]);
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: RoutesScreen()));
      await tester.tap(find.text('Tuyến Cũ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chuyến'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tạo chuyến'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('trip-date-picker')), findsOneWidget);
      expect(
        find.text('Nhập DD/MM/YYYY hoặc chọn lịch ở biểu tượng bên phải.'),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Tạo chuyến'),
        ),
      );
      await tester.pumpAndSettle();

      final posts = calls
          .where((r) => _hit(r, 'POST', '/api/quan-ly/chuyen-di'))
          .toList();
      expect(posts, hasLength(1));
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      expect(_bodyOf(posts.single), {
        'tuyenId': 10,
        'ngay': formatIsoDate(today),
        'chieu': 'DON_SANG',
      });
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Duyệt: từ chối nghỉ phép gửi PATCH', (tester) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (_hit(request, 'GET', '/api/quan-ly/nghi-phep')) {
        return _json([_leave]);
      }
      if (_hit(request, 'PATCH', '/api/quan-ly/nghi-phep/7/duyet')) {
        return _json({});
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: ApprovalsScreen()));
      expect(find.text('Tài Xế Một • TAI_XE'), findsOneWidget);

      await tester.tap(find.text('Từ chối'));
      await tester.pumpAndSettle();

      final patches = calls
          .where((r) => _hit(r, 'PATCH', '/api/quan-ly/nghi-phep/7/duyet'))
          .toList();
      expect(patches, hasLength(1));
      expect(_bodyOf(patches.single), {'trangThai': 'REJECTED'});
      expect(
        calls.where((r) => _hit(r, 'GET', '/api/quan-ly/nghi-phep')).length,
        2,
        reason: 'Sau từ chối phải tải lại danh sách nghỉ phép',
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Duyệt: chấp nhận và từ chối báo nghỉ học sinh gửi PATCH', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final trangThai = <int, String>{8: 'PENDING', 9: 'PENDING'};
    List<Map<String, dynamic>> danhSach() => [
      for (final item in [_absence1, _absence2])
        {
          ...item,
          'trang_thai': trangThai[item['id']],
          'da_chap_nhan': trangThai[item['id']] == 'APPROVED',
        },
    ];
    final client = MockClient((request) async {
      calls.add(request);
      if (_hit(request, 'GET', '/api/quan-ly/bao-nghi')) {
        return _json(danhSach());
      }
      if (request.method == 'PATCH' &&
          request.url.path.startsWith('/api/quan-ly/bao-nghi/')) {
        final id = int.parse(request.url.pathSegments[3]);
        final approved = _bodyOf(request)['daChapNhan'] as bool;
        trangThai[id] = approved ? 'APPROVED' : 'REJECTED';
        return _json({
          ...(id == 8 ? _absence1 : _absence2),
          'trang_thai': trangThai[id],
          'da_chap_nhan': approved,
        });
      }
      return _json([]);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: ApprovalsScreen()));
      await tester.tap(find.text('Học sinh nghỉ'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Học Sinh A'), findsOneWidget);
      expect(find.textContaining('Học Sinh B'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.check).first);
      await tester.pumpAndSettle();
      final approve = calls
          .where((r) => _hit(r, 'PATCH', '/api/quan-ly/bao-nghi/8/duyet'))
          .toList();
      expect(approve, hasLength(1));
      expect(_bodyOf(approve.single), {'daChapNhan': true});
      expect(find.text('Đã chấp nhận'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      final reject = calls
          .where((r) => _hit(r, 'PATCH', '/api/quan-ly/bao-nghi/9/duyet'))
          .toList();
      expect(reject, hasLength(1));
      expect(_bodyOf(reject.single), {'daChapNhan': false});
      expect(find.text('Đã từ chối'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(
        calls.where((r) => _hit(r, 'GET', '/api/quan-ly/bao-nghi')).length,
        3,
        reason: 'Mỗi lần duyệt/từ chối đều phải tải lại danh sách',
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Duyệt: đơn báo nghỉ đã bị từ chối không còn nút chấp nhận', (
    tester,
  ) async {
    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      if (_hit(request, 'GET', '/api/quan-ly/bao-nghi')) {
        return _json([_absenceRejected]);
      }
      return _json({});
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await _pump(tester, const Scaffold(body: ApprovalsScreen()));
      await tester.tap(find.text('Học sinh nghỉ'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Học Sinh C'), findsOneWidget);
      expect(find.text('Đã từ chối'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(
        calls.where((r) => r.method == 'PATCH'),
        isEmpty,
        reason: 'Không được gửi yêu cầu chấp nhận đơn đã từ chối',
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets(
    'AdminShell: điều hướng Giám sát, refresh Tổng quan, đổi giao diện, đăng xuất',
    (tester) async {
      final calls = <http.Request>[];
      var dashboardLoads = 0;
      final client = MockClient((request) async {
        calls.add(request);
        final path = request.url.path;
        if (path == '/api/quan-ly/thong-ke') {
          dashboardLoads += 1;
          return _json({'tong_xe': 1});
        }
        if (path == '/api/van-hanh/chuyen-hom-nay' ||
            path == '/api/quan-ly/thong-bao-nhan-vien' ||
            path == '/api/quan-ly/xe' ||
            path == '/api/quan-ly/phu-huynh' ||
            path == '/api/quan-ly/hoc-sinh' ||
            path == '/api/quan-ly/tuyen' ||
            path == '/api/quan-ly/nghi-phep' ||
            path == '/api/quan-ly/bao-nghi') {
          return _json([]);
        }
        return _json([]);
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        var themeMode = ThemeMode.system;
        var themeChanges = 0;
        var loggedOut = false;
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) => AdminShell(
                themeMode: themeMode,
                onThemeModeChanged: (mode) async {
                  themeChanges += 1;
                  setState(() => themeMode = mode);
                },
                onLogout: () async {
                  loggedOut = true;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Tổng quan hôm nay'), findsOneWidget);

        // Giám sát là chức năng không ghim, mở qua menu Chức năng.
        await tester.tap(find.text('Chức năng'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Giám sát'));
        await tester.pumpAndSettle();
        expect(find.text('Chuyến & GPS'), findsOneWidget);
        await tester.tap(find.text('Hộp thư phân công'));
        await tester.pumpAndSettle();
        expect(find.text('Chưa có thông báo phân công'), findsOneWidget);

        // Về Tổng quan và làm mới.
        await tester.tap(find.byTooltip('Tổng quan'));
        await tester.pumpAndSettle();
        final loadsBefore = dashboardLoads;
        await tester.tap(find.byIcon(Icons.refresh));
        await tester.pumpAndSettle();
        expect(dashboardLoads, loadsBefore + 1);

        // Mở lịch sử đăng nhập từ menu tài khoản.
        await tester.tap(find.byTooltip('Tài khoản và cài đặt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lịch sử đăng nhập'));
        await tester.pumpAndSettle();
        expect(find.text('Lịch sử đăng nhập'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Đổi giao diện.
        await tester.tap(find.byTooltip('Tài khoản và cài đặt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Giao diện'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tối'));
        await tester.pumpAndSettle();
        expect(themeChanges, 1);
        expect(themeMode, ThemeMode.dark);
        expect(find.text('Chọn chế độ hiển thị'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Đăng xuất.
        await tester.tap(find.byTooltip('Tài khoản và cài đặt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đăng xuất'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Đăng xuất'),
          ),
        );
        await tester.pumpAndSettle();
        expect(loggedOut, isTrue);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );
}
