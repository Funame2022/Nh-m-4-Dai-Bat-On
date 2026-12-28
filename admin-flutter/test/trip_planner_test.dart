import 'dart:convert';

import 'package:buscare_admin/screens/routes_screen.dart';
import 'package:buscare_admin/widgets/trip_date_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('TripDateInputFormatter tự chèn dấu / theo ngày, tháng, năm', () {
    const formatter = TripDateInputFormatter();
    String format(String oldText, String newText) => formatter
        .formatEditUpdate(
          TextEditingValue(text: oldText),
          TextEditingValue(text: newText),
        )
        .text;

    expect(format('', '2'), '2');
    expect(format('2', '25'), '25');
    expect(format('25', '251'), '25/1');
    expect(format('25/1', '25/12'), '25/12');
    expect(format('25/12', '25/121'), '25/12/1');
    expect(format('25/12/1', '25/12/12'), '25/12/12');
    expect(format('25/12/12', '25/12/122'), '25/12/122');
    expect(format('25/12/122', '25/12/1220'), '25/12/1220');
    expect(format('25/12/1220', '25/12/12202'), '25/12/1220');
    expect(format('', '25122026'), '25/12/2026');
    expect(format('25/12/2026', '25/12/202'), '25/12/202');
    expect(format('25/12/', '25/12'), '25/1');
  });

  test('parseVnDate kiểm tra ngày thực và định dạng DD/MM/YYYY', () {
    expect(parseVnDate('25/12/2026'), DateTime(2026, 12, 25));
    expect(parseVnDate('29/02/2024'), DateTime(2024, 2, 29));
    expect(parseVnDate('29/02/2025'), isNull);
    expect(parseVnDate('31/04/2026'), isNull);
    expect(parseVnDate('1/1/2026'), isNull);
    expect(parseVnDate(''), isNull);
    expect(formatIsoDate(DateTime(2026, 12, 25)), '2026-12-25');
    expect(formatVnDate(DateTime(2026, 12, 25)), '25/12/2026');
  });

  testWidgets('TripDateField tự format khi nhập và có nút Date Picker', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TripDateField(controller: controller)),
      ),
    );

    await tester.enterText(find.byType(TextField), '25122026');
    await tester.pump();
    expect(controller.text, '25/12/2026');

    final pickerButton = find.byKey(const ValueKey('trip-date-picker'));
    expect(pickerButton, findsOneWidget);
    await tester.tap(pickerButton);
    await tester.pumpAndSettle();
    expect(find.text('Chọn ngày chuyến'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
  });

  testWidgets('tab Chuyến hiển thị kiểm tra sẵn sàng và gửi ngày đã chọn', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final calls = <http.Request>[];
    final client = MockClient((request) async {
      calls.add(request);
      final path = request.url.path;
      if (path == '/api/quan-ly/tuyen/4/diem-dung') {
        return http.Response('[]', 200);
      }
      if (path == '/api/quan-ly/dang-ky-tuyen') {
        return http.Response('[]', 200);
      }
      if (path == '/api/van-hanh/chuyen-hom-nay') {
        return http.Response('[]', 200);
      }
      if (path == '/api/quan-ly/tuyen/4/chuyen-di/kiem-tra') {
        return http.Response(
          jsonEncode({
            'tuyenId': 4,
            'ngay': request.url.queryParameters['ngay'],
            'chieu': request.url.queryParameters['chieu'],
            'coTheTao': true,
            'duDieuKienChot': true,
            'chuyenHienCo': null,
            'lyDo': [],
            'canhBao': [],
            'thongTin': {
              'tenTuyen': 'Tuyến 4',
              'bienSo': '51A-12345',
              'tenTaiXe': 'Tài xế A',
              'tenBaoMau': 'Bảo mẫu B',
              'soDiemDung': 2,
              'soDiemDungCoToaDo': 2,
              'soHocSinh': 3,
            },
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (request.method == 'POST' && path == '/api/quan-ly/chuyen-di') {
        return http.Response(
          jsonEncode({
            'id': 99,
            'tuyen_id': 4,
            'ngay': '2026-12-25',
            'chieu': 'DON_SANG',
            'trang_thai': 'CHUA_CHAY',
          }),
          201,
        );
      }
      return http.Response('[]', 200);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: RouteDetailScreen(route: {'id': 4, 'ten_tuyen': 'Tuyến 4'}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chuyến'));
      await tester.pumpAndSettle();

      expect(find.text('Sẵn sàng tạo chuyến'), findsOneWidget);
      expect(find.textContaining('2 điểm dừng'), findsOneWidget);
      expect(find.textContaining('3 học sinh'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Tạo chuyến'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('trip-date-picker')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byType(TextField), '25122026');
      await tester.pump();
      final createButton = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Tạo chuyến'),
      );
      await tester.tap(createButton);
      await tester.pumpAndSettle();

      final post = calls.lastWhere(
        (r) => r.method == 'POST' && r.url.path == '/api/quan-ly/chuyen-di',
      );
      expect(jsonDecode(post.body), {
        'tuyenId': 4,
        'ngay': '2026-12-25',
        'chieu': 'DON_SANG',
      });
    }, () => client);
  });

  testWidgets('ẩn kiểm tra tạo chuyến khi chuyến đã được chốt', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final today = formatIsoDate(DateTime.now());
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/quan-ly/tuyen/4/diem-dung') {
        return http.Response('[]', 200);
      }
      if (path == '/api/quan-ly/dang-ky-tuyen') {
        return http.Response('[]', 200);
      }
      if (path == '/api/van-hanh/chuyen-hom-nay') {
        return http.Response(
          jsonEncode([
            {
              'id': 31,
              'tuyen_id': 4,
              'ngay': today,
              'chieu': 'DON_SANG',
              'trang_thai': 'CHUA_CHAY',
              'chot_luc': DateTime.now().toIso8601String(),
            },
          ]),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path == '/api/quan-ly/tuyen/4/chuyen-di/kiem-tra') {
        return http.Response(
          jsonEncode({
            'coTheTao': false,
            'lyDo': [
              {
                'ma': 'CHUYEN_DA_TON_TAI',
                'thongDiep': 'Chuyến cho tuyến, ngày và chiều này đã tồn tại.',
              },
            ],
            'canhBao': [],
            'thongTin': {
              'bienSo': '51B-246.89',
              'tenTaiXe': 'Trần Văn Tài Xế',
              'tenBaoMau': 'Lê Thị Bảo Mẫu',
              'soDiemDung': 2,
              'soDiemDungCoToaDo': 2,
              'soHocSinh': 1,
            },
          }),
          200,
          headers: const {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('[]', 200);
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: RouteDetailScreen(route: {'id': 4, 'ten_tuyen': 'Tuyến 4'}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chuyến'));
      await tester.pumpAndSettle();

      expect(
        find.text('Chuyến đã chốt; cấu hình và phân công đang bị khóa.'),
        findsOneWidget,
      );
      expect(find.text('Chưa thể tạo chuyến'), findsNothing);
      expect(
        find.text('Chuyến cho tuyến, ngày và chiều này đã tồn tại.'),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tạo chuyến'),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
