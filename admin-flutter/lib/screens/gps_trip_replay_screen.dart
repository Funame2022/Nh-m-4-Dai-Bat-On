import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../services/api_service.dart';
import '../services/goong_map_config.dart';

class GpsTripReplayScreen extends StatefulWidget {
  final int tripId;
  final String routeName;

  const GpsTripReplayScreen({
    super.key,
    required this.tripId,
    required this.routeName,
  });

  @override
  State<GpsTripReplayScreen> createState() => _GpsTripReplayScreenState();
}

class _GpsTripReplayScreenState extends State<GpsTripReplayScreen> {
  static const int _maximumPlaybackGapSeconds = 120;

  late Future<Map<String, dynamic>> _future;
  MapLibreMapController? _controller;
  bool _styleReady = false;
  bool _playing = false;
  int _index = 0;
  int _totalPoints = 0;
  bool _sampled = false;
  String? _mapError;
  Timer? _timer;
  final List<Map<String, dynamic>> _points = [];
  final List<Line> _lines = [];
  final List<Circle> _circles = [];
  Circle? _vehicle;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final data = await ApiService.gpsTripHistory(widget.tripId);
    _totalPoints = int.tryParse(data['totalPoints']?.toString() ?? '') ?? 0;
    _sampled = data['sampled'] == true;
    _points
      ..clear()
      ..addAll(
        (data['points'] as List? ?? const [])
            .whereType<Map>()
            .map((raw) => Map<String, dynamic>.from(raw))
            .where(_isValidPoint),
      );
    return data;
  }

  bool _isValidPoint(Map<String, dynamic> point) {
    final latitude = double.tryParse(point['latitude']?.toString() ?? '');
    final longitude = double.tryParse(point['longitude']?.toString() ?? '');
    return latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180;
  }

  LatLng _position(Map<String, dynamic> point) => LatLng(
    double.parse(point['latitude'].toString()),
    double.parse(point['longitude'].toString()),
  );

  List<List<LatLng>> _segments() {
    final segments = <List<LatLng>>[];
    var current = <LatLng>[];
    DateTime? previousTime;
    for (final point in _points) {
      final time = DateTime.tryParse(point['recordedAt']?.toString() ?? '');
      if (previousTime != null &&
          time != null &&
          time.difference(previousTime).inSeconds >
              _maximumPlaybackGapSeconds) {
        if (current.length > 1) segments.add(current);
        current = [];
      }
      current.add(_position(point));
      previousTime = time;
    }
    if (current.length > 1) segments.add(current);
    return segments;
  }

  Future<void> _drawRoute() async {
    final controller = _controller;
    if (!mounted || !_styleReady || controller == null || _points.isEmpty) {
      return;
    }
    try {
      if (_lines.isNotEmpty) {
        await controller.removeLines(List<Line>.of(_lines));
        _lines.clear();
      }
      if (_circles.isNotEmpty) {
        await controller.removeCircles(List<Circle>.of(_circles));
        _circles.clear();
      }
      _vehicle = null;
      for (final segment in _segments()) {
        _lines.add(
          await controller.addLine(
            LineOptions(
              geometry: segment,
              lineColor: '#0B6E4F',
              lineWidth: 5,
              lineOpacity: 0.9,
              lineJoin: 'round',
            ),
          ),
        );
      }
      _circles.add(
        await controller.addCircle(
          CircleOptions(
            geometry: _position(_points.first),
            circleRadius: 7,
            circleColor: '#16A34A',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 2,
          ),
        ),
      );
      _circles.add(
        await controller.addCircle(
          CircleOptions(
            geometry: _position(_points.last),
            circleRadius: 7,
            circleColor: '#DC2626',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 2,
          ),
        ),
      );
      _vehicle = await controller.addCircle(
        CircleOptions(
          geometry: _position(_points[_index]),
          circleRadius: 10,
          circleColor: '#2563EB',
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 3,
        ),
      );
      await _fitRoute(controller);
      if (mounted) setState(() => _mapError = null);
    } catch (_) {
      if (mounted) {
        setState(() => _mapError = 'Không thể vẽ lộ trình GPS lên bản đồ.');
      }
    }
  }

  Future<void> _fitRoute(MapLibreMapController controller) async {
    if (_points.length < 2) {
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(_position(_points.first), 15),
      );
      return;
    }
    final positions = _points.map(_position).toList();
    final latitudes = positions.map((point) => point.latitude);
    final longitudes = positions.map((point) => point.longitude);
    await controller.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(
            latitudes.reduce(math.min),
            longitudes.reduce(math.min),
          ),
          northeast: LatLng(
            latitudes.reduce(math.max),
            longitudes.reduce(math.max),
          ),
        ),
        left: 32,
        top: 88,
        right: 32,
        bottom: 190,
      ),
    );
  }

  Future<void> _moveVehicle() async {
    final controller = _controller;
    final vehicle = _vehicle;
    if (!_styleReady ||
        controller == null ||
        vehicle == null ||
        _points.isEmpty) {
      return;
    }
    await controller.updateCircle(
      vehicle,
      CircleOptions(geometry: _position(_points[_index])),
    );
  }

  void _setIndex(int value) {
    if (_points.isEmpty) return;
    setState(() => _index = value.clamp(0, _points.length - 1));
    unawaited(_moveVehicle());
  }

  void _togglePlayback() {
    if (_playing) {
      _timer?.cancel();
      setState(() => _playing = false);
      return;
    }
    if (_points.length < 2) return;
    if (_index == _points.length - 1) _setIndex(0);
    setState(() => _playing = true);
    _timer = Timer.periodic(const Duration(milliseconds: 650), (timer) {
      if (!mounted || _index >= _points.length - 1) {
        timer.cancel();
        if (mounted) setState(() => _playing = false);
        return;
      }
      _setIndex(_index + 1);
    });
  }

  void _retry() {
    setState(() {
      _points.clear();
      _index = 0;
      _future = _load();
    });
  }

  String _timeLabel() {
    final value = _points[_index]['recordedAt']?.toString();
    final time = value == null ? null : DateTime.tryParse(value)?.toLocal();
    if (time == null) return 'Không rõ thời điểm';
    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}:'
        '${time.second.toString().padLeft(2, '0')}'
        ' · ${time.day.toString().padLeft(2, '0')}/'
        '${time.month.toString().padLeft(2, '0')}/${time.year}';
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Lịch sử GPS · ${widget.routeName}')),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Không tải được lịch sử GPS.'),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _retry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
              ],
            ),
          );
        }
        if (_points.isEmpty) {
          return const Center(
            child: Text('Chuyến này chưa có điểm GPS hợp lệ để phát lại.'),
          );
        }
        if (!GoongMapConfig.isConfigured) {
          return const Center(child: Text('Chưa cấu hình bản đồ Goong.'));
        }
        return Stack(
          children: [
            Positioned.fill(
              child: MapLibreMap(
                styleString: GoongMapConfig.styleUrl,
                initialCameraPosition: CameraPosition(
                  target: _position(_points.first),
                  zoom: 14,
                ),
                onMapCreated: (controller) => _controller = controller,
                onStyleLoadedCallback: () {
                  _styleReady = true;
                  unawaited(_drawRoute());
                },
                annotationOrder: const [
                  AnnotationType.line,
                  AnnotationType.circle,
                ],
                scrollGesturesEnabled: true,
                zoomGesturesEnabled: true,
                rotateGesturesEnabled: false,
                tiltGesturesEnabled: false,
              ),
            ),
            if (_mapError != null)
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Material(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_mapError!),
                  ),
                ),
              ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: SafeArea(
                top: false,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            IconButton(
                              tooltip: _playing ? 'Tạm dừng' : 'Phát lộ trình',
                              onPressed: _togglePlayback,
                              icon: Icon(
                                _playing ? Icons.pause : Icons.play_arrow,
                              ),
                            ),
                            Expanded(
                              child: Slider(
                                min: 0,
                                max: math.max(1, _points.length - 1).toDouble(),
                                value: _index.toDouble(),
                                onChanged: _points.length < 2
                                    ? null
                                    : (value) => _setIndex(value.round()),
                              ),
                            ),
                            Text('${_index + 1}/${_points.length}'),
                          ],
                        ),
                        Row(
                          children: [
                            const Icon(Icons.access_time, size: 16),
                            const SizedBox(width: 6),
                            Expanded(child: Text(_timeLabel())),
                            if (_sampled)
                              Text(
                                'Đã rút gọn $_totalPoints điểm',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
