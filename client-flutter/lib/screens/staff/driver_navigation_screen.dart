import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../services/api_service.dart';
import '../../services/goong_map_config.dart';
import '../../services/route_geometry.dart';
import '../../services/route_stop_marker.dart';
import '../../widgets/ui_effects.dart';

const LatLng _hcmCenter = LatLng(10.7769, 106.7009);

class DriverNavigationScreen extends StatefulWidget {
  final int tripId;
  final String? tenTuyen;
  final String? bienSo;

  const DriverNavigationScreen({
    super.key,
    required this.tripId,
    this.tenTuyen,
    this.bienSo,
  });

  @override
  State<DriverNavigationScreen> createState() => _DriverNavigationScreenState();
}

class _DriverNavigationScreenState extends State<DriverNavigationScreen> {
  MapLibreMapController? _mapController;
  StreamSubscription<Position>? _positionSub;
  Timer? _routeRefreshTimer;
  bool _styleReady = false;
  bool _locating = false;
  bool _loadingRoute = false;
  bool _hasRoute = false;
  String? _gpsMessage;
  String? _routeError;
  LatLng? _driverPoint;
  LatLng? _cameraPoint;
  LatLng? _routeOrigin;
  DateTime? _routeFetchedAt;
  double? _lastAccuracy;
  int? _routeVersionId;
  double? _routeDistanceMeters;
  double? _routeDurationSeconds;
  double? _distanceToNextStopMeters;
  Map<String, dynamic>? _nextInstruction;
  Map<String, dynamic>? _activeAlert;
  Map<String, dynamic>? _pendingRequest;
  bool _requestingDetour = false;
  List<List<LatLng>> _segmentPoints = [];
  List<Map<String, dynamic>> _stops = [];
  List<LatLng> _stopPoints = [];
  int _nextStopIndex = 0;
  int _routeRequestId = 0;
  final List<Line> _routeLines = [];
  final List<Circle> _stopCircles = [];
  final List<Symbol> _stopLabels = [];
  final Map<String, int> _stopCircleIndices = {};
  final Map<String, int> _stopSymbolIndices = {};
  Circle? _driverCircle;
  Circle? _driverHalo;
  List<RouteMarkerPoint> _appliedStopOffsets = [];
  bool _relayoutRunning = false;
  bool _relayoutQueued = false;

  @override
  void initState() {
    super.initState();
    _startLocation();
    _routeRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      final point = _driverPoint;
      if (point != null && mounted) {
        unawaited(_fetchRoute(point, force: true, silent: true));
      }
    });
  }

  @override
  void dispose() {
    _routeRefreshTimer?.cancel();
    _positionSub?.cancel();
    super.dispose();
  }

  Future<void> _startLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _gpsMessage = null;
    });
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _gpsMessage = 'Cần quyền vị trí chính xác để dẫn đường.';
          });
        }
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) {
          setState(() => _gpsMessage = 'Dịch vụ vị trí đang tắt.');
        }
        return;
      }
      final current = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: const Duration(seconds: 10),
        ),
      );
      if (!mounted) return;
      _onPosition(current);
      await _positionSub?.cancel();
      _positionSub =
          Geolocator.getPositionStream(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.best,
              distanceFilter: 0,
              intervalDuration: const Duration(seconds: 3),
            ),
          ).listen(
            _onPosition,
            onError: (_) {
              if (mounted) {
                setState(() => _gpsMessage = 'Tạm thời không lấy được GPS.');
              }
            },
          );
    } catch (_) {
      if (mounted) {
        setState(() {
          _gpsMessage = 'Không thể lấy vị trí hiện tại. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _onPosition(Position position) {
    if (!mounted) return;
    final point = LatLng(position.latitude, position.longitude);
    _lastAccuracy = position.accuracy;
    setState(() {
      _driverPoint = point;
      _gpsMessage = null;
    });
    unawaited(_upsertDriverMarker(point));
    if (_cameraPoint == null || distanceMeters(_cameraPoint!, point) > 6) {
      unawaited(_centerOn(point));
    }
    _maybeFetchRoute(point);
  }

  void _maybeFetchRoute(LatLng point) {
    final origin = _routeOrigin;
    final fetchedAt = _routeFetchedAt;
    final due =
        !_hasRoute ||
        origin == null ||
        fetchedAt == null ||
        DateTime.now().difference(fetchedAt) > const Duration(seconds: 10) ||
        distanceMeters(origin, point) > 25;
    if (due) unawaited(_fetchRoute(point));
  }

  Future<void> _fetchRoute(
    LatLng point, {
    bool force = false,
    bool silent = false,
  }) async {
    if (_loadingRoute) return;
    final origin = _routeOrigin;
    final fetchedAt = _routeFetchedAt;
    if (!force &&
        _hasRoute &&
        origin != null &&
        fetchedAt != null &&
        distanceMeters(origin, point) <= 40 &&
        DateTime.now().difference(fetchedAt) < const Duration(seconds: 10)) {
      return;
    }
    final requestId = ++_routeRequestId;
    if (!silent) {
      setState(() {
        _loadingRoute = true;
        if (!_hasRoute) _routeError = null;
      });
    }
    try {
      final data = await ApiService.getTripNavigation(
        widget.tripId,
        viDo: point.latitude,
        kinhDo: point.longitude,
        doChinhXac: _lastAccuracy,
      );
      if (!mounted || requestId != _routeRequestId) return;
      final segmentsRaw = (data['segments'] as List?) ?? const [];
      final stopsRaw = (data['diemDung'] as List?) ?? const [];
      final segments = <List<LatLng>>[];
      for (final raw in segmentsRaw) {
        if (raw is! String || raw.isEmpty) continue;
        try {
          final points = decodePolyline(raw);
          if (points.length > 1) segments.add(points);
        } on FormatException {
          // Bỏ qua segment hỏng, không nối thẳng hai điểm dừng.
        }
      }
      final stops = <Map<String, dynamic>>[];
      final stopPoints = <LatLng>[];
      for (final raw in stopsRaw) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final lat = double.tryParse(item['vi_do']?.toString() ?? '');
        final lng = double.tryParse(item['kinh_do']?.toString() ?? '');
        if (lat == null || lng == null) continue;
        stops.add(item);
        stopPoints.add(LatLng(lat, lng));
      }
      final tienDo = data['tienDo'] is Map
          ? Map<String, dynamic>.from(data['tienDo'] as Map)
          : const <String, dynamic>{};
      final nextIndexRaw = int.tryParse(
        tienDo['nextStopIndex']?.toString() ?? '',
      );
      final nextIndex = nextIndexRaw == null
          ? _nextStopIndex
          : nextIndexRaw.clamp(0, stops.length);
      final routeVersion = data['routeVersion'] is Map
          ? Map<String, dynamic>.from(data['routeVersion'] as Map)
          : null;
      final nextInstruction = data['huongDanKeTiep'] is Map
          ? Map<String, dynamic>.from(data['huongDanKeTiep'] as Map)
          : null;
      final activeAlert = data['activeAlert'] is Map
          ? Map<String, dynamic>.from(data['activeAlert'] as Map)
          : null;
      final pendingRequest = data['yeuCauChoDuyet'] is Map
          ? Map<String, dynamic>.from(data['yeuCauChoDuyet'] as Map)
          : null;
      final remainingDistance =
          double.tryParse(
            tienDo['remainingDistanceMeters']?.toString() ?? '',
          ) ??
          (data['distanceMeters'] as num?)?.toDouble();
      final etaSeconds =
          double.tryParse(tienDo['etaSeconds']?.toString() ?? '') ??
          (data['durationSeconds'] as num?)?.toDouble();
      setState(() {
        _hasRoute = true;
        _routeOrigin = point;
        _routeFetchedAt = DateTime.now();
        _routeVersionId = int.tryParse(routeVersion?['id']?.toString() ?? '');
        _segmentPoints = segments;
        _stops = stops;
        _stopPoints = stopPoints;
        _nextStopIndex = nextIndex;
        _routeDistanceMeters = remainingDistance;
        _routeDurationSeconds = etaSeconds;
        _distanceToNextStopMeters = double.tryParse(
          tienDo['distanceToNextStopMeters']?.toString() ?? '',
        );
        _nextInstruction = nextInstruction;
        _activeAlert = activeAlert;
        _pendingRequest = pendingRequest;
        _routeError = null;
      });
      await _redrawRoute();
    } catch (e) {
      if (mounted && requestId == _routeRequestId) {
        if (!silent || !_hasRoute) {
          setState(() => _routeError = appErrorDescription(e));
        }
      }
    } finally {
      if (mounted && requestId == _routeRequestId && !silent) {
        setState(() => _loadingRoute = false);
      }
    }
  }

  Future<void> _redrawRoute() async {
    final controller = _mapController;
    if (!mounted || !_styleReady || controller == null) return;
    try {
      if (_routeLines.isNotEmpty) {
        await controller.removeLines(List<Line>.from(_routeLines));
        _routeLines.clear();
      }
      if (_stopCircles.isNotEmpty) {
        await controller.removeCircles(List<Circle>.from(_stopCircles));
        _stopCircles.clear();
        _stopCircleIndices.clear();
      }
      if (_stopLabels.isNotEmpty) {
        await controller.removeSymbols(List<Symbol>.from(_stopLabels));
        _stopLabels.clear();
        _stopSymbolIndices.clear();
      }
      for (var i = 0; i < _segmentPoints.length; i++) {
        final segment = _segmentPoints[i];
        if (segment.isEmpty) continue;
        final geometry = List<LatLng>.from(segment);
        final active = i == _nextStopIndex;
        final line = await controller.addLine(
          LineOptions(
            geometry: geometry,
            lineColor: active ? '#0B6E4F' : '#64748B',
            lineWidth: active ? 7 : 5,
            lineOpacity: active ? 1 : 0.65,
            lineJoin: 'round',
          ),
        );
        _routeLines.add(line);
      }
      for (var i = 0; i < _stopPoints.length; i++) {
        final passed = i < _nextStopIndex;
        final next = i == _nextStopIndex;
        final status = passed
            ? 'DA_HOAN_THANH'
            : next
            ? 'SAP_DEN'
            : 'DU_KIEN';
        final order = routeStopOrder(i < _stops.length ? _stops[i] : null, i);
        final circle = await controller.addCircle(
          routeStopCircleOptions(
            point: _stopPoints[i],
            order: order,
            status: status,
          ),
        );
        _stopCircles.add(circle);
        _stopCircleIndices[circle.id] = i;
        final label = await controller.addSymbol(
          routeStopSymbolOptions(
            point: _stopPoints[i],
            order: order,
            status: status,
          ),
        );
        _stopLabels.add(label);
        _stopSymbolIndices[label.id] = i;
      }
      _appliedStopOffsets = List<RouteMarkerPoint>.filled(
        _stopPoints.length,
        const RouteMarkerPoint(0, 0),
      );
      final driver = _driverPoint;
      if (driver != null) await _upsertDriverMarker(driver);
      unawaited(_relayoutStopMarkers());
    } catch (_) {
      // Bản đồ có thể đã bị đóng hoặc style chưa sẵn sàng.
    }
  }

  Future<void> _relayoutStopMarkers() async {
    if (!mounted ||
        !_styleReady ||
        _mapController == null ||
        _stopPoints.isEmpty ||
        _stopCircles.length != _stopPoints.length ||
        _stopLabels.length != _stopPoints.length) {
      return;
    }
    if (_relayoutRunning) {
      _relayoutQueued = true;
      return;
    }
    _relayoutRunning = true;
    try {
      do {
        _relayoutQueued = false;
        await _relayoutStopMarkersOnce();
      } while (_relayoutQueued && mounted && _styleReady);
    } finally {
      _relayoutRunning = false;
    }
  }

  bool _sameOffsets(
    List<RouteMarkerPoint> first,
    List<RouteMarkerPoint> second,
  ) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if ((first[i].x - second[i].x).abs() > 0.5 ||
          (first[i].y - second[i].y).abs() > 0.5) {
        return false;
      }
    }
    return true;
  }

  Future<void> _relayoutStopMarkersOnce() async {
    final controller = _mapController;
    if (controller == null ||
        _stopPoints.length != _stopCircles.length ||
        _stopPoints.length != _stopLabels.length) {
      return;
    }
    try {
      final rawScreen = await controller.toScreenLocationBatch(_stopPoints);
      if (!mounted || rawScreen.length != _stopPoints.length) return;
      final original = [
        for (final point in rawScreen)
          RouteMarkerPoint(point.x.toDouble(), point.y.toDouble()),
      ];
      final radii = <double>[];
      for (var i = 0; i < _stopPoints.length; i++) {
        final passed = i < _nextStopIndex;
        final next = i == _nextStopIndex;
        radii.add(
          routeStopMarkerStyle(
            order: routeStopOrder(i < _stops.length ? _stops[i] : null, i),
            status: passed
                ? 'DA_HOAN_THANH'
                : next
                ? 'SAP_DEN'
                : 'DU_KIEN',
          ).radius,
        );
      }
      final spread = spreadRouteStopMarkers(points: original, radii: radii);
      final offsets = [
        for (var i = 0; i < original.length; i++)
          RouteMarkerPoint(
            spread[i].x - original[i].x,
            spread[i].y - original[i].y,
          ),
      ];
      if (_sameOffsets(offsets, _appliedStopOffsets)) return;
      final display = <LatLng>[];
      for (var i = 0; i < original.length; i++) {
        if (offsets[i].x.abs() < 0.5 && offsets[i].y.abs() < 0.5) {
          display.add(_stopPoints[i]);
        } else {
          display.add(
            await controller.toLatLng(
              math.Point<double>(spread[i].x, spread[i].y),
            ),
          );
        }
      }
      if (!mounted ||
          display.length != _stopCircles.length ||
          display.length != _stopLabels.length) {
        return;
      }
      for (var i = 0; i < display.length; i++) {
        await controller.updateCircle(
          _stopCircles[i],
          CircleOptions(geometry: display[i]),
        );
        await controller.updateSymbol(
          _stopLabels[i],
          SymbolOptions(geometry: display[i]),
        );
      }
      _appliedStopOffsets = offsets;
    } catch (_) {
      // Giữ vị trí gốc nếu thiết bị không hỗ trợ chiếu tọa độ màn hình.
    }
  }

  void _onStopTapped(int? index) {
    if (!mounted || index == null || index < 0 || index >= _stops.length) {
      return;
    }
    final stop = _stops[index];
    final order = routeStopOrder(stop, index);
    final name = stop['ten']?.toString().trim();
    final passed = index < _nextStopIndex;
    final next = index == _nextStopIndex;
    final status = passed
        ? 'Đã qua'
        : next
        ? 'Sắp đến'
        : 'Theo lộ trình';
    final details = <String>[
      'Điểm dừng số $order',
      status,
      if (stop['khoang_cach_tuyen_m'] is num)
        '${(stop['khoang_cach_tuyen_m'] as num).round()} m',
      if (stop['phut_con_lai'] is num)
        '${(stop['phut_con_lai'] as num).round()} phút còn lại',
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name == null || name.isEmpty ? 'Điểm $order' : name,
                style: Theme.of(sheetContext).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(details.join(' · ')),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('Đóng'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _mapSemanticsLabel() {
    final labels = <RouteStopLabelEntry>[];
    for (var i = 0; i < _stops.length; i++) {
      final stop = _stops[i];
      final order = routeStopOrder(stop, i);
      final name = stop['ten']?.toString().trim();
      labels.add(
        RouteStopLabelEntry(
          order: order,
          name: name == null || name.isEmpty ? 'Điểm $order' : name,
        ),
      );
    }
    final title = [
      if ((widget.tenTuyen ?? '').trim().isNotEmpty) widget.tenTuyen!.trim(),
      if ((widget.bienSo ?? '').trim().isNotEmpty) widget.bienSo!.trim(),
    ].join(' · ');
    return routeStopsSemanticsLabel(
      routeName: title.isEmpty ? 'chuyến đang chạy' : title,
      stops: labels,
    );
  }

  Future<void> _upsertDriverMarker(LatLng point) async {
    final controller = _mapController;
    if (!mounted || !_styleReady || controller == null) return;
    try {
      if (_driverHalo == null) {
        _driverHalo = await controller.addCircle(
          CircleOptions(
            geometry: point,
            circleRadius: 24,
            circleColor: '#2563EB',
            circleOpacity: 0.16,
            circleStrokeWidth: 0,
          ),
        );
      } else {
        await controller.updateCircle(
          _driverHalo!,
          CircleOptions(geometry: point),
        );
      }
      if (_driverCircle == null) {
        _driverCircle = await controller.addCircle(
          CircleOptions(
            geometry: point,
            circleRadius: 9,
            circleColor: '#2563EB',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
          ),
        );
      } else {
        await controller.updateCircle(
          _driverCircle!,
          CircleOptions(geometry: point),
        );
      }
    } catch (_) {
      // Bỏ qua nếu bản đồ chưa sẵn sàng.
    }
  }

  Future<void> _centerOn(LatLng point) async {
    final controller = _mapController;
    if (controller == null) return;
    _cameraPoint = point;
    try {
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(point, 16.5),
        duration: const Duration(milliseconds: 450),
      );
    } catch (_) {
      // Camera sẽ được căn lại ở lần cập nhật kế tiếp.
    }
  }

  String _nextStopText() {
    if (_stops.isEmpty) return 'Tuyến chưa có điểm dừng';
    if (_nextStopIndex >= _stops.length) return 'Đã đến tất cả điểm dừng';
    final stop = _stops[_nextStopIndex];
    final name = stop['ten']?.toString().trim() ?? '';
    final order = stop['thu_tu'] ?? _nextStopIndex + 1;
    return 'Điểm $order${name.isEmpty ? '' : ' · $name'}';
  }

  String? _metricsText() {
    final distance = _routeDistanceMeters;
    if (distance == null) return null;
    final km = distance >= 1000
        ? '${(distance / 1000).toStringAsFixed(1)} km'
        : '${distance.round()} m';
    final seconds = _routeDurationSeconds;
    final version = _routeVersionId == null ? '' : ' · tuyến v$_routeVersionId';
    final nextDistance = _distanceToNextStopMeters;
    final nextText = nextDistance == null
        ? ''
        : ' · tới điểm kế tiếp ${nextDistance >= 1000 ? '${(nextDistance / 1000).toStringAsFixed(1)} km' : '${nextDistance.round()} m'}';
    if (seconds == null) return 'Còn $km$nextText$version';
    final minutes = (seconds / 60).ceil();
    return 'Còn $km · khoảng $minutes phút$nextText$version';
  }

  String? _nextInstructionText() {
    final raw = _nextInstruction?['huongDan']?.toString().trim() ?? '';
    if (raw.isEmpty) return null;
    final meters = _nextInstruction?['khoangCachM'];
    if (meters is num && meters > 0) {
      return '$raw (${meters.round()} m)';
    }
    return raw;
  }

  String? _alertText() {
    final pending = _pendingRequest;
    if (pending != null) {
      return 'Đã gửi yêu cầu lệch tuyến (${pending['ly_do'] ?? 'đang chờ duyệt'}) — chờ quản lý phê duyệt.';
    }
    final alert = _activeAlert;
    if (alert == null) return null;
    final status = alert['trang_thai']?.toString() ?? '';
    final level = alert['muc_do']?.toString() ?? '';
    if (level == 'KHAN_CAP' || status == 'CANH_BAO_KHAN_CAP') {
      return 'Cảnh báo: xe đang lệch tuyến khẩn cấp. Hãy quay lại tuyến hoặc gửi yêu cầu.';
    }
    return 'Cảnh báo: xe đang lệch tuyến. Hãy quay lại tuyến hoặc gửi yêu cầu.';
  }

  Future<void> _openDetourRequest() async {
    final point = _driverPoint;
    if (point == null || _requestingDetour || _pendingRequest != null) return;
    final choice = await showDialog<_DetourChoice>(
      context: context,
      builder: (_) => const _DetourRequestDialog(),
    );
    if (choice == null || !mounted) return;
    setState(() => _requestingDetour = true);
    try {
      await ApiService.requestDetour(
        widget.tripId,
        lyDo: choice.lyDo,
        ghiChu: choice.ghiChu,
        viDo: point.latitude,
        kinhDo: point.longitude,
        doChinhXac: _lastAccuracy,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Đã gửi yêu cầu lệch tuyến. Đang chờ quản lý phê duyệt.',
          ),
        ),
      );
      await _fetchRoute(point, force: true, silent: true);
    } catch (e) {
      if (mounted) {
        showAppError(context, e);
      }
    } finally {
      if (mounted) setState(() => _requestingDetour = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initialTarget = _driverPoint ?? _hcmCenter;
    final title = [
      if ((widget.tenTuyen ?? '').trim().isNotEmpty) widget.tenTuyen!.trim(),
      if ((widget.bienSo ?? '').trim().isNotEmpty) widget.bienSo!.trim(),
    ].join(' · ');

    return Scaffold(
      backgroundColor: scheme.surfaceContainerHighest,
      body: Stack(
        children: [
          Positioned.fill(
            child: GoongMapConfig.isConfigured
                ? Semantics(
                    container: true,
                    label: _mapSemanticsLabel(),
                    child: MapLibreMap(
                      styleString: GoongMapConfig.styleUrl,
                      initialCameraPosition: CameraPosition(
                        target: initialTarget,
                        zoom: _driverPoint == null ? 13 : 16.5,
                      ),
                      annotationOrder: const [
                        AnnotationType.line,
                        AnnotationType.circle,
                        AnnotationType.symbol,
                      ],
                      annotationConsumeTapEvents: const [
                        AnnotationType.circle,
                        AnnotationType.symbol,
                      ],
                      onMapCreated: (controller) {
                        _mapController = controller;
                        controller.onCircleTapped.add((circle) {
                          _onStopTapped(_stopCircleIndices[circle.id]);
                        });
                        controller.onSymbolTapped.add((symbol) {
                          _onStopTapped(_stopSymbolIndices[symbol.id]);
                        });
                      },
                      onStyleLoadedCallback: () {
                        _styleReady = true;
                        unawaited(_redrawRoute());
                        final point = _driverPoint;
                        if (point != null) unawaited(_centerOn(point));
                      },
                      onCameraIdle: () => unawaited(_relayoutStopMarkers()),
                      zoomGesturesEnabled: true,
                      scrollGesturesEnabled: true,
                      rotateGesturesEnabled: true,
                      tiltGesturesEnabled: true,
                      compassEnabled: true,
                      myLocationEnabled: false,
                    ),
                  )
                : Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    color: scheme.surfaceContainerHighest,
                    child: const Text(
                      'Chưa cấu hình Goong Maptiles Key để hiển thị bản đồ.',
                      textAlign: TextAlign.center,
                    ),
                  ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Material(
                      elevation: 3,
                      shape: const CircleBorder(),
                      color: scheme.surface,
                      child: IconButton(
                        tooltip: 'Ẩn bản đồ',
                        icon: const Icon(Icons.arrow_back),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (title.isNotEmpty)
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Material(
                            elevation: 2,
                            borderRadius: BorderRadius.circular(18),
                            color: scheme.surface.withValues(alpha: 0.94),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (_gpsMessage != null)
            Positioned(
              top: 76 + MediaQuery.paddingOf(context).top,
              left: 16,
              right: 16,
              child: _Banner(
                color: scheme.tertiaryContainer,
                foreground: scheme.onTertiaryContainer,
                text: _gpsMessage!,
                actionLabel: 'Cấp quyền',
                onAction: _locating ? null : _startLocation,
              ),
            ),
          if (_routeError != null)
            Positioned(
              top: 76 + MediaQuery.paddingOf(context).top,
              left: 16,
              right: 16,
              child: _Banner(
                color: scheme.errorContainer,
                foreground: scheme.onErrorContainer,
                text: _routeError!,
                actionLabel: 'Thử lại',
                onAction: () {
                  final point = _driverPoint;
                  if (point != null) unawaited(_fetchRoute(point, force: true));
                },
              ),
            ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 14 + MediaQuery.paddingOf(context).bottom,
            child: Card(
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_loadingRoute)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: LinearProgressIndicator(),
                      ),
                    if (_alertText() != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color:
                              (_pendingRequest != null
                                      ? scheme.tertiaryContainer
                                      : scheme.errorContainer)
                                  .withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _alertText()!,
                          style: TextStyle(
                            fontSize: 12,
                            color: _pendingRequest != null
                                ? scheme.onTertiaryContainer
                                : scheme.onErrorContainer,
                          ),
                        ),
                      ),
                    if (_nextInstructionText() != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.turn_right_rounded,
                              color: scheme.primary,
                              size: 20,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _nextInstructionText()!,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: scheme.primary.withValues(
                            alpha: 0.15,
                          ),
                          child: Icon(
                            Icons.navigation_rounded,
                            color: scheme.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Điểm đến kế tiếp',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                _nextStopText(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: () {
                            final point = _driverPoint;
                            if (point != null) unawaited(_centerOn(point));
                          },
                          icon: const Icon(Icons.my_location_rounded, size: 18),
                          label: const Text('Về vị trí tôi'),
                        ),
                      ],
                    ),
                    if (_metricsText() != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _metricsText()!,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed:
                          _requestingDetour ||
                              _driverPoint == null ||
                              _pendingRequest != null
                          ? null
                          : _openDetourRequest,
                      icon: const Icon(Icons.alt_route, size: 18),
                      label: Text(
                        _pendingRequest != null
                            ? 'Đang chờ duyệt lệch tuyến'
                            : 'Xin phép lệch tuyến',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetourChoice {
  final String lyDo;
  final String? ghiChu;
  const _DetourChoice(this.lyDo, this.ghiChu);
}

class _DetourRequestDialog extends StatefulWidget {
  const _DetourRequestDialog();

  @override
  State<_DetourRequestDialog> createState() => _DetourRequestDialogState();
}

class _DetourRequestDialogState extends State<_DetourRequestDialog> {
  static const _reasons = [
    'Kẹt xe / tai nạn',
    'Đường cấm / công trình',
    'Xe gặp sự cố',
    'Y tế khẩn cấp',
    'Lý do khác',
  ];
  String _reason = _reasons.first;
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Xin phép lệch tuyến'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Yêu cầu sẽ được gửi tới quản lý. Việc gửi yêu cầu không tự động hợp thức hóa việc lệch tuyến.',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _reason,
            decoration: const InputDecoration(
              labelText: 'Lý do',
              border: OutlineInputBorder(),
            ),
            items: _reasons
                .map((item) => DropdownMenuItem(value: item, child: Text(item)))
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _reason = value);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _noteController,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Ghi chú cho quản lý',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context)
                  .pop(_DetourChoice(_reason, _noteController.text.trim())),
          child: const Text('Gửi yêu cầu'),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  final Color color;
  final Color foreground;
  final String text;
  final String actionLabel;
  final VoidCallback? onAction;

  const _Banner({
    required this.color,
    required this.foreground,
    required this.text,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: foreground, fontSize: 13),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel,
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
