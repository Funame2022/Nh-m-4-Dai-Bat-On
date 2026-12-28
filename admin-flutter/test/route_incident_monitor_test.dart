import 'dart:convert';

import 'package:buscare_admin/screens/monitor_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _headers = {'content-type': 'application/json; charset=utf-8'};

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: _headers);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
    'tab sự vụ hiển thị yêu cầu và gửi quyết định duyệt tuyến thay thế',
    (tester) async {
      final calls = <http.Request>[];
      var decided = false;
      final client = MockClient((request) async {
        calls.add(request);
        if (request.url.path == '/api/quan-ly/giam-sat') return _json([]);
        if (request.url.path == '/api/quan-ly/thong-bao-nhan-vien') {
          return _json([]);
        }
        if (request.url.path == '/api/quan-ly/giam-sat/su-vu') {
          return _json([
            {
              'id': 9,
              'loai': 'LECH_TUYEN',
              'muc_do': 'KHAN_CAP',
              'trang_thai': 'CHO_PHE_DUYET',
              'cross_track_m': 180.5,
              'ten_tuyen': 'Tuyến 1',
              'bien_so': '51A-12345',
              'ten_tai_xe': 'Nguyễn Văn A',
              'bat_dau_luc': '2026-12-27T01:00:00Z',
            },
          ]);
        }
        if (request.url.path == '/api/quan-ly/giam-sat/yeu-cau-tuyen') {
          return _json([
            {
              'id': 31,
              'chuyen_di_id': 7,
              'ly_do': 'Kẹt xe / tai nạn',
              'ghi_chu': 'Kẹt đoạn cầu',
              'pham_vi_duyet': 'DEN_DIEM_DUNG_KE_TIEP',
              'hieu_luc_den': null,
              'trang_thai': decided ? 'DA_DUYET' : 'CHO_DUYET',
              'ten_tuyen': 'Tuyến 1',
              'bien_so': '51A-12345',
              'ten_tai_xe': 'Nguyễn Văn A',
              'chieu': 'DON_SANG',
              'tao_luc': '2026-12-27T01:02:00Z',
              'tong_khoang_cach_m': 1250,
              'tong_thoi_gian_s': 300,
              'tuyen_de_xuat_segments': [],
            },
          ]);
        }
        if (request.url.path == '/api/quan-ly/giam-sat/yeu-cau-tuyen/31' &&
            request.method == 'GET') {
          return _json({
            'yeuCau': {
              'id': 31,
              'chuyen_di_id': 7,
              'ly_do': 'Kẹt xe / tai nạn',
              'ghi_chu': 'Kẹt đoạn cầu',
              'pham_vi_duyet': 'DEN_DIEM_DUNG_KE_TIEP',
              'trang_thai': decided ? 'DA_DUYET' : 'CHO_DUYET',
              'ten_tuyen': 'Tuyến 1',
              'bien_so': '51A-12345',
              'ten_tai_xe': 'Nguyễn Văn A',
              'tao_luc': '2026-12-27T01:02:00Z',
            },
            'phienBanHienTai': {'id': 11, 'phien_ban': 1, 'segments': []},
            'phienBanDeXuat': {
              'id': 12,
              'phien_ban': 2,
              'segments': [],
              'tong_khoang_cach_m': 1250,
              'tong_thoi_gian_s': 300,
            },
            'quyetDinh': [],
          });
        }
        if (request.url.path ==
            '/api/quan-ly/giam-sat/yeu-cau-tuyen/31/da-xem') {
          return _json({'ok': true});
        }
        if (request.url.path ==
            '/api/quan-ly/giam-sat/yeu-cau-tuyen/31/quyet-dinh') {
          decided = true;
          return _json({
            'yeuCau': {
              'id': 31,
              'trang_thai': 'DA_DUYET',
              'pham_vi_duyet': 'DEN_DIEM_DUNG_KE_TIEP',
            },
            'quyetDinh': {
              'id': 1,
              'yeu_cau_id': 31,
              'hanh_dong': 'DUYET',
              'pham_vi': 'DEN_DIEM_DUNG_KE_TIEP',
            },
          });
        }
        return _json({});
      });
      addTearDown(client.close);

      await http.runWithClient(() async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: MonitorScreen())),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Sự vụ lệch tuyến'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Yêu cầu tuyến thay thế chờ duyệt'),
          findsOneWidget,
        );
        expect(find.textContaining('Kẹt xe / tai nạn'), findsWidgets);
        expect(find.textContaining('Sự vụ gần đây'), findsOneWidget);

        await tester.tap(find.text('Xem và quyết định').first);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Yêu cầu tuyến thay thế #31'),
          findsOneWidget,
        );

        await tester.tap(find.text('Đã xem'));
        await tester.pumpAndSettle();
        expect(
          calls.any((request) => request.url.path.endsWith('/31/da-xem')),
          isTrue,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Duyệt'));
        await tester.pumpAndSettle();
        final decision = calls.firstWhere(
          (request) => request.url.path.endsWith('/31/quyet-dinh'),
        );
        final body = jsonDecode(decision.body) as Map<String, dynamic>;
        expect(body['hanhDong'], 'DUYET');
        expect(body['phamVi'], 'DEN_DIEM_DUNG_KE_TIEP');
        expect(decided, isTrue);
        expect(tester.takeException(), isNull);
      }, () => client);
    },
  );
}
