import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'token_storage.dart';

class ApiException implements Exception {
  final int? statusCode;
  final String? code;
  final String message;
  const ApiException(this.message, {this.statusCode, this.code});
  @override
  String toString() => message;
}

class ApiService {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );
  static const Duration _timeout = Duration(seconds: 30);
  static void Function()? onSessionExpired;

  static Future<Map<String, String>> _headers() async {
    final token = await TokenStorage().read() ?? '';
    return {
      'Content-Type': 'application/json; charset=utf-8',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<bool> hasToken() async {
    return (await TokenStorage().read()) != null;
  }

  static Future<Map<String, dynamic>?> currentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('nguoiDung');
    if (raw == null || raw.isEmpty) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>> login(
    String email,
    String matKhau,
  ) async {
    late http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$baseUrl/api/auth/dang-nhap'),
            headers: {'Content-Type': 'application/json; charset=utf-8'},
            body: jsonEncode({
              'email': email,
              'matKhau': matKhau,
              'ungDung': 'ADMIN',
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const ApiException(
        'Máy chủ phản hồi quá lâu. Vui lòng thử lại.',
        statusCode: null,
        code: 'HET_THOI_GIAN',
      );
    } on SocketException {
      throw const ApiException(
        'Không thể kết nối máy chủ. Hãy kiểm tra backend đang chạy và thử lại.',
        statusCode: null,
        code: 'KHONG_KET_NOI',
      );
    } on http.ClientException {
      throw const ApiException(
        'Không thể kết nối máy chủ. Hãy kiểm tra backend đang chạy và thử lại.',
        statusCode: null,
        code: 'KHONG_KET_NOI',
      );
    } catch (_) {
      throw const ApiException(
        'Không thể gửi yêu cầu đăng nhập. Vui lòng thử lại.',
        statusCode: null,
        code: 'LOI_CLIENT',
      );
    }
    final decoded = _decode(response);
    if (decoded['_phanHoiKhongHopLe'] == true) {
      throw const ApiException(
        'Máy chủ trả về dữ liệu không hợp lệ.',
        statusCode: null,
        code: 'PHAN_HOI_KHONG_HOP_LE',
      );
    }
    if (response.statusCode != 200) {
      throw ApiException(
        decoded['loi']?.toString() ?? 'Đăng nhập thất bại',
        statusCode: response.statusCode,
        code: decoded['maLoi']?.toString(),
      );
    }
    final user = (decoded['nguoiDung'] as Map<String, dynamic>?) ?? {};
    if (user['vaiTro'] != 'QUAN_LY') {
      throw const ApiException(
        'Tài khoản này không phải quản lý. Vui lòng dùng ứng dụng Client.',
        statusCode: 403,
        code: 'SAI_UNG_DUNG',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await TokenStorage().write(decoded['token']?.toString() ?? '');
    await prefs.setString('nguoiDung', jsonEncode(user));
    return user;
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await TokenStorage().clear();
    await prefs.remove('nguoiDung');
  }

  static Future<Map<String, dynamic>> restoreSession() async {
    if (!await hasToken()) throw const ApiException('Chưa đăng nhập');
    final user = await currentUser();
    final data = await request('GET', '/api/auth/toi');
    final current = data as Map<String, dynamic>;
    if (current['vai_tro'] != 'QUAN_LY') {
      await logout();
      throw const ApiException(
        'Tài khoản không còn quyền quản lý',
        statusCode: 403,
      );
    }
    final refreshed = {
      'id': current['id'],
      'email': current['email'],
      'hoTen': current['ho_ten'],
      'sdt': current['sdt'],
      'vaiTro': current['vai_tro'],
    };
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('nguoiDung', jsonEncode(refreshed));
    return user ?? refreshed;
  }

  static Map<String, dynamic> _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return {};
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      return decoded is Map<String, dynamic>
          ? decoded
          : {'_phanHoiKhongHopLe': true};
    } catch (_) {
      return {'_phanHoiKhongHopLe': true};
    }
  }

  static dynamic _payload(http.Response response) {
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw const ApiException(
        'Máy chủ trả về dữ liệu không hợp lệ.',
        statusCode: null,
        code: 'PHAN_HOI_KHONG_HOP_LE',
      );
    }
  }

  static Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    late http.Response response;
    final headers = await _headers();
    try {
      switch (method) {
        case 'POST':
          response = await http
              .post(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(_timeout);
          break;
        case 'PUT':
          response = await http
              .put(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(_timeout);
          break;
        case 'PATCH':
          response = await http
              .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(_timeout);
          break;
        case 'DELETE':
          response = await http.delete(uri, headers: headers).timeout(_timeout);
          break;
        default:
          response = await http.get(uri, headers: headers).timeout(_timeout);
      }
    } on TimeoutException {
      throw const ApiException(
        'Máy chủ phản hồi quá lâu. Vui lòng thử lại.',
        statusCode: null,
        code: 'HET_THOI_GIAN',
      );
    } on SocketException {
      throw const ApiException(
        'Không thể kết nối máy chủ.',
        statusCode: null,
        code: 'KHONG_KET_NOI',
      );
    } on http.ClientException {
      throw const ApiException(
        'Không thể kết nối máy chủ.',
        statusCode: null,
        code: 'KHONG_KET_NOI',
      );
    } catch (_) {
      throw const ApiException(
        'Không thể gửi yêu cầu đến máy chủ.',
        statusCode: null,
        code: 'LOI_CLIENT',
      );
    }
    if (response.statusCode == 401) {
      await logout();
      onSessionExpired?.call();
      throw const ApiException(
        'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        statusCode: 401,
        code: 'PHIEN_HET_HAN',
      );
    }
    if (response.statusCode >= 400) {
      final decoded = _decode(response);
      if (decoded['_phanHoiKhongHopLe'] == true) {
        throw ApiException(
          'Máy chủ trả về phản hồi không hợp lệ (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
          code: 'PHAN_HOI_KHONG_HOP_LE',
        );
      }
      throw ApiException(
        decoded['loi']?.toString() ??
            decoded['canhBao']?.toString() ??
            'Yêu cầu thất bại (${response.statusCode})',
        statusCode: response.statusCode,
        code: decoded['maLoi']?.toString(),
      );
    }
    return _payload(response);
  }

  static Future<List<dynamic>> list(String path) async {
    final data = await request('GET', path);
    if (data is List) return data;
    throw const ApiException(
      'Máy chủ trả về danh sách không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> dashboard([String? ngay]) async {
    final query = ngay == null ? '' : '?ngay=$ngay';
    final data = await request('GET', '/api/quan-ly/thong-ke$query');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về dữ liệu thống kê không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<List<dynamic>> tripsToday() =>
      list('/api/van-hanh/chuyen-hom-nay');

  static Future<List<dynamic>> monitor() => list('/api/quan-ly/giam-sat');

  static Future<List<dynamic>> staffNotifications() =>
      list('/api/quan-ly/thong-bao-nhan-vien');

  static Future<List<dynamic>> leaveRequests({String? status}) => list(
    '/api/quan-ly/nghi-phep${status == null ? '' : '?trangThai=$status'}',
  );

  static Future<void> decideLeave(int id, String status) => request(
    'PATCH',
    '/api/quan-ly/nghi-phep/$id/duyet',
    body: {'trangThai': status},
  );

  static Future<List<dynamic>> studentAbsences({String? ngay}) =>
      list('/api/quan-ly/bao-nghi${ngay == null ? '' : '?ngay=$ngay'}');

  static Future<void> decideAbsence(int id, bool approved) => request(
    'PATCH',
    '/api/quan-ly/bao-nghi/$id/duyet',
    body: {'daChapNhan': approved},
  );
}
