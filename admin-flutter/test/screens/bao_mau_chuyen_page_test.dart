import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xe_truong_admin/operations/van_hanh_service.dart';
import 'package:xe_truong_admin/screens/operations/bao_mau_chuyen_page.dart';

import '../support/fake_token_storage.dart';

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets(
    'Bảo mẫu xem lý do nghỉ và điểm danh lên/xuống bằng đúng trạm học sinh',
    (tester) async {
      final suKienGui = <Map<String, dynamic>>[];
      final client = MockClient((request) async {
        if (request.method == 'GET') {
          return _json({
            'chuyenDi': {
              'id': 50,
              'tuyen_id': 3,
              'ngay': '2026-11-20',
              'chieu': 'TRA_CHIEU',
              'trang_thai': 'DANG_CHAY',
              'ten_tuyen': 'Tuyến Q1 - Bình Thạnh',
              'bien_so': '51B-888.99',
            },
            'diemDung': [
              {
                'id': 7,
                'tuyen_id': 3,
                'thu_tu': 1,
                'ten': 'Trạm Ngã tư Hàng Xanh',
                'vi_do': 10.8,
                'kinh_do': 106.71,
              },
            ],
            'hocSinh': [
              {
                'id': 201,
                'ma_hs': 'HS201',
                'ho_ten': 'Nguyễn Hoàng Nam',
                'ten_lop': '3B',
                'diem_dung_id': 7,
                'da_len_xe': false,
                'da_xuong_xe': false,
              },
              {
                'id': 202,
                'ma_hs': 'HS202',
                'ho_ten': 'Vũ Phương Linh',
                'ten_lop': '3B',
                'diem_dung_id': 7,
                'ly_do_nghi': 'Sốt cao',
                'da_len_xe': false,
                'da_xuong_xe': false,
              },
            ],
          });
        }
        if (request.url.path.endsWith('/diem-danh')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          suKienGui.add(body);
          return _json({
            'id': suKienGui.length,
            'chuyen_di_id': 50,
            'hoc_sinh_id': body['hocSinhId'],
            'diem_dung_id': body['diemDungId'],
            'su_kien': body['suKien'],
          }, 201);
        }
        return _json({'loi': 'Not found'}, 404);
      });
      final service = VanHanhService(
        client: client,
        storage: FakeTokenStorage('test-token'),
        baseUrl: 'http://api.test',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BaoMauChuyenPage(chuyenId: 50, vanHanhService: service),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TUYẾN ĐANG CHẠY'), findsOneWidget);
      expect(find.textContaining('Sốt cao'), findsOneWidget);
      expect(find.byKey(const Key('btn-len-xe-202')), findsNothing);
      expect(find.byKey(const Key('btn-bat-dau-chuyen')), findsNothing);
      expect(find.byKey(const Key('btn-ket-thuc-chuyen')), findsNothing);
      expect(find.textContaining('GPS'), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('btn-len-xe-201')));
      await tester.tap(find.byKey(const Key('btn-len-xe-201')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('btn-xuong-xe-201')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('btn-xuong-xe-201')));
      await tester.tap(find.byKey(const Key('btn-xuong-xe-201')));
      await tester.pumpAndSettle();

      expect(suKienGui, [
        {'hocSinhId': 201, 'diemDungId': 7, 'suKien': 'LEN_XE'},
        {'hocSinhId': 201, 'diemDungId': 7, 'suKien': 'XUONG_XE'},
      ]);
      expect(find.text('Hoàn tất'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
