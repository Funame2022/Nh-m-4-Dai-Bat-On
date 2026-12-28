import 'dart:convert';

import 'package:buscare_admin/screens/staff/staff_screens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('bảo mẫu xem roster theo điểm dừng và xác nhận đối soát', (
    tester,
  ) async {
    var caregiverConfirmed = false;
    var confirmCalls = 0;
    final client = MockClient((request) async {
      if (request.method == 'POST' &&
          request.url.path.endsWith('/xac-nhan-quet-xe')) {
        confirmCalls += 1;
        caregiverConfirmed = true;
        return http.Response(
          '{}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      final confirmationList = <Map<String, dynamic>>[
        if (caregiverConfirmed)
          {
            'vai_tro': 'BAO_MAU',
            'nguoi_dung_id': 20,
            'xac_nhan_luc': '2026-12-13T01:00:00.000Z',
          },
      ];
      return http.Response(
        jsonEncode({
          'chuyenDi': {
            'id': 7,
            'ten_tuyen': 'Tuyến 02',
            'bien_so': '51A-12345',
            'chieu': 'DON_SANG',
            'trang_thai': 'DANG_CHAY',
          },
          'diemDung': [
            {'id': 3, 'thu_tu': 1, 'ten': 'Cổng trường'},
          ],
          'hocSinh': [
            {
              'id': 8,
              'ho_ten': 'Nguyễn An',
              'ten_lop': 'Lớp 1A',
              'diem_dung_id': 3,
              'da_len_xe': false,
              'da_xuong_xe': false,
            },
          ],
          'xacNhanQuetXe': {
            'vaiTroBatBuoc': [
              {'vai_tro': 'TAI_XE', 'nguoi_dung_id': 10},
              {'vai_tro': 'BAO_MAU', 'nguoi_dung_id': 20},
            ],
            'daXacNhan': confirmationList,
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    addTearDown(client.close);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: StaffTripDetailScreen(tripId: 7, role: 'BAO_MAU'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Cổng trường'), findsOneWidget);
      expect(find.text('Xác nhận đã đối soát học sinh'), findsOneWidget);
      await tester.tap(find.text('Xác nhận đã đối soát học sinh'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(confirmCalls, 1);
      expect(find.text('Đã xác nhận'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Nguyễn An'), 300);
      expect(find.text('Nguyễn An'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => client);
  });
}
