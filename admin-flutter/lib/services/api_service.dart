import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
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
    defaultValue: 'https://buscare-goong-replica.onrender.com',
  );
  static const Duration _timeout = Duration(seconds: 30);
  static const Duration _loginTimeout = Duration(seconds: 90);
  static void Function()? onSessionExpired;
  static bool _sessionExpiredNotified = false;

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
    if (!const ['QUAN_LY', 'TAI_XE', 'BAO_MAU'].contains(user['vaiTro'])) {
      throw const ApiException(
        'Tài khoản này không thuộc nhóm được phép dùng ứng dụng Admin.',
        statusCode: 403,
        code: 'SAI_UNG_DUNG',
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await TokenStorage().write(decoded['token']?.toString() ?? '');
    await prefs.setString('nguoiDung', jsonEncode(user));
    _sessionExpiredNotified = false;
    return user;
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await TokenStorage().clear();
    await prefs.remove('nguoiDung');
  }

  static Future<Map<String, dynamic>> restoreSession() async {
    if (!await hasToken()) throw const ApiException('Chưa đăng nhập');
    final data = await request('GET', '/api/auth/toi');
    final current = data as Map<String, dynamic>;
    final role = current['vai_tro']?.toString();
    if (!const ['QUAN_LY', 'TAI_XE', 'BAO_MAU'].contains(role)) {
      await logout();
      throw const ApiException(
        'Tài khoản không còn quyền sử dụng ứng dụng Admin',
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
    return refreshed;
  }

  static Future<Map<String, dynamic>> getLoginSessions({int page = 1}) async {
    final data = await request(
      'GET',
      '/api/auth/phien-dang-nhap?page=$page&limit=20',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về lịch sử đăng nhập không hợp lệ.',
      statusCode: null,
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
    final data = await request('GET', '/api/auth/lich-su-dang-nhap?$query');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về lịch sử đăng nhập không hợp lệ.',
      statusCode: null,
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getSecurityAlerts() async {
    final data = await request('GET', '/api/auth/canh-bao-bao-mat');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về cảnh báo bảo mật không hợp lệ.',
      statusCode: null,
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<void> revokeLoginSession(String sessionId) =>
      request('DELETE', '/api/auth/phien-dang-nhap/$sessionId');

  static Future<void> acknowledgeSecurityAlert(
    int alertId, {
    required bool reported,
  }) {
    final action = reported ? 'bao-cao' : 'xac-nhan';
    return request('POST', '/api/auth/canh-bao-bao-mat/$alertId/$action');
  }

  static Future<void> revokeAllLoginSessions() =>
      request('POST', '/api/auth/dang-xuat-khac');

  static Future<Map<String, dynamic>> getDriverCredentialDocuments(
    int driverId,
  ) async {
    final data = await request(
      'GET',
      '/api/quan-ly/tai-xe/$driverId/ho-so-tai-lieu',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về dữ liệu hồ sơ tài liệu không hợp lệ.',
      statusCode: null,
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> requestDriverSupplement(
    int driverId,
    String message,
  ) async {
    final data = await request(
      'POST',
      '/api/quan-ly/tai-xe/$driverId/yeu-cau-bo-sung',
      body: {'noiDung': message},
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ không tạo được yêu cầu bổ sung.',
      code: 'YEU_CAU_BO_SUNG_THAT_BAI',
    );
  }

  static Future<Map<String, dynamic>> getCredentialViewUrl(
    int driverId,
    int documentId,
  ) async {
    final data = await request(
      'GET',
      '/api/quan-ly/tai-xe/$driverId/ho-so-tai-lieu/$documentId/view-url',
    );
    if (data is Map<String, dynamic>) {
      final rawUrl = data['signedUrl']?.toString();
      if (rawUrl == null || rawUrl.isEmpty) {
        throw const ApiException(
          'Máy chủ không trả về link xem tài liệu.',
          code: 'LINK_TAI_LIEU_KHONG_HOP_LE',
        );
      }
      final uri = Uri.tryParse(rawUrl);
      if (uri == null) {
        throw const ApiException(
          'Máy chủ trả về link xem tài liệu không hợp lệ.',
          code: 'LINK_TAI_LIEU_KHONG_HOP_LE',
        );
      }
      return {
        ...data,
        'signedUrl': uri.hasScheme
            ? uri.toString()
            : Uri.parse(baseUrl).resolveUri(uri).toString(),
      };
    }
    throw const ApiException(
      'Máy chủ không trả về link xem tài liệu.',
      statusCode: null,
      code: 'LINK_TAI_LIEU_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> requestDriverDocumentOcr({
    required int driverId,
    required int documentId,
  }) async {
    final data = await request(
      'POST',
      '/api/quan-ly/tai-xe/$driverId/ho-so-tai-lieu/$documentId/ocr',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ không tạo được yêu cầu OCR.',
      code: 'OCR_JOB_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getDriverOcrJob({
    required int driverId,
    required String jobId,
  }) async {
    final data = await request(
      'GET',
      '/api/quan-ly/tai-xe/$driverId/ho-so-tai-lieu/ocr-jobs/$jobId',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về trạng thái OCR không hợp lệ.',
      code: 'OCR_JOB_KHONG_HOP_LE',
    );
  }

  static Future<void> confirmDriverOcrFields({
    required int driverId,
    required String jobId,
    required List<String> fields,
  }) async {
    await request(
      'POST',
      '/api/quan-ly/tai-xe/$driverId/ocr-jobs/$jobId/xac-nhan',
      body: {'fields': fields},
    );
  }

  static Future<void> saveDriverManualFields({
    required int driverId,
    required Map<String, Map<String, String>> fields,
    int? sourceDocumentId,
  }) async {
    await request(
      'PUT',
      '/api/quan-ly/tai-xe/$driverId/ho-so-truong',
      body: {'fields': fields, 'documentId': ?sourceDocumentId},
    );
  }

  static Future<void> saveDriverDocumentManualFields({
    required int driverId,
    required int documentId,
    required Map<String, Map<String, String>> fields,
  }) async {
    await request(
      'POST',
      '/api/quan-ly/tai-xe/$driverId/ho-so-tai-lieu/$documentId/truong-manual',
      body: {'fields': fields},
    );
  }

  static Future<Map<String, dynamic>> submitDriverProfileForReview(
    int driverId,
  ) async {
    final data = await request(
      'POST',
      '/api/quan-ly/tai-xe/$driverId/gui-duyet-ho-so',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ không trả về trạng thái gửi duyệt hợp lệ.',
      code: 'HO_SO_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> reviewDriverProfile({
    required int driverId,
    required String decision,
    String? reason,
  }) async {
    final data = await request(
      'POST',
      '/api/quan-ly/tai-xe/$driverId/duyet-ho-so',
      body: {'quyetDinh': decision, 'lyDo': ?reason},
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ không trả về kết quả duyệt hợp lệ.',
      code: 'HO_SO_KHONG_HOP_LE',
    );
  }

  static Future<void> setDriverDocumentExpiryPolicy({
    required String policyCode,
    required int validDays,
    required String dateAnchor,
  }) async {
    await request(
      'PUT',
      '/api/quan-ly/tai-xe/ho-so-tai-lieu/cau-hinh-han',
      body: {
        'maCauHinh': policyCode,
        'soNgayHieuLuc': validDays,
        'mocNgay': dateAnchor,
        'xacNhan': true,
      },
    );
  }

  static Future<List<dynamic>> getDriverDocumentExpiryPolicies() async =>
      list('/api/quan-ly/tai-xe/cau-hinh-han');

  static Future<Map<String, dynamic>> uploadDriverCredential({
    required int driverId,
    required String documentType,
    required String fileName,
    required String contentType,
    required List<int> bytes,
    String? documentNumber,
    String? issuedDate,
    String? expiryDate,
    String? sampleDate,
    String? signedDate,
    int? tripId,
    bool confirmConfiguredExpiry = false,
  }) async {
    final extension = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';
    final uploadHeaders = await _headers();
    uploadHeaders
      ..['Content-Type'] = 'application/octet-stream'
      ..['x-document-type'] = documentType
      ..['x-content-type'] = contentType
      ..['x-extension'] = extension;
    if (tripId != null) uploadHeaders['x-trip-id'] = tripId.toString();
    final upload = await http
        .post(
          Uri.parse(
            '$baseUrl/api/quan-ly/tai-xe/$driverId/ho-so-tai-lieu/upload-object',
          ),
          headers: uploadHeaders,
          body: bytes,
        )
        .timeout(_timeout);
    if (upload.statusCode < 200 || upload.statusCode >= 300) {
      final payload = upload.bodyBytes.isEmpty
          ? null
          : jsonDecode(utf8.decode(upload.bodyBytes));
      final serverMessage = payload is Map
          ? payload['loi']?.toString() ?? payload['message']?.toString()
          : null;
      final serverCode = payload is Map ? payload['code']?.toString() : null;
      throw ApiException(
        serverMessage?.isNotEmpty == true
            ? serverMessage!
            : 'Không thể tải tài liệu lên kho riêng tư.',
        statusCode: upload.statusCode,
        code: serverCode ?? 'UPLOAD_TAI_LIEU_THAT_BAI',
      );
    }
    final uploadData =
        jsonDecode(utf8.decode(upload.bodyBytes)) as Map<String, dynamic>;
    final objectKey = uploadData['objectKey']?.toString();
    if (objectKey == null || objectKey.isEmpty) {
      throw const ApiException(
        'Máy chủ không xác nhận được tài liệu đã tải.',
        statusCode: null,
        code: 'LUU_TAI_LIEU_THAT_BAI',
      );
    }
    final confirm = await request(
      'POST',
      '/api/quan-ly/tai-xe/$driverId/ho-so-tai-lieu',
      body: {
        'loaiTaiLieu': documentType,
        'objectKey': objectKey,
        'tenGoc': fileName,
        'contentType': contentType,
        'kichThuoc': bytes.length,
        'soTaiLieu': documentNumber,
        'ngayCap': issuedDate,
        'hanSuDung': expiryDate,
        'ngayLayMau': sampleDate,
        'ngayKy': signedDate,
        'chuyenDiId': ?tripId,
        'xacNhanHanTheoCauHinh': confirmConfiguredExpiry,
      },
    );
    if (confirm is! Map<String, dynamic>) {
      throw const ApiException(
        'Tài liệu đã tải nhưng chưa xác nhận được với hồ sơ.',
        statusCode: null,
        code: 'LUU_TAI_LIEU_THAT_BAI',
      );
    }
    return confirm;
  }

  static Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    await request(
      'PATCH',
      '/api/auth/mat-khau',
      body: {'matKhauHienTai': currentPassword, 'matKhauMoi': newPassword},
    );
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
          response = await http
              .delete(
                uri,
                headers: headers,
                body: body == null ? null : jsonEncode(body),
              )
              .timeout(_timeout);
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
      final sessionExpiredHandler = onSessionExpired;
      if (!_sessionExpiredNotified && sessionExpiredHandler != null) {
        _sessionExpiredNotified = true;
        sessionExpiredHandler();
      }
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

  static Future<List<dynamic>> getTodayTrips() async {
    final data = await request('GET', '/api/van-hanh/chuyen-hom-nay');
    if (data is List) return data;
    throw const ApiException(
      'Máy chủ trả về danh sách chuyến không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> getTripDetail(int id) async {
    final data = await request('GET', '/api/van-hanh/chuyen/$id');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về chi tiết chuyến không hợp lệ.',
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
    final data = await request(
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
    final data = await request(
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
  }) => request(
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
      request('POST', '/api/van-hanh/chuyen/$id/bat-dau');

  static Future<void> reportCaregiverAbsence(
    int tripId, {
    required String lyDo,
  }) => request(
    'POST',
    '/api/van-hanh/chuyen/$tripId/bao-vang-bao-mau',
    body: {'lyDo': lyDo},
  );

  static Future<Map<String, dynamic>> saveVehicleInspection(
    int tripId, {
    required Map<String, bool> cacMuc,
    String? ghiChu,
  }) async {
    final data = await request(
      'POST',
      '/api/van-hanh/chuyen/$tripId/kiem-tra-xe',
      body: {'cacMuc': cacMuc, 'ghiChu': ?ghiChu},
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về checklist xe không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<void> approveVehicleInspectionException(
    int tripId, {
    required String lyDo,
  }) => request(
    'POST',
    '/api/van-hanh/chuyen/$tripId/ngoai-le-kiem-tra-xe',
    body: {'lyDo': lyDo},
  );

  static Future<Map<String, dynamic>> reportTripIncident(
    int tripId, {
    required String loai,
    required String mucDo,
    required String noiDung,
  }) async {
    final data = await request(
      'POST',
      '/api/van-hanh/chuyen/$tripId/bao-cao',
      body: {'loai': loai, 'mucDo': mucDo, 'noiDung': noiDung},
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về báo cáo vận hành không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<List<dynamic>> operationalIncidentReports({
    String trangThai = 'TAT_CA',
  }) => list('/api/quan-ly/bao-cao-van-hanh?trangThai=$trangThai');

  static Future<List<dynamic>> vehicleInspectionExceptions() =>
      list('/api/quan-ly/kiem-tra-xe/ngoai-le');

  static Future<void> updateOperationalIncidentReport(
    int reportId, {
    required String trangThai,
    String? ketQua,
  }) => request(
    'PATCH',
    '/api/quan-ly/bao-cao-van-hanh/$reportId',
    body: {'trangThai': trangThai, 'ketQua': ?ketQua},
  );

  static Future<void> confirmVehicleSweep(int id) =>
      request('POST', '/api/van-hanh/chuyen/$id/xac-nhan-quet-xe');

  static Future<void> confirmStudentHandoff(
    int tripId, {
    required int hocSinhId,
    required String maXacNhan,
  }) => request(
    'POST',
    '/api/van-hanh/chuyen/$tripId/ban-giao',
    body: {'hocSinhId': hocSinhId, 'maXacNhan': maXacNhan},
  );

  static Future<void> finishTrip(int id, {String? lyDoNgoaiLe}) => request(
    'POST',
    '/api/van-hanh/chuyen/$id/ket-thuc',
    body: {'lyDoNgoaiLe': ?lyDoNgoaiLe},
  );

  static Future<void> submitAttendance(
    int tripId, {
    required int hocSinhId,
    required int diemDungId,
    required String suKien,
  }) => request(
    'POST',
    '/api/van-hanh/chuyen/$tripId/diem-danh',
    body: {'hocSinhId': hocSinhId, 'diemDungId': diemDungId, 'suKien': suKien},
  );

  static Future<void> submitAttendanceQr(
    int tripId, {
    required String qrToken,
    required String suKien,
  }) => request(
    'POST',
    '/api/van-hanh/chuyen/$tripId/diem-danh',
    body: {'qrToken': qrToken, 'suKien': suKien},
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
  }) => request(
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

  static Future<List<dynamic>> getMyLeaveRequests() =>
      list('/api/van-hanh/nghi-phep/cua-toi');

  static Future<Map<String, dynamic>> submitLeave({
    required String tuNgay,
    required String denNgay,
    String? lyDo,
  }) async {
    final data = await request(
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

  static Future<List<dynamic>> getStaffNotifications() =>
      list('/api/van-hanh/thong-bao-nhan-vien');

  static Future<void> markStaffNotificationRead(int id) =>
      request('PATCH', '/api/van-hanh/thong-bao-nhan-vien/$id/doc');

  static Future<List<Map<String, dynamic>>> goiYDiaDiem(
    String query, {
    required String sessionToken,
    double? viDo,
    double? kinhDo,
  }) async {
    final params = Uri(
      queryParameters: {
        'q': query,
        'sessionToken': sessionToken,
        if (viDo != null) 'viDo': viDo.toString(),
        if (kinhDo != null) 'kinhDo': kinhDo.toString(),
      },
    ).query;
    final data = await request('GET', '/api/quan-ly/dia-diem/goi-y?$params');
    if (data is Map<String, dynamic> && data['goiY'] is List) {
      return (data['goiY'] as List<dynamic>)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    throw const ApiException(
      'Máy chủ trả về gợi ý địa điểm không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> layChiTietDiaDiem(String placeId) async {
    final data = await request(
      'GET',
      '/api/quan-ly/dia-diem/${Uri.encodeComponent(placeId)}',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về địa điểm không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> daoNguocToaDo(
    double viDo,
    double kinhDo,
  ) async {
    final params = Uri(
      queryParameters: {'viDo': viDo.toString(), 'kinhDo': kinhDo.toString()},
    ).query;
    final data = await request(
      'GET',
      '/api/quan-ly/dia-diem/dao-nguoc?$params',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về địa chỉ không hợp lệ.',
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

  static Future<List<dynamic>> tripsToday([String? ngay]) {
    final query = ngay == null ? '' : '?ngay=${Uri.encodeQueryComponent(ngay)}';
    return list('/api/van-hanh/chuyen-hom-nay$query');
  }

  static Future<List<dynamic>> tripStaffingHistory(int tripId) =>
      list('/api/quan-ly/chuyen-di/$tripId/yeu-cau-nhan-su');

  static Future<void> resolveTripStaffing(
    int tripId, {
    required String mode,
    required String lyDo,
    int? baoMauId,
  }) => request(
    'POST',
    '/api/quan-ly/chuyen-di/$tripId/xu-ly-nhan-su',
    body: {'mode': mode, 'lyDo': lyDo, 'baoMauId': ?baoMauId},
  );

  static Future<Map<String, dynamic>> tripReadiness(
    int routeId, {
    required String ngay,
    required String chieu,
  }) async {
    final query = Uri(queryParameters: {'ngay': ngay, 'chieu': chieu}).query;
    final data = await request(
      'GET',
      '/api/quan-ly/tuyen/$routeId/chuyen-di/kiem-tra?$query',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về thông tin kiểm tra chuyến không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> routeDirections(int routeId) async {
    final data = await request('GET', '/api/quan-ly/tuyen/$routeId/duong-di');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về hình học tuyến không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> finalizeTrip(int id) async {
    final data = await request('POST', '/api/quan-ly/chuyen-di/$id/chot');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về thông tin chốt chuyến không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<List<dynamic>> monitor({String? ngay}) {
    final query = ngay == null ? '' : '?ngay=${Uri.encodeQueryComponent(ngay)}';
    return list('/api/quan-ly/giam-sat$query');
  }

  static Future<Map<String, dynamic>> gpsTripHistory(int tripId) async {
    final data = await request(
      'GET',
      '/api/quan-ly/giam-sat/chuyen/$tripId/gps',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về lịch sử GPS không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<List<dynamic>> routeIncidents({String? trangThai}) {
    final query = trangThai == null
        ? ''
        : '?trangThai=${Uri.encodeQueryComponent(trangThai)}';
    return list('/api/quan-ly/giam-sat/su-vu$query');
  }

  static Future<List<dynamic>> routeRequests({
    String trangThai = 'CHO_DUYET',
  }) => list(
    '/api/quan-ly/giam-sat/yeu-cau-tuyen?trangThai=${Uri.encodeQueryComponent(trangThai)}',
  );

  static Future<Map<String, dynamic>> routeRequestDetail(int id) async {
    final data = await request(
      'GET',
      '/api/quan-ly/giam-sat/yeu-cau-tuyen/$id',
    );
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về chi tiết yêu cầu tuyến không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> routeIncidentDetail(int id) async {
    final data = await request('GET', '/api/quan-ly/giam-sat/su-vu/$id');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về chi tiết sự vụ không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> markRouteRequestSeen(int id) async {
    final data = await request(
      'POST',
      '/api/quan-ly/giam-sat/yeu-cau-tuyen/$id/da-xem',
    );
    return data is Map<String, dynamic> ? data : <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> decideRouteRequest(
    int id, {
    required String hanhDong,
    String? phamVi,
    DateTime? hieuLucDen,
    String? lyDo,
  }) async {
    final data = await request(
      'POST',
      '/api/quan-ly/giam-sat/yeu-cau-tuyen/$id/quyet-dinh',
      body: {
        'hanhDong': hanhDong,
        'phamVi': ?phamVi,
        if (hieuLucDen != null)
          'hieuLucDen': hieuLucDen.toUtc().toIso8601String(),
        if (lyDo != null && lyDo.trim().isNotEmpty) 'lyDo': lyDo.trim(),
        'idempotencyKey':
            'admin-$id-$hanhDong-${DateTime.now().microsecondsSinceEpoch}',
      },
    );
    return data is Map<String, dynamic> ? data : <String, dynamic>{};
  }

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

  static Future<Map<String, dynamic>> notifications() async {
    final data = await request('GET', '/api/thong-bao');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về hộp thư thông báo không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, dynamic>> notificationById(int id) async {
    final data = await request('GET', '/api/thong-bao/$id');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về thông báo không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<void> markNotificationRead(int id) =>
      request('PATCH', '/api/thong-bao/$id/doc');

  static Future<Map<String, dynamic>> notificationDeliveryReport() async {
    final data = await request('GET', '/api/thong-bao/van-hanh');
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(
      'Máy chủ trả về báo cáo gửi thông báo không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<Map<String, bool>> notificationSettings() async {
    final data = await request('GET', '/api/thong-bao/cai-dat');
    if (data is Map<String, dynamic>) {
      final prefs = data['preferences'] as Map<String, dynamic>? ?? {};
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
    final data = await request(
      'PUT',
      '/api/thong-bao/cai-dat',
      body: {'preferences': preferences},
    );
    if (data is Map<String, dynamic>) {
      final prefs = data['preferences'] as Map<String, dynamic>? ?? {};
      return prefs.map((k, v) => MapEntry(k, v == true));
    }
    throw const ApiException(
      'Máy chủ trả về cài đặt thông báo không hợp lệ.',
      code: 'PHAN_HOI_KHONG_HOP_LE',
    );
  }

  static Future<String> _notificationAppForCurrentRole() async {
    final role = (await currentUser())?['vaiTro']?.toString();
    return role == 'TAI_XE' || role == 'BAO_MAU' ? 'CLIENT' : 'ADMIN';
  }

  static Future<void> registerNotificationDevice(String fid) async {
    final app = await _notificationAppForCurrentRole();
    await request(
      'POST',
      '/api/thong-bao/thiet-bi',
      body: {
        'fid': fid,
        'ungDung': app,
        'nenTang': 'ANDROID',
        'loaiDinhDanh': 'FID',
      },
    );
  }

  static Future<void> removeNotificationDevice(String fid) async {
    final app = await _notificationAppForCurrentRole();
    await request(
      'DELETE',
      '/api/thong-bao/thiet-bi',
      body: {'fid': fid, 'ungDung': app},
    );
  }
}
