import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../services/api_service.dart';
import '../../services/gps_reporter.dart';

String _text(Map<String, dynamic> map, String key, [String fallback = '']) =>
    map[key]?.toString() ?? fallback;

class DriverHomeScreen extends StatelessWidget {
  final VoidCallback onLogout;
  const DriverHomeScreen({super.key, required this.onLogout});

  @override
  Widget build(BuildContext context) => _StaffTripList(
        title: 'BusCare Tài xế',
        role: 'TAI_XE',
        onLogout: onLogout,
      );
}

class CaregiverHomeScreen extends StatelessWidget {
  final VoidCallback onLogout;
  const CaregiverHomeScreen({super.key, required this.onLogout});

  @override
  Widget build(BuildContext context) => _StaffTripList(
        title: 'BusCare Bảo mẫu',
        role: 'BAO_MAU',
        onLogout: onLogout,
      );
}

class _StaffTripList extends StatefulWidget {
  final String title;
  final String role;
  final VoidCallback onLogout;
  const _StaffTripList({
    required this.title,
    required this.role,
    required this.onLogout,
  });

  @override
  State<_StaffTripList> createState() => _StaffTripListState();
}

class _StaffTripListState extends State<_StaffTripList> {
  late Future<List<dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = ApiService.getTodayTrips();
  }

  void _reload() => setState(() => _future = ApiService.getTodayTrips());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'Đơn nghỉ phép',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const StaffLeaveScreen())),
            icon: const Icon(Icons.event_busy_outlined),
          ),
          IconButton(
            tooltip: 'Thông báo',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const StaffInboxScreen())),
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: FutureBuilder<List<dynamic>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _ErrorRetry(error: snapshot.error!, onRetry: _reload);
            }
            final trips = snapshot.data!;
            if (trips.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 140),
                Icon(Icons.event_available, size: 64),
                Center(child: Text('Hôm nay chưa có chuyến được phân công')),
              ]);
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: trips.length,
              itemBuilder: (context, index) {
                final trip = trips[index] as Map<String, dynamic>;
                return Card(
                  child: ListTile(
                    leading: Icon(
                      trip['trang_thai'] == 'DANG_CHAY'
                          ? Icons.play_circle
                          : Icons.directions_bus,
                      color: trip['trang_thai'] == 'DANG_CHAY'
                          ? Colors.green
                          : Colors.teal,
                    ),
                    title: Text(_text(trip, 'ten_tuyen')),
                    subtitle: Text(
                        '${_text(trip, 'bien_so')} • ${_text(trip, 'chieu')} • ${_text(trip, 'trang_thai')}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => StaffTripDetailScreen(
                          tripId: trip['id'] as int,
                          role: widget.role,
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class StaffTripDetailScreen extends StatefulWidget {
  final int tripId;
  final String role;
  const StaffTripDetailScreen(
      {super.key, required this.tripId, required this.role});

  @override
  State<StaffTripDetailScreen> createState() => _StaffTripDetailScreenState();
}

class _StaffTripDetailScreenState extends State<StaffTripDetailScreen>
    with WidgetsBindingObserver {
  late Future<Map<String, dynamic>> _future;
  late final AutoGpsReporter _gps;
  bool _busy = false;
  bool _isForeground = true;
  String _tripStatus = '';

  @override
  void initState() {
    super.initState();
    _gps = AutoGpsReporter(
      getPosition: _layViTriHienTai,
      send: (latitude, longitude) => ApiService.sendGps(
        widget.tripId,
        viDo: latitude,
        kinhDo: longitude,
      ),
    );
    WidgetsBinding.instance.addObserver(this);
    _future = _loadDetail();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _gps.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isForeground = true;
      if (widget.role == 'TAI_XE' && _tripStatus == 'DANG_CHAY') {
        _gps.start();
      }
    } else {
      _isForeground = false;
      _gps.stop();
    }
  }

  Future<Map<String, dynamic>> _loadDetail() async {
    final data = await ApiService.getTripDetail(widget.tripId);
    if (!mounted) return data;
    final trip = (data['chuyenDi'] as Map<String, dynamic>?) ?? {};
    _tripStatus = trip['trang_thai']?.toString() ?? '';
    if (widget.role == 'TAI_XE' &&
        _tripStatus == 'DANG_CHAY' &&
        _isForeground) {
      _gps.start();
    } else {
      _gps.stop();
    }
    return data;
  }

  void _reload() => setState(() => _future = _loadDetail());

  Future<void> _run(
    Future<void> Function() action,
    String success, {
    bool stopGps = false,
  }) async {
    setState(() => _busy = true);
    try {
      await action();
      if (stopGps) _gps.stop();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(success), backgroundColor: Colors.green));
      _reload();
    } on SessionExpiredException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Phiên đăng nhập đã hết hạn')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<GpsPosition?> _layViTriHienTai() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw const GpsPermissionDenied('Cần quyền vị trí để gửi GPS');
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Dịch vụ vị trí đang tắt');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      return GpsPosition(position.latitude, position.longitude);
    } on GpsPermissionDenied {
      rethrow;
    } catch (_) {
      rethrow;
    }
  }

  String _gpsText(GpsReportStatus gps) {
    switch (gps.state) {
      case GpsReporterState.sent:
        final seconds = gps.lastSent == null
            ? 0
            : DateTime.now().difference(gps.lastSent!).inSeconds;
        return gps.isStale
            ? 'GPS có thể đã cũ (${seconds}s trước)'
            : 'Đang gửi GPS mỗi 5 giây (${seconds}s trước)';
      case GpsReporterState.sending:
        return 'Đang lấy vị trí...';
      case GpsReporterState.denied:
        return gps.message ?? 'Chưa được cấp quyền vị trí';
      case GpsReporterState.error:
        return 'Lỗi GPS: ${gps.message ?? 'không xác định'}';
      case GpsReporterState.stopped:
        return gps.message ?? 'Đã dừng gửi GPS';
      case GpsReporterState.idle:
        return 'Chưa gửi GPS';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết chuyến')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ErrorRetry(error: snapshot.error!, onRetry: _reload);
          }
          final data = snapshot.data!;
          final trip = (data['chuyenDi'] as Map<String, dynamic>?) ?? {};
          final students = (data['hocSinh'] as List?) ?? const [];
          final status = _text(trip, 'trang_thai');
          final isDriver = widget.role == 'TAI_XE';
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_text(trip, 'ten_tuyen'),
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 4),
                        Text('${_text(trip, 'bien_so')} • ${_text(trip, 'chieu')} • $status'),
                        const SizedBox(height: 10),
                        if (_busy) const LinearProgressIndicator(),
                        if (isDriver && status == 'CHUA_CHAY')
                          FilledButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _run(() => ApiService.startTrip(widget.tripId),
                                    'Đã bắt đầu chuyến'),
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Bắt đầu chuyến'),
                          ),
                        if (isDriver && status == 'DANG_CHAY') ...[
                          FilledButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _run(() => ApiService.finishTrip(widget.tripId),
                                    'Đã kết thúc chuyến', stopGps: true),
                            icon: const Icon(Icons.stop),
                            label: const Text('Kết thúc chuyến'),
                          ),
                          const SizedBox(height: 8),
                          ValueListenableBuilder<GpsReportStatus>(
                            valueListenable: _gps.status,
                            builder: (context, gps, _) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_gpsText(gps)),
                                const SizedBox(height: 6),
                                OutlinedButton.icon(
                                  onPressed: _busy ? null : _gps.tick,
                                  icon: const Icon(Icons.my_location),
                                  label: const Text('Gửi GPS ngay'),
                                ),
                                const Text(
                                  'Chỉ gửi khi ứng dụng đang mở; không theo dõi nền.',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (!isDriver && status != 'DANG_CHAY')
                          const Text('Chỉ điểm danh được khi chuyến đang chạy'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text('Học sinh (${students.length})',
                    style: Theme.of(context).textTheme.titleMedium),
                ...students.map((e) {
                  final student = e as Map<String, dynamic>;
                  final boarded = student['da_len_xe'] == true;
                  final dropped = student['da_xuong_xe'] == true;
                  final stopId = student['diem_dung_id'];
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        dropped
                            ? Icons.check_circle
                            : boarded
                                ? Icons.directions_bus
                                : Icons.person_outline,
                        color: dropped
                            ? Colors.green
                            : boarded
                                ? Colors.orange
                                : null,
                      ),
                      title: Text(_text(student, 'ho_ten')),
                      subtitle: Text(
                          '${_text(student, 'ten_lop')} • ${boarded ? 'Đã lên' : 'Chưa lên'} • ${dropped ? 'Đã xuống' : 'Chưa xuống'}'),
                      trailing: isDriver
                          ? null
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Lên xe',
                                  onPressed: (!boarded && status == 'DANG_CHAY' && stopId is int)
                                      ? () => _run(
                                          () => ApiService.submitAttendance(
                                                widget.tripId,
                                                hocSinhId: student['id'] as int,
                                                diemDungId: stopId,
                                                suKien: 'LEN_XE',
                                              ),
                                          'Đã điểm danh lên xe')
                                      : null,
                                  icon: const Icon(Icons.login),
                                ),
                                IconButton(
                                  tooltip: 'Xuống xe',
                                  onPressed: (boarded && !dropped && status == 'DANG_CHAY' && stopId is int)
                                      ? () => _run(
                                          () => ApiService.submitAttendance(
                                                widget.tripId,
                                                hocSinhId: student['id'] as int,
                                                diemDungId: stopId,
                                                suKien: 'XUONG_XE',
                                              ),
                                          'Đã điểm danh xuống xe')
                                      : null,
                                  icon: const Icon(Icons.logout),
                                ),
                              ],
                            ),
                    ),
                  );
                }),
              ],
            ),
          );
        },
      ),
    );
  }
}

class StaffLeaveScreen extends StatefulWidget {
  const StaffLeaveScreen({super.key});
  @override
  State<StaffLeaveScreen> createState() => _StaffLeaveScreenState();
}

class _StaffLeaveScreenState extends State<StaffLeaveScreen> {
  late Future<List<dynamic>> _future;
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _reason = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = ApiService.getMyLeaveRequests();
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await ApiService.submitLeave(
          tuNgay: _from.text.trim(),
          denNgay: _to.text.trim(),
          lyDo: _reason.text.trim().isEmpty ? null : _reason.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã gửi đơn, trạng thái chờ duyệt')));
      _from.clear();
      _to.clear();
      _reason.clear();
      setState(() => _future = ApiService.getMyLeaveRequests());
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Đơn nghỉ phép')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                TextField(
                    controller: _from,
                    decoration: const InputDecoration(
                        labelText: 'Từ ngày (YYYY-MM-DD)')),
                const SizedBox(height: 8),
                TextField(
                    controller: _to,
                    decoration: const InputDecoration(
                        labelText: 'Đến ngày (YYYY-MM-DD)')),
                const SizedBox(height: 8),
                TextField(
                    controller: _reason,
                    decoration: const InputDecoration(labelText: 'Lý do')),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_busy ? 'Đang gửi...' : 'Gửi đơn'),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<dynamic>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _ErrorRetry(
                    error: snapshot.error!,
                    onRetry: () => setState(
                        () => _future = ApiService.getMyLeaveRequests()));
              }
              final items = snapshot.data!;
              if (items.isEmpty) return const Text('Chưa có đơn nghỉ phép');
              return Column(
                children: items.map((e) {
                  final item = e as Map<String, dynamic>;
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_busy),
                      title: Text(
                          '${_text(item, 'tu_ngay')} → ${_text(item, 'den_ngay')}'),
                      subtitle: Text(
                          '${_text(item, 'trang_thai')} • ${_text(item, 'ly_do', 'Không lý do')}'),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class StaffInboxScreen extends StatefulWidget {
  const StaffInboxScreen({super.key});
  @override
  State<StaffInboxScreen> createState() => _StaffInboxScreenState();
}

class _StaffInboxScreenState extends State<StaffInboxScreen> {
  late Future<List<dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = ApiService.getStaffNotifications();
  }

  void _reload() =>
      setState(() => _future = ApiService.getStaffNotifications());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Thông báo phân công')),
      body: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ErrorRetry(error: snapshot.error!, onRetry: _reload);
          }
          final items = snapshot.data!;
          if (items.isEmpty) return const Center(child: Text('Chưa có thông báo'));
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index] as Map<String, dynamic>;
              final read = item['da_doc_luc'] != null;
              return Card(
                child: ListTile(
                  leading: Icon(read
                      ? Icons.mark_email_read
                      : Icons.mark_email_unread),
                  title: Text(_text(item, 'tieu_de')),
                  subtitle: Text(_text(item, 'noi_dung')),
                  onTap: read
                      ? null
                      : () async {
                          try {
                            await ApiService.markStaffNotificationRead(
                                item['id'] as int);
                            _reload();
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('$e')));
                            }
                          }
                        },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ErrorRetry extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const _ErrorRetry({required this.error, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline, size: 54, color: Colors.redAccent),
          const SizedBox(height: 8),
          Text('$error', textAlign: TextAlign.center),
          const SizedBox(height: 10),
          OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại')),
        ]),
      );
}
