import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../services/api_service.dart';
import '../services/goong_map_config.dart';
import '../services/route_geometry.dart';
import '../services/route_monitor_socket.dart';
import '../services/route_stop_marker.dart';

typedef RouteDirectionsLoader = Future<Map<String, dynamic>> Function({
  bool force,
});
typedef RouteStopsLoader = Future<List<dynamic>> Function();

Future<void> showRouteStopsMap(
  BuildContext context, {
  required int routeId,
  required String routeName,
  required Future<List<dynamic>> stopsFuture,
  required RouteDirectionsLoader loadDirections,
  RouteStopsLoader? reloadStops,
  Future<List<dynamic>>? tripsFuture,
  String direction = 'DON_SANG',
  String stopDirection = 'DON_SANG',
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => RouteStopsMapScreen(
        routeId: routeId,
        routeName: routeName,
        stopsFuture: stopsFuture,
        loadDirections: loadDirections,
        reloadStops: reloadStops,
        tripsFuture: tripsFuture,
        direction: direction,
        stopDirection: stopDirection,
      ),
    ),
  );
}

class RouteStopsMapScreen extends StatefulWidget {
  final int routeId;
  final String routeName;
  final Future<List<dynamic>> stopsFuture;
  final RouteDirectionsLoader loadDirections;
  final RouteStopsLoader? reloadStops;
  final Future<List<dynamic>>? tripsFuture;
  final String direction;
  final String stopDirection;

  const RouteStopsMapScreen({
    super.key,
    required this.routeId,
    required this.routeName,
    required this.stopsFuture,
    required this.loadDirections,
    this.reloadStops,
    this.tripsFuture,
    this.direction = 'DON_SANG',
    this.stopDirection = 'DON_SANG',
  });

  @override
  State<RouteStopsMapScreen> createState() => _RouteStopsMapScreenState();
}

class _RouteStopsMapScreenState extends State<RouteStopsMapScreen> {
  static const LatLng _hcmCenter = LatLng(10.7769, 106.7009);
  static const Duration _mapLoadTimeout = Duration(seconds: 18);

  MapLibreMapController? _controller;
  RouteMonitorSocket? _socket;
  Timer? _styleTimeout;
  bool _styleReady = false;
  bool _mapTimedOut = false;
  int _mapAttempt = 0;

  final List<Line> _lines = [];
  final List<Circle> _stopCircles = [];
  final List<Symbol> _stopSymbols = [];
  final Map<String, int> _circleStopIndices = {};
  final Map<String, int> _symbolStopIndices = {};
  Circle? _vehicleHalo;
  Circle? _vehicleCircle;
  Symbol? _vehicleLabel;

  List<List<LatLng>> _routeSegments = const [];
  List<_RouteStop> _stops = [];
  List<LatLng> _stopPoints = [];
  List<RouteMarkerPoint> _appliedStopOffsets = [];
  int? _selectedStopIndex;
  int _missingCoordinateCount = 0;

  bool _loadingStops = true;
  bool _loadingDirections = true;
  bool _loadingMonitor = true;
  String? _stopsError;
  String? _directionsError;
  String? _monitorError;
  String? _drawError;
  double? _distanceMeters;
  double? _durationSeconds;

  Map<String, dynamic>? _trip;
  Map<String, dynamic>? _fallbackTrip;
  LatLng? _vehiclePoint;
  String? _vehicleUpdatedAt;

  bool _hasFittedCamera = false;
  bool _drawing = false;
  bool _redrawQueued = false;
  bool _vehicleSyncQueued = false;
  bool _relayoutRunning = false;
  bool _relayoutQueued = false;

  int _stopsRequest = 0;
  int _directionsRequest = 0;
  int _monitorRequest = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadStops(widget.stopsFuture));
    unawaited(_loadDirections(force: false));
    final tripsFuture = widget.tripsFuture;
    if (tripsFuture != null) unawaited(_loadFallbackTrip(tripsFuture));
    unawaited(_loadMonitor());
    final socket = RouteMonitorSocket(onEvent: _onMonitorEvent);
    _socket = socket;
    socket.start();
    if (GoongMapConfig.isConfigured) _startStyleTimeout();
  }

  @override
  void didUpdateWidget(covariant RouteStopsMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stopsFuture != widget.stopsFuture) {
      unawaited(_loadStops(widget.stopsFuture));
    }
  }

  @override
  void dispose() {
    _styleTimeout?.cancel();
    _styleTimeout = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.dispose());
    super.dispose();
  }

  void _startStyleTimeout() {
    _styleTimeout?.cancel();
    _styleTimeout = Timer(_mapLoadTimeout, () {
      if (!mounted || _styleReady) return;
      setState(() => _mapTimedOut = true);
    });
  }

  Map<String, dynamic>? get _displayTrip => _trip ?? _fallbackTrip;

  Future<void> _loadStops(Future<List<dynamic>> future) async {
    final request = ++_stopsRequest;
    if (mounted) {
      setState(() {
        _loadingStops = true;
        _stopsError = null;
      });
    }
    try {
      final raw = await future;
      if (!mounted || request != _stopsRequest) return;
      final ordered = sortRouteStopsByOrder(raw);
      final stops = <_RouteStop>[];
      var missingCoordinates = 0;
      for (var i = 0; i < ordered.length; i++) {
        final item = ordered[i];
        final point = _pointOf(item);
        if (point == null) {
          missingCoordinates += 1;
          continue;
        }
        stops.add(
          _RouteStop(
            order: routeStopOrder(item, i),
            name: _stopName(item, i),
            point: point,
            status: item['trang_thai']?.toString(),
            address: (item['dia_chi'] ?? item['diaChi'])?.toString(),
          ),
        );
      }
      if (!mounted || request != _stopsRequest) return;
      setState(() {
        _stops = stops;
        _stopPoints = [for (final stop in stops) stop.point];
        _appliedStopOffsets = List<RouteMarkerPoint>.filled(
          _stopPoints.length,
          const RouteMarkerPoint(0, 0),
        );
        _missingCoordinateCount = missingCoordinates;
        _selectedStopIndex = null;
        _loadingStops = false;
        _hasFittedCamera = false;
      });
      await _requestFeatureDraw();
      await _fitCameraIfReady();
    } catch (error) {
      if (!mounted || request != _stopsRequest) return;
      setState(() {
        _loadingStops = false;
        _stopsError = error is ApiException
            ? error.message
            : 'Không tải được danh sách điểm dừng.';
      });
      await _fitCameraIfReady();
    }
  }

  Future<void> _loadDirections({required bool force}) async {
    final request = ++_directionsRequest;
    if (mounted) {
      setState(() {
        _loadingDirections = true;
        _directionsError = null;
      });
    }
    try {
      final data = await widget.loadDirections(force: force);
      if (!mounted || request != _directionsRequest) return;
      final rawSegments = data['segments'];
      final segments = <List<LatLng>>[];
      if (rawSegments is List) {
        for (final raw in rawSegments) {
          if (raw is! String || raw.isEmpty) continue;
          try {
            final points = decodePolyline(raw);
            if (points.length > 1) segments.add(points);
          } on FormatException {
            // Bỏ qua polyline hỏng, không tự nối điểm dừng bằng đường thẳng.
          }
        }
      }
      final hadSegments =
          rawSegments is List &&
          rawSegments.any((item) => item is String && item.isNotEmpty);
      if (hadSegments && segments.isEmpty) {
        throw const ApiException('Máy chủ trả về hình học tuyến không hợp lệ.');
      }
      if (!mounted || request != _directionsRequest) return;
      setState(() {
        _routeSegments = segments;
        _distanceMeters = (data['distanceMeters'] as num?)?.toDouble();
        _durationSeconds = (data['durationSeconds'] as num?)?.toDouble();
        _loadingDirections = false;
        _directionsError = null;
      });
      await _requestFeatureDraw();
      await _fitCameraIfReady();
    } catch (error) {
      if (!mounted || request != _directionsRequest) return;
      setState(() {
        _loadingDirections = false;
        _directionsError = error is ApiException
            ? error.message
            : 'Không tải được đường đi của tuyến.';
      });
      await _fitCameraIfReady();
    }
  }

  Future<void> _loadFallbackTrip(Future<List<dynamic>> future) async {
    try {
      final items = await future;
      if (!mounted) return;
      final match = _chooseTrip(items);
      if (match != null && _trip == null && mounted) {
        setState(() => _fallbackTrip = match);
      }
    } catch (_) {
      // Trạng thái dự phòng không chặn bản đồ nếu API chuyến lỗi.
    }
  }

  Future<void> _loadMonitor({bool silent = false}) async {
    final request = ++_monitorRequest;
    if (!silent && mounted) {
      setState(() => _loadingMonitor = true);
    }
    try {
      final items = await ApiService.monitor();
      if (!mounted || request != _monitorRequest) return;
      final match = _chooseTrip(items);
      _applyTrip(match ?? _fallbackTrip, fromMonitor: true);
      if (mounted) {
        setState(() {
          _loadingMonitor = false;
          _monitorError = null;
        });
      }
    } catch (error) {
      if (!mounted || request != _monitorRequest) return;
      setState(() {
        _loadingMonitor = false;
        _monitorError = error is ApiException
            ? error.message
            : 'Không tải được trạng thái chuyến.';
      });
    }
  }

  Map<String, dynamic>? _chooseTrip(List<dynamic> raw) {
    final matches = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final trip = Map<String, dynamic>.from(item);
      final routeId = int.tryParse(
        (trip['tuyen_id'] ?? trip['tuyenId'])?.toString() ?? '',
      );
      final direction = (trip['chieu'] ?? '').toString();
      if (routeId != widget.routeId || direction != widget.direction) {
        continue;
      }
      matches.add(trip);
    }
    if (matches.isEmpty) return null;
    return matches.firstWhere(
      (trip) => trip['trang_thai'] == 'DANG_CHAY',
      orElse: () => matches.first,
    );
  }

  void _applyTrip(Map<String, dynamic>? trip, {required bool fromMonitor}) {
    final point = _pointOf(trip);
    final updatedAt =
        trip?['vi_tri_cap_nhat_luc'] ??
        trip?['thoi_diem'] ??
        trip?['cap_nhat_luc'];
    if (!mounted) return;
    setState(() {
      if (fromMonitor) _trip = trip;
      if (point != null) {
        _vehiclePoint = point;
        _vehicleUpdatedAt = updatedAt?.toString();
      } else if (fromMonitor) {
        _vehiclePoint = null;
        _vehicleUpdatedAt = null;
      }
    });
    unawaited(_syncVehicleMarker());
  }

  void _onMonitorEvent(Map<String, dynamic> event) {
    final type = event['type']?.toString();
    if (type == 'reconnected') {
      unawaited(_loadMonitor(silent: true));
      return;
    }
    if (type != 'gps_updated') return;
    final data = event['data'];
    if (data is! Map || !mounted) return;
    final upd = Map<String, dynamic>.from(data);
    final tripId = int.tryParse((upd['chuyen_di_id'] ?? '').toString());
    final currentTripId = int.tryParse((_trip?['id'] ?? '').toString());
    if (tripId == null || currentTripId == null || tripId != currentTripId) {
      return;
    }
    final point = _pointOf(upd);
    if (point == null) return;
    setState(() {
      _trip = {
        ...?_trip,
        'vi_do': point.latitude,
        'kinh_do': point.longitude,
        if (upd['thoi_diem'] != null) 'vi_tri_cap_nhat_luc': upd['thoi_diem'],
      };
      _vehiclePoint = point;
      _vehicleUpdatedAt = upd['thoi_diem']?.toString();
    });
    unawaited(_syncVehicleMarker());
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

  Future<void> _requestFeatureDraw() async {
    if (!mounted || !_styleReady || _controller == null) return;
    if (_drawing) {
      _redrawQueued = true;
      return;
    }
    _drawing = true;
    try {
      do {
        _redrawQueued = false;
        if (!mounted || !_styleReady || _controller == null) break;
        await _drawFeaturesOnce();
      } while (_redrawQueued && mounted && _styleReady && _controller != null);
    } finally {
      _drawing = false;
    }
    if (_vehicleSyncQueued && mounted) {
      _vehicleSyncQueued = false;
      unawaited(_syncVehicleMarker());
    }
    if (_relayoutQueued && mounted) {
      _relayoutQueued = false;
      unawaited(_relayoutStopMarkers());
    }
  }

  Future<void> _clearFeatureAnnotations(
    MapLibreMapController controller,
  ) async {
    if (_lines.isNotEmpty) {
      try {
        await controller.removeLines(List<Line>.of(_lines));
      } catch (_) {}
      _lines.clear();
    }
    final circles = <Circle>[..._stopCircles, ?_vehicleHalo, ?_vehicleCircle];
    if (circles.isNotEmpty) {
      try {
        await controller.removeCircles(circles);
      } catch (_) {}
    }
    final symbols = <Symbol>[..._stopSymbols, ?_vehicleLabel];
    if (symbols.isNotEmpty) {
      try {
        await controller.removeSymbols(symbols);
      } catch (_) {}
    }
    _stopCircles.clear();
    _stopSymbols.clear();
    _circleStopIndices.clear();
    _symbolStopIndices.clear();
    _vehicleHalo = null;
    _vehicleCircle = null;
    _vehicleLabel = null;
  }

  Future<void> _drawFeaturesOnce() async {
    final controller = _controller;
    if (controller == null || !mounted || !_styleReady) return;
    try {
      await _clearFeatureAnnotations(controller);
      for (final segment in _routeSegments) {
        if (segment.length < 2) continue;
        final line = await controller.addLine(
          LineOptions(
            geometry: segment,
            lineColor: '#0B6E4F',
            lineWidth: 5,
            lineJoin: 'round',
            lineOpacity: 0.9,
          ),
        );
        _lines.add(line);
      }
      for (var i = 0; i < _stops.length; i++) {
        final stop = _stops[i];
        final point = _stopPoints[i];
        final circle = await controller.addCircle(
          routeStopCircleOptions(
            point: point,
            order: stop.order,
            status: stop.status,
            selected: i == _selectedStopIndex,
          ),
        );
        _stopCircles.add(circle);
        _circleStopIndices[circle.id] = i;
        final symbol = await controller.addSymbol(
          routeStopSymbolOptions(
            point: point,
            order: stop.order,
            status: stop.status,
            selected: i == _selectedStopIndex,
          ),
        );
        _stopSymbols.add(symbol);
        _symbolStopIndices[symbol.id] = i;
      }
      _appliedStopOffsets = List<RouteMarkerPoint>.filled(
        _stopPoints.length,
        const RouteMarkerPoint(0, 0),
      );
      await _drawVehicleMarkerDirect(controller);
      if (mounted) unawaited(_relayoutStopMarkers());
    } catch (_) {
      if (mounted) {
        setState(() => _drawError = 'Không thể vẽ tuyến đường lên bản đồ.');
      }
    }
  }

  Future<void> _syncVehicleMarker() async {
    final controller = _controller;
    if (controller == null || !mounted || !_styleReady) return;
    if (_drawing) {
      _vehicleSyncQueued = true;
      return;
    }
    try {
      if (_vehiclePoint == null) {
        final circles = <Circle>[?_vehicleHalo, ?_vehicleCircle];
        if (circles.isNotEmpty) await controller.removeCircles(circles);
        final label = _vehicleLabel;
        if (label != null) await controller.removeSymbol(label);
        _vehicleHalo = null;
        _vehicleCircle = null;
        _vehicleLabel = null;
        return;
      }
      await _drawVehicleMarkerDirect(controller);
    } catch (_) {
      // Bản đồ có thể đã đóng hoặc style đang tải lại.
    }
  }

  Future<void> _drawVehicleMarkerDirect(
    MapLibreMapController controller,
  ) async {
    final point = _vehiclePoint;
    if (point == null) return;
    if (_vehicleHalo == null) {
      _vehicleHalo = await controller.addCircle(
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
        _vehicleHalo!,
        CircleOptions(geometry: point),
      );
    }
    if (_vehicleCircle == null) {
      _vehicleCircle = await controller.addCircle(
        CircleOptions(
          geometry: point,
          circleRadius: 14.5,
          circleColor: '#2563EB',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 3,
        ),
      );
    } else {
      await controller.updateCircle(
        _vehicleCircle!,
        CircleOptions(geometry: point),
      );
    }
    if (_vehicleLabel == null) {
      _vehicleLabel = await controller.addSymbol(
        SymbolOptions(
          geometry: point,
          textField: 'Xe',
          textSize: 10.5,
          textColor: '#FFFFFF',
          textHaloColor: '#2563EB',
          textHaloWidth: 1,
          textAnchor: 'center',
          fontNames: routeStopMapFonts,
          zIndex: 2000,
        ),
      );
    } else {
      await controller.updateSymbol(
        _vehicleLabel!,
        SymbolOptions(geometry: point),
      );
    }
  }

  Future<void> _relayoutStopMarkers() async {
    if (!mounted ||
        !_styleReady ||
        _controller == null ||
        _stops.isEmpty ||
        _drawing) {
      if (_drawing) _relayoutQueued = true;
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

  Future<void> _relayoutStopMarkersOnce() async {
    final controller = _controller;
    if (controller == null ||
        _stops.isEmpty ||
        _stopCircles.length != _stops.length ||
        _stopSymbols.length != _stops.length ||
        _stopPoints.length != _stops.length) {
      return;
    }
    try {
      final rawScreen = await controller.toScreenLocationBatch(_stopPoints);
      if (!mounted || rawScreen.length != _stopPoints.length) return;
      final original = [
        for (final point in rawScreen)
          RouteMarkerPoint(point.x.toDouble(), point.y.toDouble()),
      ];
      final radii = [
        for (var i = 0; i < _stops.length; i++)
          routeStopMarkerStyle(
            order: _stops[i].order,
            status: _stops[i].status,
          ).radius,
      ];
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
          _stopCircles.length != display.length ||
          _stopSymbols.length != display.length) {
        return;
      }
      for (var i = 0; i < display.length; i++) {
        await controller.updateCircle(
          _stopCircles[i],
          CircleOptions(geometry: display[i]),
        );
        await controller.updateSymbol(
          _stopSymbols[i],
          SymbolOptions(geometry: display[i]),
        );
      }
      _appliedStopOffsets = offsets;
    } catch (_) {
      // Giữ vị trí gốc nếu thiết bị không hỗ trợ chiếu tọa độ màn hình.
    }
  }

  Future<void> _fitCameraIfReady() async {
    final controller = _controller;
    if (!mounted ||
        !_styleReady ||
        controller == null ||
        _hasFittedCamera ||
        _loadingStops ||
        _loadingDirections) {
      return;
    }
    final points = <LatLng>[
      ..._routeSegments.expand((segment) => segment),
      ..._stopPoints,
      ?_vehiclePoint,
    ];
    if (points.isEmpty) {
      _hasFittedCamera = true;
      return;
    }
    _hasFittedCamera = true;
    final latitudes = points.map((point) => point.latitude);
    final longitudes = points.map((point) => point.longitude);
    final bounds = LatLngBounds(
      southwest: LatLng(
        latitudes.reduce((a, b) => a < b ? a : b),
        longitudes.reduce((a, b) => a < b ? a : b),
      ),
      northeast: LatLng(
        latitudes.reduce((a, b) => a > b ? a : b),
        longitudes.reduce((a, b) => a > b ? a : b),
      ),
    );
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final compact = size.height < 480;
    var top = (compact ? 68 : 100) + padding.top;
    var bottom = (compact ? 96 : 160) + padding.bottom;
    final available = math.max(24.0, size.height - 128);
    if (top + bottom > available) {
      final factor = available / (top + bottom);
      top *= factor;
      bottom *= factor;
    }
    try {
      await controller.animateCamera(
        CameraUpdate.newLatLngBounds(
          bounds,
          left: 28,
          top: top,
          right: 52,
          bottom: bottom,
        ),
      );
    } catch (_) {
      // Camera sẽ giữ vị trí mặc định nếu bản đồ chưa sẵn sàng.
    }
  }

  void _onStyleLoaded() {
    if (!mounted) return;
    _styleTimeout?.cancel();
    _styleTimeout = null;
    setState(() {
      _styleReady = true;
      _mapTimedOut = false;
      _drawError = null;
    });
    unawaited(_requestFeatureDraw());
    unawaited(_fitCameraIfReady());
  }

  Future<void> _retryMap() async {
    _styleTimeout?.cancel();
    _styleReady = false;
    _mapTimedOut = false;
    _drawError = null;
    _controller = null;
    _lines.clear();
    _stopCircles.clear();
    _stopSymbols.clear();
    _circleStopIndices.clear();
    _symbolStopIndices.clear();
    _vehicleHalo = null;
    _vehicleCircle = null;
    _vehicleLabel = null;
    setState(() => _mapAttempt += 1);
    _startStyleTimeout();
  }

  Future<void> _retryStops() async {
    final loader =
        widget.reloadStops ??
        () => ApiService.list(
          '/api/quan-ly/tuyen/${widget.routeId}/diem-dung'
          '?chieu=${widget.stopDirection}',
        );
    await _loadStops(loader());
  }

  Future<void> _zoomBy(double delta) async {
    final controller = _controller;
    if (controller == null || !_styleReady) return;
    await controller.animateCamera(CameraUpdate.zoomBy(delta));
  }

  Future<void> _goToVehicle() async {
    final point = _vehiclePoint;
    final controller = _controller;
    if (point == null || controller == null || !_styleReady) return;
    await controller.animateCamera(CameraUpdate.newLatLngZoom(point, 16.5));
  }

  Future<void> _fitAllRoute() async {
    final controller = _controller;
    if (controller == null || !_styleReady) return;
    _hasFittedCamera = false;
    await _fitCameraIfReady();
  }

  void _selectStop(String id, {required bool fromSymbol}) {
    final index = fromSymbol ? _symbolStopIndices[id] : _circleStopIndices[id];
    if (index == null || index < 0 || index >= _stops.length || !mounted) {
      return;
    }
    setState(() => _selectedStopIndex = index);
    unawaited(_updateStopSelectionStyle());
  }

  void _clearStopSelection() {
    if (_selectedStopIndex == null || !mounted) return;
    setState(() => _selectedStopIndex = null);
    unawaited(_updateStopSelectionStyle());
  }

  Future<void> _updateStopSelectionStyle() async {
    final controller = _controller;
    if (controller == null ||
        !mounted ||
        !_styleReady ||
        _drawing ||
        _stopCircles.length != _stops.length ||
        _stopSymbols.length != _stops.length) {
      return;
    }
    try {
      for (var i = 0; i < _stops.length; i++) {
        final stop = _stops[i];
        final selected = i == _selectedStopIndex;
        final style = routeStopMarkerStyle(
          order: stop.order,
          status: stop.status,
          selected: selected,
        );
        await controller.updateCircle(
          _stopCircles[i],
          CircleOptions(
            circleStrokeColor: style.strokeColor,
            circleStrokeWidth: style.strokeWidth,
          ),
        );
        await controller.updateSymbol(
          _stopSymbols[i],
          SymbolOptions(
            textSize: style.textSize,
            textColor: style.textColor,
            textHaloColor: style.fillColor,
            textHaloWidth: 1,
            textAnchor: 'center',
            fontNames: routeStopMapFonts,
            zIndex: style.zIndex,
          ),
        );
      }
    } catch (_) {
      // Giữ marker hiện tại nếu bản đồ vừa đóng.
    }
  }

  String? _routeSummary() {
    final parts = <String>[];
    if (_distanceMeters != null) {
      final distance = _distanceMeters!;
      parts.add(
        distance >= 1000
            ? '${(distance / 1000).toStringAsFixed(1)} km'
            : '${distance.round()} m',
      );
    }
    if (_durationSeconds != null) {
      parts.add('${(_durationSeconds! / 60).ceil()} phút');
    }
    parts.add('${_stops.length} điểm dừng');
    return parts.join(' · ');
  }

  String _mapSemanticsLabel() {
    return routeStopsSemanticsLabel(
      routeName: widget.routeName,
      stops: [
        for (final stop in _stops)
          RouteStopLabelEntry(order: stop.order, name: stop.name),
      ],
    );
  }

  String _stopStatusLabel(String? status) {
    switch (status?.toUpperCase()) {
      case 'DA_HOAN_THANH':
      case 'DA_QUA':
        return 'Đã qua';
      case 'SAP_DEN':
      case 'DA_DEN':
        return 'Sắp đến';
      default:
        return 'Theo lộ trình';
    }
  }

  String _tripStatusLabel(Map<String, dynamic>? trip) {
    if (trip == null) return 'Chưa có chuyến';
    switch (trip['trang_thai']?.toString()) {
      case 'CHUA_CHAY':
        return 'Chưa chạy';
      case 'DANG_CHAY':
        return 'Đang chạy';
      case 'HOAN_THANH':
        return 'Hoàn thành';
      default:
        return trip['trang_thai']?.toString() ?? 'Chưa có chuyến';
    }
  }

  String _directionLabel(String direction) =>
      direction == 'TRA_CHIEU' ? 'Trả chiều' : 'Đón sáng';

  String _formatTime(dynamic raw) {
    if (raw == null) return '—';
    final parsed = DateTime.tryParse(raw.toString())?.toLocal();
    if (parsed == null) return raw.toString();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(parsed.hour)}:${two(parsed.minute)}:${two(parsed.second)}';
  }

  Color _colorFromHex(String hex) {
    final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    return Color((value ?? 0x0B6E4F) | 0xFF000000);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final configured = GoongMapConfig.isConfigured;
    final size = MediaQuery.sizeOf(context);
    final compact = size.height < 480;
    return Scaffold(
      backgroundColor: scheme.surfaceContainerHighest,
      body: Stack(
        children: [
          Positioned.fill(child: _buildMapArea(configured, scheme)),
          Positioned.fill(
            child: SafeArea(
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: _buildTopBar(scheme),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 72, right: 12),
                      child: _buildMapControls(configured, scheme, compact),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: compact ? 520 : 720,
                        ),
                        child: _buildBottomCard(scheme),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(child: _buildMapStatus(configured, scheme)),
        ],
      ),
    );
  }

  Widget _buildMapArea(bool configured, ColorScheme scheme) {
    if (!configured) {
      return Container(color: scheme.surfaceContainerHighest);
    }
    final target = _stopPoints.isNotEmpty
        ? _stopPoints.first
        : _routeSegments.isNotEmpty
        ? _routeSegments.first.first
        : _hcmCenter;
    return Semantics(
      container: true,
      label: _mapSemanticsLabel(),
      child: MapLibreMap(
        key: ValueKey('route-stops-map-$_mapAttempt'),
        styleString: GoongMapConfig.styleUrl,
        initialCameraPosition: CameraPosition(target: target, zoom: 13.0),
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
          _controller = controller;
          controller.onCircleTapped.add((circle) {
            _selectStop(circle.id, fromSymbol: false);
          });
          controller.onSymbolTapped.add((symbol) {
            _selectStop(symbol.id, fromSymbol: true);
          });
        },
        onStyleLoadedCallback: _onStyleLoaded,
        onCameraIdle: () => unawaited(_relayoutStopMarkers()),
        zoomGesturesEnabled: true,
        scrollGesturesEnabled: true,
        rotateGesturesEnabled: true,
        tiltGesturesEnabled: true,
        compassEnabled: true,
        myLocationEnabled: false,
      ),
    );
  }

  Widget _buildTopBar(ColorScheme scheme) {
    final trip = _displayTrip;
    final status = _loadingMonitor && trip == null
        ? 'Đang tải…'
        : _tripStatusLabel(trip);
    final active = trip?['trang_thai'] == 'DANG_CHAY';
    return Material(
      elevation: 3,
      color: scheme.surface.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(16),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Đóng bản đồ',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.routeName.trim().isEmpty
                      ? 'Bản đồ tuyến'
                      : widget.routeName.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                Text(
                  'Bản đồ tuyến · ${_directionLabel(widget.direction)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 126),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: active
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                status,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: active
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildMapControls(bool configured, ColorScheme scheme, bool compact) {
    final canUse = configured && _styleReady && _controller != null;
    Widget button({
      required String tooltip,
      required IconData icon,
      required VoidCallback? onPressed,
    }) => IconButton(
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      onPressed: onPressed,
      icon: Icon(icon, size: 21),
    );
    return Material(
      key: const ValueKey('route-map-controls'),
      elevation: 3,
      color: scheme.surface.withValues(alpha: 0.95),
      borderRadius: BorderRadius.circular(12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(
            tooltip: 'Phóng to bản đồ',
            icon: Icons.add,
            onPressed: canUse ? () => _zoomBy(1) : null,
          ),
          Container(
            width: 1,
            height: 24,
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
          button(
            tooltip: 'Thu nhỏ bản đồ',
            icon: Icons.remove,
            onPressed: canUse ? () => _zoomBy(-1) : null,
          ),
          if (!compact && canUse) ...[
            Container(
              width: 1,
              height: 24,
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
            button(
              tooltip: 'Xem toàn tuyến',
              icon: Icons.fit_screen_outlined,
              onPressed: _fitAllRoute,
            ),
          ],
          if (canUse && _vehiclePoint != null) ...[
            Container(
              width: 1,
              height: 24,
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
            button(
              tooltip: 'Về vị trí xe',
              icon: Icons.my_location_rounded,
              onPressed: _goToVehicle,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMapStatus(bool configured, ColorScheme scheme) {
    if (!configured) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Material(
            elevation: 2,
            borderRadius: BorderRadius.circular(16),
            color: scheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.map_outlined, color: scheme.primary, size: 30),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      'Chưa cấu hình Goong Maptiles Key để hiển thị bản đồ.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (_mapTimedOut) {
      return Center(
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_off_rounded, color: scheme.error, size: 32),
                const SizedBox(height: 8),
                const Text(
                  'Không thể tải bản đồ.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  'Kiểm tra kết nối mạng rồi thử lại.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _retryMap,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại bản đồ'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (!_styleReady || _loadingStops) {
      return Center(
        child: Material(
          elevation: 2,
          borderRadius: BorderRadius.circular(14),
          color: scheme.surface.withValues(alpha: 0.96),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
                const SizedBox(width: 10),
                Text(
                  _loadingStops
                      ? 'Đang tải điểm dừng...'
                      : 'Đang tải bản đồ...',
                  style: TextStyle(color: scheme.onSurface),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildBottomCard(ColorScheme scheme) {
    final selected = _selectedStopIndex;
    if (selected != null && selected >= 0 && selected < _stops.length) {
      final stop = _stops[selected];
      final style = routeStopMarkerStyle(
        order: stop.order,
        status: stop.status,
        selected: true,
      );
      return Semantics(
        container: true,
        label:
            'Điểm dừng số ${stop.order}: ${stop.name}. '
            '${_stopStatusLabel(stop.status)}',
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(16),
          color: scheme.surface.withValues(alpha: 0.97),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _colorFromHex(style.fillColor),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _colorFromHex(style.strokeColor),
                      width: 2,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Text(
                        '${stop.order}',
                        style: TextStyle(
                          color: _colorFromHex(style.textColor),
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stop.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        'Điểm số ${stop.order} · ${_stopStatusLabel(stop.status)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                      if (stop.address != null &&
                          stop.address!.trim().isNotEmpty)
                        Text(
                          stop.address!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng chi tiết điểm dừng',
                  onPressed: _clearStopSelection,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final trip = _displayTrip;
    final vehicleText = _vehiclePoint != null
        ? 'Xe${(trip?['bien_so']?.toString().trim().isNotEmpty ?? false) ? ' ${trip!['bien_so']}' : ''}'
              ' · GPS ${_formatTime(_vehicleUpdatedAt)}'
        : _loadingMonitor
        ? 'Đang tải vị trí xe...'
        : _monitorError != null
        ? 'Không tải được vị trí xe.'
        : 'Xe chưa có tín hiệu GPS.';
    final summary = _routeSummary();
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(16),
      color: scheme.surface.withValues(alpha: 0.97),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_loadingDirections)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (_drawError != null)
              _errorLine(
                _drawError!,
                scheme,
                onRetry: _retryMap,
                label: 'Thử lại',
              ),
            if (_stopsError != null)
              _errorLine(
                _stopsError!,
                scheme,
                onRetry: _retryStops,
                label: 'Thử lại',
              ),
            if (_directionsError != null)
              _errorLine(
                _directionsError!,
                scheme,
                onRetry: () => unawaited(_loadDirections(force: true)),
                label: 'Thử lại đường đi',
              ),
            if (_monitorError != null && _vehiclePoint == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'Không tải được vị trí xe; vẫn hiển thị tuyến và điểm dừng.',
                  style: TextStyle(color: scheme.error, fontSize: 12),
                ),
              ),
            Row(
              children: [
                Icon(Icons.route_outlined, size: 17, color: scheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _loadingStops
                        ? 'Đang tải điểm dừng...'
                        : _stopsError != null
                        ? 'Chưa tải được điểm dừng.'
                        : summary ?? 'Tuyến chưa có điểm dừng.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.directions_bus_outlined,
                  size: 17,
                  color: scheme.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    vehicleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            if (_missingCoordinateCount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '$_missingCoordinateCount điểm dừng chưa có tọa độ hợp lệ.',
                  style: TextStyle(color: scheme.error, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _errorLine(
    String message,
    ColorScheme scheme, {
    required VoidCallback onRetry,
    required String label,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 17, color: scheme.error),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.error, fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
            ),
            child: Text(label),
          ),
        ],
      ),
    );
  }
}

class _RouteStop {
  final int order;
  final String name;
  final LatLng point;
  final String? status;
  final String? address;

  const _RouteStop({
    required this.order,
    required this.name,
    required this.point,
    this.status,
    this.address,
  });
}

LatLng? _pointOf(Map<String, dynamic>? data) {
  if (data == null) return null;
  final lat = double.tryParse(
    (data['vi_do'] ?? data['viDo'])?.toString().trim() ?? '',
  );
  final lng = double.tryParse(
    (data['kinh_do'] ?? data['kinhDo'])?.toString().trim() ?? '',
  );
  if (lat == null ||
      lng == null ||
      !lat.isFinite ||
      !lng.isFinite ||
      lat < -90 ||
      lat > 90 ||
      lng < -180 ||
      lng > 180) {
    return null;
  }
  return LatLng(lat, lng);
}

String _stopName(Map<String, dynamic> stop, int index) {
  final name = (stop['ten'] ?? stop['name'])?.toString().trim();
  return name != null && name.isNotEmpty ? name : 'Điểm ${index + 1}';
}
