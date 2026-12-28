import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../services/api_service.dart';
import '../../services/driver_location_access.dart';
import '../../services/gps_reporter.dart';
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui_effects.dart';
import 'driver_navigation_screen.dart';

String _text(Map<String, dynamic> map, String key, [String fallback = '']) =>
    map[key]?.toString() ?? fallback;

class DriverHomeScreen extends StatefulWidget {
  final VoidCallback onLogout;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode)? onThemeModeChanged;
  final DriverLocationAccess? locationAccess;
  const DriverHomeScreen({
    super.key,
    required this.onLogout,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
    this.locationAccess,
  });

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen>
    with WidgetsBindingObserver {
  late final DriverLocationAccess _access =
      widget.locationAccess ?? DriverLocationAccess();
  DriverLocationStatus? _status;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_requestAccess());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _status != DriverLocationStatus.granted) {
      unawaited(_checkAccess());
    }
  }

  Future<void> _requestAccess() async {
    if (!_checking) setState(() => _checking = true);
    final status = await _access.request();
    if (!mounted) return;
    setState(() {
      _status = status;
      _checking = false;
    });
  }

  Future<void> _checkAccess() async {
    final status = await _access.check();
    if (!mounted) return;
    setState(() {
      _status = status;
      _checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_status == DriverLocationStatus.granted) {
      return _StaffTripList(
        title: 'BusCare Tài xế',
        role: 'TAI_XE',
        themeMode: widget.themeMode,
        onThemeModeChanged: widget.onThemeModeChanged,
        onLogout: widget.onLogout,
      );
    }
    if (_status == null || _checking) {
      return Scaffold(
        appBar: AppBar(title: const Text('BusCare Tài xế')),
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Đang yêu cầu quyền định vị chính xác...'),
            ],
          ),
        ),
      );
    }
    return _DriverLocationBlocked(
      status: _status!,
      onRetry: _requestAccess,
      onRecheck: _checkAccess,
      onOpenAppSettings: _access.openAppSettings,
      onOpenLocationSettings: _access.openLocationSettings,
      onLogout: widget.onLogout,
    );
  }
}

class _DriverLocationBlocked extends StatelessWidget {
  final DriverLocationStatus status;
  final Future<void> Function() onRetry;
  final Future<void> Function() onRecheck;
  final Future<bool> Function() onOpenAppSettings;
  final Future<bool> Function() onOpenLocationSettings;
  final VoidCallback onLogout;

  const _DriverLocationBlocked({
    required this.status,
    required this.onRetry,
    required this.onRecheck,
    required this.onOpenAppSettings,
    required this.onOpenLocationSettings,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (title, message, actions) = switch (status) {
      DriverLocationStatus.denied => (
        'Cần quyền truy cập vị trí',
        'Ứng dụng cần quyền Vị trí chính xác để dẫn đường và cập nhật GPS chuyến xe cho phụ huynh.',
        <Widget>[
          FilledButton.icon(
            onPressed: () => unawaited(onRetry()),
            icon: const Icon(Icons.location_on),
            label: const Text('Cấp quyền định vị'),
          ),
        ],
      ),
      DriverLocationStatus.deniedForever => (
        'Quyền vị trí đã bị từ chối',
        'Hãy mở Cài đặt ứng dụng và bật Vị trí → Cho phép chính xác (Precise location).',
        <Widget>[
          FilledButton.icon(
            onPressed: () => unawaited(onOpenAppSettings()),
            icon: const Icon(Icons.settings),
            label: const Text('Mở cài đặt ứng dụng'),
          ),
          OutlinedButton(
            onPressed: () => unawaited(onRecheck()),
            child: const Text('Kiểm tra lại'),
          ),
        ],
      ),
      DriverLocationStatus.serviceDisabled => (
        'Dịch vụ vị trí đang tắt',
        'Hãy bật Dịch vụ vị trí (GPS) trên thiết bị để bắt đầu chuyến và theo dõi tuyến đường.',
        <Widget>[
          FilledButton.icon(
            onPressed: () => unawaited(onOpenLocationSettings()),
            icon: const Icon(Icons.location_searching),
            label: const Text('Bật dịch vụ vị trí'),
          ),
          OutlinedButton(
            onPressed: () => unawaited(onRecheck()),
            child: const Text('Kiểm tra lại'),
          ),
        ],
      ),
      DriverLocationStatus.approximate => (
        'Cần vị trí chính xác',
        'Ứng dụng đang nhận vị trí gần đúng. Mở Cài đặt → Quyền → Vị trí và chọn Cho phép chính xác (Precise location).',
        <Widget>[
          FilledButton.icon(
            onPressed: () => unawaited(onOpenAppSettings()),
            icon: const Icon(Icons.gps_fixed),
            label: const Text('Chọn vị trí chính xác'),
          ),
          OutlinedButton(
            onPressed: () => unawaited(onRecheck()),
            child: const Text('Kiểm tra lại'),
          ),
        ],
      ),
      DriverLocationStatus.granted => ('', '', const <Widget>[]),
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('BusCare Tài xế'),
        actions: [
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: onLogout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_off_outlined, size: 64, color: scheme.error),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 20),
              for (final action in actions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(width: double.infinity, child: action),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class CaregiverHomeScreen extends StatelessWidget {
  final VoidCallback onLogout;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode)? onThemeModeChanged;
  const CaregiverHomeScreen({
    super.key,
    required this.onLogout,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
  });

  @override
  Widget build(BuildContext context) => _StaffTripList(
    title: 'BusCare Bảo mẫu',
    role: 'BAO_MAU',
    themeMode: themeMode,
    onThemeModeChanged: onThemeModeChanged,
    onLogout: onLogout,
  );
}

class _StaffTripList extends StatefulWidget {
  final String title;
  final String role;
  final VoidCallback onLogout;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode)? onThemeModeChanged;
  const _StaffTripList({
    required this.title,
    required this.role,
    required this.onLogout,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
  });

  @override
  State<_StaffTripList> createState() => _StaffTripListState();
}

class _StaffTripListState extends State<_StaffTripList>
    with WidgetsBindingObserver {
  late Future<List<dynamic>> _future;
  final Set<int> _knownNotificationIds = {};
  Timer? _notificationPollTimer;
  StreamSubscription<Map<String, dynamic>>? _inboxSubscription;
  bool _hasNotificationSnapshot = false;
  bool _pollingNotifications = false;
  bool _refreshPending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = ApiService.getTodayTrips();
    _pollNotificationInbox();
    _notificationPollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _pollNotificationInbox(announceNew: true),
    );
    _inboxSubscription = NotificationService.instance.inboxChanges.listen((_) {
      _pollNotificationInbox(announceNew: true);
      _reload();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationPollTimer?.cancel();
    unawaited(_inboxSubscription?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pollNotificationInbox(announceNew: true);
      _reload();
    }
  }

  Future<void> _pollNotificationInbox({bool announceNew = false}) async {
    if (_pollingNotifications) {
      _refreshPending = true;
      return;
    }
    _pollingNotifications = true;
    try {
      final items = await ApiService.getStaffNotifications();
      final newItems = <Map<String, dynamic>>[];
      for (final raw in items) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final id = int.tryParse(item['id']?.toString() ?? '');
        if (id == null) continue;
        if (announceNew &&
            _hasNotificationSnapshot &&
            !_knownNotificationIds.contains(id)) {
          newItems.add(item);
        }
        _knownNotificationIds.add(id);
      }
      _hasNotificationSnapshot = true;
      for (final item in newItems) {
        final id = int.tryParse(item['id']?.toString() ?? '');
        if (id == null) continue;
        await NotificationService.instance.showInboxNotification(
          id: id,
          title: _text(item, 'tieu_de', 'BusCare'),
          body: _text(item, 'noi_dung'),
          data: item,
        );
      }
    } catch (_) {
      // Mạng tạm thời gián đoạn; lần poll tiếp theo sẽ thử lại.
    } finally {
      _pollingNotifications = false;
      if (_refreshPending) {
        _refreshPending = false;
        unawaited(_pollNotificationInbox(announceNew: true));
      }
    }
  }

  void _reload() {
    setState(() {
      _future = ApiService.getTodayTrips();
    });
  }

  Future<void> _openThemeSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ThemeModeSettingsScreen(
        mode: widget.themeMode,
        onChanged: (mode) async {
          await widget.onThemeModeChanged?.call(mode);
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'Đơn nghỉ phép',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StaffLeaveScreen()),
            ),
            icon: const Icon(Icons.event_busy_outlined),
          ),
          IconButton(
            tooltip: 'Thông báo',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StaffInboxScreen()),
            ),
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: 'Giao diện',
            onPressed: _openThemeSettings,
            icon: const Icon(Icons.palette_outlined),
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
            Widget tripCard(Map<String, dynamic> trip) => Card(
              child: ListTile(
                leading: Icon(
                  trip['trang_thai'] == 'DANG_CHAY'
                      ? Icons.play_circle
                      : Icons.directions_bus,
                  color: trip['trang_thai'] == 'DANG_CHAY'
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.tertiary,
                ),
                title: Text(_text(trip, 'ten_tuyen')),
                subtitle: Text(
                  '${_text(trip, 'bien_so')} • ${_text(trip, 'chieu')} • ${_text(trip, 'trang_thai')}',
                ),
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
            if (trips.isEmpty) {
              if (widget.role == 'BAO_MAU') {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    const _CaregiverOverviewCard(),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.event_available_outlined),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Chưa có ca được phân công',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Các lượt đón và trả sẽ xuất hiện ở đây sau khi quản lý cập nhật phân công. Thông báo và đơn nghỉ vẫn có thể mở từ thanh phía trên.',
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _reload,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Kiểm tra lại ca'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              }
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 140),
                  Icon(Icons.event_available, size: 64),
                  Center(child: Text('Hôm nay chưa có chuyến được phân công')),
                ],
              );
            }
            if (widget.role == 'BAO_MAU') {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  const _CaregiverOverviewCard(),
                  const SizedBox(height: 16),
                  Text(
                    'Ca được phân công',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ...trips.map(
                    (raw) => tripCard(Map<String, dynamic>.from(raw as Map)),
                  ),
                ],
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: trips.length,
              itemBuilder: (context, index) {
                final trip = trips[index] as Map<String, dynamic>;
                return tripCard(trip);
              },
            );
          },
        ),
      ),
    );
  }
}

class _CaregiverOverviewCard extends StatelessWidget {
  const _CaregiverOverviewCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.brightness == Brightness.light
        ? AppTheme.caregiverAccent
        : AppTheme.warmOrangeLight;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 25,
            backgroundColor: accent.withValues(alpha: .12),
            child: Icon(Icons.child_care_outlined, color: accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chăm sóc học sinh',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  'Theo dõi an toàn từng lượt đón và trả.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class StaffTripDetailScreen extends StatefulWidget {
  final int tripId;
  final String role;
  const StaffTripDetailScreen({
    super.key,
    required this.tripId,
    required this.role,
  });

  @override
  State<StaffTripDetailScreen> createState() => _StaffTripDetailScreenState();
}

class _StaffTripDetailScreenState extends State<StaffTripDetailScreen>
    with WidgetsBindingObserver {
  late Future<Map<String, dynamic>> _future;
  late final GpsStreamReporter _gps;
  Timer? _heartbeatTimer;
  bool _busy = false;
  bool _isForeground = true;
  String _tripStatus = '';
  String? _tenTuyen;
  String? _bienSo;
  int _gpsSequence = 0;

  @override
  void initState() {
    super.initState();
    _gps = GpsStreamReporter(
      openStream: _moDongViTri,
      getPosition: _layViTriHienTai,
      send: (position) {
        _gpsSequence += 1;
        return ApiService.sendGps(
          widget.tripId,
          viDo: position.latitude,
          kinhDo: position.longitude,
          doChinhXac: position.accuracy,
          thoiDiemDo: position.recordedAt,
          tocDo: position.speedMetersPerSecond == null
              ? null
              : position.speedMetersPerSecond! * 3.6,
          huong: position.headingDegrees,
          clientSeq: _gpsSequence,
          isMocked: position.isMocked,
        );
      },
    );
    WidgetsBinding.instance.addObserver(this);
    _future = _loadDetail();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _heartbeatTimer?.cancel();
    _gps.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      if (widget.role == 'TAI_XE' && _tripStatus == 'DANG_CHAY') {
        _gps.restart();
      }
    }
  }

  void _capNhatHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    if (widget.role != 'TAI_XE' || _tripStatus != 'DANG_CHAY') return;
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (!mounted) return;
      try {
        final permission = await Geolocator.checkPermission();
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        final permissionLabel = switch (permission) {
          LocationPermission.denied => 'denied',
          LocationPermission.deniedForever => 'deniedForever',
          LocationPermission.whileInUse => 'whileInUse',
          LocationPermission.always => 'always',
          LocationPermission.unableToDetermine => 'unknown',
        };
        await ApiService.sendHeartbeat(
          widget.tripId,
          appState: _isForeground ? 'foreground' : 'background',
          locationPermission: permissionLabel,
          locationService: serviceEnabled,
        );
      } catch (_) {
        // GPS reporter sẽ phản ánh lỗi kết nối; heartbeat không chặn UI.
      }
    });
  }

  Future<Map<String, dynamic>> _loadDetail() async {
    final data = await ApiService.getTripDetail(widget.tripId);
    if (!mounted) return data;
    final trip = (data['chuyenDi'] as Map<String, dynamic>?) ?? {};
    _tripStatus = trip['trang_thai']?.toString() ?? '';
    _tenTuyen = trip['ten_tuyen']?.toString();
    _bienSo = trip['bien_so']?.toString();
    if (widget.role == 'TAI_XE' &&
        _tripStatus == 'DANG_CHAY' &&
        _isForeground) {
      _gps.start();
      _capNhatHeartbeat();
    } else {
      _gps.stop();
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
    }
    return data;
  }

  void _reload() {
    setState(() {
      _future = _loadDetail();
    });
  }

  Future<void> _run(
    Future<void> Function() action,
    String success, {
    bool stopGps = false,
    bool openNavigation = false,
  }) async {
    setState(() => _busy = true);
    try {
      await action();
      if (stopGps) {
        _gps.stop();
        _heartbeatTimer?.cancel();
        _heartbeatTimer = null;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(success), backgroundColor: Colors.green),
      );
      _reload();
      if (openNavigation) {
        await _openNavigation();
      }
    } on SessionExpiredException {
      if (mounted) showAppError(context, const SessionExpiredException());
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openNavigation() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DriverNavigationScreen(
          tripId: widget.tripId,
          tenTuyen: _tenTuyen,
          bienSo: _bienSo,
        ),
      ),
    );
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
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
        ),
      );
      return GpsPosition(
        position.latitude,
        position.longitude,
        accuracy: position.accuracy,
        recordedAt: position.timestamp.toUtc(),
        speedMetersPerSecond: position.speed,
        headingDegrees: position.heading,
        isMocked: position.isMocked,
      );
    } on GpsPermissionDenied {
      rethrow;
    } catch (_) {
      rethrow;
    }
  }

  Stream<GpsPosition> _moDongViTri() {
    return Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'BusCare đang theo dõi chuyến',
          notificationText: 'Vị trí xe đang được gửi để phụ huynh theo dõi.',
          notificationChannelName: 'Theo dõi chuyến xe',
          setOngoing: true,
          enableWakeLock: true,
        ),
      ),
    ).map(
      (position) => GpsPosition(
        position.latitude,
        position.longitude,
        accuracy: position.accuracy,
        recordedAt: position.timestamp.toUtc(),
        speedMetersPerSecond: position.speed,
        headingDegrees: position.heading,
        isMocked: position.isMocked,
      ),
    );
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
                        Text(
                          _text(trip, 'ten_tuyen'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_text(trip, 'bien_so')} • ${_text(trip, 'chieu')} • $status',
                        ),
                        const SizedBox(height: 10),
                        if (_busy) const LinearProgressIndicator(),
                        if (isDriver && status == 'CHUA_CHAY')
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _run(
                                          () => ApiService.startTrip(
                                            widget.tripId,
                                          ),
                                          'Đã bắt đầu chuyến',
                                          openNavigation: true,
                                        ),
                                  icon: const Icon(Icons.play_arrow),
                                  label: const Text('Bắt đầu chuyến'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _MapButton(
                                onPressed: _busy ? null : _openNavigation,
                              ),
                            ],
                          ),
                        if (isDriver && status == 'DANG_CHAY') ...[
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _run(
                                          () => ApiService.finishTrip(
                                            widget.tripId,
                                          ),
                                          'Đã kết thúc chuyến',
                                          stopGps: true,
                                        ),
                                  icon: const Icon(Icons.stop),
                                  label: const Text('Kết thúc chuyến'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _MapButton(
                                onPressed: _busy ? null : _openNavigation,
                              ),
                            ],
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
                                  'GPS tiếp tục gửi khi ứng dụng chạy nền trong chuyến đang hoạt động.',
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
                Text(
                  'Học sinh (${students.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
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
                        '${_text(student, 'ten_lop')} • ${boarded ? 'Đã lên' : 'Chưa lên'} • ${dropped ? 'Đã xuống' : 'Chưa xuống'}',
                      ),
                      trailing: isDriver
                          ? null
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Lên xe',
                                  onPressed:
                                      (!boarded &&
                                          status == 'DANG_CHAY' &&
                                          stopId is int)
                                      ? () => _run(
                                          () => ApiService.submitAttendance(
                                            widget.tripId,
                                            hocSinhId: student['id'] as int,
                                            diemDungId: stopId,
                                            suKien: 'LEN_XE',
                                          ),
                                          'Đã điểm danh lên xe',
                                        )
                                      : null,
                                  icon: const Icon(Icons.login),
                                ),
                                IconButton(
                                  tooltip: 'Xuống xe',
                                  onPressed:
                                      (boarded &&
                                          !dropped &&
                                          status == 'DANG_CHAY' &&
                                          stopId is int)
                                      ? () => _run(
                                          () => ApiService.submitAttendance(
                                            widget.tripId,
                                            hocSinhId: student['id'] as int,
                                            diemDungId: stopId,
                                            suKien: 'XUONG_XE',
                                          ),
                                          'Đã điểm danh xuống xe',
                                        )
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
        lyDo: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã gửi đơn, trạng thái chờ duyệt')),
      );
      _from.clear();
      _to.clear();
      _reason.clear();
      setState(() {
        _future = ApiService.getMyLeaveRequests();
      });
    } catch (e) {
      if (mounted) showAppError(context, e);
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
              child: Column(
                children: [
                  TextField(
                    controller: _from,
                    decoration: const InputDecoration(
                      labelText: 'Từ ngày (YYYY-MM-DD)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _to,
                    decoration: const InputDecoration(
                      labelText: 'Đến ngày (YYYY-MM-DD)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _reason,
                    decoration: const InputDecoration(labelText: 'Lý do'),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(_busy ? 'Đang gửi...' : 'Gửi đơn'),
                    ),
                  ),
                ],
              ),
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
                  onRetry: () =>
                      setState(() => _future = ApiService.getMyLeaveRequests()),
                );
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
                        '${_text(item, 'tu_ngay')} → ${_text(item, 'den_ngay')}',
                      ),
                      subtitle: Text(
                        '${_text(item, 'trang_thai')} • ${_text(item, 'ly_do', 'Không lý do')}',
                      ),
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
  final int? initialNotificationId;

  const StaffInboxScreen({super.key, this.initialNotificationId});
  @override
  State<StaffInboxScreen> createState() => _StaffInboxScreenState();
}

class _StaffInboxScreenState extends State<StaffInboxScreen>
    with WidgetsBindingObserver {
  late Future<void> _future;
  List<Map<String, dynamic>> _items = [];
  final Set<int> _knownNotificationIds = {};
  Timer? _pollTimer;
  bool _loaded = false;
  bool _initialNotificationOpened = false;
  bool _polling = false;
  bool _pollAgain = false;
  StreamSubscription<Map<String, dynamic>>? _inboxSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _pollForUpdates();
    });
    _inboxSubscription = NotificationService.instance.inboxChanges.listen((_) {
      _pollForUpdates();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    unawaited(_inboxSubscription?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pollForUpdates();
    }
  }

  Future<void> _load({bool announceNew = false}) async {
    final data = await ApiService.getStaffNotifications();
    if (!mounted) return;
    final items = data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final newItems = <Map<String, dynamic>>[];
    for (final item in items) {
      final id = int.tryParse(item['id']?.toString() ?? '');
      if (id == null) continue;
      if (announceNew && _loaded && !_knownNotificationIds.contains(id)) {
        newItems.add(item);
      }
      _knownNotificationIds.add(id);
    }
    setState(() {
      _items = items;
      _loaded = true;
    });
    _openInitialNotificationIfAvailable();
    for (final item in newItems) {
      final id = int.tryParse(item['id']?.toString() ?? '');
      if (id == null) continue;
      await NotificationService.instance.showInboxNotification(
        id: id,
        title: _text(item, 'tieu_de', 'BusCare'),
        body: _text(item, 'noi_dung'),
        data: item,
      );
    }
  }

  void _openInitialNotificationIfAvailable() {
    final targetId = widget.initialNotificationId;
    if (_initialNotificationOpened || targetId == null) return;
    final index = _items.indexWhere(
      (item) => int.tryParse(item['id']?.toString() ?? '') == targetId,
    );
    if (index < 0) return;
    _initialNotificationOpened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openDetail(index));
    });
  }

  Future<void> _pollForUpdates() async {
    if (_polling) {
      _pollAgain = true;
      return;
    }
    _polling = true;
    try {
      await _load(announceNew: true);
    } catch (_) {
      // Mạng tạm thời gián đoạn; lần poll tiếp theo sẽ thử lại.
    } finally {
      _polling = false;
      if (_pollAgain && mounted) {
        _pollAgain = false;
        unawaited(_pollForUpdates());
      }
    }
  }

  void _reload() => setState(() {
    _future = _load();
  });

  Future<void> _openDetail(int index) async {
    final item = _items[index];
    final read = item['da_doc_luc'] != null;
    final id = int.tryParse(item['id']?.toString() ?? '');
    if (!read && id != null) {
      try {
        await ApiService.markStaffNotificationRead(id);
        if (mounted) {
          setState(() {
            _items[index] = {
              ..._items[index],
              'da_doc_luc': DateTime.now().toIso8601String(),
            };
          });
        }
      } catch (e) {
        if (mounted) {
          showAppError(context, e);
        }
      }
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StaffNotificationDetailScreen(item: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Thông báo')),
      body: FutureBuilder<void>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              _items.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && _items.isEmpty) {
            return _ErrorRetry(error: snapshot.error!, onRetry: _reload);
          }
          if (_items.isEmpty) {
            return const Center(child: Text('Chưa có thông báo'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: _items.length,
            itemBuilder: (context, index) {
              final item = _items[index];
              final read = item['da_doc_luc'] != null;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .primaryContainer,
                    child: Icon(
                      Icons.mail_outline_rounded,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  title: Text(
                    _text(item, 'tieu_de'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: read ? FontWeight.normal : FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    'BusCare • ${_formatDateTime(_text(item, 'tao_luc'))}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!read)
                        const Icon(Icons.circle, color: Colors.red, size: 10),
                      const SizedBox(width: 6),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  onTap: () => _openDetail(index),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

String _formatDateTime(String iso) {
  final dt = DateTime.tryParse(iso);
  if (dt == null) return iso;
  final local = dt.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)} ${two(local.day)}/${two(local.month)}/${local.year}';
}

class StaffNotificationDetailScreen extends StatelessWidget {
  final Map<String, dynamic> item;
  const StaffNotificationDetailScreen({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = _text(item, 'tieu_de');
    final content = _text(item, 'noi_dung');
    final date = _formatDateTime(_text(item, 'tao_luc'));
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết thông báo')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Text(
                  'THÔNG BÁO',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  title.isEmpty ? 'Thông báo' : title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.mail_outline_rounded,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Người gửi: BusCare',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(date, style: theme.textTheme.bodySmall),
                ],
              ),
              const Divider(height: 28),
              Text(
                'Nội dung',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              SelectableText(
                content.isEmpty ? 'Không có nội dung.' : content,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
              ),
            ],
          ),
        ),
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
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.error_outline, size: 54, color: Colors.redAccent),
        const SizedBox(height: 8),
        SelectableText(appErrorDescription(error), textAlign: TextAlign.center),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('Thử lại'),
        ),
      ],
    ),
  );
}

class _MapButton extends StatelessWidget {
  final VoidCallback? onPressed;
  const _MapButton({required this.onPressed});

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: 'Mở bản đồ',
    onPressed: onPressed,
    icon: const Icon(Icons.map_outlined),
  );
}
