import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../services/goong_map_config.dart';
import '../services/route_stop_marker.dart';

String _hexColor(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

Color _colorFromHex(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  return Color((value ?? 0x0B6E4F) | 0xFF000000);
}

class BusMapView extends StatefulWidget {
  final LatLng target;
  final double zoom;
  final bool showMarker;
  final Color? markerColor;
  final String? routeName;
  final ValueChanged<MapLibreMapController>? onMapCreated;
  final List<List<LatLng>> routeSegments;
  final List<LatLng> stopPoints;
  final List<Map<String, dynamic>> stopDetails;
  final EdgeInsets fitPadding;

  const BusMapView({
    super.key,
    required this.target,
    required this.zoom,
    this.showMarker = true,
    this.markerColor,
    this.routeName,
    this.onMapCreated,
    this.routeSegments = const [],
    this.stopPoints = const [],
    this.stopDetails = const [],
    this.fitPadding = const EdgeInsets.all(32),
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
  final Map<String, int> _stopCircleIndices = {};
  final Map<String, int> _stopSymbolIndices = {};
  int? _selectedStopIndex;
  bool _styleReady = false;
  bool _hasFittedRoute = false;
  List<RouteMarkerPoint> _appliedStopOffsets = [];
  bool _relayoutRunning = false;
  bool _relayoutQueued = false;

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
    final geometryChanged =
        !_sameSegments(oldWidget.routeSegments, widget.routeSegments) ||
        !listEquals(oldWidget.stopPoints, widget.stopPoints);
    final detailsChanged = !_sameStopDetails(
      oldWidget.stopDetails,
      widget.stopDetails,
    );
    if (geometryChanged || detailsChanged) {
      if (geometryChanged) {
        _selectedStopIndex = null;
      } else if (_selectedStopIndex != null &&
          _selectedStopIndex! >= widget.stopPoints.length) {
        _selectedStopIndex = null;
      }
      unawaited(_syncRoute(fitCamera: geometryChanged || !_hasFittedRoute));
    }
  }

  bool _sameSegments(List<List<LatLng>> first, List<List<LatLng>> second) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (!listEquals(first[i], second[i])) return false;
    }
    return true;
  }

  bool _sameStopDetails(
    List<Map<String, dynamic>> first,
    List<Map<String, dynamic>> second,
  ) {
    if (first.length != second.length) return false;
    for (var i = 0; i < first.length; i++) {
      if (!mapEquals(first[i], second[i])) return false;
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

  Future<void> _syncRoute({required bool fitCamera}) async {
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
        _stopCircleIndices.clear();
      }
      if (_stopLabels.isNotEmpty) {
        await controller.removeSymbols(List<Symbol>.of(_stopLabels));
        _stopLabels.clear();
        _stopSymbolIndices.clear();
      }
      for (final points in widget.routeSegments) {
        if (points.length < 2) continue;
        final nextStopIndex = widget.stopDetails.indexWhere(
          (stop) => stop['trang_thai'] != 'DA_HOAN_THANH',
        );
        final isPast = nextStopIndex >= 0 && _routeLines.length < nextStopIndex;
        final isActive =
            nextStopIndex >= 0 && _routeLines.length == nextStopIndex;
        final line = await controller.addLine(
          LineOptions(
            geometry: points,
            lineColor: isActive
                ? '#0B6E4F'
                : isPast
                ? '#94A3B8'
                : '#64748B',
            lineWidth: isActive ? 6 : 5,
            lineOpacity: isActive ? 1 : 0.7,
            lineJoin: 'round',
          ),
        );
        _routeLines.add(line);
      }
      for (var i = 0; i < widget.stopPoints.length; i++) {
        final point = widget.stopPoints[i];
        final detail = i < widget.stopDetails.length
            ? widget.stopDetails[i]
            : null;
        final status = detail?['trang_thai']?.toString();
        final order = routeStopOrder(detail, i);
        final circle = await controller.addCircle(
          routeStopCircleOptions(
            point: point,
            order: order,
            status: status,
            selected: i == _selectedStopIndex,
          ),
        );
        _stopCircles.add(circle);
        _stopCircleIndices[circle.id] = i;
        final label = await controller.addSymbol(
          routeStopSymbolOptions(
            point: point,
            order: order,
            status: status,
            selected: i == _selectedStopIndex,
          ),
        );
        _stopLabels.add(label);
        _stopSymbolIndices[label.id] = i;
      }
      _appliedStopOffsets = List<RouteMarkerPoint>.filled(
        widget.stopPoints.length,
        const RouteMarkerPoint(0, 0),
      );
      final points = [
        ...widget.routeSegments.expand((segment) => segment),
        ...widget.stopPoints,
        if (widget.showMarker) widget.target,
      ];
      if (fitCamera && points.length > 1) {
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
            left: widget.fitPadding.left,
            top: widget.fitPadding.top,
            right: widget.fitPadding.right,
            bottom: widget.fitPadding.bottom,
          ),
        );
        _hasFittedRoute = true;
      }
      unawaited(_relayoutStopMarkers());
    } catch (_) {
      // Bản đồ có thể chưa sẵn sàng hoặc đã bị dispose.
    }
  }

  Future<void> _relayoutStopMarkers() async {
    if (!mounted ||
        !_styleReady ||
        _controller == null ||
        widget.stopPoints.isEmpty ||
        _stopCircles.length != widget.stopPoints.length ||
        _stopLabels.length != widget.stopPoints.length) {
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
    final controller = _controller;
    if (controller == null ||
        widget.stopPoints.length != _stopCircles.length ||
        widget.stopPoints.length != _stopLabels.length) {
      return;
    }
    try {
      final rawScreen = await controller.toScreenLocationBatch(
        widget.stopPoints,
      );
      if (!mounted || rawScreen.length != widget.stopPoints.length) return;
      final original = [
        for (final point in rawScreen)
          RouteMarkerPoint(point.x.toDouble(), point.y.toDouble()),
      ];
      final radii = <double>[];
      for (var i = 0; i < widget.stopPoints.length; i++) {
        final detail = i < widget.stopDetails.length
            ? widget.stopDetails[i]
            : null;
        radii.add(
          routeStopMarkerStyle(
            order: routeStopOrder(detail, i),
            status: detail?['trang_thai']?.toString(),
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
          display.add(widget.stopPoints[i]);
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

  String _stopStatusLabel(dynamic status) {
    switch (status?.toString()) {
      case 'DA_HOAN_THANH':
        return 'Đã hoàn thành';
      case 'SAP_DEN':
        return 'Xe sắp đến';
      case 'DU_KIEN':
        return 'Đang trên lộ trình';
      case 'CHUA_CO_UOC_TINH':
        return 'Chưa có ước tính';
      default:
        return 'Điểm dừng';
    }
  }

  String _mapSemanticsLabel() {
    final labels = <RouteStopLabelEntry>[];
    for (var i = 0; i < widget.stopPoints.length; i++) {
      final detail = i < widget.stopDetails.length
          ? widget.stopDetails[i]
          : null;
      final order = routeStopOrder(detail, i);
      final name = detail?['ten']?.toString().trim();
      labels.add(
        RouteStopLabelEntry(
          order: order,
          name: name == null || name.isEmpty ? 'Điểm $order' : name,
        ),
      );
    }
    return routeStopsSemanticsLabel(
      routeName: widget.routeName ?? 'tuyến',
      stops: labels,
    );
  }

  Widget _selectedStopCard(ColorScheme colors) {
    final index = _selectedStopIndex;
    if (index == null || index >= widget.stopPoints.length) {
      return const SizedBox.shrink();
    }
    final detail = index < widget.stopDetails.length
        ? widget.stopDetails[index]
        : const <String, dynamic>{};
    final order = routeStopOrder(detail, index);
    final name = detail['ten']?.toString().trim();
    final address = detail['dia_chi']?.toString().trim();
    final eta = detail['gio_den_du_kien']?.toString().trim();
    final minutes = detail['phut_con_lai'];
    final distance = detail['khoang_cach_m'];
    final status = detail['trang_thai'];
    final subtitle = <String>[
      _stopStatusLabel(status),
      if (eta != null && eta.isNotEmpty) 'Dự kiến $eta',
      if (minutes is num) '$minutes phút còn lại',
      if (distance is num) '${(distance / 1000).toStringAsFixed(1)} km',
    ].join(' · ');

    final style = routeStopMarkerStyle(
      order: order,
      status: status?.toString(),
      selected: true,
    );
    final displayName = name?.isNotEmpty == true ? name! : 'Điểm $order';
    return Positioned(
      left: 8,
      right: 8,
      bottom: 8,
      child: Semantics(
        container: true,
        label:
            'Điểm dừng số $order: $displayName. '
            '${_stopStatusLabel(status)}',
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(12),
          color: colors.surface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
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
                        '$order',
                        style: TextStyle(
                          color: _colorFromHex(style.textColor),
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Điểm số $order · $subtitle',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                      if (address?.isNotEmpty == true)
                        Text(
                          address!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng chi tiết điểm dừng',
                  onPressed: () => setState(() => _selectedStopIndex = null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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

    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Semantics(
          container: true,
          label: _mapSemanticsLabel(),
          child: MapLibreMap(
            styleString: GoongMapConfig.styleUrl,
            initialCameraPosition: CameraPosition(
              target: widget.target,
              zoom: widget.zoom,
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
              _controller = controller;
              controller.onCircleTapped.add((circle) {
                final index = _stopCircleIndices[circle.id];
                if (index != null && mounted) {
                  setState(() => _selectedStopIndex = index);
                }
              });
              controller.onSymbolTapped.add((symbol) {
                final index = _stopSymbolIndices[symbol.id];
                if (index != null && mounted) {
                  setState(() => _selectedStopIndex = index);
                }
              });
              widget.onMapCreated?.call(controller);
            },
            onStyleLoadedCallback: () {
              if (mounted) {
                setState(() => _styleReady = true);
              } else {
                _styleReady = true;
              }
              unawaited(_syncMarker());
              unawaited(_syncRoute(fitCamera: !_hasFittedRoute));
            },
            onCameraIdle: () => unawaited(_relayoutStopMarkers()),
            myLocationEnabled: false,
            compassEnabled: true,
            rotateGesturesEnabled: true,
            tiltGesturesEnabled: true,
            zoomGesturesEnabled: true,
            scrollGesturesEnabled: true,
          ),
        ),
        if (!_styleReady)
          IgnorePointer(
            child: Container(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.72),
              alignment: Alignment.center,
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  SizedBox(height: 8),
                  Text('Đang tải bản đồ...', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
        _selectedStopCard(colors),
      ],
    );
  }
}
