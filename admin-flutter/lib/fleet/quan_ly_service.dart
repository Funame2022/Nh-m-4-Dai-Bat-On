import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../auth/token_storage.dart';

class QuanLyApiException implements Exception {
  const QuanLyApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class Xe {
  const Xe({
    required this.id,
    required this.bienSo,
    required this.sucChua,
    this.hanDangKiem,
  });

  final int id;
  final String bienSo;
  final int sucChua;
  final DateTime? hanDangKiem;

  factory Xe.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final bienSo = json['bien_so'];
    final sucChua = json['suc_chua'];
    if (id is! num || bienSo is! String || sucChua is! num) {
      throw const FormatException('Dữ liệu xe không hợp lệ');
    }
    return Xe(
      id: id.toInt(),
      bienSo: bienSo,
      sucChua: sucChua.toInt(),
      hanDangKiem: _docNgay(json['han_dang_kiem']),
    );
  }
}

class TaiXe {
  const TaiXe({
    required this.id,
    required this.nguoiDungId,
    required this.email,
    required this.hoTen,
    required this.soGplx,
    this.sdt,
    this.hanGplx,
    this.ngayVaoLam,
    this.trangThai = 'DANG_HOAT_DONG',
    this.maCccd,
    this.ngayCapCccd,
    this.hanCccd,
    this.hangGplx,
    this.ngayCapGplx,
    this.nguoiLienHeKhanCap,
    this.sdtLienHeKhanCap,
    this.taiLieuUrls = const {},
    this.soAnhHoSo = 0,
    this.coCccd = false,
  });

  final int id;
  final int nguoiDungId;
  final String email;
  final String hoTen;
  final String? sdt;
  final String soGplx;
  final DateTime? hanGplx;
  final DateTime? ngayVaoLam;
  final String trangThai;
  final String? maCccd;
  final DateTime? ngayCapCccd;
  final DateTime? hanCccd;
  final String? hangGplx;
  final DateTime? ngayCapGplx;
  final String? nguoiLienHeKhanCap;
  final String? sdtLienHeKhanCap;
  final Map<String, String> taiLieuUrls;
  final int soAnhHoSo;
  final bool coCccd;

  String get maNhanVien => 'TX-${id.toString().padLeft(5, '0')}';
  bool get dangHoatDong => trangThai == 'DANG_HOAT_DONG';

  factory TaiXe.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final nguoiDungId = json['nguoi_dung_id'];
    final email = json['email'];
    final hoTen = json['ho_ten'];
    final soGplx = json['so_gplx'];
    if (id is! num ||
        nguoiDungId is! num ||
        email is! String ||
        hoTen is! String ||
        soGplx is! String) {
      throw const FormatException('Dữ liệu tài xế không hợp lệ');
    }
    return TaiXe(
      id: id.toInt(),
      nguoiDungId: nguoiDungId.toInt(),
      email: email,
      hoTen: hoTen,
      sdt: json['sdt'] is String ? json['sdt'] as String : null,
      soGplx: soGplx,
      hanGplx: _docNgay(json['han_gplx']),
      ngayVaoLam: _docNgay(json['ngay_vao_lam']),
      trangThai: json['trang_thai'] is String
          ? json['trang_thai'] as String
          : 'DANG_HOAT_DONG',
      maCccd: json['ma_cccd'] is String ? json['ma_cccd'] as String : null,
      ngayCapCccd: _docNgay(json['ngay_cap_cccd']),
      hanCccd: _docNgay(json['han_cccd']),
      hangGplx: json['hang_gplx'] is String
          ? json['hang_gplx'] as String
          : null,
      ngayCapGplx: _docNgay(json['ngay_cap_gplx']),
      nguoiLienHeKhanCap: json['nguoi_lien_he_khan_cap'] is String
          ? json['nguoi_lien_he_khan_cap'] as String
          : null,
      sdtLienHeKhanCap: json['sdt_lien_he_khan_cap'] is String
          ? json['sdt_lien_he_khan_cap'] as String
          : null,
      taiLieuUrls: json['tai_lieu_urls'] is Map<String, dynamic>
          ? (json['tai_lieu_urls'] as Map<String, dynamic>).map(
              (key, value) => MapEntry(key, value.toString()),
            )
          : const {},
      soAnhHoSo: json['so_anh_ho_so'] is num
          ? (json['so_anh_ho_so'] as num).toInt()
          : 0,
      coCccd: json['co_cccd'] == true || json['ma_cccd'] is String,
    );
  }
}

DateTime? _docNgay(Object? giaTri) {
  if (giaTri is! String || giaTri.isEmpty) return null;
  return DateTime.tryParse(giaTri);
}

String? _ngayGui(DateTime? giaTri) {
  if (giaTri == null) return null;
  final nam = giaTri.year.toString().padLeft(4, '0');
  final thang = giaTri.month.toString().padLeft(2, '0');
  final ngay = giaTri.day.toString().padLeft(2, '0');
  return '$nam-$thang-$ngay';
}

class QuanLyService {
  QuanLyService({
    required http.Client client,
    required TokenStorage storage,
    required String baseUrl,
  }) : this._(client, storage, baseUrl.trim());

  QuanLyService._(this._client, this._storage, this._baseUrl);

  final http.Client _client;
  final TokenStorage _storage;
  final String _baseUrl;

  static const Duration _timeout = Duration(seconds: 20);

  Uri _uri(String duongDan) {
    final goc = _baseUrl.endsWith('/')
        ? _baseUrl.substring(0, _baseUrl.length - 1)
        : _baseUrl;
    return Uri.parse('$goc$duongDan');
  }

  Future<Map<String, String>> _headers({bool json = false}) async {
    final token = await _storage.readToken();
    return {
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Future<http.Response> _goi(Future<http.Response> Function() thucHien) async {
    try {
      return await thucHien().timeout(_timeout);
    } on QuanLyApiException {
      rethrow;
    } on Exception {
      throw const QuanLyApiException(
        0,
        'Không thể kết nối máy chủ. Vui lòng thử lại.',
      );
    }
  }

  void _kiemTraThanhCong(http.Response response, Set<int> maThanhCong) {
    if (maThanhCong.contains(response.statusCode)) return;

    var thongDiep = '';
    try {
      final json = jsonDecode(response.body);
      if (json is Map<String, dynamic> && json['loi'] is String) {
        thongDiep = json['loi'] as String;
      }
    } catch (_) {
      // Giữ thông báo mặc định khi body không phải JSON.
    }

    throw QuanLyApiException(
      response.statusCode,
      thongDiep.isNotEmpty
          ? thongDiep
          : 'Yêu cầu thất bại (mã ${response.statusCode}).',
    );
  }

  Xe _docXe(http.Response response, Set<int> maThanhCong) {
    _kiemTraThanhCong(response, maThanhCong);
    try {
      final json = jsonDecode(response.body);
      if (json is! Map<String, dynamic>) {
        throw const FormatException('Phản hồi không phải JSON object');
      }
      return Xe.fromJson(json);
    } catch (_) {
      throw const QuanLyApiException(0, 'Phản hồi xe không hợp lệ.');
    }
  }

  TaiXe _docTaiXe(http.Response response, Set<int> maThanhCong) {
    _kiemTraThanhCong(response, maThanhCong);
    try {
      final json = jsonDecode(response.body);
      if (json is! Map<String, dynamic>) {
        throw const FormatException('Phản hồi không phải JSON object');
      }
      return TaiXe.fromJson(json);
    } catch (_) {
      throw const QuanLyApiException(0, 'Phản hồi tài xế không hợp lệ.');
    }
  }

  Future<List<Xe>> layDanhSachXe() async {
    final headers = await _headers();
    final response = await _goi(
      () => _client.get(_uri('/api/quan-ly/xe'), headers: headers),
    );
    _kiemTraThanhCong(response, {200});

    try {
      final json = jsonDecode(response.body);
      if (json is! List) {
        throw const FormatException('Phản hồi không phải danh sách');
      }
      return json
          .map((item) => Xe.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      throw const QuanLyApiException(0, 'Danh sách xe không hợp lệ.');
    }
  }

  Future<Xe> taoXe({
    required String bienSo,
    required int sucChua,
    DateTime? hanDangKiem,
  }) async {
    final headers = await _headers(json: true);
    final response = await _goi(
      () => _client.post(
        _uri('/api/quan-ly/xe'),
        headers: headers,
        body: jsonEncode({
          'bienSo': bienSo,
          'sucChua': sucChua,
          'hanDangKiem': _ngayGui(hanDangKiem),
        }),
      ),
    );
    return _docXe(response, {201});
  }

  Future<Xe> capNhatXe(
    int id, {
    required String bienSo,
    required int sucChua,
    DateTime? hanDangKiem,
  }) async {
    final headers = await _headers(json: true);
    final response = await _goi(
      () => _client.put(
        _uri('/api/quan-ly/xe/$id'),
        headers: headers,
        body: jsonEncode({
          'bienSo': bienSo,
          'sucChua': sucChua,
          'hanDangKiem': _ngayGui(hanDangKiem),
        }),
      ),
    );
    return _docXe(response, {200});
  }

  Future<void> xoaXe(int id) async {
    final headers = await _headers();
    final response = await _goi(
      () => _client.delete(_uri('/api/quan-ly/xe/$id'), headers: headers),
    );
    _kiemTraThanhCong(response, {200});
  }

  Future<List<TaiXe>> layDanhSachTaiXe() async {
    final headers = await _headers();
    final response = await _goi(
      () => _client.get(_uri('/api/quan-ly/tai-xe'), headers: headers),
    );
    _kiemTraThanhCong(response, {200});

    try {
      final json = jsonDecode(response.body);
      if (json is! List) {
        throw const FormatException('Phản hồi không phải danh sách');
      }
      return json
          .map((item) => TaiXe.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      throw const QuanLyApiException(0, 'Danh sách tài xế không hợp lệ.');
    }
  }

  Future<TaiXe> layChiTietTaiXe(int id) async {
    final headers = await _headers();
    final response = await _goi(
      () => _client.get(_uri('/api/quan-ly/tai-xe/$id'), headers: headers),
    );
    _kiemTraThanhCong(response, {200});
    try {
      final json = jsonDecode(response.body);
      if (json is! Map<String, dynamic>) {
        throw const FormatException('Phản hồi không phải JSON object');
      }
      return TaiXe.fromJson(json);
    } catch (_) {
      throw const QuanLyApiException(0, 'Hồ sơ tài xế không hợp lệ.');
    }
  }

  Future<TaiXe> taoTaiXe({
    required String email,
    required String matKhau,
    required String hoTen,
    String? sdt,
    required String soGplx,
    DateTime? hanGplx,
    DateTime? ngayVaoLam,
    String trangThai = 'DANG_HOAT_DONG',
    String? maCccd,
    DateTime? ngayCapCccd,
    DateTime? hanCccd,
    String? hangGplx,
    DateTime? ngayCapGplx,
    String? nguoiLienHeKhanCap,
    String? sdtLienHeKhanCap,
  }) async {
    final headers = await _headers(json: true);
    final response = await _goi(
      () => _client.post(
        _uri('/api/quan-ly/tai-xe'),
        headers: headers,
        body: jsonEncode({
          'email': email,
          'matKhau': matKhau,
          'hoTen': hoTen,
          'sdt': sdt,
          'soGplx': soGplx,
          'hanGplx': _ngayGui(hanGplx),
          'ngayVaoLam': _ngayGui(ngayVaoLam),
          'trangThai': trangThai,
          'maCccd': maCccd,
          'ngayCapCccd': _ngayGui(ngayCapCccd),
          'hanCccd': _ngayGui(hanCccd),
          'hangGplx': hangGplx,
          'ngayCapGplx': _ngayGui(ngayCapGplx),
          'nguoiLienHeKhanCap': nguoiLienHeKhanCap,
          'sdtLienHeKhanCap': sdtLienHeKhanCap,
        }),
      ),
    );
    return _docTaiXe(response, {201});
  }

  Future<void> capNhatTaiXe(
    int id, {
    String? email,
    required String hoTen,
    String? sdt,
    required String soGplx,
    DateTime? hanGplx,
    DateTime? ngayVaoLam,
    String trangThai = 'DANG_HOAT_DONG',
    String? maCccd,
    DateTime? ngayCapCccd,
    DateTime? hanCccd,
    String? hangGplx,
    DateTime? ngayCapGplx,
    String? nguoiLienHeKhanCap,
    String? sdtLienHeKhanCap,
  }) async {
    final headers = await _headers(json: true);
    final response = await _goi(
      () => _client.put(
        _uri('/api/quan-ly/tai-xe/$id'),
        headers: headers,
        body: jsonEncode({
          if (email != null) 'email': email.trim(),
          'hoTen': hoTen,
          'sdt': sdt,
          'soGplx': soGplx,
          'hanGplx': _ngayGui(hanGplx),
          'ngayVaoLam': _ngayGui(ngayVaoLam),
          'trangThai': trangThai,
          'maCccd': maCccd,
          'ngayCapCccd': _ngayGui(ngayCapCccd),
          'hanCccd': _ngayGui(hanCccd),
          'hangGplx': hangGplx,
          'ngayCapGplx': _ngayGui(ngayCapGplx),
          'nguoiLienHeKhanCap': nguoiLienHeKhanCap,
          'sdtLienHeKhanCap': sdtLienHeKhanCap,
        }),
      ),
    );
    _kiemTraThanhCong(response, {200});
  }

  Future<String> taiLenTaiLieu({
    required int id,
    required String loai,
    required Uint8List noiDung,
    required String mimeType,
  }) async {
    final headers = await _headers();
    headers['Content-Type'] = mimeType;
    final response = await _goi(
      () => _client.post(
        _uri('/api/quan-ly/tai-xe/$id/tai-lieu/$loai'),
        headers: headers,
        body: noiDung,
      ),
    );
    _kiemTraThanhCong(response, {200});
    try {
      final json = jsonDecode(response.body);
      if (json is! Map<String, dynamic> || json['url'] is! String) {
        throw const FormatException('Thiếu URL xem ảnh');
      }
      return json['url'] as String;
    } catch (_) {
      throw const QuanLyApiException(0, 'Phản hồi tải ảnh không hợp lệ.');
    }
  }

  Future<void> xoaTaiLieuTaiXe({required int id, required String loai}) async {
    final headers = await _headers();
    final response = await _goi(
      () => _client.delete(
        _uri('/api/quan-ly/tai-xe/$id/tai-lieu/$loai'),
        headers: headers,
      ),
    );
    _kiemTraThanhCong(response, {200});
  }

  Future<void> xoaTaiXe(int id) async {
    final headers = await _headers();
    final response = await _goi(
      () => _client.delete(_uri('/api/quan-ly/tai-xe/$id'), headers: headers),
    );
    _kiemTraThanhCong(response, {200});
  }
}
