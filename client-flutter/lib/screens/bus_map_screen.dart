import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../theme/app_theme.dart';
import '../widgets/bus_map_view.dart';

/// Màn hình bản đồ toàn màn hình theo dõi vị trí xe trường.
class BusMapScreen extends StatefulWidget {
  final String hoTen;
  final double? lat;
  final double? lng;
  final String? bienSo;
  final String? tenTuyen;
  final String? capNhatLuc;
  final double? doChinhXac;
  final List<List<LatLng>> routeSegments;
  final List<LatLng> stopPoints;
  final List<Map<String, dynamic>> stopDetails;

  const BusMapScreen({
    super.key,
    required this.hoTen,
    this.lat,
    this.lng,
    this.bienSo,
    this.tenTuyen,
    this.capNhatLuc,
    this.doChinhXac,
    this.routeSegments = const [],
    this.stopPoints = const [],
    this.stopDetails = const [],
  });

  @override
  State<BusMapScreen> createState() => _BusMapScreenState();
}

class _BusMapScreenState extends State<BusMapScreen> {
  MapLibreMapController? _mapController;
  static const LatLng _hcmCenter = LatLng(10.7769, 106.7009);

  bool get _hasGps => widget.lat != null && widget.lng != null;

  bool get _isInVietnam =>
      _hasGps &&
      widget.lat! >= 8.0 &&
      widget.lat! <= 24.0 &&
      widget.lng! >= 102.0 &&
      widget.lng! <= 110.0;

  void _moveTo(LatLng target, double zoom) {
    _mapController?.animateCamera(CameraUpdate.newLatLngZoom(target, zoom));
  }

  String _gpsText() {
    if (!_hasGps) return 'Xe chưa phát tín hiệu GPS hôm nay.';
    final accuracy = widget.doChinhXac == null
        ? ''
        : ' · sai số ±${widget.doChinhXac!.toStringAsFixed(0)}m';
    final updated = (widget.capNhatLuc == null || widget.capNhatLuc!.isEmpty)
        ? ''
        : ' · cập nhật ${widget.capNhatLuc}';
    return 'Biển số: ${widget.bienSo ?? 'N/A'}$accuracy$updated';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final busPoint = _hasGps ? LatLng(widget.lat!, widget.lng!) : _hcmCenter;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Bản đồ · ${widget.hoTen}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Về TP.HCM',
            icon: const Icon(Icons.location_city_rounded),
            onPressed: () => _moveTo(_hcmCenter, 13.5),
          ),
          if (_hasGps)
            IconButton(
              tooltip: 'Về vị trí xe',
              icon: const Icon(Icons.my_location_rounded),
              onPressed: () => _moveTo(busPoint, 15.5),
            ),
        ],
      ),
      body: Stack(
        children: [
          BusMapView(
            target: busPoint,
            zoom: _hasGps ? 15.0 : 13.0,
            showMarker: _hasGps,
            markerColor: scheme.primary,
            routeName: widget.tenTuyen,
            routeSegments: widget.routeSegments,
            stopPoints: widget.stopPoints,
            stopDetails: widget.stopDetails,
            fitPadding: const EdgeInsets.fromLTRB(40, 48, 40, 176),
            onMapCreated: (controller) => _mapController = controller,
          ),
          if (_hasGps && !_isInVietnam)
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(14),
                color: AppTheme.warmOrange,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Tọa độ GPS đang nằm ngoài Việt Nam.',
                          style: TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _moveTo(_hcmCenter, 13.5),
                        child: const Text(
                          'Xem TP.HCM',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20 + MediaQuery.paddingOf(context).bottom,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: _hasGps
                          ? Colors.green.withValues(alpha: 0.16)
                          : scheme.surfaceContainerHighest,
                      child: Icon(
                        _hasGps
                            ? Icons.gps_fixed_rounded
                            : Icons.gps_off_rounded,
                        color: _hasGps ? Colors.green : scheme.outline,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.tenTuyen ?? 'Xe đưa đón học sinh',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            _gpsText(),
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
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
