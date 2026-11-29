import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../models/van_hanh.dart';
import 'van_hanh_service.dart';

@immutable
class ViTriGps {
  const ViTriGps({
    required this.viDo,
    required this.kinhDo,
    required this.thoiDiem,
    this.tocDo = 0,
  });

  final double viDo;
  final double kinhDo;
  final DateTime thoiDiem;
  final double tocDo;

  String get toaDoChuoi =>
      '${viDo.toStringAsFixed(5)}° N, ${kinhDo.toStringAsFixed(5)}° E';

  @override
  String toString() => 'ViTriGps($viDo, $kinhDo, $thoiDiem)';
}

@immutable
class GpsCoordinates {
  const GpsCoordinates({
    required this.latitude,
    required this.longitude,
    this.speedKmh = 0,
  });

  final double latitude;
  final double longitude;
  final double speedKmh;
}

abstract interface class GpsLocationSource {
  Future<bool> isLocationServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Stream<GpsCoordinates> get positions;
}

class _GeolocatorGpsLocationSource implements GpsLocationSource {
  static final AndroidSettings _androidSettings = AndroidSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 20,
    intervalDuration: Duration(seconds: 5),
    foregroundNotificationConfig: ForegroundNotificationConfig(
      notificationTitle: 'BusCare đang chia sẻ vị trí xe',
      notificationText: 'Vị trí được cập nhật trong chuyến đi đang chạy.',
      notificationChannelName: 'Theo dõi GPS xe',
      enableWakeLock: true,
      setOngoing: true,
    ),
  );

  @override
  Future<bool> isLocationServiceEnabled() =>
      Geolocator.isLocationServiceEnabled();

  @override
  Future<LocationPermission> checkPermission() =>
      Geolocator.checkPermission();

  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();

  @override
  Stream<GpsCoordinates> get positions {
    final settings = defaultTargetPlatform == TargetPlatform.android
        ? _androidSettings
        : const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 20,
          );
    return Geolocator.getPositionStream(locationSettings: settings).map(
      (position) => GpsCoordinates(
        latitude: position.latitude,
        longitude: position.longitude,
        speedKmh: position.speed.isFinite && position.speed > 0
            ? position.speed * 3.6
            : 0,
      ),
    );
  }
}

class GpsTrackerService {
  GpsTrackerService({
    required this.vanHanhService,
    GpsLocationSource? locationSource,
  }) : _locationSource = locationSource ?? _GeolocatorGpsLocationSource();

  final VanHanhService vanHanhService;
  final GpsLocationSource _locationSource;

  StreamSubscription<GpsCoordinates>? _locationSubscription;
  int? _chuyenIdHienTai;
  ViTriGps? _viTriHienTai;
  bool _dangTamDung = false;
  String? _loiGps;

  final StreamController<ViTriGps> _viTriController =
      StreamController<ViTriGps>.broadcast();
  final StreamController<bool> _trangThaiController =
      StreamController<bool>.broadcast();

  bool get dangTracking => _locationSubscription != null && !_dangTamDung;
  bool get dangTamDung => _dangTamDung;
  ViTriGps? get viTriHienTai => _viTriHienTai;
  String? get loiGps => _loiGps;
  Stream<ViTriGps> get viTriStream => _viTriController.stream;
  Stream<bool> get trangThaiStream => _trangThaiController.stream;

  Future<bool> batDauTracking({
    required int chuyenId,
    List<DiemDung> loTrinh = const [],
    ViTriGps? viTriBanDau,
  }) async {
    if (_chuyenIdHienTai == chuyenId && _locationSubscription != null) {
      return true;
    }
    await _dungTracking();
    _loiGps = null;
    _viTriHienTai = null;

    try {
      if (!await _locationSource.isLocationServiceEnabled()) {
        _loiGps = 'Hãy bật dịch vụ vị trí trên thiết bị để chia sẻ GPS.';
        return false;
      }

      var permission = await _locationSource.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _locationSource.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever ||
          permission == LocationPermission.unableToDetermine) {
        _loiGps = 'Cần cấp quyền vị trí khi dùng ứng dụng để gửi GPS.';
        return false;
      }

      _chuyenIdHienTai = chuyenId;
      _locationSubscription = _locationSource.positions.listen(
        _nhanToaDo,
        onError: _xuLyLoiViTri,
        cancelOnError: true,
      );
      _trangThaiController.add(true);
      return true;
    } catch (error) {
      _loiGps = 'Không thể khởi động GPS: $error';
      await _dungTracking();
      return false;
    }
  }

  void tamDung() {
    if (_locationSubscription == null || _dangTamDung) return;
    _dangTamDung = true;
    _trangThaiController.add(false);
  }

  void tiepTuc() {
    if (_locationSubscription == null || !_dangTamDung) return;
    _dangTamDung = false;
    _trangThaiController.add(true);
  }

  Future<void> dungTracking() => _dungTracking();

  Future<void> _dungTracking() async {
    final subscription = _locationSubscription;
    _locationSubscription = null;
    _chuyenIdHienTai = null;
    _dangTamDung = false;
    if (!_trangThaiController.isClosed) _trangThaiController.add(false);
    await subscription?.cancel();
  }

  void _nhanToaDo(GpsCoordinates coordinates) {
    final chuyenId = _chuyenIdHienTai;
    if (_dangTamDung || chuyenId == null) return;
    _viTriHienTai = ViTriGps(
      viDo: coordinates.latitude,
      kinhDo: coordinates.longitude,
      thoiDiem: DateTime.now(),
      tocDo: coordinates.speedKmh,
    );
    if (!_viTriController.isClosed) _viTriController.add(_viTriHienTai!);
    unawaited(_guiToaDo(chuyenId, _viTriHienTai!));
  }

  void _xuLyLoiViTri(Object error, [StackTrace? stackTrace]) {
    _loiGps = 'Không thể nhận vị trí GPS: $error';
    unawaited(_dungTracking());
  }

  Future<void> _guiToaDo(int chuyenId, ViTriGps viTri) async {
    try {
      await vanHanhService.capNhatViTriGps(
        chuyenId: chuyenId,
        viDo: viTri.viDo,
        kinhDo: viTri.kinhDo,
      );
    } catch (error) {
      debugPrint('[GPS Tracker] Gửi vị trí thất bại: $error');
    }
  }

  Future<void> guiToaDoThuCong({
    required int chuyenId,
    required double viDo,
    required double kinhDo,
  }) async {
    _viTriHienTai = ViTriGps(
      viDo: viDo,
      kinhDo: kinhDo,
      thoiDiem: DateTime.now(),
    );
    if (!_viTriController.isClosed) _viTriController.add(_viTriHienTai!);
    await _guiToaDo(chuyenId, _viTriHienTai!);
  }

  Future<void> dispose() async {
    await _dungTracking();
    await _viTriController.close();
    await _trangThaiController.close();
  }
}
