import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:xe_truong_admin/fleet/quan_ly_service.dart';

import 'support/fake_token_storage.dart';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

QuanLyService taoService(http.Client client, FakeTokenStorage storage) =>
    QuanLyService(client: client, storage: storage, baseUrl: 'http://api.test');

void main() {
  group('xe', () {
    test('layDanhSachXe đọc snake_case và gửi bearer token', () async {
      final storage = FakeTokenStorage('saved-token');
      late http.Request request;
      final client = MockClient((req) async {
        request = req;
        return jsonResponse([
          {
            'id': 1,
            'bien_so': '51B-246.89',
            'suc_chua': 29,
            'han_dang_kiem': '2027-06-30',
          },
          {
            'id': 2,
            'bien_so': '51B-111.11',
            'suc_chua': 16,
            'han_dang_kiem': null,
          },
        ]);
      });

      final danhSach = await taoService(client, storage).layDanhSachXe();

      expect(request.method, 'GET');
      expect(request.url.toString(), 'http://api.test/api/quan-ly/xe');
      expect(request.headers['Authorization'], 'Bearer saved-token');
      expect(danhSach, hasLength(2));
      expect(danhSach[0].id, 1);
      expect(danhSach[0].bienSo, '51B-246.89');
      expect(danhSach[0].sucChua, 29);
      expect(danhSach[0].hanDangKiem?.year, 2027);
      expect(danhSach[0].hanDangKiem?.month, 6);
      expect(danhSach[0].hanDangKiem?.day, 30);
      expect(danhSach[1].hanDangKiem, isNull);
    });

    test('taoXe gửi body camelCase, ngày yyyy-MM-dd và đọc response', () async {
      final storage = FakeTokenStorage('saved-token');
      late http.Request request;
      final client = MockClient((req) async {
        request = req;
        return jsonResponse({
          'id': 12,
          'bien_so': '51B-999.99',
          'suc_chua': 30,
          'han_dang_kiem': '2027-06-30',
        }, 201);
      });

      final xe = await taoService(client, storage).taoXe(
        bienSo: '51B-999.99',
        sucChua: 30,
        hanDangKiem: DateTime(2027, 6, 30),
      );

      expect(request.method, 'POST');
      expect(request.url.toString(), 'http://api.test/api/quan-ly/xe');
      expect(request.headers['Authorization'], 'Bearer saved-token');
      expect(jsonDecode(request.body), {
        'bienSo': '51B-999.99',
        'sucChua': 30,
        'hanDangKiem': '2027-06-30',
      });
      expect(xe.id, 12);
      expect(xe.bienSo, '51B-999.99');
      expect(xe.sucChua, 30);
      expect(xe.hanDangKiem?.year, 2027);
    });

    test('capNhatXe gửi PUT đúng id/body và đọc response', () async {
      final storage = FakeTokenStorage('saved-token');
      late http.Request request;
      final client = MockClient((req) async {
        request = req;
        return jsonResponse({
          'id': 12,
          'bien_so': '51B-888.88',
          'suc_chua': 32,
          'han_dang_kiem': '2028-01-15',
        });
      });

      final xe = await taoService(client, storage).capNhatXe(
        12,
        bienSo: '51B-888.88',
        sucChua: 32,
        hanDangKiem: DateTime(2028, 1, 15),
      );

      expect(request.method, 'PUT');
      expect(request.url.toString(), 'http://api.test/api/quan-ly/xe/12');
      expect(request.headers['Authorization'], 'Bearer saved-token');
      expect(jsonDecode(request.body), {
        'bienSo': '51B-888.88',
        'sucChua': 32,
        'hanDangKiem': '2028-01-15',
      });
      expect(xe.bienSo, '51B-888.88');
      expect(xe.sucChua, 32);
    });

    test('xoaXe gửi DELETE đúng route và token', () async {
      final storage = FakeTokenStorage('saved-token');
      late http.Request request;
      final client = MockClient((req) async {
        request = req;
        return jsonResponse({'thongBao': 'Đã xóa xe'});
      });

      await taoService(client, storage).xoaXe(12);

      expect(request.method, 'DELETE');
      expect(request.url.toString(), 'http://api.test/api/quan-ly/xe/12');
      expect(request.headers['Authorization'], 'Bearer saved-token');
    });
  });

  group('tai xe', () {
    test('layDanhSachTaiXe đọc snake_case và gửi bearer token', () async {
      final storage = FakeTokenStorage('saved-token');
      late http.Request request;
      final client = MockClient((req) async {
        request = req;
        return jsonResponse([
          {
            'id': 9,
            'nguoi_dung_id': 3,
            'email': 'taixe@xetruong.vn',
            'ho_ten': 'Trần Văn Tài Xế',
            'sdt': '0901000002',
            'so_gplx': '790123456789',
            'han_gplx': '2029-12-31',
            'ngay_vao_lam': '2024-02-01',
            'trang_thai': 'NGUNG_HOAT_DONG',
            'ma_cccd': '079123456789',
            'ngay_cap_cccd': '2021-08-01',
            'han_cccd': '2041-08-01',
            'hang_gplx': 'D',
            'ngay_cap_gplx': '2023-01-01',
            'nguoi_lien_he_khan_cap': 'Nguyễn Thị A',
            'sdt_lien_he_khan_cap': '0901111111',
            'tai_lieu_urls': {'anh_chan_dung': 'https://files.test/photo'},
          },
        ]);
      });

      final danhSach = await taoService(client, storage).layDanhSachTaiXe();

      expect(request.method, 'GET');
      expect(request.url.toString(), 'http://api.test/api/quan-ly/tai-xe');
      expect(request.headers['Authorization'], 'Bearer saved-token');
      expect(danhSach, hasLength(1));
      expect(danhSach.single.id, 9);
      expect(danhSach.single.nguoiDungId, 3);
      expect(danhSach.single.email, 'taixe@xetruong.vn');
      expect(danhSach.single.hoTen, 'Trần Văn Tài Xế');
      expect(danhSach.single.sdt, '0901000002');
      expect(danhSach.single.soGplx, '790123456789');
      expect(danhSach.single.hanGplx?.year, 2029);
      expect(danhSach.single.maNhanVien, 'TX-00009');
      expect(danhSach.single.dangHoatDong, isFalse);
      expect(danhSach.single.maCccd, '079123456789');
      expect(danhSach.single.hangGplx, 'D');
      expect(
        danhSach.single.taiLieuUrls['anh_chan_dung'],
        'https://files.test/photo',
      );
    });

    test(
      'taoTaiXe gửi body camelCase gồm mật khẩu/ngày và đọc response',
      () async {
        final storage = FakeTokenStorage('saved-token');
        late http.Request request;
        final client = MockClient((req) async {
          request = req;
          return jsonResponse({
            'id': 10,
            'nguoi_dung_id': 4,
            'email': 'taixe2@xetruong.vn',
            'ho_ten': 'Nguyễn Văn Tài Xế',
            'sdt': '0901000005',
            'so_gplx': '790987654321',
            'han_gplx': '2030-05-20',
            'ngay_vao_lam': '2030-05-01',
            'trang_thai': 'DANG_HOAT_DONG',
            'ma_cccd': null,
            'ngay_cap_cccd': null,
            'han_cccd': null,
            'hang_gplx': 'B2',
            'ngay_cap_gplx': '2028-01-01',
            'nguoi_lien_he_khan_cap': null,
            'sdt_lien_he_khan_cap': null,
            'vai_tro': 'TAI_XE',
          }, 201);
        });

        final taiXe = await taoService(client, storage).taoTaiXe(
          email: 'taixe2@xetruong.vn',
          matKhau: '123456',
          hoTen: 'Nguyễn Văn Tài Xế',
          sdt: '0901000005',
          soGplx: '790987654321',
          hanGplx: DateTime(2030, 5, 20),
          ngayVaoLam: DateTime(2030, 5, 1),
          hangGplx: 'B2',
          ngayCapGplx: DateTime(2028, 1, 1),
        );

        expect(request.method, 'POST');
        expect(request.url.toString(), 'http://api.test/api/quan-ly/tai-xe');
        expect(request.headers['Authorization'], 'Bearer saved-token');
        expect(jsonDecode(request.body), {
          'email': 'taixe2@xetruong.vn',
          'matKhau': '123456',
          'hoTen': 'Nguyễn Văn Tài Xế',
          'sdt': '0901000005',
          'soGplx': '790987654321',
          'hanGplx': '2030-05-20',
          'ngayVaoLam': '2030-05-01',
          'trangThai': 'DANG_HOAT_DONG',
          'maCccd': null,
          'ngayCapCccd': null,
          'hanCccd': null,
          'hangGplx': 'B2',
          'ngayCapGplx': '2028-01-01',
          'nguoiLienHeKhanCap': null,
          'sdtLienHeKhanCap': null,
        });
        expect(taiXe.id, 10);
        expect(taiXe.nguoiDungId, 4);
        expect(taiXe.email, 'taixe2@xetruong.vn');
        expect(taiXe.hoTen, 'Nguyễn Văn Tài Xế');
        expect(taiXe.sdt, '0901000005');
        expect(taiXe.soGplx, '790987654321');
        expect(taiXe.hanGplx?.year, 2030);
      },
    );

    test('capNhatTaiXe gửi PUT đúng id/body và token', () async {
      final storage = FakeTokenStorage('saved-token');
      late http.Request request;
      final client = MockClient((req) async {
        request = req;
        return jsonResponse({'id': 9, 'nguoi_dung_id': 3});
      });

      await taoService(client, storage).capNhatTaiXe(
        9,
        email: 'taixe.moi@xetruong.vn',
        hoTen: 'Trần Văn Tài Xế Mới',
        sdt: '0909999999',
        soGplx: '790000000001',
        hanGplx: DateTime(2031, 2, 10),
        trangThai: 'NGUNG_HOAT_DONG',
        maCccd: '079123456789',
        hangGplx: 'D',
        nguoiLienHeKhanCap: 'Nguyễn Thị B',
        sdtLienHeKhanCap: '0902222222',
      );

      expect(request.method, 'PUT');
      expect(request.url.toString(), 'http://api.test/api/quan-ly/tai-xe/9');
      expect(request.headers['Authorization'], 'Bearer saved-token');
      expect(jsonDecode(request.body), {
        'email': 'taixe.moi@xetruong.vn',
        'hoTen': 'Trần Văn Tài Xế Mới',
        'sdt': '0909999999',
        'soGplx': '790000000001',
        'hanGplx': '2031-02-10',
        'ngayVaoLam': null,
        'trangThai': 'NGUNG_HOAT_DONG',
        'maCccd': '079123456789',
        'ngayCapCccd': null,
        'hanCccd': null,
        'hangGplx': 'D',
        'ngayCapGplx': null,
        'nguoiLienHeKhanCap': 'Nguyễn Thị B',
        'sdtLienHeKhanCap': '0902222222',
      });
    });

    test('xoaTaiXe gửi DELETE đúng route và token', () async {
      final storage = FakeTokenStorage('saved-token');
      late http.Request request;
      final client = MockClient((req) async {
        request = req;
        return jsonResponse({'thongBao': 'Đã xóa tài xế'});
      });

      await taoService(client, storage).xoaTaiXe(9);

      expect(request.method, 'DELETE');
      expect(request.url.toString(), 'http://api.test/api/quan-ly/tai-xe/9');
      expect(request.headers['Authorization'], 'Bearer saved-token');
    });

    test(
      'layChiTietTaiXe đọc trạng thái và URL ký, không lộ object path',
      () async {
        final storage = FakeTokenStorage('saved-token');
        final client = MockClient(
          (_) async => jsonResponse({
            'id': 9,
            'nguoi_dung_id': 3,
            'email': 'taixe@xetruong.vn',
            'ho_ten': 'Trần Văn Tài Xế',
            'so_gplx': '790123456789',
            'trang_thai': 'DANG_HOAT_DONG',
            'ma_cccd': '079123456789',
            'tai_lieu_urls': {'cccd_truoc': 'https://files.test/signed-photo'},
          }),
        );

        final taiXe = await taoService(client, storage).layChiTietTaiXe(9);

        expect(taiXe.maNhanVien, 'TX-00009');
        expect(taiXe.dangHoatDong, isTrue);
        expect(
          taiXe.taiLieuUrls['cccd_truoc'],
          'https://files.test/signed-photo',
        );
      },
    );

    test('taiLenTaiLieu gửi bytes với MIME và bearer token', () async {
      final storage = FakeTokenStorage('saved-token');
      late http.Request request;
      final client = MockClient((req) async {
        request = req;
        return jsonResponse({'url': 'https://files.test/signed'});
      });
      final bytes = Uint8List.fromList([0xff, 0xd8, 0xff, 1]);

      final url = await taoService(client, storage).taiLenTaiLieu(
        id: 9,
        loai: 'cccd_truoc',
        noiDung: bytes,
        mimeType: 'image/jpeg',
      );

      expect(request.method, 'POST');
      expect(request.url.path, '/api/quan-ly/tai-xe/9/tai-lieu/cccd_truoc');
      expect(request.headers['Authorization'], 'Bearer saved-token');
      expect(request.headers['Content-Type'], 'image/jpeg');
      expect(request.bodyBytes, bytes);
      expect(url, 'https://files.test/signed');
    });
  });

  test('400 với {loi} ném typed exception có status và message', () async {
    final storage = FakeTokenStorage('saved-token');
    final client = MockClient(
      (_) async => jsonResponse({'loi': 'Biển số đã tồn tại'}, 400),
    );

    await expectLater(
      taoService(client, storage).taoXe(bienSo: '51B-246.89', sucChua: 29),
      throwsA(
        isA<QuanLyApiException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having(
              (e) => e.message,
              'message',
              contains('Biển số đã tồn tại'),
            ),
      ),
    );
  });
}
