import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../services/goong_map_config.dart';
import '../services/route_geometry.dart';

class RouteIncidentMap extends StatefulWidget {
  final List<dynamic> baselineSegments;
  final List<dynamic> proposedSegments;

  const RouteIncidentMap({
    super.key,
    required this.baselineSegments,
    required this.proposedSegments,
  });

  @override
  State<RouteIncidentMap> createState() => _RouteIncidentMapState();
}

class _RouteIncidentMapState extends State<RouteIncidentMap> {
  MapLibreMapController? _controller;
  bool _styleReady = false;
  final List<Line> _lines = [];

  List<List<LatLng>> _decode(List<dynamic> rawSegments) {
    final result = <List<LatLng>>[];
    for (final raw in rawSegments) {
      if (raw is! String || raw.isEmpty) continue;
      try {
        final points = decodePolyline(raw);
        if (points.length > 1) result.add(points);
      } catch (_) {
        // Bỏ qua polyline hỏng, không tự nối điểm dừng bằng đường thẳng.
      }
    }
    return result;
  }

  Future<void> _draw() async {
    final controller = _controller;
    if (!mounted || !_styleReady || controller == null) return;
    final baseline = _decode(widget.baselineSegments);
    final proposed = _decode(widget.proposedSegments);
    try {
      if (_lines.isNotEmpty) {
        await controller.removeLines(List<Line>.of(_lines));
        _lines.clear();
      }
      for (final segment in baseline) {
        final line = await controller.addLine(
          LineOptions(
            geometry: segment,
            lineColor: '#64748B',
            lineWidth: 4,
            lineOpacity: 0.75,
            lineJoin: 'round',
          ),
        );
        _lines.add(line);
      }
      for (final segment in proposed) {
        final line = await controller.addLine(
          LineOptions(
            geometry: segment,
            lineColor: '#2563EB',
            lineWidth: 6,
            lineOpacity: 1,
            lineJoin: 'round',
          ),
        );
        _lines.add(line);
      }
    } catch (_) {
      // Bản đồ có thể đã đóng hoặc style chưa sẵn sàng.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!GoongMapConfig.isConfigured) {
      return const SizedBox(
        height: 100,
        child: Center(child: Text('Chưa cấu hình Goong Maptiles Key.')),
      );
    }
    final baseline = _decode(widget.baselineSegments);
    final proposed = _decode(widget.proposedSegments);
    final points = [...baseline.expand((e) => e), ...proposed.expand((e) => e)];
    final center = points.isNotEmpty
        ? points.first
        : const LatLng(10.7769, 106.7009);
    return SizedBox(
      height: 230,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: MapLibreMap(
          styleString: GoongMapConfig.styleUrl,
          initialCameraPosition: CameraPosition(target: center, zoom: 12.5),
          onMapCreated: (controller) {
            _controller = controller;
          },
          onStyleLoadedCallback: () {
            _styleReady = true;
            unawaited(_draw());
          },
          scrollGesturesEnabled: true,
          zoomGesturesEnabled: true,
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant RouteIncidentMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.baselineSegments != widget.baselineSegments ||
        oldWidget.proposedSegments != widget.proposedSegments) {
      unawaited(_draw());
    }
  }
}
