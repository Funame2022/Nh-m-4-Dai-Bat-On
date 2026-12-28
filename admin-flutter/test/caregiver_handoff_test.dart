import 'dart:convert';

import 'package:buscare_admin/screens/staff/staff_screens.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object data, {int status = 200}) => http.Response(
  jsonEncode(data),
  status,
  headers: const {'content-type': 'application/json'},
);

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'caregiver can enter one-time handoff code only after alighting',
    (tester) async {
      var alighted = false;
      var handedOff = false;
      var handoffCalls = 0;
      String? receivedCode;
      final client = MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/api/van-hanh/chuyen/51') {
          return _json({
            'chuyenDi': {
              'id': 51,
              'ten_tuyen': 'Tuyến trả',
              'bien_so': '51A-12345',
              'chieu': 'TRA_CHIEU',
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
                'da_len_xe': true,
                'da_xuong_xe': alighted,
              },
            ],
            'xacNhanQuetXe': {'vaiTroBatBuoc': [], 'daXacNhan': []},
            'banGiao': [
              if (handedOff) {'hoc_sinh_id': 8},
            ],
            'kiemTraXe': null,
          });
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/diem-danh')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['suKien'], 'XUONG_XE');
          alighted = true;
          return _json({'id': 1}, status: 201);
        }
        if (request.method == 'POST' &&
            request.url.path.endsWith('/ban-giao')) {
          handoffCalls++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          receivedCode = body['maXacNhan']?.toString();
          handedOff = true;
          return _json({'hoc_sinh_id': 8}, status: 201);
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        await tester.pumpWidget(
          const MaterialApp(
            home: StaffTripDetailScreen(tripId: 51, role: 'BAO_MAU'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Xác nhận người đón'), findsNothing);
        expect(find.byTooltip('Nhập mã xác minh người đón'), findsNothing);

        await tester.tap(find.byTooltip('Xuống xe'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Nhập mã xác minh người đón'), findsOneWidget);

        await tester.tap(find.byTooltip('Nhập mã xác minh người đón'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField),
          List.filled(32, '!').join(),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Xác nhận'),
              )
              .onPressed,
          isNull,
        );
        await tester.tap(find.text('Hủy'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Nhập mã xác minh người đón'));
        await tester.pumpAndSettle();
        const code = 'AbCdEfGhIjKlMnOpQrStUvWxYz012345';
        await tester.enterText(find.byType(TextField), code);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Xác nhận'),
              )
              .onPressed,
          isNotNull,
        );
        await tester.tap(find.text('Xác nhận'));
        await tester.pumpAndSettle();

        expect(handoffCalls, 1);
        expect(receivedCode, code);
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Icon &&
                widget.semanticLabel == 'Đã xác nhận bàn giao',
          ),
          findsOneWidget,
        );
        expect(find.byTooltip('Nhập mã xác minh người đón'), findsNothing);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );
}
