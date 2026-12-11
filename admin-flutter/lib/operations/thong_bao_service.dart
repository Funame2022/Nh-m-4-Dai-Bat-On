import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/token_storage.dart';

class ThongBaoApiException implements Exception {
  const ThongBaoApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class ThongBao {
  const ThongBao({
    required this.id,
    required this.loai,
    required this.loaiDoiTuong,
    required this.tieuDe,
    required this.noiDung,
    required this.taoLuc,
    this.doiTuongId,
    this.mucDo = 'THUONG',
    this.daDocLuc,
  });

  final int id;
  final String loai;
  final String loaiDoiTuong;
  final int? doiTuongId;
  final String mucDo;
  final String tieuDe;
  final String noiDung;
  final DateTime? taoLuc;
  final DateTime? daDocLuc;

  bool get daDoc => daDocLuc != null;

  factory ThongBao.fromJson(Map<String, dynamic> json) => ThongBao(
    id: _soNguyen(json, 'id'),
    loai: _chuoi(json, 'loai_su_kien'),
    loaiDoiTuong: _chuoi(json, 'loai_doi_tuong'),
    doiTuongId: _soNguyenCoTheNull(json, 'doi_tuong_id'),
    mucDo: _chuoiCoTheNull(json, 'muc_do') ?? 'THUONG',
    tieuDe: _chuoi(json, 'tieu_de'),
    noiDung: _chuoi(json, 'noi_dung'),
    taoLuc: _thoiGian(json['tao_luc']),
    daDocLuc: _thoiGian(json['da_doc_luc']),
  );
}

class ThongBaoHopThu {
  const ThongBaoHopThu({
    required this.notifications,
    required this.unreadCount,
  });

  final List<ThongBao> notifications;
  final int unreadCount;
}

int _soNguyen(Map<String, dynamic> json, String khoa) {
  final value = json[khoa];
  if (value is! num) throw FormatException('Thiếu số nguyên $khoa');
  return value.toInt();
}

int? _soNguyenCoTheNull(Map<String, dynamic> json, String khoa) {
  final value = json[khoa];
  if (value == null) return null;
  if (value is! num) return int.tryParse(value.toString());
  return value.toInt();
}

String _chuoi(Map<String, dynamic> json, String khoa) {
  final value = json[khoa];
  if (value is! String) throw FormatException('Thiếu chuỗi $khoa');
  return value;
}

String? _chuoiCoTheNull(Map<String, dynamic> json, String khoa) {
  final value = json[khoa];
  if (value == null) return null;
  if (value is! String) throw FormatException('Sai kiểu chuỗi $khoa');
  return value;
}

DateTime? _thoiGian(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

class ThongBaoService {
  factory ThongBaoService({
    required http.Client client,
    required TokenStorage storage,
    required String baseUrl,
  }) => ThongBaoService._(client, storage, baseUrl.trim());

  ThongBaoService._(this._client, this._storage, this._baseUrl);

  final http.Client _client;
  final TokenStorage _storage;
  final String _baseUrl;
  static const _timeout = Duration(seconds: 20);

  void close() => _client.close();

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = _baseUrl.endsWith('/')
        ? _baseUrl.substring(0, _baseUrl.length - 1)
        : _baseUrl;
    final uri = Uri.parse('$base$path');
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  Future<Map<String, String>> _headers({bool json = false}) async {
    final token = await _storage.readToken();
    if (token == null || token.isEmpty) {
      throw const ThongBaoApiException(401, 'Vui lòng đăng nhập lại.');
    }
    return {
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Never _loi(http.Response response) {
    var message = 'Không thể tải thông báo.';
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic> && body['loi'] is String) {
        message = body['loi'] as String;
      }
    } catch (_) {}
    throw ThongBaoApiException(response.statusCode, message);
  }

  Future<ThongBaoHopThu> layHopThu({int limit = 50, int? before}) async {
    final query = <String, String>{'limit': '$limit'};
    if (before != null) query['before'] = '$before';
    final response = await _client
        .get(_uri('/api/thong-bao', query), headers: await _headers())
        .timeout(_timeout);
    if (response.statusCode != 200) _loi(response);
    try {
      final json = jsonDecode(response.body);
      if (json is! Map<String, dynamic> || json['notifications'] is! List) {
        throw const FormatException('Hộp thư sai định dạng');
      }
      return ThongBaoHopThu(
        notifications: (json['notifications'] as List)
            .map((item) => ThongBao.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
        unreadCount: _soNguyen(json, 'unreadCount'),
      );
    } on FormatException {
      throw const ThongBaoApiException(500, 'Dữ liệu hộp thư không hợp lệ.');
    }
  }

  Future<void> danhDauDaDoc(int id) async {
    final response = await _client
        .patch(_uri('/api/thong-bao/$id/doc'), headers: await _headers())
        .timeout(_timeout);
    if (response.statusCode != 200) _loi(response);
  }

  Future<void> danhDauTatCaDaDoc() async {
    final response = await _client
        .patch(_uri('/api/thong-bao/doc-tat-ca'), headers: await _headers())
        .timeout(_timeout);
    if (response.statusCode != 200) _loi(response);
  }

  Future<Map<String, bool>> layCaiDat() async {
    final response = await _client
        .get(_uri('/api/thong-bao/cai-dat'), headers: await _headers())
        .timeout(_timeout);
    if (response.statusCode != 200) _loi(response);
    final json = jsonDecode(response.body);
    final values = json is Map<String, dynamic>
        ? json['preferences'] as Map<String, dynamic>?
        : null;
    if (values == null) {
      throw const ThongBaoApiException(500, 'Cài đặt sai định dạng.');
    }
    return values.map((key, value) => MapEntry(key, value == true));
  }

  Future<Map<String, bool>> luuCaiDat(Map<String, bool> preferences) async {
    final response = await _client
        .put(
          _uri('/api/thong-bao/cai-dat'),
          headers: await _headers(json: true),
          body: jsonEncode({'preferences': preferences}),
        )
        .timeout(_timeout);
    if (response.statusCode != 200) _loi(response);
    final json = jsonDecode(response.body);
    final values = json is Map<String, dynamic>
        ? json['preferences'] as Map<String, dynamic>?
        : null;
    if (values == null) {
      throw const ThongBaoApiException(500, 'Cài đặt sai định dạng.');
    }
    return values.map((key, value) => MapEntry(key, value == true));
  }

  Future<void> dangKyThietBi({
    required String fcmToken,
    required String nenTang,
  }) async {
    final response = await _client
        .post(
          _uri('/api/thong-bao/thiet-bi'),
          headers: await _headers(json: true),
          body: jsonEncode({'fcmToken': fcmToken, 'nenTang': nenTang}),
        )
        .timeout(_timeout);
    if (response.statusCode != 204) _loi(response);
  }

  Future<void> goThietBi(String fcmToken) async {
    final response = await _client
        .delete(
          _uri('/api/thong-bao/thiet-bi'),
          headers: await _headers(json: true),
          body: jsonEncode({'fcmToken': fcmToken}),
        )
        .timeout(_timeout);
    if (response.statusCode != 204) _loi(response);
  }
}
