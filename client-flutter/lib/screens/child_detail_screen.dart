import 'dart:async';

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/api_service.dart';
import '../services/parent_tracking_socket.dart';
import '../services/route_geometry.dart';
import '../theme/app_theme.dart';
import '../widgets/bus_map_view.dart';
import '../widgets/trip_schedule_section.dart';
import '../widgets/ui_effects.dart';
import 'bao_nghi_screen.dart';
import 'bus_map_screen.dart';
import 'history_screen.dart';
import 'note_bao_mau_screen.dart';
import 'route_detail_screen.dart';

/// Màn hình chi tiết học sinh — Theo dõi bản đồ GPS + Điểm danh + Điều hướng nhanh
class ChildDetailScreen extends StatefulWidget {
  final int hocSinhId;
  final String hoTen;
  final String? anhUrl;
  final String? tenLop;
  final String? tenTruong;
  final Future<void> Function() onSessionExpired;

  const ChildDetailScreen({
    super.key,
    required this.hocSinhId,
    required this.hoTen,
    this.anhUrl,
    this.tenLop,
    this.tenTruong,
    required this.onSessionExpired,
  });

  @override
  State<ChildDetailScreen> createState() => _ChildDetailScreenState();
}

class _ChildDetailScreenState extends State<ChildDetailScreen> {
  late Future<List<dynamic>> _futureTracking;
  List<dynamic>? _trackingList;
  ParentTrackingSocket? _socket;
  Map<String, dynamic>? _thoiGianBieu;
  Timer? _timerThoiGianBieu;
  bool _dangTaiThoiGianBieu = false;
  String? _loiThoiGianBieu;
  DateTime? _lanTaiThoiGianBieuCuoi;

  @override
  void initState() {
    super.initState();
    _futureTracking = _loadTracking();
    unawaited(_taiThoiGianBieu());
    _timerThoiGianBieu = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      final coChuyenDangChay = (_trackingList ?? []).any((raw) {
        if (raw is! Map) return false;
        final coChuyen =
            raw['co_chuyen_hom_nay'] == true ||
            (raw['co_chuyen_hom_nay'] == null && raw['chuyen_di_id'] != null);
        return coChuyen && raw['trang_thai'] == 'DANG_CHAY';
      });
      if (coChuyenDangChay) unawaited(_taiThoiGianBieu());
    });
    _socket = ParentTrackingSocket(
      hocSinhId: widget.hocSinhId,
      onMessage: _onSocketMessage,
    )..start();
  }

  @override
  void dispose() {
    _timerThoiGianBieu?.cancel();
    _timerThoiGianBieu = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.dispose());
    super.dispose();
  }

  void _onSocketMessage(Map<String, dynamic> message) {
    if (message['type'] != 'gps_updated') return;
    final data = message['data'];
    final current = _trackingList;
    if (data is! Map || current == null) return;
    final tripId = int.tryParse(data['chuyen_di_id']?.toString() ?? '');
    final studentDropped = current.any(
      (raw) =>
          raw is Map &&
          int.tryParse(raw['chuyen_di_id']?.toString() ?? '') == tripId &&
          raw['da_xuong_xe'] == true,
    );
    if (studentDropped) return;
    final merged = mergeGpsUpdate(current, Map<String, dynamic>.from(data));
    if (identical(merged, current) || !mounted) return;
    setState(() => _trackingList = merged);
    final lanCuoi = _lanTaiThoiGianBieuCuoi;
    if (lanCuoi == null ||
        DateTime.now().difference(lanCuoi) >= const Duration(seconds: 20)) {
      unawaited(_taiThoiGianBieu());
    }
  }

  Future<void> _taiThoiGianBieu({
    bool lamMoi = false,
    bool hienThiDangTai = false,
  }) async {
    if (_dangTaiThoiGianBieu) return;
    _dangTaiThoiGianBieu = true;
    if (hienThiDangTai && mounted) {
      setState(() {});
    }
    try {
      final data = await ApiService.getTimetable(
        widget.hocSinhId,
        lamMoi: lamMoi,
      );
      if (!mounted) {
        _dangTaiThoiGianBieu = false;
        return;
      }
      setState(() {
        _thoiGianBieu = data;
        _loiThoiGianBieu = null;
        _dangTaiThoiGianBieu = false;
        _lanTaiThoiGianBieuCuoi = DateTime.now();
      });
    } on SessionExpiredException {
      _dangTaiThoiGianBieu = false;
      await widget.onSessionExpired();
    } catch (e) {
      _dangTaiThoiGianBieu = false;
      if (!mounted) return;
      setState(() {
        _loiThoiGianBieu = appErrorDescription(e);
      });
    }
  }

  Future<List<dynamic>> _loadTracking() async {
    try {
      final tracking = await ApiService.getTracking(widget.hocSinhId);
      _trackingList = tracking;
      return tracking;
    } on SessionExpiredException {
      await widget.onSessionExpired();
      _trackingList = const [];
      return [];
    }
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      _trackingList = null;
      _futureTracking = _loadTracking();
    });
    unawaited(_taiThoiGianBieu(lamMoi: true, hienThiDangTai: true));
  }

  Future<void> _openBaoNghi() async {
    // Điều hướng và nhận kết quả trả về từ màn hình BaoNghiScreen (tiêu chí C.2.2)
    final submitted = await Navigator.push<bool>(
      context,
      SmoothPageRoute(
        page: BaoNghiScreen(hocSinhId: widget.hocSinhId, hoTen: widget.hoTen),
      ),
    );
    if (!mounted) return;
    if (submitted == true) {
      _refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã ghi nhận đơn báo nghỉ cho con'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showHandoffCode() async {
    try {
      final data = await ApiService.createHandoffCode(widget.hocSinhId);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Mã xác minh người đón'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Đưa mã này cho bảo mẫu tại điểm trả. Mã chỉ dùng một lần và hết hạn sau 5 phút.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              QrImageView(
                data: data['maXacNhan'] as String,
                size: 220,
                semanticsLabel: 'Mã xác minh bàn giao học sinh',
              ),
              SelectableText(data['maXacNhan'] as String),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    } on SessionExpiredException {
      await widget.onSessionExpired();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.hoTen),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Cập nhật GPS',
            onPressed: () => _refresh(),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _futureTracking,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              _trackingList == null) {
            return const Padding(
              padding: EdgeInsets.only(top: 16),
              child: ShimmerListPlaceholder(itemCount: 4, itemHeight: 100),
            );
          }
          if (snapshot.hasError && _trackingList == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.wifi_off_rounded,
                      size: 56,
                      color: scheme.outline,
                    ),
                    const SizedBox(height: 12),
                    const Text('Lỗi kết nối máy chủ'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => _refresh(),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            );
          }

          final trackingList = _trackingList ?? snapshot.data ?? [];
          final firstTrip = trackingList.isNotEmpty
              ? trackingList.first as Map<String, dynamic>
              : null;

          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                28 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                // ── 1. Card học sinh ────────────────────────────────────────
                _buildStudentHeader(scheme),
                const SizedBox(height: 12),

                // ── 2. Hàng 4 nút thao tác nhanh ────────────────────────────
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.route_rounded,
                          label: 'Tuyến xe',
                          color: scheme.primary,
                          onTap: () {
                            Navigator.push(
                              context,
                              SmoothPageRoute(
                                page: RouteDetailScreen(
                                  hocSinhId: widget.hocSinhId,
                                  hoTen: widget.hoTen,
                                  trackingList: trackingList,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.history_rounded,
                          label: 'Lịch sử',
                          color: Colors.teal,
                          onTap: () {
                            Navigator.push(
                              context,
                              SmoothPageRoute(
                                page: HistoryScreen(
                                  hocSinhId: widget.hocSinhId,
                                  hoTen: widget.hoTen,
                                  onSessionExpired: widget.onSessionExpired,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.chat_outlined,
                          label: 'Bảo mẫu',
                          color: Colors.indigo,
                          onTap: () {
                            Navigator.push(
                              context,
                              SmoothPageRoute(
                                page: NoteBaoMauScreen(
                                  hocSinhId: widget.hocSinhId,
                                  hoTen: widget.hoTen,
                                  tenTuyen: firstTrip?['ten_tuyen']?.toString(),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.event_busy_rounded,
                          label: 'Báo nghỉ',
                          color: Colors.orange.shade700,
                          onTap: _openBaoNghi,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── 3. Bản đồ vị trí xe ─────────────────────────────────────
                _buildMapCard(context, trackingList),
                if (firstTrip?['trang_thai'] == 'DANG_CHAY' &&
                    ['TRA', 'TRA_CHIEU'].contains(firstTrip?['chieu']))
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.verified_user_outlined),
                      title: const Text('Xác minh người đón'),
                      subtitle: const Text(
                        'Tạo mã dùng một lần để bảo mẫu xác nhận bàn giao con.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _showHandoffCode,
                    ),
                  ),
                const SizedBox(height: 16),

                // ── 4. Danh sách chuyến hôm nay & điểm danh ─────────────────
                if (trackingList.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'Hôm nay chưa có chuyến đi nào được khởi tạo cho con em.',
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...trackingList.map((item) => _buildTripCard(context, item)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStudentHeader(ColorScheme scheme) {
    final url = widget.anhUrl?.trim() ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Hero(
              tag: 'student_avatar_${widget.hocSinhId}',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: url.isEmpty
                    ? Container(
                        width: 56,
                        height: 56,
                        color: scheme.primaryContainer,
                        child: Icon(
                          Icons.face_rounded,
                          size: 32,
                          color: scheme.onPrimaryContainer,
                        ),
                      )
                    : Image.network(
                        url,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        loadingBuilder: (ctx, child, progress) {
                          if (progress == null) return child;
                          return Container(
                            width: 56,
                            height: 56,
                            color: scheme.surfaceContainerHighest,
                            child: const Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          );
                        },
                        errorBuilder: (ctx, err, st) => Container(
                          width: 56,
                          height: 56,
                          color: scheme.primaryContainer,
                          child: Icon(
                            Icons.face_rounded,
                            size: 32,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.hoTen,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  if ((widget.tenLop ?? '').isNotEmpty ||
                      (widget.tenTruong ?? '').isNotEmpty)
                    Text(
                      '${widget.tenLop ?? ''} · ${widget.tenTruong ?? ''}',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapCard(BuildContext context, List<dynamic> trackingList) {
    final scheme = Theme.of(context).colorScheme;

    Map<String, dynamic>? mapTrip;
    for (final raw in trackingList) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      mapTrip ??= item;
      if (item['trang_thai'] == 'DANG_CHAY' && item['da_xuong_xe'] != true) {
        mapTrip = item;
        break;
      }
    }
    final timetable = mapTrip == null
        ? null
        : _timThoiGianBieuCuaChuyen(mapTrip);
    final routeSegments = _decodeRouteSegments(timetable?['duong_di']);
    final stopDetails = _decodeStopDetails(timetable?['diem_dung']);
    final stopPoints = stopDetails
        .map(
          (stop) => LatLng(stop['vi_do'] as double, stop['kinh_do'] as double),
        )
        .toList();

    double? lat;
    double? lng;
    String? bienSo;
    String? tenTuyen;
    String? capNhatLuc;
    double? doChinhXac;
    final daXuongXe =
        mapTrip?['da_xuong_xe'] == true || timetable?['da_xuong_xe'] == true;
    final gpsDangHoatDong = mapTrip?['trang_thai'] == 'DANG_CHAY' && !daXuongXe;
    final v = double.tryParse(mapTrip?['vi_do']?.toString() ?? '');
    final k = double.tryParse(mapTrip?['kinh_do']?.toString() ?? '');
    if (gpsDangHoatDong && v != null && k != null) {
      lat = v;
      lng = k;
      bienSo = mapTrip?['bien_so']?.toString();
      tenTuyen = mapTrip?['ten_tuyen']?.toString();
      capNhatLuc = mapTrip?['cap_nhat_luc']?.toString();
      doChinhXac = double.tryParse(mapTrip?['do_chinh_xac']?.toString() ?? '');
    }

    final hasGps = lat != null && lng != null;
    final center = hasGps
        ? LatLng(lat, lng)
        : stopPoints.isNotEmpty
        ? stopPoints.first
        : const LatLng(10.7769, 106.7009);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Icon(
                  hasGps ? Icons.gps_fixed_rounded : Icons.gps_off_rounded,
                  color: hasGps ? Colors.green : scheme.outline,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Vị trí xe trên bản đồ',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        daXuongXe
                            ? 'Con đã xuống xe · theo dõi GPS cho con đã dừng'
                            : hasGps
                            ? '${bienSo ?? 'Xe trường'} · Cập nhật ${_formatTime(capNhatLuc)}'
                            : 'Chưa có tín hiệu GPS trực tiếp',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BusMapScreen(
                          hoTen: widget.hoTen,
                          lat: lat,
                          lng: lng,
                          bienSo: bienSo,
                          tenTuyen: tenTuyen,
                          capNhatLuc: capNhatLuc,
                          doChinhXac: doChinhXac,
                          routeSegments: routeSegments,
                          stopPoints: stopPoints,
                          stopDetails: stopDetails,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.fullscreen_rounded, size: 18),
                  label: const Text('Mở rộng'),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 200,
            child: BusMapView(
              target: center,
              zoom: hasGps ? 15.0 : 12.5,
              showMarker: hasGps,
              markerColor: scheme.primary,
              routeName: tenTuyen,
              routeSegments: routeSegments,
              stopPoints: stopPoints,
              stopDetails: stopDetails,
            ),
          ),
        ],
      ),
    );
  }

  List<List<LatLng>> _decodeRouteSegments(dynamic raw) {
    if (raw is! List) return const [];
    final segments = <List<LatLng>>[];
    for (final encoded in raw) {
      if (encoded is! String || encoded.isEmpty) continue;
      try {
        final points = decodePolyline(encoded);
        if (points.length > 1) segments.add(points);
      } on FormatException {
        continue;
      }
    }
    return segments;
  }

  List<Map<String, dynamic>> _decodeStopDetails(dynamic raw) {
    if (raw is! List) return const [];
    final stops = <Map<String, dynamic>>[];
    for (final stop in raw) {
      if (stop is! Map) continue;
      final lat = double.tryParse(stop['vi_do']?.toString() ?? '');
      final lng = double.tryParse(stop['kinh_do']?.toString() ?? '');
      if (lat == null ||
          lng == null ||
          !lat.isFinite ||
          !lng.isFinite ||
          lat < -90 ||
          lat > 90 ||
          lng < -180 ||
          lng > 180) {
        continue;
      }
      stops.add({
        ...Map<String, dynamic>.from(stop),
        'vi_do': lat,
        'kinh_do': lng,
      });
    }
    return stops;
  }

  Widget _buildTripCard(BuildContext context, dynamic rawItem) {
    final item = rawItem as Map<String, dynamic>;
    final scheme = Theme.of(context).colorScheme;
    final coChuyenHomNay =
        item['co_chuyen_hom_nay'] == true ||
        (item['co_chuyen_hom_nay'] == null && item['chuyen_di_id'] != null);
    final trangThai = coChuyenHomNay
        ? item['trang_thai']?.toString() ?? 'CHUA_CHAY'
        : 'CHUA_TAO';
    final tenTuyen = item['ten_tuyen']?.toString() ?? '';
    final bienSo = item['bien_so']?.toString() ?? '';
    final tenTaiXe = item['ten_tai_xe']?.toString() ?? '';
    final sdtTaiXe = item['sdt_tai_xe']?.toString() ?? '';
    final tenDiemDung = item['ten_diem_dung']?.toString() ?? '';
    final gioDuKien = item['gio_du_kien']?.toString() ?? '';
    final chieu = item['chieu']?.toString() ?? '';
    final List<dynamic> lichSu = item['lich_su_diem_danh'] is List
        ? item['lich_su_diem_danh']
        : [];

    final chieuLabel = (chieu == 'DON' || chieu == 'DON_SANG')
        ? 'Đón buổi sáng'
        : 'Trả buổi chiều';
    final statusColor = _colorForStatus(trangThai);
    final statusLabel = _labelForStatus(trangThai);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  (chieu == 'DON' || chieu == 'DON_SANG')
                      ? Icons.wb_sunny_outlined
                      : Icons.nights_stay_outlined,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    chieuLabel,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                if (trangThai == 'DANG_CHAY')
                  const LivePulseBadge(label: 'LIVE')
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
            const Divider(height: 20),
            _infoRow(Icons.route_outlined, 'Tuyến', tenTuyen),
            _infoRow(Icons.airport_shuttle_outlined, 'Xe', bienSo),
            _infoRow(
              Icons.person_outline,
              'Tài xế',
              '$tenTaiXe${sdtTaiXe.isNotEmpty ? ' · $sdtTaiXe' : ''}',
            ),
            _infoRow(
              Icons.location_on_outlined,
              'Điểm đón',
              '$tenDiemDung${gioDuKien.isNotEmpty ? ' ($gioDuKien)' : ''}',
            ),
            const SizedBox(height: 12),
            Text(
              'Hành trình & Điểm danh hôm nay',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TripScheduleSection(
              trip: item,
              schedule: _timThoiGianBieuCuaChuyen(item),
              loading: _dangTaiThoiGianBieu,
              error: _loiThoiGianBieu,
              onRefresh: () =>
                  _taiThoiGianBieu(lamMoi: true, hienThiDangTai: true),
              attendance: coChuyenHomNay
                  ? Builder(
                      builder: (_) {
                        String? gioLen;
                        String? gioXuong;
                        for (final dd in lichSu) {
                          final sk = dd['su_kien']?.toString() ?? '';
                          final td = _formatTime(dd['thoi_diem']?.toString());
                          if (sk == 'LEN_XE') gioLen = td;
                          if (sk == 'XUONG_XE') gioXuong = td;
                        }
                        return TripTimeline(
                          trangThaiChuyen: trangThai,
                          gioLenXe: gioLen,
                          gioXuongXe: gioXuong,
                        );
                      },
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Map<String, dynamic>? _timThoiGianBieuCuaChuyen(Map<String, dynamic> item) {
    final rawList = _thoiGianBieu?['chuyen'];
    if (rawList is! List) return null;
    final chieu = item['chieu']?.toString() ?? '';
    final chuyenId = item['chuyen_di_id'];
    Map<String, dynamic>? theoChieu;
    for (final raw in rawList) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      if (map['chieu']?.toString() != chieu) continue;
      if (chuyenId != null &&
          map['chuyen_di_id']?.toString() == chuyenId.toString()) {
        return map;
      }
      theoChieu ??= map;
    }
    return theoChieu;
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text('$label: ', style: const TextStyle(fontWeight: FontWeight.w600)),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Color _colorForStatus(String status) {
    switch (status) {
      case 'DANG_CHAY':
        return Colors.green;
      case 'HOAN_THANH':
        return Colors.blue;
      case 'CHUA_CHAY':
        return Colors.orange;
      case 'CHUA_TAO':
        return Colors.blueGrey;
      default:
        return Colors.grey;
    }
  }

  String _labelForStatus(String status) {
    switch (status) {
      case 'DANG_CHAY':
        return 'Đang chạy';
      case 'HOAN_THANH':
        return 'Hoàn thành';
      case 'CHUA_CHAY':
        return 'Chưa chạy';
      case 'CHUA_TAO':
        return 'Chưa khởi tạo';
      default:
        return status;
    }
  }

  String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} '
          '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
    } catch (_) {
      return iso;
    }
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
