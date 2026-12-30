import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:school_bus_client/screens/bao_nghi_screen.dart';
import 'package:school_bus_client/screens/bus_map_screen.dart';
import 'package:school_bus_client/screens/child_detail_screen.dart';
import 'package:school_bus_client/screens/children_screen.dart';
import 'package:school_bus_client/screens/history_screen.dart';
import 'package:school_bus_client/screens/home_screen.dart';
import 'package:school_bus_client/screens/login_screen.dart';
import 'package:school_bus_client/screens/note_bao_mau_screen.dart';
import 'package:school_bus_client/screens/notification_settings_screen.dart';
import 'package:school_bus_client/screens/notifications_screen.dart';
import 'package:school_bus_client/screens/profile_screen.dart';
import 'package:school_bus_client/screens/route_detail_screen.dart';
import 'package:school_bus_client/screens/staff/staff_screens.dart';
import 'package:school_bus_client/screens/student_pass_screen.dart';
import 'package:school_bus_client/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _headers = {'content-type': 'application/json; charset=utf-8'};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: _headers);

// Cùng kích thước logic với thiết bị kiểm thử: 720x1600, mật độ 340 dpi.
const _devicePhysicalSize = Size(720, 1600);
const _deviceDpr = 2.125;

final _child = {
  'id': 1,
  'ho_ten': 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
  'ma_hs': 'HS003',
  'ten_lop': '10A1',
  'ten_truong': 'THPT Thực Hành Sài Gòn - Cơ Sở Rất Dài',
  'quan_he': 'PHU_HUYNH',
  'anh_url': '',
};

final _trackingItem = {
  'id': 1,
  'chuyen_di_id': 1,
  'co_chuyen_hom_nay': true,
  'trang_thai': 'DANG_CHAY',
  'chieu': 'DON_SANG',
  'ten_tuyen': 'Tuyến 01 - Đón sáng khu vực trung tâm',
  'bien_so': '51A-12345',
  'ten_tai_xe': 'Nguyễn Văn Tài Xế Có Tên Rất Dài',
  'sdt_tai_xe': '0901234567',
  'ten_diem_dung': 'Cổng trường Trung học Phổ thông Thực Hành Sài Gòn',
  'gio_du_kien': '07:10:00',
  'vi_do': 10.7625,
  'kinh_do': 106.6602,
  'cap_nhat_luc': '2026-12-15T01:00:00Z',
  'do_chinh_xac': 12,
  'lich_su_diem_danh': [
    {'su_kien': 'LEN_XE', 'thoi_diem': '2026-12-15T00:50:00Z'},
  ],
};

final _notification = {
  'id': 101,
  'loai_su_kien': 'STUDENT_BOARDED',
  'tieu_de': 'Học sinh đã lên xe tại điểm dừng rất dài',
  'noi_dung': 'Nguyễn Hoàng Eimi Fukada đã lên xe tại Cổng trường Trung học Phổ thông Thực Hành Sài Gòn lúc 06:50.',
  'tao_luc': '2026-12-15T00:50:00Z',
  'da_doc_luc': null,
  'hoc_sinh_id': 1,
};

final _trip = {
  'id': 1,
  'ten_tuyen': 'Tuyến 01 - Đón sáng khu vực trung tâm',
  'bien_so': '51A-12345',
  'chieu': 'DON_SANG',
  'trang_thai': 'DANG_CHAY',
};

final _tripDetail = {
  'chuyenDi': _trip,
  'hocSinh': [
    {
      'id': 1,
      'ho_ten': 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
      'ten_lop': '10A1',
      'da_len_xe': true,
      'da_xuong_xe': false,
      'diem_dung_id': 5,
    },
  ],
};

MockClient _client() => MockClient((request) async {
  final path = request.url.path;
  if (path == '/api/phu-huynh/con-cua-toi') return _json([_child]);
  if (path == '/api/phu-huynh/con/1/theo-doi') return _json([_trackingItem]);
  if (path == '/api/phu-huynh/thong-bao') {
    return _json({
      'notifications': [_notification],
      'unreadCount': 1,
    });
  }
  if (path == '/api/phu-huynh/thong-bao/cai-dat') {
    return _json({
      'preferences': {
        'TRIP_STARTED': true,
        'STUDENT_BOARDED': true,
        'STUDENT_DROPPED_OFF': true,
        'TRIP_COMPLETED': true,
      },
    });
  }
  if (path == '/api/phu-huynh/ghi-chu') {
    return _json([
      {
        'noi_dung': 'Nhờ cô nhắc bé uống thuốc sau khi lên xe và kiểm tra cặp sách giúp bé nhé.',
        'nguoi_nhan': 'Cô bảo mẫu tuyến 01',
        'tao_luc': '2026-12-15T00:40:00Z',
      },
    ]);
  }
  if (path == '/api/van-hanh/chuyen-hom-nay') return _json([_trip]);
  if (path == '/api/van-hanh/chuyen/1') return _json(_tripDetail);
  if (path == '/api/van-hanh/nghi-phep/cua-toi') {
    return _json([
      {
        'tu_ngay': '2026-12-20',
        'den_ngay': '2026-12-21',
        'trang_thai': 'PENDING',
        'ly_do': 'Việc gia đình có lý do rất dài để kiểm tra xuống dòng',
      },
    ]);
  }
  if (path == '/api/van-hanh/thong-bao-nhan-vien') {
    return _json([
      {
        'id': 1,
        'tieu_de': 'Phân công chuyến sáng tuyến 01',
        'noi_dung': 'Bạn được phân công phụ trách chuyến sáng tuyến 01 với học sinh Nguyễn Hoàng Eimi Fukada.',
        'da_doc_luc': null,
      },
    ]);
  }
  return _json({});
});

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  double textScale = 1.15,
}) async {
  tester.view.physicalSize = _devicePhysicalSize;
  tester.view.devicePixelRatio = _deviceDpr;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(Brightness.dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: screen,
    ),
  );
  await _pumpFrames(tester);
}

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'nguoiDung': jsonEncode({
        'id': 1,
        'hoTen': 'Nguyễn Hoàng Phụ Huynh Có Tên Rất Dài',
        'email': 'phu.huynh.co.email.rat.dai@example.com',
        'sdt': '0123456789',
        'vaiTro': 'PHU_HUYNH',
      }),
    });
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Trang chủ không overflow ở thiết bị 338dp, chữ 1.15', (
    tester,
  ) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        ChildrenScreen(
          unreadCount: 3,
          onSessionExpired: () async {},
          onOpenQrTab: () {},
          onOpenNotifTab: () {},
          onOpenProfileTab: () {},
        ),
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Home + sheet Thao tác nhanh không overflow', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        HomeScreen(isDark: true, onToggleTheme: () async {}, onLogout: () {}),
      );
      expect(tester.takeException(), isNull);

      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.tap(find.byTooltip('Thao tác nhanh'));
      await _pumpFrames(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Thao tác nhanh'), findsOneWidget);
      expect(find.text('Cài đặt nhận thông báo'), findsOneWidget);
    }, () => client);
  });

  testWidgets(
    'Parent dùng NavigationRail và giữ QR/Thao tác nhanh trên tablet',
    (tester) async {
      final client = _client();
      addTearDown(client.close);
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build(Brightness.dark),
            home: HomeScreen(
              isDark: true,
              onToggleTheme: () async {},
              onLogout: () {},
            ),
          ),
        );
        await _pumpFrames(tester);
        expect(find.byType(NavigationRail), findsOneWidget);
        expect(find.byType(BottomAppBar), findsNothing);

        await tester.tap(find.text('Thẻ QR'));
        await _pumpFrames(tester);
        expect(find.text('Thẻ xe buýt & Mã QR'), findsOneWidget);

        await tester.tap(find.byTooltip('Thao tác nhanh'));
        await _pumpFrames(tester);
        expect(find.text('Thao tác nhanh'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );

  testWidgets('Chi tiết học sinh không overflow ở 1.15', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        const ChildDetailScreen(
          hocSinhId: 1,
          hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
          tenLop: '10A1',
          tenTruong: 'THPT Thực Hành Sài Gòn - Cơ Sở Rất Dài',
          onSessionExpired: _noopAsync,
        ),
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Tuyến xe của con không overflow ở 1.15', (tester) async {
    await _pump(
      tester,
      RouteDetailScreen(
        hocSinhId: 1,
        hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
        trackingList: [_trackingItem],
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bản đồ toàn màn hình không overflow ở 1.15', (tester) async {
    await _pump(
      tester,
      const BusMapScreen(
        hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
        lat: 10.7625,
        lng: 106.6602,
        bienSo: '51A-12345',
        tenTuyen: 'Tuyến 01 - Đón sáng khu vực trung tâm',
        capNhatLuc: '2026-12-15T07:00:00Z',
        doChinhXac: 12,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Thẻ QR học sinh không overflow ở 1.15', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(tester, StudentPassScreen(onSessionExpired: _noopAsync));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Khóa mã QR'));
      await _pumpFrames(tester);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Thông báo không overflow ở 1.15', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(tester, NotificationsScreen(onSessionExpired: _noopAsync));
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Lịch sử không overflow ở 1.15', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        HistoryScreen(
          hocSinhId: 1,
          hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
          onSessionExpired: _noopAsync,
        ),
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Nhắn bảo mẫu không overflow ở 1.15', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        const NoteBaoMauScreen(
          hocSinhId: 1,
          hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
          tenTuyen: 'Tuyến 01 - Đón sáng khu vực trung tâm',
        ),
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Báo nghỉ không overflow ở 1.15', (tester) async {
    await _pump(
      tester,
      const BaoNghiScreen(
        hocSinhId: 1,
        hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cá nhân và 2 hộp thoại không overflow ở 1.15', (tester) async {
    await _pump(
      tester,
      ProfileScreen(
        isDark: true,
        onToggleTheme: () async {},
        onLogout: () {},
        onSessionExpired: _noopAsync,
      ),
    );
    expect(tester.takeException(), isNull);

    final editName = find.text('Đổi họ tên hiển thị');
    await tester.ensureVisible(editName);
    await _pumpFrames(tester);
    await tester.tap(editName);
    await _pumpFrames(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Hủy'));
    await _pumpFrames(tester);

    await tester.tap(find.text('Đổi mật khẩu'));
    await _pumpFrames(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cài đặt thông báo không overflow ở 1.15', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        NotificationSettingsScreen(onSessionExpired: _noopAsync),
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Màn nhân sự không overflow ở 1.15', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(tester, DriverHomeScreen(onLogout: () {}));
      expect(tester.takeException(), isNull);

      await _pump(
        tester,
        const StaffTripDetailScreen(tripId: 1, role: 'BAO_MAU'),
      );
      expect(tester.takeException(), isNull);

      await _pump(tester, const StaffLeaveScreen());
      expect(tester.takeException(), isNull);

      await _pump(tester, const StaffInboxScreen());
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Đăng nhập không overflow ở thiết bị 338dp, chữ 1.15', (
    tester,
  ) async {
    await _pump(tester, LoginScreen(onLoginSuccess: () {}));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trang chủ không overflow khi chữ phóng 200%', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        ChildrenScreen(
          unreadCount: 3,
          onSessionExpired: () async {},
          onOpenQrTab: () {},
          onOpenNotifTab: () {},
          onOpenProfileTab: () {},
        ),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Home + sheet Thao tác nhanh không overflow khi chữ 200%', (
    tester,
  ) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        HomeScreen(isDark: true, onToggleTheme: () async {}, onLogout: () {}),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(FloatingActionButton), findsNothing);
      await tester.tap(find.byTooltip('Thao tác nhanh'));
      await _pumpFrames(tester);
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Chi tiết học sinh không overflow khi chữ 200%', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        const ChildDetailScreen(
          hocSinhId: 1,
          hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
          tenLop: '10A1',
          tenTruong: 'THPT Thực Hành Sài Gòn - Cơ Sở Rất Dài',
          onSessionExpired: _noopAsync,
        ),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Tuyến xe & Bản đồ không overflow khi chữ 200%', (tester) async {
    await _pump(
      tester,
      RouteDetailScreen(
        hocSinhId: 1,
        hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
        trackingList: [_trackingItem],
      ),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);

    await _pump(
      tester,
      const BusMapScreen(
        hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
        lat: 10.7625,
        lng: 106.6602,
        bienSo: '51A-12345',
        tenTuyen: 'Tuyến 01 - Đón sáng khu vực trung tâm',
        capNhatLuc: '2026-12-15T07:00:00Z',
        doChinhXac: 12,
      ),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Thẻ QR và Lịch sử không overflow khi chữ 200%', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        StudentPassScreen(onSessionExpired: _noopAsync),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Khóa mã QR'));
      await _pumpFrames(tester);
      expect(tester.takeException(), isNull);

      await _pump(
        tester,
        HistoryScreen(
          hocSinhId: 1,
          hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
          onSessionExpired: _noopAsync,
        ),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Nhắn bảo mẫu & Báo nghỉ không overflow khi chữ 200%', (
    tester,
  ) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        const NoteBaoMauScreen(
          hocSinhId: 1,
          hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
          tenTuyen: 'Tuyến 01 - Đón sáng khu vực trung tâm',
        ),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);

      await _pump(
        tester,
        const BaoNghiScreen(
          hocSinhId: 1,
          hoTen: 'Nguyễn Hoàng Eimi Fukada Phụ Huynh Rất Dài',
        ),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Thông báo & Cài đặt thông báo không overflow khi chữ 200%', (
    tester,
  ) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(
        tester,
        NotificationsScreen(onSessionExpired: _noopAsync),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);

      await _pump(
        tester,
        NotificationSettingsScreen(onSessionExpired: _noopAsync),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });

  testWidgets('Cá nhân và hộp thoại không overflow khi chữ 200%', (
    tester,
  ) async {
    await _pump(
      tester,
      ProfileScreen(
        isDark: true,
        onToggleTheme: () async {},
        onLogout: () {},
        onSessionExpired: _noopAsync,
      ),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);

    final editName = find.text('Đổi họ tên hiển thị');
    await tester.ensureVisible(editName);
    await _pumpFrames(tester);
    await tester.tap(editName);
    await _pumpFrames(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Hủy'));
    await _pumpFrames(tester);

    final password = find.text('Đổi mật khẩu');
    await tester.ensureVisible(password);
    await _pumpFrames(tester);
    await tester.tap(password);
    await _pumpFrames(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Màn nhân sự không overflow khi chữ 200%', (tester) async {
    final client = _client();
    addTearDown(client.close);
    await http.runWithClient(() async {
      await _pump(tester, DriverHomeScreen(onLogout: () {}), textScale: 2.0);
      expect(tester.takeException(), isNull);

      await _pump(
        tester,
        const StaffTripDetailScreen(tripId: 1, role: 'BAO_MAU'),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);

      await _pump(
        tester,
        const StaffTripDetailScreen(tripId: 1, role: 'TAI_XE'),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);

      await _pump(tester, const StaffLeaveScreen(), textScale: 2.0);
      expect(tester.takeException(), isNull);

      await _pump(tester, const StaffInboxScreen(), textScale: 2.0);
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}

Future<void> _noopAsync() async {}
