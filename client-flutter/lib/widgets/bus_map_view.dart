import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../services/goong_map_config.dart';

String _hexColor(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

class BusMapView extends StatefulWidget {
  final LatLng target;
  final double zoom;
  final bool showMarker;
  final Color? markerColor;
  final ValueChanged<MapLibreMapController>? onMapCreated;
  final List<List<LatLng>> routeSegments;
  final List<LatLng> stopPoints;

  const BusMapView({
    super.key,
    required this.target,
    required this.zoom,
    this.showMarker = true,
    this.markerColor,
    this.onMapCreated,
    this.routeSegments = const [],
    this.stopPoints = const [],
  });

  @override
  State<BusMapView> createState() => _BusMapViewState();
}

class _BusMapViewState extends State<BusMapView> {
  MapLibreMapController? _controller;
  Circle? _marker;
  final List<Line> _routeLines = [];
  final List<Circle> _stopCircles = [];
  final List<Symbol> _stopLabels = [];
  bool _styleReady = false;

  @override
  void didUpdateWidget(covariant BusMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target != widget.target) {
      final controller = _controller;
      if (controller != null) {
        controller.animateCamera(
          CameraUpdate.newLatLngZoom(widget.target, widget.zoom),
        );
      }
    }
    if (oldWidget.target != widget.target ||
        oldWidget.showMarker != widget.showMarker ||
        oldWidget.markerColor != widget.markerColor) {
      _syncMarker();
    }
    if (!_sameSegments(oldWidget.routeSegments, widget.routeSegments) ||
        !listEquals(oldWidget.stopPoints, widget.stopPoints)) {
      _syncRoute();
    }
  }

  bool _sameSegments(List<List<LatLng>> first, List<List<LatLng>> second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (!listEquals(first[i], second[i])) return false;
    }
    return true;
  }

  Future<void> _syncMarker() async {
    final controller = _controller;
    if (!mounted || !_styleReady || controller == null) return;
    try {
      if (!widget.showMarker) {
        final marker = _marker;
        if (marker != null) {
          _marker = null;
          await controller.removeCircle(marker);
        }
        return;
      }
      final color = _hexColor(
        widget.markerColor ?? Theme.of(context).colorScheme.primary,
      );
      if (_marker == null) {
        _marker = await controller.addCircle(
          CircleOptions(
            geometry: widget.target,
            circleRadius: 10,
            circleColor: color,
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
          ),
        );
      } else {
        await controller.updateCircle(
          _marker!,
          CircleOptions(geometry: widget.target, circleColor: color),
        );
      }
    } catch (_) {
      // Bản đồ có thể đã bị dispose hoặc style chưa sẵn sàng.
    }
  }

  Future<void> _syncRoute() async {
    final controller = _controller;
    if (!mounted || !_styleReady || controller == null) return;
    try {
      if (_routeLines.isNotEmpty) {
        await controller.removeLines(List<Line>.of(_routeLines));
        _routeLines.clear();
      }
      if (_stopCircles.isNotEmpty) {
        await controller.removeCircles(List<Circle>.of(_stopCircles));
        _stopCircles.clear();
      }
      if (_stopLabels.isNotEmpty) {
        await controller.removeSymbols(List<Symbol>.of(_stopLabels));
        _stopLabels.clear();
      }
      for (final points in widget.routeSegments) {
        if (points.length < 2) continue;
        final line = await controller.addLine(
          LineOptions(
            geometry: points,
            lineColor: '#0B6E4F',
            lineWidth: 5,
            lineOpacity: 0.85,
            lineJoin: 'round',
          ),
        );
        _routeLines.add(line);
      }
      for (var i = 0; i < widget.stopPoints.length; i++) {
        final point = widget.stopPoints[i];
        final circle = await controller.addCircle(
          CircleOptions(
            geometry: point,
            circleRadius: 9,
            circleColor: '#F59E0B',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
          ),
        );
        _stopCircles.add(circle);
        final label = await controller.addSymbol(
          SymbolOptions(
            geometry: point,
            textField: '${i + 1}',
            textSize: 10,
            textColor: '#FFFFFF',
            textHaloColor: '#0F172A',
            textHaloWidth: 1,
            textAnchor: 'center',
          ),
        );
        _stopLabels.add(label);
      }
      final points = [
        ...widget.routeSegments.expand((segment) => segment),
        ...widget.stopPoints,
        if (widget.showMarker) widget.target,
      ];
      if (points.length > 1) {
        final latitudes = points.map((point) => point.latitude);
        final longitudes = points.map((point) => point.longitude);
        await controller.animateCamera(
          CameraUpdate.newLatLngBounds(
            LatLngBounds(
              southwest: LatLng(
                latitudes.reduce((a, b) => a < b ? a : b),
                longitudes.reduce((a, b) => a < b ? a : b),
              ),
              northeast: LatLng(
                latitudes.reduce((a, b) => a > b ? a : b),
                longitudes.reduce((a, b) => a > b ? a : b),
              ),
            ),
            left: 32,
            top: 32,
            right: 32,
            bottom: 32,
          ),
        );
      }
    } catch (_) {
      // Bản đồ có thể chưa sẵn sàng hoặc đã bị dispose.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!GoongMapConfig.isConfigured) {
      return Container(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: const Text(
          'Chưa cấu hình Goong Maptiles Key để hiển thị bản đồ.',
          textAlign: TextAlign.center,
        ),
      );
    }

    return MapLibreMap(
      styleString: GoongMapConfig.styleUrl,
      initialCameraPosition: CameraPosition(
        target: widget.target,
        zoom: widget.zoom,
      ),
      onMapCreated: (controller) {
        _controller = controller;
        widget.onMapCreated?.call(controller);
      },
      onStyleLoadedCallback: () {
        _styleReady = true;
        _syncMarker();
        _syncRoute();
      },
      myLocationEnabled: false,
      compassEnabled: true,
      rotateGesturesEnabled: true,
      tiltGesturesEnabled: true,
      zoomGesturesEnabled: true,
      scrollGesturesEnabled: true,
    );
  }
}
