import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xe_truong_admin/operations/quan_ly_operations_service.dart';
import 'package:xe_truong_admin/screens/fleet/bao_mau_page.dart';

import '../support/fake_token_storage.dart';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> baoMauJson({
  required int id,
  required String hoTen,
  String? hanChungChi,
}) => {
  'id': id,
  'nguoi_dung_id': id + 20,
  'ho_ten': hoTen,
  'email': 'bm$id@example.test',
  'sdt': '090000000$id',
  'trang_thai': 'DANG_HOAT_DONG',
  'chung_chi_so_cuu': 'Sơ cứu cơ bản',
  'han_chung_chi_so_cuu': hanChungChi,
};

void main() {
  testWidgets('hiển thị cảnh báo hạn chứng chỉ và mở chi tiết CCCD', (
    tester,
  ) async {
    final quaHan = DateTime.now().subtract(const Duration(days: 1));
    final hanSapToi = DateTime.now().add(const Duration(days: 10));
    final data = [
      baoMauJson(
        id: 1,
        hoTen: 'Nguyễn Bảo Mẫu Hết Hạn',
        hanChungChi:
            '${quaHan.year.toString().padLeft(4, '0')}-'
            '${quaHan.month.toString().padLeft(2, '0')}-'
            '${quaHan.day.toString().padLeft(2, '0')}',
      ),
      baoMauJson(
        id: 2,
        hoTen: 'Trần Bảo Mẫu Sắp Hạn',
        hanChungChi:
            '${hanSapToi.year.toString().padLeft(4, '0')}-'
            '${hanSapToi.month.toString().padLeft(2, '0')}-'
            '${hanSapToi.day.toString().padLeft(2, '0')}',
      ),
      baoMauJson(id: 3, hoTen: 'Lê Bảo Mẫu'),
    ];
    final client = MockClient((request) async {
      if (request.url.path == '/api/quan-ly/bao-mau') return jsonResponse(data);
      if (request.url.path == '/api/quan-ly/bao-mau/3') {
        return jsonResponse({
          ...baoMauJson(id: 3, hoTen: 'Lê Bảo Mẫu'),
          'ma_cccd': '079123456789',
          'ngay_cap_cccd': '2024-01-02',
          'han_cccd': '2034-01-02',
          'tai_lieu_urls': {},
        });
      }
      return http.Response('Not Found', 404);
    });
    final service = QuanLyOperationsService(
      client: client,
      storage: FakeTokenStorage('saved-token'),
      baseUrl: 'http://api.test',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BaoMauPage(service: service)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chứng chỉ đã hết hạn'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('bao-mau-certificate-2')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('bao-mau-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Chứng chỉ sắp hết hạn'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('bao-mau-details-3')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('bao-mau-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bao-mau-details-3')));
    await tester.pumpAndSettle();
    expect(find.textContaining('079123456789'), findsOneWidget);
  });

  testWidgets(
    'biểu mẫu chia bước lưu email, CCCD và giữ nút thao tác trên máy nhỏ',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.binding.setSurfaceSize(const Size(320, 720));
      Map<String, dynamic>? duLieuDaTao;
      var daTao = false;
      final client = MockClient((request) async {
        if (request.url.path == '/api/quan-ly/bao-mau' &&
            request.method == 'GET') {
          if (!daTao) return jsonResponse([]);
          return jsonResponse([
            {
              ...baoMauJson(id: 8, hoTen: 'Lê Bảo Mẫu'),
              'email': duLieuDaTao!['email'],
              'ma_cccd': duLieuDaTao!['maCccd'],
            },
          ]);
        }
        if (request.url.path == '/api/quan-ly/bao-mau' &&
            request.method == 'POST') {
          duLieuDaTao = jsonDecode(request.body) as Map<String, dynamic>;
          daTao = true;
          return jsonResponse({
            'id': 8,
            'nguoi_dung_id': 28,
            'ho_ten': duLieuDaTao!['hoTen'],
            'email': duLieuDaTao!['email'],
            'ma_cccd': duLieuDaTao!['maCccd'],
            'trang_thai': 'DANG_HOAT_DONG',
          }, 201);
        }
        return http.Response('Not Found', 404);
      });
      final service = QuanLyOperationsService(
        client: client,
        storage: FakeTokenStorage('saved-token'),
        baseUrl: 'http://api.test',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BaoMauPage(service: service)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bao-mau-add')));
      await tester.pumpAndSettle();

      expect(find.text('Bước 1 / 4  ·  Thông tin cơ bản'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('bao-mau-form-email')),
        'bao.mau.moi@example.test',
      );
      await tester.enterText(
        find.byKey(const Key('bao-mau-form-password')),
        'matkhau123',
      );
      await tester.enterText(
        find.byKey(const Key('bao-mau-form-name')),
        'Lê Bảo Mẫu',
      );
      await tester.tap(find.byKey(const Key('bao-mau-form-save')));
      await tester.pumpAndSettle();

      expect(find.text('Bước 2 / 4  ·  Căn cước'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('bao-mau-form-cccd')),
        '079123456789',
      );
      await tester.tap(find.byKey(const Key('bao-mau-form-save')));
      await tester.pumpAndSettle();
      expect(find.text('Bước 3 / 4  ·  Liên hệ & chứng chỉ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('bao-mau-form-save')));
      await tester.pumpAndSettle();

      expect(find.text('Bước 4 / 4  ·  Ảnh hồ sơ'), findsOneWidget);
      for (final loai in const [
        'anh_chan_dung',
        'cccd_truoc',
        'cccd_sau',
        'chung_chi_so_cuu',
      ]) {
        expect(find.byKey(Key('bao-mau-photo-$loai')), findsOneWidget);
      }
      final nutLuu = tester.getRect(find.byKey(const Key('bao-mau-form-save')));
      expect(nutLuu.right, lessThanOrEqualTo(320));
      expect(nutLuu.bottom, lessThanOrEqualTo(720));
      await expectLater(
        find.byType(Dialog).last,
        matchesGoldenFile('goldens/bao_mau_form_step_4.png'),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('bao-mau-photo-chung_chi_so_cuu')),
        120,
        scrollable: find
            .descendant(
              of: find.byType(Dialog).last,
              matching: find.byType(Scrollable),
            )
            .last,
      );
      await tester.pumpAndSettle();
      final anhChungChi = tester.getRect(
        find.byKey(const Key('bao-mau-photo-chung_chi_so_cuu')),
      );
      final nutLuuCuoi = tester.getRect(
        find.byKey(const Key('bao-mau-form-save')),
      );
      expect(anhChungChi.bottom, lessThanOrEqualTo(nutLuuCuoi.top));
      expect(nutLuuCuoi.bottom, lessThanOrEqualTo(720));
      await tester.tap(find.byKey(const Key('bao-mau-form-save')));
      await tester.pumpAndSettle();

      expect(duLieuDaTao!['email'], 'bao.mau.moi@example.test');
      expect(duLieuDaTao!['maCccd'], '079123456789');
      expect(find.text('Lê Bảo Mẫu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
