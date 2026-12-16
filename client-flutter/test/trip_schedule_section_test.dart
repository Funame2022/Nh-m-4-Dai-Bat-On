import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/widgets/trip_schedule_section.dart';

Map<String, dynamic> _trip() => {
  'chuyen_di_id': 30,
  'chieu': 'TRA_CHIEU',
  'trang_thai': 'DANG_CHAY',
  'co_chuyen_hom_nay': true,
  'ten_diem_dung': 'Ngã tư B',
  'gio_du_kien': '07:12:00',
};

Map<String, dynamic> _schedule() => {
  'chuyen_di_id': 30,
  'chieu': 'TRA_CHIEU',
  'trang_thai': 'DANG_CHAY',
  'nguon_uoc_tinh': 'GOONG',
  'thoi_diem_tinh': '2026-12-15T00:00:00.000Z',
  'dung_tram_giay': 45,
  'vi_tri_bat_dau': {
    'vi_do': 10.76,
    'kinh_do': 106.69,
    'thoi_diem': '2026-12-14T23:50:00.000Z',
  },
  'diem_dung': [
    {
      'id': 20,
      'thu_tu': 1,
      'ten': 'Cổng chính',
      'dia_chi': '1 Đường A',
      'gio_du_kien': '07:05:00',
      'la_diem_cua_con': false,
      'gio_den_du_kien': '07:05',
      'phut_con_lai': 5,
      'tre_phut': 0,
      'khoang_cach_m': 1000,
      'trang_thai': 'DU_KIEN',
    },
    {
      'id': 21,
      'thu_tu': 2,
      'ten': 'Ngã tư B',
      'dia_chi': '2 Đường B',
      'gio_du_kien': '07:12:00',
      'la_diem_cua_con': true,
      'gio_den_du_kien': '07:11',
      'phut_con_lai': 11,
      'tre_phut': -1,
      'khoang_cach_m': 2000,
      'trang_thai': 'DU_KIEN',
    },
    {
      'id': 22,
      'thu_tu': 3,
      'ten': 'Trường học',
      'dia_chi': '3 Đường C',
      'gio_du_kien': '07:14:00',
      'la_diem_cua_con': false,
      'gio_den_du_kien': '07:17',
      'phut_con_lai': 17,
      'tre_phut': 3,
      'khoang_cach_m': 3000,
      'trang_thai': 'DU_KIEN',
    },
  ],
};

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('Điểm dừng hiển thị vị trí bắt đầu, các trạm và điểm của con', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        TripScheduleSection(
          trip: _trip(),
          schedule: _schedule(),
          loading: false,
          error: null,
          onRefresh: () {},
          attendance: const Text('Xe khởi hành'),
        ),
      ),
    );

    expect(find.text('Điểm dừng'), findsOneWidget);
    expect(find.text('Thời gian biểu'), findsOneWidget);
    expect(find.text('Vị trí bắt đầu'), findsOneWidget);
    expect(find.textContaining('Đã xuất phát lúc'), findsOneWidget);
    expect(find.text('Cổng chính'), findsOneWidget);
    expect(find.text('Ngã tư B'), findsOneWidget);
    expect(find.text('Trường học'), findsOneWidget);
    expect(find.text('Điểm của con'), findsOneWidget);
    expect(find.text('Điểm danh của con'), findsOneWidget);
    expect(find.text('Xe khởi hành'), findsOneWidget);
  });

  testWidgets('Thời gian biểu hiển thị ETA, số phút còn lại và độ trễ', (
    tester,
  ) async {
    var refreshed = 0;
    await tester.pumpWidget(
      _wrap(
        TripScheduleSection(
          trip: _trip(),
          schedule: _schedule(),
          loading: false,
          error: null,
          onRefresh: () => refreshed++,
        ),
      ),
    );

    await tester.tap(find.text('Thời gian biểu'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Goong'), findsOneWidget);
    expect(find.text('Dự kiến 07:05 • Đến khoảng 07:05'), findsOneWidget);
    expect(find.text('Dự kiến 07:12 • Đến khoảng 07:11'), findsOneWidget);
    expect(find.text('Còn 5 phút'), findsOneWidget);
    expect(find.text('Còn 11 phút'), findsOneWidget);
    expect(find.text('Đúng giờ'), findsOneWidget);
    expect(find.text('Sớm 1 phút'), findsOneWidget);
    expect(find.text('Trễ 3 phút'), findsOneWidget);
    expect(find.text('Còn 1.0 km'), findsOneWidget);
    expect(find.textContaining('Cập nhật lúc'), findsOneWidget);

    await tester.tap(find.byTooltip('Cập nhật thời gian biểu'));
    await tester.pump();
    expect(refreshed, 1);
  });

  testWidgets('Chuyến chưa khởi hành hiển thị giờ dự kiến, không bịa ETA', (
    tester,
  ) async {
    final schedule = _schedule();
    schedule['trang_thai'] = 'CHUA_CHAY';
    schedule['nguon_uoc_tinh'] = 'CHUA_CO_DU_LIEU';
    schedule['vi_tri_bat_dau'] = null;
    final stops = <Map<String, dynamic>>[];
    for (final raw in schedule['diem_dung'] as List) {
      final map = Map<String, dynamic>.from(raw as Map);
      map['gio_den_du_kien'] = null;
      map['phut_con_lai'] = null;
      map['tre_phut'] = null;
      map['trang_thai'] = 'CHUA_CO_UOC_TINH';
      stops.add(map);
    }
    schedule['diem_dung'] = stops;

    await tester.pumpWidget(
      _wrap(
        TripScheduleSection(
          trip: {..._trip(), 'trang_thai': 'CHUA_CHAY'},
          schedule: schedule,
          loading: false,
          error: null,
          onRefresh: () {},
        ),
      ),
    );

    expect(find.text('Xe chưa khởi hành'), findsOneWidget);
    await tester.tap(find.text('Thời gian biểu'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Xe chưa khởi hành — hiển thị giờ dự kiến'),
      findsOneWidget,
    );
    expect(find.text('Dự kiến 07:05'), findsOneWidget);
    expect(find.textContaining('Còn'), findsNothing);
    expect(find.textContaining('Trễ'), findsNothing);
  });

  testWidgets('Lỗi tải thời gian biểu có nút thử lại', (tester) async {
    var refreshed = 0;
    await tester.pumpWidget(
      _wrap(
        TripScheduleSection(
          trip: _trip(),
          schedule: null,
          loading: false,
          error: 'Mất kết nối máy chủ',
          onRefresh: () => refreshed++,
        ),
      ),
    );

    await tester.tap(find.text('Thời gian biểu'));
    await tester.pumpAndSettle();
    expect(find.text('Mất kết nối máy chủ'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pump();
    expect(refreshed, 1);
  });

  testWidgets('Không overflow ở màn hẹp với dữ liệu dài', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final schedule = _schedule();
    final stops = (schedule['diem_dung'] as List)
        .map((raw) => Map<String, dynamic>.from(raw as Map))
        .toList();
    stops.first['ten'] =
        'Điểm dừng có tên rất dài để kiểm tra tràn chữ trên màn hình nhỏ';
    schedule['diem_dung'] = stops;
    await tester.pumpWidget(
      _wrap(
        TripScheduleSection(
          trip: _trip(),
          schedule: schedule,
          loading: false,
          error: null,
          onRefresh: () {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Thời gian biểu'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
