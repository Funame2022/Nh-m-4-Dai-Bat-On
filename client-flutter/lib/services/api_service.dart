import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'session_policy.dart';
import 'session_store.dart';
import 'token_storage.dart';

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
      };
    }

    final vaiTro = decoded['nguoiDung']?['vaiTro']?.toString();
    if (vaiTro == 'QUAN_LY') {
      return {
        'ok': false,
        'maLoi': 'SAI_UNG_DUNG',
        'loi': 'Tài khoản quản lý vui lòng dùng ứng dụng BusCare Admin.',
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
        await SessionStore().saveRemembered(
          email: email.trim(),
          password: SessionPolicy.isStaff(role) ? matKhau : '',
          role: role,
        );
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
  }) => _goiApi(
    'POST',
    '/api/van-hanh/chuyen/$tripId/vi-tri',
    body: {
      'viDo': viDo,
      'kinhDo': kinhDo,
      'doChinhXac': doChinhXac,
      'thoiDiemDo': thoiDiemDo?.toUtc().toIso8601String(),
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

  static Future<String?> updateProfileName(String hoTen) async {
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
      return e.message;
    }
  }

  static Future<String?> changePassword(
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
      return e.message;
    }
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
      'nenTang': 'ANDROID',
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

  // ─── 9. Ghi chú một chiều tới bảo mẫu (ưu tiên API server, fallback cục bộ) ─
  static Future<List<Map<String, String>>> getNotesForChild(
    int hocSinhId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('notes_hs_$hocSinhId');
    final localNotes = (raw == null || raw.isEmpty)
        ? <Map<String, String>>[]
        : (jsonDecode(raw) as List)
              .map((e) => Map<String, String>.from(e as Map))
              .toList();

    try {
      final res = await http
          .get(
            Uri.parse('$baseUrl/api/phu-huynh/ghi-chu?hocSinhId=$hocSinhId'),
            headers: await _headers(),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final List serverList = jsonDecode(utf8.decode(res.bodyBytes)) as List;
        return serverList.map((e) {
          final m = e as Map<String, dynamic>;
          return {
            'noiDung':
                m['noi_dung']?.toString() ?? m['noiDung']?.toString() ?? '',
            'nguoiNhan': m['nguoi_nhan']?.toString() ?? 'Bảo mẫu',
            'thoiGian': m['tao_luc']?.toString() ?? '',
            'synced': 'true',
          };
        }).toList();
      }
    } catch (_) {}

    return localNotes;
  }

  static Future<bool> addNoteForChild(
    int hocSinhId,
    String noiDung,
    String nguoiNhan,
  ) async {
    bool synced = false;
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/api/phu-huynh/ghi-chu'),
            headers: await _headers(),
            body: jsonEncode({
              'hocSinhId': hocSinhId,
              'noiDung': noiDung,
              'nguoiNhan': nguoiNhan,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200 || res.statusCode == 201) {
        synced = true;
      }
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('notes_hs_$hocSinhId');
    final notes = (raw == null || raw.isEmpty)
        ? <Map<String, String>>[]
        : (jsonDecode(raw) as List)
              .map((e) => Map<String, String>.from(e as Map))
              .toList();

    notes.insert(0, {
      'noiDung': noiDung,
      'nguoiNhan': nguoiNhan,
      'thoiGian': DateTime.now().toIso8601String(),
      'synced': synced ? 'true' : 'false',
    });
    await prefs.setString('notes_hs_$hocSinhId', jsonEncode(notes));
    return synced;
  }

  static Future<void> deleteNoteForChild(int hocSinhId, int index) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('notes_hs_$hocSinhId');
    if (raw == null || raw.isEmpty) return;
    final notes = (jsonDecode(raw) as List)
        .map((e) => Map<String, String>.from(e as Map))
        .toList();
    if (index >= 0 && index < notes.length) {
      notes.removeAt(index);
      await prefs.setString('notes_hs_$hocSinhId', jsonEncode(notes));
    }
  }
}
