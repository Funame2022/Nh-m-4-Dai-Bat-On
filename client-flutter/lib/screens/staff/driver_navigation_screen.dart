import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../services/api_service.dart';
import '../../services/goong_map_config.dart';
import '../../services/route_geometry.dart';

const LatLng _hcmCenter = LatLng(10.7769, 106.7009);
const double _arriveRadiusMeters = 35;
const List<String> _mapFonts = [
  'Open Sans Regular',
  'Arial Unicode MS Regular',
];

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
  double? _routeDistanceMeters;
  double? _routeDurationSeconds;
  List<List<LatLng>> _segmentPoints = [];
  List<Map<String, dynamic>> _stops = [];
  List<LatLng> _stopPoints = [];
  int _nextStopIndex = 0;
  int _routeRequestId = 0;
  final List<Line> _routeLines = [];
  final List<Circle> _stopCircles = [];
  final List<Symbol> _stopLabels = [];
  Circle? _driverCircle;
  Circle? _driverHalo;

  @override
  void initState() {
    super.initState();
    _startLocation();
    _routeRefreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      final point = _driverPoint;
      if (point != null && mounted) {
        unawaited(_fetchRoute(point, force: true));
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
    setState(() {
      _driverPoint = point;
      _gpsMessage = null;
    });
    unawaited(_upsertDriverMarker(point));
    if (_cameraPoint == null || distanceMeters(_cameraPoint!, point) > 6) {
      unawaited(_centerOn(point));
    }
    _maybeAdvanceStop(point);
    _maybeFetchRoute(point);
  }

  void _maybeAdvanceStop(LatLng point) {
    if (_stopPoints.isEmpty || _nextStopIndex >= _stopPoints.length) return;
    if (distanceMeters(point, _stopPoints[_nextStopIndex]) >
        _arriveRadiusMeters) {
      return;
    }
    setState(() => _nextStopIndex++);
    unawaited(_redrawRoute());
  }

  void _maybeFetchRoute(LatLng point) {
    final origin = _routeOrigin;
    final fetchedAt = _routeFetchedAt;
    final due =
        !_hasRoute ||
        origin == null ||
        fetchedAt == null ||
        DateTime.now().difference(fetchedAt) > const Duration(seconds: 20) ||
        distanceMeters(origin, point) > 40;
    if (due) unawaited(_fetchRoute(point));
  }

  Future<void> _fetchRoute(LatLng point, {bool force = false}) async {
    if (_loadingRoute) return;
    final origin = _routeOrigin;
    final fetchedAt = _routeFetchedAt;
    if (!force &&
        _hasRoute &&
        origin != null &&
        fetchedAt != null &&
        distanceMeters(origin, point) <= 40 &&
        DateTime.now().difference(fetchedAt) < const Duration(seconds: 20)) {
      return;
    }
    final requestId = ++_routeRequestId;
    setState(() {
      _loadingRoute = true;
      if (!_hasRoute) _routeError = null;
    });
    try {
      final data = await ApiService.getTripRoute(
        widget.tripId,
        viDo: point.latitude,
        kinhDo: point.longitude,
      );
      if (!mounted || requestId != _routeRequestId) return;
      final segmentsRaw = (data['segments'] as List?) ?? const [];
      final stopsRaw = (data['diemDung'] as List?) ?? const [];
      final segments = <List<LatLng>>[];
      for (final raw in segmentsRaw) {
        segments.add(decodePolyline(raw.toString()));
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
      setState(() {
        _hasRoute = true;
        _routeOrigin = point;
        _routeFetchedAt = DateTime.now();
        _segmentPoints = segments;
        _stops = stops;
        _stopPoints = stopPoints;
        _routeDistanceMeters = (data['distanceMeters'] as num?)?.toDouble();
        _routeDurationSeconds = (data['durationSeconds'] as num?)?.toDouble();
        _routeError = null;
        if (_nextStopIndex > stops.length) _nextStopIndex = stops.length;
      });
      await _redrawRoute();
    } catch (e) {
      if (mounted && requestId == _routeRequestId) {
        setState(() => _routeError = e.toString());
      }
    } finally {
      if (mounted && requestId == _routeRequestId) {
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
      }
      if (_stopLabels.isNotEmpty) {
        await controller.removeSymbols(List<Symbol>.from(_stopLabels));
        _stopLabels.clear();
      }
      final origin = _routeOrigin;
      for (var i = 0; i < _segmentPoints.length; i++) {
        final segment = _segmentPoints[i];
        if (segment.isEmpty) continue;
        final geometry = <LatLng>[];
        if (i == 0 && origin != null) {
          geometry.add(origin);
        } else if (i > 0 && i - 1 < _stopPoints.length) {
          geometry.add(_stopPoints[i - 1]);
        }
        geometry.addAll(segment);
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
        final color = passed
            ? '#94A3B8'
            : (next ? '#F59E0B' : '#0B6E4F');
        final circle = await controller.addCircle(
          CircleOptions(
            geometry: _stopPoints[i],
            circleRadius: next ? 12 : 9,
            circleColor: color,
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
          ),
        );
        _stopCircles.add(circle);
        final label = await controller.addSymbol(
          SymbolOptions(
            geometry: _stopPoints[i],
            textField: '${_stops[i]['thu_tu'] ?? (i + 1)}',
            textSize: 11,
            textColor: '#FFFFFF',
            textHaloColor: '#0F172A',
            textHaloWidth: 1,
            textAnchor: 'center',
            fontNames: _mapFonts,
          ),
        );
        _stopLabels.add(label);
      }
      final driver = _driverPoint;
      if (driver != null) await _upsertDriverMarker(driver);
    } catch (_) {
      // Bản đồ có thể đã bị đóng hoặc style chưa sẵn sàng.
    }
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
    if (seconds == null) return 'Quãng đường $km';
    final minutes = (seconds / 60).ceil();
    return 'Quãng đường $km · khoảng $minutes phút';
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
                ? MapLibreMap(
                    styleString: GoongMapConfig.styleUrl,
                    initialCameraPosition: CameraPosition(
                      target: initialTarget,
                      zoom: _driverPoint == null ? 13 : 16.5,
                    ),
                    onMapCreated: (controller) {
                      _mapController = controller;
                    },
                    onStyleLoadedCallback: () {
                      _styleReady = true;
                      unawaited(_redrawRoute());
                      final point = _driverPoint;
                      if (point != null) unawaited(_centerOn(point));
                    },
                    zoomGesturesEnabled: true,
                    scrollGesturesEnabled: true,
                    rotateGesturesEnabled: true,
                    tiltGesturesEnabled: true,
                    compassEnabled: true,
                    myLocationEnabled: false,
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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: scheme.primary.withValues(alpha: 0.15),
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
