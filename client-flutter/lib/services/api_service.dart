import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'session_store.dart';
import 'token_storage.dart';

String notificationPlatformName(TargetPlatform platform) {
  return switch (platform) {
    TargetPlatform.android => 'ANDROID',
    TargetPlatform.iOS => 'IOS',
    _ => throw UnsupportedError(
      'Thông báo đẩy chưa hỗ trợ nền tảng $platform.',
    ),
  };
}

class SessionExpiredException implements Exception {
  final String message;
  const SessionExpiredException([
    this.message = 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
  ]);
  @override
  String toString() => message;
}

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;

  const ApiException(this.message, {this.statusCode, this.code});

  @override
  String toString() => message;
}

class ApiService {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://buscare-goong-replica.onrender.com',
  );
  static const String logTag = 'BusCare_Nhom09';
  static const Duration _timeout = Duration(seconds: 90);
  static const Duration _loginTimeout = Duration(seconds: 90);
  static void Function()? onSessionExpired;

  // ─── Headers tự động gắn Token ────────────────────────────────────────────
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

  // ─── Theme Mode (đồng bộ với admin-flutter) ───────────────────────────────
  static Future<String?> readThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('theme_mode');
  }

  static Future<void> saveThemeMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', mode);
  }

  // ─── Ảnh đại diện phụ huynh (lưu base64 cục bộ) ────────────────────────────
  static Future<String?> getParentAvatarBase64() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('parent_avatar_b64');
  }

  static Future<void> saveParentAvatarBase64(String b64) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('parent_avatar_b64', b64);
  }

  static Future<void> clearParentAvatar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('parent_avatar_b64');
  }

  // ─── 1. Đăng nhập ─────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> login(
    String email,
    String matKhau,
  ) async {
    late http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$baseUrl/api/auth/dang-nhap'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email,
              'matKhau': matKhau,
              'ungDung': 'CLIENT',
              'nenTang': kIsWeb
                  ? 'web'
                  : switch (defaultTargetPlatform) {
                      TargetPlatform.android => 'android',
                      TargetPlatform.iOS => 'ios',
                      TargetPlatform.windows => 'windows',
                      TargetPlatform.macOS => 'macos',
                      TargetPlatform.linux => 'linux',
                      TargetPlatform.fuchsia => null,
                    },
            }),
          )
          .timeout(_loginTimeout);
    } on TimeoutException {
      return {
        'ok': false,
        'maLoi': 'HET_THOI_GIAN',
        'loi': 'Máy chủ phản hồi quá lâu. Vui lòng thử lại.',
      };
    } on SocketException {
      return {
        'ok': false,
        'maLoi': 'KHONG_KET_NOI',
        'loi': 'Không thể kết nối máy chủ. Vui lòng kiểm tra kết nối.',
      };
    } on http.ClientException {
      return {
        'ok': false,
        'maLoi': 'KHONG_KET_NOI',
        'loi': 'Không thể kết nối máy chủ. Vui lòng kiểm tra kết nối.',
      };
    } catch (_) {
      return {
        'ok': false,
        'maLoi': 'LOI_CLIENT',
        'loi': 'Không thể gửi yêu cầu đăng nhập. Vui lòng thử lại.',
      };
    }

    final decoded = _decode(response);
    if (decoded['_phanHoiKhongHopLe'] == true) {
      return {
        'ok': false,
        'maLoi': 'PHAN_HOI_KHONG_HOP_LE',
        'loi': 'Máy chủ trả về dữ liệu không hợp lệ.',
        'httpStatus': response.statusCode,
      };
    }
    if (response.statusCode != 200) {
      return {
        'ok': false,
        'maLoi': decoded['maLoi']?.toString() ?? 'DANG_NHAP_THAT_BAI',
        'loi':
            decoded['loi']?.toString() ??
            decoded['canhBao']?.toString() ??
            'Đăng nhập thất bại. Vui lòng thử lại.',
        'httpStatus': response.statusCode,
      };
    }

    final vaiTro = decoded['nguoiDung']?['vaiTro']?.toString();
    if (vaiTro == 'QUAN_LY') {
      return {
        'ok': false,
        'maLoi': 'SAI_UNG_DUNG',
        'loi': 'Tài khoản quản lý vui lòng dùng ứng dụng BusCare Admin.',
        'httpStatus': 403,
      };
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await TokenStorage().write(decoded['token']?.toString() ?? '');
      await prefs.setString(
        'nguoiDung',
        jsonEncode(decoded['nguoiDung'] ?? {}),
      );
      try {
        final role = vaiTro ?? '';
        await SessionStore().saveRemembered(email: email.trim(), role: role);
        await SessionStore().markActive();
      } catch (_) {
        // Authentication succeeded; remembered-session metadata is optional.
      }
    } catch (_) {
      return {
        'ok': false,
        'maLoi': 'LOI_LUU_PHIEU',
        'loi': 'Đăng nhập thành công nhưng không thể lưu phiên trên thiết bị.',
      };
    }
    return {'ok': true, 'data': decoded};
  }

  static Future<String?> getVaiTro() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('nguoiDung');
    if (raw == null || raw.isEmpty) return null;
    return (jsonDecode(raw) as Map<String, dynamic>)['vaiTro']?.toString();
  }

  static Map<String, dynamic> _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return {};
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      return decoded is Map<String, dynamic>
          ? decoded
          : {'_phanHoiKhongHopLe': true};
    } on FormatException {
      return {'_phanHoiKhongHopLe': true};
    }
  }

  static ApiException _apiError(http.Response response) {
    final decoded = _decode(response);
    if (decoded['_phanHoiKhongHopLe'] == true) {
      return ApiException(
        'Máy chủ trả về thông báo lỗi không hợp lệ.',
        statusCode: response.statusCode,
        code: 'PHAN_HOI_KHONG_HOP_LE',
      );
    }
    return ApiException(
      decoded['loi']?.toString() ??
          decoded['canhBao']?.toString() ??
          'Yêu cầu thất bại (${response.statusCode}).',
      statusCode: response.statusCode,
      code: decoded['maLoi']?.toString(),
    );
  }

  static Never _throwTransportError(Object error) {
    if (error is TimeoutException) {
      throw const ApiException(
        'Máy chủ phản hồi quá lâu. Vui lòng thử lại.',
        code: 'HET_THOI_GIAN',
      );
    }
    if (error is SocketException || error is http.ClientException) {
      throw const ApiException(
        'Không thể kết nối máy chủ. Vui lòng kiểm tra kết nối.',
        code: 'KHONG_KET_NOI',
      );
    }
    throw const ApiException(
      'Không thể gửi yêu cầu đến máy chủ.',
      code: 'LOI_CLIENT',
    );
  }

  static Future<dynamic> _goiApi(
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
        case 'PATCH':
          response = await http
              .patch(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(_timeout);
          break;
        case 'PUT':
          response = await http
              .put(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(_timeout);
          break;
        case 'DELETE':
          response = await http
              .delete(uri, headers: headers, body: jsonEncode(body ?? {}))
              .timeout(_timeout);
          break;
        default:
          response = await http.get(uri, headers: headers).timeout(_timeout);
      }
    } catch (e) {
      _throwTransportError(e);
    }
    if (response.statusCode == 401) {
      onSessionExpired?.call();
      throw const SessionExpiredException();
    }
    if (response.statusCode >= 400) {
      throw _apiError(response);
    }
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ApiException(
        'Máy chủ trả về dữ liệu không hợp lệ.',
        code: 'PHAN_HOI_KHONG_HOP_LE',
      );
    }
  }

  static Future<List<dynamic>> getTodayTrips() async {
    final data = await _goiApi('GET', '/api/van-hanh/chuyen-hom-nay');
    if (data is List) return data;
    throw const ApiException(
      'Máy chủ trả về danh sách chuyến không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getTripDetail(int id) async {
    final data = await _goiApi('GET', '/api/van-hanh/chuyen/$id');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về chi tiết chuyến không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getTripRoute(
    int id, {
    required double viDo,
    required double kinhDo,
  }) async {
    final query = Uri(
      queryParameters: {'viDo': viDo.toString(), 'kinhDo': kinhDo.toString()},
    ).query;
    final data = await _goiApi(
      'GET',
      '/api/van-hanh/chuyen/$id/duong-di?$query',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về đường đi không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getTripNavigation(
    int id, {
    required double viDo,
    required double kinhDo,
    double? doChinhXac,
  }) async {
    final query = Uri(
      queryParameters: {
        'viDo': viDo.toString(),
        'kinhDo': kinhDo.toString(),
        if (doChinhXac != null) 'doChinhXac': doChinhXac.toString(),
      },
    ).query;
    final data = await _goiApi(
      'GET',
      '/api/van-hanh/chuyen/$id/dan-duong?$query',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về dữ liệu dẫn đường không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> requestDetour(
    int id, {
    required String lyDo,
    required double viDo,
    required double kinhDo,
    double? doChinhXac,
    String? ghiChu,
  }) async {
    final data = await _goiApi(
      'POST',
      '/api/van-hanh/chuyen/$id/yeu-cau-lech-tuyen',
      body: {
        'lyDo': lyDo,
        'viDo': viDo,
        'kinhDo': kinhDo,
        'doChinhXac': ?doChinhXac,
        if (ghiChu != null && ghiChu.trim().isNotEmpty) 'ghiChu': ghiChu.trim(),
      },
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về yêu cầu lệch tuyến không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<void> sendHeartbeat(
    int id, {
    String? appState,
    String? locationPermission,
    bool? locationService,
    bool? isMocked,
    int? clientSeq,
    double? pin,
  }) => _goiApi(
    'POST',
    '/api/van-hanh/chuyen/$id/heartbeat',
    body: {
      'clientSeq': ?clientSeq,
      'appState': ?appState,
      'locationPermission': ?locationPermission,
      'locationService': ?locationService,
      'isMocked': ?isMocked,
      'pin': ?pin,
    },
  );

  static Future<void> startTrip(int id) =>
      _goiApi('POST', '/api/van-hanh/chuyen/$id/bat-dau');

  static Future<void> finishTrip(int id) =>
      _goiApi('POST', '/api/van-hanh/chuyen/$id/ket-thuc');

  static Future<void> submitAttendance(
    int tripId, {
    required int hocSinhId,
    required int diemDungId,
    required String suKien,
  }) => _goiApi(
    'POST',
    '/api/van-hanh/chuyen/$tripId/diem-danh',
    body: {'hocSinhId': hocSinhId, 'diemDungId': diemDungId, 'suKien': suKien},
  );

  static Future<void> sendGps(
    int tripId, {
    required double viDo,
    required double kinhDo,
    double? doChinhXac,
    DateTime? thoiDiemDo,
    double? tocDo,
    double? huong,
    int? clientSeq,
    bool? isMocked,
  }) => _goiApi(
    'POST',
    '/api/van-hanh/chuyen/$tripId/vi-tri',
    body: {
      'viDo': viDo,
      'kinhDo': kinhDo,
      'doChinhXac': doChinhXac,
      'thoiDiemDo': thoiDiemDo?.toUtc().toIso8601String(),
      if (tocDo != null && tocDo.isFinite && tocDo >= 0) 'tocDo': tocDo,
      if (huong != null && huong.isFinite && huong >= 0) 'huong': huong,
      'clientSeq': ?clientSeq,
      'isMocked': ?isMocked,
    },
  );

  static Future<List<dynamic>> getMyLeaveRequests() async {
    final data = await _goiApi('GET', '/api/van-hanh/nghi-phep/cua-toi');
    if (data is List) return data;
    throw const ApiException(
      'Máy chủ trả về danh sách đơn nghỉ không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> submitLeave({
    required String tuNgay,
    required String denNgay,
    String? lyDo,
  }) async {
    final data = await _goiApi(
      'POST',
      '/api/van-hanh/nghi-phep',
      body: {'tuNgay': tuNgay, 'denNgay': denNgay, 'lyDo': lyDo},
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về đơn nghỉ không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<List<dynamic>> getStaffNotifications() async {
    final data = await _goiApi('GET', '/api/van-hanh/thong-bao-nhan-vien');
    if (data is List) return data;
    throw const ApiException(
      'Máy chủ trả về thông báo không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<void> markStaffNotificationRead(int id) =>
      _goiApi('PATCH', '/api/van-hanh/thong-bao-nhan-vien/$id/doc');

  // ─── 2. Đăng xuất ─────────────────────────────────────────────────────────
  static Future<void> logout({bool keepRemembered = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await TokenStorage().clear();
    await prefs.remove('nguoiDung');
    if (keepRemembered) {
      return;
    }
    await SessionStore().clearPassword();
    await SessionStore().clearLastActive();
  }

  // ─── 3. Thông tin tài khoản ───────────────────────────────────────────────
  static Future<Map<String, dynamic>?> getNguoiDungHienTai() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('nguoiDung');
    if (raw == null || raw.isEmpty) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  static Future<Map<String, dynamic>?> fetchProfile() async {
    final data = await _goiApi('GET', '/api/auth/toi');
    if (data is! Map<String, dynamic>) {
      throw const ApiException(
        'Máy chủ trả về hồ sơ không hợp lệ.',
        code: 'PHAN_HOI_KHONG_HOP_LE',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'nguoiDung',
      jsonEncode({
        'id': data['id'],
        'email': data['email'],
        'hoTen': data['ho_ten'],
        'sdt': data['sdt'],
        'vaiTro': data['vai_tro'],
      }),
    );
    return data;
  }

  static Future<ApiException?> updateProfileName(String hoTen) async {
    try {
      final decoded = await _goiApi(
        'PATCH',
        '/api/auth/toi',
        body: {'hoTen': hoTen},
      );
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException(
          'Máy chủ trả về hồ sơ không hợp lệ.',
          code: 'PHAN_HOI_KHONG_HOP_LE',
        );
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'nguoiDung',
        jsonEncode({
          'id': decoded['id'],
          'email': decoded['email'],
          'hoTen': decoded['ho_ten'],
          'sdt': decoded['sdt'],
          'vaiTro': decoded['vai_tro'],
        }),
      );
      return null;
    } on SessionExpiredException {
      rethrow;
    } on ApiException catch (e) {
      return e;
    }
  }

  static Future<ApiException?> changePassword(
    String matKhauHienTai,
    String matKhauMoi,
  ) async {
    try {
      await _goiApi(
        'PATCH',
        '/api/auth/mat-khau',
        body: {'matKhauHienTai': matKhauHienTai, 'matKhauMoi': matKhauMoi},
      );
      return null;
    } on SessionExpiredException {
      rethrow;
    } on ApiException catch (e) {
      return e;
    }
  }

  static Future<Map<String, dynamic>> getLoginSessions({int page = 1}) async {
    final decoded = await _goiApi(
      'GET',
      '/api/auth/phien-dang-nhap?page=$page&limit=20',
    );
    if (decoded is Map<String, dynamic>) return decoded;
    throw const ApiException(
      'Máy chủ trả về lịch sử đăng nhập không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getLoginHistory({
    int page = 1,
    String? status,
  }) async {
    final query = <String>[
      'page=$page',
      'limit=20',
      if (status != null) 'status=${Uri.encodeQueryComponent(status)}',
    ].join('&');
    final decoded = await _goiApi('GET', '/api/auth/lich-su-dang-nhap?$query');
    if (decoded is Map<String, dynamic>) return decoded;
    throw const ApiException(
      'Máy chủ trả về lịch sử đăng nhập không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getSecurityAlerts() async {
    final decoded = await _goiApi('GET', '/api/auth/canh-bao-bao-mat');
    if (decoded is Map<String, dynamic>) return decoded;
    throw const ApiException(
      'Máy chủ trả về cảnh báo bảo mật không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<void> revokeLoginSession(String sessionId) async {
    await _goiApi('DELETE', '/api/auth/phien-dang-nhap/$sessionId');
  }

  static Future<void> acknowledgeSecurityAlert(
    int alertId, {
    required bool reported,
  }) async {
    final action = reported ? 'bao-cao' : 'xac-nhan';
    await _goiApi('POST', '/api/auth/canh-bao-bao-mat/$alertId/$action');
  }

  static Future<void> revokeAllLoginSessions() async {
    await _goiApi('POST', '/api/auth/dang-xuat-khac');
  }

  // ─── 4. Lấy danh sách con của phụ huynh ───────────────────────────────────
  static Future<List<dynamic>> getChildren() async {
    final data = await _goiApi('GET', '/api/phu-huynh/con-cua-toi');
    if (data is List) return data;
    throw const ApiException(
      'Máy chủ trả về danh sách con không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<String> getStudentQrToken(int hocSinhId) async {
    final data = await _goiApi('GET', '/api/phu-huynh/con/$hocSinhId/ma-qr');
    if (data is Map && data['token'] is String) {
      return data['token'] as String;
    }
    throw const ApiException(
      'Máy chủ trả về mã QR điểm danh không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<void> revokeStudentQrToken(int hocSinhId) async {
    await _goiApi('DELETE', '/api/phu-huynh/con/$hocSinhId/ma-qr');
  }

  static Future<Map<String, dynamic>> createHandoffCode(int hocSinhId) async {
    final data = await _goiApi(
      'POST',
      '/api/phu-huynh/con/$hocSinhId/ma-ban-giao',
      body: const {},
    );
    if (data is Map<String, dynamic> &&
        data['maXacNhan'] is String &&
        data['chuyenDiId'] != null) {
      return data;
    }
    throw const ApiException(
      'Máy chủ trả về mã bàn giao không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  // ─── 5. Theo dõi chuyến đi hôm nay của con ────────────────────────────────
  static Future<List<dynamic>> getTracking(int hocSinhId) async {
    final data = await _goiApi('GET', '/api/phu-huynh/con/$hocSinhId/theo-doi');
    if (data is List) return data;
    throw const ApiException(
      'Máy chủ trả về dữ liệu theo dõi không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getTimetable(
    int hocSinhId, {
    bool lamMoi = false,
  }) async {
    final query = lamMoi ? '?lamMoi=1' : '';
    final data = await _goiApi(
      'GET',
      '/api/phu-huynh/con/$hocSinhId/thoi-gian-bieu$query',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về thời gian biểu không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  // ─── 6. Gửi đơn báo nghỉ ──────────────────────────────────────────────────
  static Future<bool> postBaoNghi(
    int hocSinhId,
    String ngay,
    String lyDo,
  ) async {
    await _goiApi(
      'POST',
      '/api/phu-huynh/bao-nghi',
      body: {'hocSinhId': hocSinhId, 'ngay': ngay, 'lyDo': lyDo},
    );
    return true;
  }

  // ─── 7. Thông báo ─────────────────────────────────────────────────────────
  static Future<Map<String, dynamic>> getThongBao({int limit = 50}) async {
    final data = await _goiApi('GET', '/api/phu-huynh/thong-bao?limit=$limit');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về danh sách thông báo không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getThongBaoById(int id) async {
    final data = await _goiApi('GET', '/api/phu-huynh/thong-bao/$id');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về thông báo không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<void> docThongBao(int thongBaoId) =>
      _goiApi('PATCH', '/api/phu-huynh/thong-bao/$thongBaoId/doc');

  static Future<void> xoaThongBao(int thongBaoId) =>
      _goiApi('DELETE', '/api/phu-huynh/thong-bao/$thongBaoId');

  static Future<void> khoiPhucThongBao(int thongBaoId) =>
      _goiApi('PATCH', '/api/phu-huynh/thong-bao/$thongBaoId/khoi-phuc');

  static Future<void> registerNotificationDevice(String fid) => _goiApi(
    'POST',
    '/api/thong-bao/thiet-bi',
    body: {
      'fid': fid,
      'ungDung': 'CLIENT',
      'nenTang': notificationPlatformName(defaultTargetPlatform),
      'loaiDinhDanh': 'FID',
    },
  );

  static Future<void> removeNotificationDevice(String fid) => _goiApi(
    'DELETE',
    '/api/thong-bao/thiet-bi',
    body: {'fid': fid, 'ungDung': 'CLIENT'},
  );

  // ─── 8. Cài đặt thông báo ─────────────────────────────────────────────────
  static Future<Map<String, bool>> getNotificationSettings() async {
    final decoded = await _goiApi('GET', '/api/thong-bao/cai-dat');
    if (decoded is Map<String, dynamic>) {
      final prefs = decoded['preferences'] as Map<String, dynamic>? ?? {};
      return prefs.map((k, v) => MapEntry(k, v == true));
    }
    throw const ApiException(
      'Máy chủ trả về cài đặt thông báo không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, bool>> updateNotificationSettings(
    Map<String, bool> preferences,
  ) async {
    final decoded = await _goiApi(
      'PUT',
      '/api/thong-bao/cai-dat',
      body: {'preferences': preferences},
    );
    if (decoded is Map<String, dynamic>) {
      final prefs = decoded['preferences'] as Map<String, dynamic>? ?? {};
      return prefs.map((k, v) => MapEntry(k, v == true));
    }
    throw const ApiException(
      'Máy chủ trả về cài đặt thông báo không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  // ─── 9. Ghi chú một chiều tới bảo mẫu ──────────────────────────────────────
  static String _notesStorageKey(int hocSinhId) => 'notes_hs_$hocSinhId';

  static Future<List<Map<String, String>>> _readLocalNotes(
    int hocSinhId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notesStorageKey(hocSinhId));
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .map((item) => Map<String, String>.from(item as Map))
        .toList();
  }

  static Future<void> _saveLocalNotes(
    int hocSinhId,
    List<Map<String, String>> notes,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_notesStorageKey(hocSinhId), jsonEncode(notes));
  }

  static String _newNoteRequestId() {
    final random = Random.secure();
    return List.generate(
      4,
      (_) => random.nextInt(0x100000000).toRadixString(16).padLeft(8, '0'),
    ).join();
  }

  static bool _canRetryNote(ApiException error) =>
      error.statusCode == null ||
      error.statusCode! >= 500 ||
      error.statusCode == 408 ||
      error.statusCode == 409 ||
      error.statusCode == 429 ||
      error.statusCode == 404;

  static Future<bool> _syncNote(int hocSinhId, Map<String, String> note) async {
    note.putIfAbsent('maYeuCau', _newNoteRequestId);
    try {
      final response = await _goiApi(
        'POST',
        '/api/phu-huynh/ghi-chu',
        body: {
          'hocSinhId': hocSinhId,
          'noiDung': note['noiDung'],
          'maYeuCau': note['maYeuCau'],
        },
      );
      if (response is! Map<String, dynamic> || response['id'] == null) {
        throw const ApiException(
          'Máy chủ trả về ghi chú không hợp lệ.',
          code: 'PHAN_HOI_KHONG_HOP_LE',
        );
      }
      note['serverId'] = response['id'].toString();
      note['synced'] = 'true';
      note['syncError'] = '';
      note['nguoiNhan'] =
          response['nguoi_nhan']?.toString() ??
          response['ten_tuyen']?.toString() ??
          note['nguoiNhan'] ??
          'Bảo mẫu';
      note['thoiGian'] =
          response['tao_luc']?.toString() ?? note['thoiGian'] ?? '';
      return true;
    } on ApiException catch (error) {
      if (!_canRetryNote(error)) rethrow;
      note['synced'] = 'false';
      note['syncError'] = error.message;
      return false;
    }
  }

  static Future<List<Map<String, String>>> _retryPendingNotes(
    int hocSinhId,
  ) async {
    final notes = await _readLocalNotes(hocSinhId);
    var changed = false;
    for (final note in notes) {
      if (note['synced'] == 'true') continue;
      final synced = await _syncNote(hocSinhId, note);
      changed = true;
      if (!synced) break;
    }
    if (changed) await _saveLocalNotes(hocSinhId, notes);
    return notes;
  }

  static Future<List<Map<String, String>>> getNotesForChild(
    int hocSinhId,
  ) async {
    var localNotes = await _readLocalNotes(hocSinhId);
    try {
      final data = await _goiApi(
        'GET',
        '/api/phu-huynh/ghi-chu?hocSinhId=$hocSinhId',
      );
      if (data is! List) {
        throw const ApiException(
          'Máy chủ trả về danh sách ghi chú không hợp lệ.',
          code: 'PHAN_HOI_KHONG_HOP_LE',
        );
      }
      var serverNotes = data.whereType<Map>().map((item) {
        final note = Map<String, dynamic>.from(item);
        return <String, String>{
          'serverId': note['id']?.toString() ?? '',
          'maYeuCau': note['ma_yeu_cau']?.toString() ?? '',
          'noiDung': note['noi_dung']?.toString() ?? '',
          'nguoiNhan': note['nguoi_nhan']?.toString() ?? 'Bảo mẫu',
          'thoiGian': note['tao_luc']?.toString() ?? '',
          'synced': 'true',
          'syncError': '',
        };
      }).toList();
      final pendingIds = localNotes
          .where((note) => note['synced'] != 'true')
          .map((note) => note['maYeuCau'])
          .whereType<String>()
          .toSet();
      if (pendingIds.isNotEmpty) {
        localNotes = await _retryPendingNotes(hocSinhId);
        final sentPending = localNotes.any(
          (note) =>
              pendingIds.contains(note['maYeuCau']) && note['synced'] == 'true',
        );
        if (sentPending) {
          final refreshed = await _goiApi(
            'GET',
            '/api/phu-huynh/ghi-chu?hocSinhId=$hocSinhId',
          );
          if (refreshed is List) {
            serverNotes = refreshed.whereType<Map>().map((item) {
              final note = Map<String, dynamic>.from(item);
              return <String, String>{
                'serverId': note['id']?.toString() ?? '',
                'maYeuCau': note['ma_yeu_cau']?.toString() ?? '',
                'noiDung': note['noi_dung']?.toString() ?? '',
                'nguoiNhan': note['nguoi_nhan']?.toString() ?? 'Bảo mẫu',
                'thoiGian': note['tao_luc']?.toString() ?? '',
                'synced': 'true',
                'syncError': '',
              };
            }).toList();
          }
        }
      }
      final serverRequestIds = serverNotes
          .map((note) => note['maYeuCau'])
          .toSet();
      final pendingNotes = localNotes
          .where(
            (note) =>
                note['synced'] != 'true' &&
                !serverRequestIds.contains(note['maYeuCau']),
          )
          .toList();
      final combined = [...serverNotes, ...pendingNotes];
      combined.sort((a, b) {
        final aDate = DateTime.tryParse(a['thoiGian'] ?? '');
        final bDate = DateTime.tryParse(b['thoiGian'] ?? '');
        if (aDate == null || bDate == null) return 0;
        return bDate.compareTo(aDate);
      });
      return combined;
    } on ApiException catch (error) {
      if (_canRetryNote(error)) return localNotes;
      rethrow;
    }
  }

  static Future<bool> addNoteForChild(
    int hocSinhId,
    String noiDung,
    String nguoiNhan,
  ) async {
    final notes = await _readLocalNotes(hocSinhId);
    final note = <String, String>{
      'noiDung': noiDung,
      'nguoiNhan': nguoiNhan,
      'thoiGian': DateTime.now().toIso8601String(),
      'synced': 'false',
      'syncError': '',
      'maYeuCau': _newNoteRequestId(),
    };
    notes.insert(0, note);
    await _saveLocalNotes(hocSinhId, notes);
    try {
      final synced = await _syncNote(hocSinhId, note);
      await _saveLocalNotes(hocSinhId, notes);
      return synced;
    } on ApiException {
      notes.removeWhere((item) => item['maYeuCau'] == note['maYeuCau']);
      await _saveLocalNotes(hocSinhId, notes);
      rethrow;
    }
  }

  static Future<void> deleteNoteForChild(
    int hocSinhId,
    Map<String, String> note,
  ) async {
    final serverId = int.tryParse(note['serverId'] ?? '');
    if (serverId != null) {
      try {
        await _goiApi('DELETE', '/api/phu-huynh/ghi-chu/$serverId');
      } on ApiException catch (error) {
        if (error.statusCode != 404) rethrow;
      }
    }
    final notes = await _readLocalNotes(hocSinhId);
    notes.removeWhere((item) => item['maYeuCau'] == note['maYeuCau']);
    await _saveLocalNotes(hocSinhId, notes);
  }
}
