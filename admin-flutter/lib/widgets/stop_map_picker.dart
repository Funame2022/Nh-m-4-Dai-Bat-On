import 'dart:async';

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../services/api_service.dart';
import '../services/goong_map_config.dart';

const LatLng hcmCenter = LatLng(10.7769, 106.7009);

String _hexColor(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

class StopMapSelection {
  final LatLng position;
  final String? placeId;
  final String? address;

  const StopMapSelection({required this.position, this.placeId, this.address});

  static StopMapSelection? fromPlaceDetails(Map<String, dynamic> details) {
    final latitude = double.tryParse(details['viDo']?.toString() ?? '');
    final longitude = double.tryParse(details['kinhDo']?.toString() ?? '');
    if (latitude == null || longitude == null) return null;

    final placeId = details['placeId']?.toString().trim() ?? '';
    final address = details['diaChi']?.toString().trim() ?? '';
    return StopMapSelection(
      position: LatLng(latitude, longitude),
      placeId: placeId.isEmpty ? null : placeId,
      address: address.isEmpty ? null : address,
    );
  }

  bool get hasPlaceId => placeId != null && placeId!.trim().isNotEmpty;

  String get displayText {
    final diaChi = address?.trim() ?? '';
    if (diaChi.isNotEmpty) return diaChi;
    return 'Vị trí đã chọn trên bản đồ '
        '(${position.latitude.toStringAsFixed(6)}, '
        '${position.longitude.toStringAsFixed(6)})';
  }
}

typedef StopMapPicker = Future<StopMapSelection?> Function(
  BuildContext context, {
  double? initialLat,
  double? initialLng,
});

Future<StopMapSelection?> showStopMapPicker(
  BuildContext context, {
  double? initialLat,
  double? initialLng,
}) {
  final initial = (initialLat != null && initialLng != null)
      ? LatLng(initialLat, initialLng)
      : null;
  return Navigator.of(context).push<StopMapSelection>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _StopMapPickerPage(initial: initial),
    ),
  );
}

class _StopMapPickerPage extends StatefulWidget {
  final LatLng? initial;
  const _StopMapPickerPage({this.initial});

  @override
  State<_StopMapPickerPage> createState() => _StopMapPickerPageState();
}

class _StopMapPickerPageState extends State<_StopMapPickerPage> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  MapLibreMapController? _mapController;
  Circle? _selectedMarker;
  bool _mapReady = false;
  Timer? _searchDebounce;

  List<Map<String, dynamic>> _suggestions = [];
  bool _searching = false;
  String? _searchError;
  String? _sessionToken;
  int _searchRequest = 0;

  LatLng? _selected;
  String? _placeId;
  String? _address;
  bool _locating = false;
  String? _locationError;
  int _locationRequest = 0;

  LatLng get _mapCenter => _selected ?? widget.initial ?? hcmCenter;

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    _mapController = null;
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final query = value.trim();
    setState(() {
      _searchError = null;
      if (query.length < 3) {
        _suggestions = [];
        _searching = false;
      }
    });
    if (query.length < 3) return;
    _searchDebounce = Timer(
      const Duration(milliseconds: 500),
      () => _loadSuggestions(query),
    );
  }

  Future<void> _loadSuggestions(String query) async {
    final request = ++_searchRequest;
    final token = _sessionToken ??= DateTime.now().microsecondsSinceEpoch
        .toString();
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final center = _mapCenter;
      final result = await ApiService.goiYDiaDiem(
        query,
        sessionToken: token,
        viDo: center.latitude,
        kinhDo: center.longitude,
      );
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _suggestions = result.cast<Map<String, dynamic>>();
        _searching = false;
      });
    } catch (e) {
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _suggestions = [];
        _searching = false;
        _searchError = e.toString();
      });
    }
  }

  Future<void> _moveCamera(LatLng position, double zoom) async {
    final controller = _mapController;
    if (controller == null) return;
    await controller.animateCamera(CameraUpdate.newLatLngZoom(position, zoom));
  }

  Future<void> _changeZoom(double delta) async {
    final controller = _mapController;
    if (controller == null) return;
    await controller.animateCamera(CameraUpdate.zoomBy(delta));
  }

  void _onMapCreated(MapLibreMapController controller) {
    _mapController = controller;
    controller.onFeatureDrag.add((
      point,
      origin,
      current,
      delta,
      id,
      annotation,
      eventType,
    ) {
      if (annotation is Circle &&
          annotation.id == _selectedMarker?.id &&
          eventType == DragEventType.end) {
        _chooseMapPoint(current);
      }
    });
  }

  void _onStyleLoaded() {
    _mapReady = true;
    _syncSelectedMarker();
  }

  Future<void> _syncSelectedMarker() async {
    final controller = _mapController;
    final selected = _selected;
    if (!mounted || controller == null || !_mapReady || selected == null) {
      return;
    }
    try {
      if (_selectedMarker == null) {
        _selectedMarker = await controller.addCircle(
          CircleOptions(
            geometry: selected,
            circleRadius: 9,
            circleColor: '#E53935',
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 3,
            draggable: true,
          ),
        );
      } else {
        await controller.updateCircle(
          _selectedMarker!,
          CircleOptions(geometry: selected),
        );
      }
    } catch (_) {
      // MapLibre có thể chưa sẵn sàng trong lúc style đang tải lại.
    }
  }

  Future<void> _choosePlaceId(String placeId) async {
    _searchDebounce?.cancel();
    _searchFocus.unfocus();
    _searchRequest++;
    final request = ++_locationRequest;
    final truocDo = _selected == null
        ? null
        : StopMapSelection(
            position: _selected!,
            placeId: _placeId,
            address: _address,
          );
    setState(() {
      _suggestions = [];
      _searchError = null;
      _locating = true;
      _locationError = null;
      _placeId = null;
      _address = null;
      _sessionToken = null;
    });
    try {
      final data = await ApiService.layChiTietDiaDiem(placeId);
      if (!mounted || request != _locationRequest) return;
      final selection = StopMapSelection.fromPlaceDetails(data);
      if (selection == null) {
        throw const ApiException('Không lấy được vị trí của địa điểm này.');
      }
      setState(() {
        _selected = selection.position;
        _placeId = selection.placeId;
        _address = selection.address;
        _locating = false;
      });
      await _syncSelectedMarker();
      await _moveCamera(selection.position, 17);
    } catch (e) {
      if (!mounted || request != _locationRequest) return;
      setState(() {
        _selected = truocDo?.position;
        _placeId = truocDo?.placeId;
        _address = truocDo?.address;
        _locating = false;
        _locationError = e.toString();
      });
    }
  }

  Future<void> _chooseMapPoint(LatLng position) async {
    _searchDebounce?.cancel();
    _searchFocus.unfocus();
    _searchRequest++;
    final request = ++_locationRequest;
    setState(() {
      _selected = position;
      _placeId = null;
      _address = null;
      _suggestions = [];
      _searchError = null;
      _locating = true;
      _locationError = null;
    });
    await _syncSelectedMarker();
    try {
      final data = await ApiService.daoNguocToaDo(
        position.latitude,
        position.longitude,
      );
      if (!mounted || request != _locationRequest) return;
      final resolvedPlaceId = data['placeId']?.toString() ?? '';
      final address = data['diaChi']?.toString() ?? '';
      if (resolvedPlaceId.isEmpty && address.isEmpty) {
        throw const ApiException('Không tìm thấy địa điểm tại vị trí này.');
      }
      setState(() {
        _placeId = resolvedPlaceId.isEmpty ? null : resolvedPlaceId;
        _address = address.isNotEmpty ? address : null;
        _locating = false;
      });
    } catch (e) {
      if (!mounted || request != _locationRequest) return;
      setState(() {
        _locating = false;
        _placeId = null;
        _address = null;
        _locationError =
            'Không lấy được địa chỉ: $e. Bạn vẫn có thể dùng vị trí đã chọn.';
      });
    }
  }

  void _confirm() {
    final position = _selected;
    if (position == null || _locating) {
      return;
    }
    Navigator.pop(
      context,
      StopMapSelection(
        position: position,
        placeId: _placeId,
        address: _address,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final canConfirm = _selected != null && !_locating;
    final trangThaiViTri = _locating
        ? 'Đang xác định địa chỉ…'
        : _address ??
              _locationError ??
              (_selected == null
                  ? 'Chạm bản đồ, chọn biểu tượng địa điểm hoặc tìm kiếm để chọn vị trí'
                  : 'Vị trí đã chọn trên bản đồ '
                        '(${_selected!.latitude.toStringAsFixed(6)}, '
                        '${_selected!.longitude.toStringAsFixed(6)})');
    return Scaffold(
      appBar: AppBar(title: const Text('Chọn vị trí điểm dừng')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                onSubmitted: (value) {
                  _searchDebounce?.cancel();
                  if (value.trim().length >= 3) {
                    _loadSuggestions(value.trim());
                  }
                },
                decoration: InputDecoration(
                  hintText: 'Tìm địa điểm, địa chỉ hoặc địa danh',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searching
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Xóa tìm kiếm',
                          onPressed: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            setState(() {
                              _suggestions = [];
                              _searchError = null;
                              _searching = false;
                            });
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
            ),
            if (_searchError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  _searchError!,
                  style: TextStyle(color: colors.error, fontSize: 12),
                ),
              ),
            if (_suggestions.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: Material(
                  elevation: 2,
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _suggestions.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = _suggestions[index];
                      final text = item['text']?.toString() ?? '';
                      final placeId = item['placeId']?.toString() ?? '';
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.place_outlined),
                        title: Text(
                          text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: placeId.isEmpty
                            ? null
                            : () => _choosePlaceId(placeId),
                      );
                    },
                  ),
                ),
              ),
            Expanded(
              child: Stack(
                children: [
                  if (GoongMapConfig.isConfigured)
                    MapLibreMap(
                      styleString: GoongMapConfig.styleUrl,
                      initialCameraPosition: CameraPosition(
                        target: _mapCenter,
                        zoom: 15,
                      ),
                      onMapCreated: _onMapCreated,
                      onStyleLoadedCallback: _onStyleLoaded,
                      onMapClick: (_, coordinates) =>
                          _chooseMapPoint(coordinates),
                      featureTapsTriggersMapClick: true,
                      zoomGesturesEnabled: true,
                      scrollGesturesEnabled: true,
                      rotateGesturesEnabled: true,
                      tiltGesturesEnabled: true,
                      compassEnabled: true,
                      myLocationEnabled: false,
                    )
                  else
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Chưa cấu hình Goong Maptiles Key để hiển thị bản đồ.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                    ),
                  if (_locating)
                    const Center(child: CircularProgressIndicator()),
                  Positioned(
                    right: 12,
                    top: 12,
                    child: Material(
                      elevation: 3,
                      borderRadius: BorderRadius.circular(8),
                      color: colors.surface,
                      child: Column(
                        children: [
                          Tooltip(
                            message: 'Phóng to bản đồ',
                            child: IconButton(
                              onPressed: () => _changeZoom(1),
                              icon: const Icon(Icons.add),
                            ),
                          ),
                          const Divider(height: 1),
                          Tooltip(
                            message: 'Thu nhỏ bản đồ',
                            child: IconButton(
                              onPressed: () => _changeZoom(-1),
                              icon: const Icon(Icons.remove),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Material(
              elevation: 8,
              color: colors.surface,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.location_on_outlined, color: colors.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            trangThaiViTri,
                            key: const ValueKey('selected-stop-address'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: colors.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                    if (_locationError != null && _address != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 32),
                        child: Text(
                          _locationError!,
                          style: TextStyle(color: colors.error, fontSize: 12),
                        ),
                      ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: canConfirm ? _confirm : null,
                      icon: const Icon(Icons.check),
                      label: const Text('Dùng vị trí này'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showRouteStopsMap(BuildContext context, List<dynamic> stops) {
  return showDialog<void>(
    context: context,
    builder: (_) => _RouteStopsMapDialog(stops: stops),
  );
}

class _RouteStopsMapDialog extends StatefulWidget {
  final List<dynamic> stops;
  const _RouteStopsMapDialog({required this.stops});

  @override
  State<_RouteStopsMapDialog> createState() => _RouteStopsMapDialogState();
}

class _RouteStopsMapDialogState extends State<_RouteStopsMapDialog> {
  MapLibreMapController? _controller;
  final Map<String, String> _circleLabels = {};
  String? _selectedStopName;
  late final List<LatLng> _points;
  late final List<String> _names;

  @override
  void initState() {
    super.initState();
    final points = <LatLng>[];
    final names = <String>[];
    for (var i = 0; i < widget.stops.length; i++) {
      final raw = widget.stops[i];
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final lat = double.tryParse(item['vi_do']?.toString() ?? '');
      final lng = double.tryParse(item['kinh_do']?.toString() ?? '');
      if (lat == null || lng == null) continue;
      points.add(LatLng(lat, lng));
      names.add(
        item['ten']?.toString().trim().isNotEmpty == true
            ? item['ten'].toString().trim()
            : 'Điểm ${points.length}',
      );
    }
    _points = points;
    _names = names;
  }

  Future<void> _drawStops() async {
    final controller = _controller;
    if (!mounted || controller == null) return;
    try {
      final color = _hexColor(Theme.of(context).colorScheme.primary);
      if (_points.length > 1) {
        await controller.addLine(
          LineOptions(
            geometry: _points,
            lineColor: color,
            lineWidth: 4,
            lineJoin: 'round',
          ),
        );
      }
      for (var i = 0; i < _points.length; i++) {
        final circle = await controller.addCircle(
          CircleOptions(
            geometry: _points[i],
            circleRadius: 9,
            circleColor: color,
            circleStrokeColor: '#FFFFFF',
            circleStrokeWidth: 2,
          ),
        );
        _circleLabels[circle.id] = _names[i];
      }
    } catch (_) {
      // Bản đồ có thể đã đóng hoặc style chưa sẵn sàng.
    }
  }

  Future<void> _zoomBy(double delta) async {
    final controller = _controller;
    if (controller == null) return;
    await controller.animateCamera(CameraUpdate.zoomBy(delta));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final center = _points.isEmpty ? hcmCenter : _points.first;
    return AlertDialog(
      title: const Text('Bản đồ tuyến'),
      content: SizedBox(
        width: 420,
        height: 400,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            children: [
              if (GoongMapConfig.isConfigured)
                MapLibreMap(
                  styleString: GoongMapConfig.styleUrl,
                  initialCameraPosition: CameraPosition(
                    target: center,
                    zoom: 13,
                  ),
                  onMapCreated: (controller) {
                    _controller = controller;
                    controller.onCircleTapped.add((circle) {
                      final name = _circleLabels[circle.id];
                      if (name != null && mounted) {
                        setState(() => _selectedStopName = name);
                      }
                    });
                  },
                  onStyleLoadedCallback: _drawStops,
                  zoomGesturesEnabled: true,
                  scrollGesturesEnabled: true,
                  rotateGesturesEnabled: true,
                  tiltGesturesEnabled: true,
                  compassEnabled: true,
                  myLocationEnabled: false,
                )
              else
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Chưa cấu hình Goong Maptiles Key để hiển thị bản đồ.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ),
                ),
              if (_selectedStopName != null)
                Positioned(
                  left: 8,
                  right: 8,
                  top: 8,
                  child: Material(
                    elevation: 3,
                    borderRadius: BorderRadius.circular(8),
                    color: colors.surface,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Text(
                        _selectedStopName!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 10,
                top: 10,
                child: Material(
                  elevation: 3,
                  borderRadius: BorderRadius.circular(8),
                  color: colors.surface,
                  child: Column(
                    children: [
                      IconButton(
                        tooltip: 'Phóng to bản đồ',
                        onPressed: () => _zoomBy(1),
                        icon: const Icon(Icons.add),
                      ),
                      const Divider(height: 1),
                      IconButton(
                        tooltip: 'Thu nhỏ bản đồ',
                        onPressed: () => _zoomBy(-1),
                        icon: const Icon(Icons.remove),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
      ],
    );
  }
}
