import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:geolocator/geolocator.dart';

import '../../services/api_service.dart';
import '../../services/driver_location_access.dart';
import '../../services/gps_reporter.dart';
import '../../services/notification_service.dart';
import '../../services/offline_attendance_queue.dart';
import '../../theme/app_theme.dart';
import '../../widgets/theme_mode_selector.dart';
import '../common.dart' show showError;
import 'caregiver_shell.dart';
import 'driver_shell.dart';
import 'driver_navigation_screen.dart';
import '../login_history_screen.dart';

String _text(Map<String, dynamic> map, String key, [String fallback = '']) =>
    map[key]?.toString() ?? fallback;

Widget _themeSettingsTile(
  BuildContext context,
  ThemeMode mode,
  Future<void> Function(ThemeMode mode) onChanged,
) => Card(
  child: ListTile(
    leading: const Icon(Icons.palette_outlined),
    title: const Text('Giao diện'),
    subtitle: Text(themeModeLabel(mode)),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ThemeModeSettingsScreen(mode: mode, onChanged: onChanged),
      ),
    ),
  ),
);

class _StaffInboxWatcher {
  final VoidCallback onInboxChanged;
  final Set<int> _knownNotificationIds = {};
  late final Timer _pollTimer;
  late final StreamSubscription<Map<String, dynamic>> _subscription;
  bool _hasSnapshot = false;
  bool _polling = false;
  bool _refreshPending = false;

  _StaffInboxWatcher({required this.onInboxChanged}) {
    unawaited(refresh());
    _pollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => refresh(announceNew: true),
    );
    _subscription = NotificationService.instance.inboxChanges.listen((_) {
      refresh(announceNew: true);
      onInboxChanged();
    });
  }

  void dispose() {
    _pollTimer.cancel();
    unawaited(_subscription.cancel());
  }

  Future<void> refresh({bool announceNew = false}) async {
    if (_polling) {
      _refreshPending = true;
      return;
    }
    _polling = true;
    try {
      final items = await ApiService.getStaffNotifications();
      final newItems = <Map<String, dynamic>>[];
      for (final raw in items) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final id = int.tryParse(item['id']?.toString() ?? '');
        if (id == null) continue;
        if (announceNew &&
            _hasSnapshot &&
            !_knownNotificationIds.contains(id)) {
          newItems.add(item);
        }
        _knownNotificationIds.add(id);
      }
      _hasSnapshot = true;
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
      // Lần poll tiếp theo sẽ thử lại khi mạng tạm thời gián đoạn.
    } finally {
      _polling = false;
      if (_refreshPending) {
        _refreshPending = false;
        unawaited(refresh(announceNew: true));
      }
    }
  }
}

bool _isSweepConfirmed(
  List<Map<String, dynamic>> requiredRoles,
  List<Map<String, dynamic>> confirmations,
  String role,
) {
  final assignment = requiredRoles.where((item) => item['vai_tro'] == role);
  if (assignment.isEmpty) return false;
  final assignedUserId = int.tryParse(
    assignment.first['nguoi_dung_id']?.toString() ?? '',
  );
  return assignedUserId != null &&
      confirmations.any(
        (item) =>
            item['vai_tro'] == role &&
            int.tryParse(item['nguoi_dung_id']?.toString() ?? '') ==
                assignedUserId,
      );
}

class _TripSweepCard extends StatelessWidget {
  final List<Map<String, dynamic>> requiredRoles;
  final List<Map<String, dynamic>> confirmations;
  final String role;
  final bool busy;
  final VoidCallback onConfirm;

  const _TripSweepCard({
    required this.requiredRoles,
    required this.confirmations,
    required this.role,
    required this.busy,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    final ownRoleRequired = requiredRoles.any(
      (item) => item['vai_tro'] == role,
    );
    final ownRoleConfirmed = _isSweepConfirmed(
      requiredRoles,
      confirmations,
      role,
    );
    final allConfirmed = requiredRoles.every(
      (item) => _isSweepConfirmed(
        requiredRoles,
        confirmations,
        item['vai_tro']?.toString() ?? '',
      ),
    );

    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Xác nhận an toàn cuối chuyến',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            for (final item in requiredRoles)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _isSweepConfirmed(
                        requiredRoles,
                        confirmations,
                        item['vai_tro']?.toString() ?? '',
                      )
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color:
                      _isSweepConfirmed(
                        requiredRoles,
                        confirmations,
                        item['vai_tro']?.toString() ?? '',
                      )
                      ? Colors.green
                      : null,
                ),
                title: Text(
                  item['vai_tro'] == 'TAI_XE'
                      ? 'Tài xế: quét kiểm tra xe'
                      : 'Bảo mẫu: đối soát học sinh',
                ),
                subtitle: Text(
                  _isSweepConfirmed(
                        requiredRoles,
                        confirmations,
                        item['vai_tro']?.toString() ?? '',
                      )
                      ? 'Đã xác nhận'
                      : 'Đang chờ xác nhận',
                ),
              ),
            if (ownRoleRequired && !ownRoleConfirmed)
              OutlinedButton.icon(
                onPressed: busy ? null : onConfirm,
                icon: const Icon(Icons.fact_check),
                label: Text(
                  role == 'TAI_XE'
                      ? 'Xác nhận đã quét xe'
                      : 'Xác nhận đã đối soát học sinh',
                ),
              ),
            if (!allConfirmed)
              const Text(
                'Cần xác nhận của các nhân sự được phân công trước khi kết thúc chuyến.',
                style: TextStyle(fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}

class _VehicleInspectionDialog extends StatefulWidget {
  const _VehicleInspectionDialog();

  @override
  State<_VehicleInspectionDialog> createState() =>
      _VehicleInspectionDialogState();
}

class _VehicleInspectionDialogState extends State<_VehicleInspectionDialog> {
  final Map<String, bool> _items = {
    'lop_xe': false,
    'den_xe': false,
    'phanh': false,
    'day_an_toan': false,
    'cua_xe': false,
    'thiet_bi_khan_cap': false,
  };
  final TextEditingController _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const labels = {
      'lop_xe': 'Lốp xe và áp suất lốp',
      'den_xe': 'Đèn chiếu sáng và đèn tín hiệu',
      'phanh': 'Phanh và phanh tay',
      'day_an_toan': 'Dây an toàn và ghế ngồi',
      'cua_xe': 'Cửa xe và lối thoát hiểm',
      'thiet_bi_khan_cap': 'Bình chữa cháy và dụng cụ khẩn cấp',
    };
    return AlertDialog(
      title: const Text('Kiểm tra an toàn xe'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Đánh dấu các hạng mục đã kiểm tra và đạt yêu cầu.'),
              for (final entry in labels.entries)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _items[entry.key],
                  title: Text(entry.value),
                  onChanged: (value) =>
                      setState(() => _items[entry.key] = value ?? false),
                ),
              TextField(
                controller: _notes,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú (không bắt buộc)',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop({
            'cacMuc': Map<String, bool>.from(_items),
            'ghiChu': _notes.text.trim(),
          }),
          child: const Text('Lưu checklist'),
        ),
      ],
    );
  }
}

class _TripIncidentDialog extends StatefulWidget {
  const _TripIncidentDialog();

  @override
  State<_TripIncidentDialog> createState() => _TripIncidentDialogState();
}

class _TripIncidentDialogState extends State<_TripIncidentDialog> {
  final TextEditingController _notes = TextEditingController();
  String _type = 'CHUONG_NGAI';
  String _severity = 'TRUNG_BINH';

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Báo cáo vận hành'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Loại sự việc'),
              items: const [
                DropdownMenuItem(value: 'TRE_GIO', child: Text('Trễ giờ')),
                DropdownMenuItem(
                  value: 'CHUONG_NGAI',
                  child: Text('Chướng ngại đường'),
                ),
                DropdownMenuItem(
                  value: 'HU_HONG_XE',
                  child: Text('Hư hỏng xe'),
                ),
                DropdownMenuItem(
                  value: 'KHAN_CAP',
                  child: Text('Tình huống khẩn cấp'),
                ),
                DropdownMenuItem(value: 'KHAC', child: Text('Khác')),
              ],
              onChanged: (value) => setState(() => _type = value ?? _type),
            ),
            DropdownButtonFormField<String>(
              initialValue: _severity,
              decoration: const InputDecoration(labelText: 'Mức độ'),
              items: const [
                DropdownMenuItem(value: 'THAP', child: Text('Thấp')),
                DropdownMenuItem(
                  value: 'TRUNG_BINH',
                  child: Text('Trung bình'),
                ),
                DropdownMenuItem(value: 'CAO', child: Text('Cao')),
                DropdownMenuItem(value: 'KHAN_CAP', child: Text('Khẩn cấp')),
              ],
              onChanged: (value) =>
                  setState(() => _severity = value ?? _severity),
            ),
            TextField(
              controller: _notes,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Mô tả (tối thiểu 5 ký tự)',
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          final notes = _notes.text.trim();
          if (notes.length < 5) return;
          Navigator.of(context)
              .pop({'loai': _type, 'mucDo': _severity, 'noiDung': notes});
        },
        child: const Text('Gửi quản lý'),
      ),
    ],
  );
}

class DriverHomeScreen extends StatefulWidget {
  final VoidCallback onLogout;
  final DriverLocationAccess? locationAccess;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode mode)? onThemeModeChanged;

  const DriverHomeScreen({
    super.key,
    required this.onLogout,
    this.locationAccess,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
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
      return _DriverHomeContent(
        onLogout: widget.onLogout,
        themeMode: widget.themeMode,
        onThemeModeChanged: widget.onThemeModeChanged,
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

class _DriverHomeContent extends StatefulWidget {
  final VoidCallback onLogout;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode mode)? onThemeModeChanged;

  const _DriverHomeContent({
    required this.onLogout,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  State<_DriverHomeContent> createState() => _DriverHomeContentState();
}

class _DriverHomeContentState extends State<_DriverHomeContent>
    with WidgetsBindingObserver {
  late Future<List<dynamic>> _tripsFuture;
  late final _StaffInboxWatcher _inboxWatcher;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tripsFuture = ApiService.getTodayTrips();
    _inboxWatcher = _StaffInboxWatcher(
      onInboxChanged: () {
        if (mounted && _selectedTab != 2) _reloadTrips();
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _inboxWatcher.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _inboxWatcher.refresh(announceNew: true);
      if (_selectedTab != 2) _reloadTrips();
    }
  }

  void _reloadTrips() {
    setState(() {
      _tripsFuture = ApiService.getTodayTrips();
    });
  }

  Future<void> _openTrip(
    int tripId, {
    bool openNavigationInitially = false,
  }) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => StaffTripDetailScreen(
          tripId: tripId,
          role: 'TAI_XE',
          openNavigationInitially: openNavigationInitially,
        ),
      ),
    );
    if (mounted) _reloadTrips();
  }

  @override
  Widget build(BuildContext context) {
    return DriverShell(
      selectedIndex: _selectedTab,
      onTabSelected: (index) => setState(() => _selectedTab = index),
      pages: [
        _DriverTodayTab(
          tripsFuture: _tripsFuture,
          onRefresh: _reloadTrips,
          onOpenTrip: _openTrip,
          onOpenAccount: () => setState(() => _selectedTab = 3),
          onOpenNavigation: () => setState(() => _selectedTab = 2),
        ),
        _DriverTripsTab(
          tripsFuture: _tripsFuture,
          onRefresh: _reloadTrips,
          onOpenTrip: _openTrip,
        ),
        _DriverNavigationTab(
          tripsFuture: _tripsFuture,
          onRefresh: _reloadTrips,
          onOpenNavigation: (id) =>
              _openTrip(id, openNavigationInitially: true),
          onOpenTrips: () => setState(() => _selectedTab = 1),
        ),
        _DriverAccountTab(
          onLogout: widget.onLogout,
          onOpenTrips: () => setState(() => _selectedTab = 1),
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
        ),
      ],
    );
  }
}

List<Map<String, dynamic>> _asTripMaps(List<dynamic> trips) => trips
    .whereType<Map>()
    .map((trip) => Map<String, dynamic>.from(trip))
    .toList();

int? _tripId(Map<String, dynamic> trip) =>
    int.tryParse(trip['id']?.toString() ?? '');

String _tripDirection(Map<String, dynamic> trip) {
  final direction = _text(trip, 'chieu');
  return switch (direction) {
    'DON_SANG' => 'Đón buổi sáng',
    'TRA_CHIEU' => 'Trả buổi chiều',
    _ => direction,
  };
}

String _tripStatusLabel(Map<String, dynamic> trip) {
  final status = _text(trip, 'trang_thai');
  return switch (status) {
    'CHUA_CHAY' => 'Chưa bắt đầu',
    'DANG_CHAY' => 'Đang chạy',
    'HOAN_THANH' => 'Đã hoàn thành',
    _ => status.isEmpty ? 'Chưa rõ trạng thái' : status,
  };
}

Widget _tripLoadError(Object error, VoidCallback onRetry) => ListView(
  physics: const AlwaysScrollableScrollPhysics(),
  padding: const EdgeInsets.all(24),
  children: [
    const SizedBox(height: 100),
    const Icon(Icons.cloud_off_outlined, size: 48),
    const SizedBox(height: 12),
    const Text(
      'Chưa tải được dữ liệu chuyến',
      textAlign: TextAlign.center,
      style: TextStyle(fontWeight: FontWeight.w600),
    ),
    const SizedBox(height: 8),
    Text(error.toString(), textAlign: TextAlign.center),
    const SizedBox(height: 12),
    Center(
      child: OutlinedButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: const Text('Thử lại'),
      ),
    ),
  ],
);

Widget _tripLoading() => ListView(
  physics: const AlwaysScrollableScrollPhysics(),
  children: const [
    SizedBox(height: 180),
    Center(child: CircularProgressIndicator()),
  ],
);

class _DriverTodayTab extends StatelessWidget {
  final Future<List<dynamic>> tripsFuture;
  final VoidCallback onRefresh;
  final ValueChanged<int> onOpenTrip;
  final VoidCallback onOpenAccount;
  final VoidCallback onOpenNavigation;

  const _DriverTodayTab({
    required this.tripsFuture,
    required this.onRefresh,
    required this.onOpenTrip,
    required this.onOpenAccount,
    required this.onOpenNavigation,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: tripsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return RefreshIndicator(
            onRefresh: () async => onRefresh(),
            child: _tripLoading(),
          );
        }
        if (snapshot.hasError) {
          return RefreshIndicator(
            onRefresh: () async => onRefresh(),
            child: _tripLoadError(snapshot.error!, onRefresh),
          );
        }
        final trips = _asTripMaps(snapshot.data ?? const []);
        final activeTrips = trips
            .where((trip) => trip['trang_thai'] == 'DANG_CHAY')
            .toList();
        final nextTrips = trips
            .where((trip) => trip['trang_thai'] == 'CHUA_CHAY')
            .toList();
        return RefreshIndicator(
          onRefresh: () async => onRefresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Ngày làm việc hôm nay',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                '${activeTrips.length} chuyến đang chạy • ${nextTrips.length} chuyến sắp bắt đầu',
              ),
              const SizedBox(height: 16),
              if (trips.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        const Icon(Icons.event_available, size: 56),
                        const SizedBox(height: 12),
                        Text(
                          'Hôm nay chưa có chuyến được phân công',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Kéo xuống để kiểm tra lại. Bạn vẫn có thể xem thông báo và đơn nghỉ trong Tài khoản.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: onRefresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Kiểm tra lại chuyến'),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                for (final trip in activeTrips)
                  _DriverTripCard(
                    trip: trip,
                    onTap: _tripId(trip) == null
                        ? null
                        : () => onOpenTrip(_tripId(trip)!),
                  ),
                if (activeTrips.isEmpty && nextTrips.isNotEmpty)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.play_circle_outline),
                      title: const Text('Chuyến tiếp theo'),
                      subtitle: Text(
                        '${_text(nextTrips.first, 'ten_tuyen')} • ${_tripDirection(nextTrips.first)}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _tripId(nextTrips.first) == null
                          ? null
                          : () => onOpenTrip(_tripId(nextTrips.first)!),
                    ),
                  ),
                if (activeTrips.isEmpty && nextTrips.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.task_alt),
                      title: Text('Các chuyến hôm nay đã hoàn thành'),
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              Text(
                'Truy cập nhanh',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.navigation_outlined),
                  title: const Text('Dẫn đường chuyến đang chạy'),
                  subtitle: Text(
                    activeTrips.isEmpty
                        ? 'Khả dụng khi có chuyến đang chạy'
                        : 'Mở bản đồ và theo dõi tuyến hiện tại',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  enabled: activeTrips.isNotEmpty,
                  onTap: activeTrips.isEmpty ? null : onOpenNavigation,
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.notifications_outlined),
                  title: const Text('Thông báo và đơn nghỉ'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onOpenAccount,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DriverTripsTab extends StatefulWidget {
  final Future<List<dynamic>> tripsFuture;
  final VoidCallback onRefresh;
  final ValueChanged<int> onOpenTrip;

  const _DriverTripsTab({
    required this.tripsFuture,
    required this.onRefresh,
    required this.onOpenTrip,
  });

  @override
  State<_DriverTripsTab> createState() => _DriverTripsTabState();
}

class _DriverTripsTabState extends State<_DriverTripsTab> {
  String _filter = 'TAT_CA';

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: widget.tripsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return RefreshIndicator(
            onRefresh: () async => widget.onRefresh(),
            child: _tripLoading(),
          );
        }
        if (snapshot.hasError) {
          return RefreshIndicator(
            onRefresh: () async => widget.onRefresh(),
            child: _tripLoadError(snapshot.error!, widget.onRefresh),
          );
        }
        final allTrips = _asTripMaps(snapshot.data ?? const []);
        final trips = _filter == 'TAT_CA'
            ? allTrips
            : allTrips.where((trip) => trip['trang_thai'] == _filter).toList();
        return RefreshIndicator(
          onRefresh: () async => widget.onRefresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            children: [
              Text(
                'Chuyến hôm nay',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children:
                      [
                        ('TAT_CA', 'Tất cả'),
                        ('CHUA_CHAY', 'Chưa bắt đầu'),
                        ('DANG_CHAY', 'Đang chạy'),
                        ('HOAN_THANH', 'Hoàn thành'),
                      ].map((item) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(item.$2),
                            selected: _filter == item.$1,
                            onSelected: (_) =>
                                setState(() => _filter = item.$1),
                          ),
                        );
                      }).toList(),
                ),
              ),
              const SizedBox(height: 8),
              if (trips.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Text(
                    allTrips.isEmpty
                        ? 'Hôm nay chưa có chuyến được phân công'
                        : 'Không có chuyến ở trạng thái này',
                    textAlign: TextAlign.center,
                  ),
                )
              else
                ...trips.map(
                  (trip) => _DriverTripCard(
                    trip: trip,
                    onTap: _tripId(trip) == null
                        ? null
                        : () => widget.onOpenTrip(_tripId(trip)!),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DriverTripCard extends StatelessWidget {
  final Map<String, dynamic> trip;
  final VoidCallback? onTap;

  const _DriverTripCard({required this.trip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final running = trip['trang_thai'] == 'DANG_CHAY';
    return Card(
      child: ListTile(
        leading: Icon(
          running ? Icons.play_circle : Icons.directions_bus,
          color: running ? Colors.green : Colors.teal,
        ),
        title: Text(_text(trip, 'ten_tuyen')),
        subtitle: Text(
          '${_text(trip, 'bien_so')} • ${_tripDirection(trip)} • ${_tripStatusLabel(trip)}',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

class _DriverNavigationTab extends StatelessWidget {
  final Future<List<dynamic>> tripsFuture;
  final VoidCallback onRefresh;
  final ValueChanged<int> onOpenNavigation;
  final VoidCallback onOpenTrips;

  const _DriverNavigationTab({
    required this.tripsFuture,
    required this.onRefresh,
    required this.onOpenNavigation,
    required this.onOpenTrips,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: tripsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _tripLoading();
        }
        if (snapshot.hasError) {
          return _tripLoadError(snapshot.error!, onRefresh);
        }
        final activeTrips = _asTripMaps(snapshot.data ?? const [])
            .where((trip) => trip['trang_thai'] == 'DANG_CHAY')
            .toList();
        if (activeTrips.isEmpty) {
          return RefreshIndicator(
            onRefresh: () async => onRefresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 100),
                const Icon(Icons.navigation_outlined, size: 56),
                const SizedBox(height: 12),
                Text(
                  'Chưa có chuyến đang chạy',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Chỉ chuyến đang chạy mới có thể mở bản đồ trực tiếp và chỉ dẫn.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Center(
                  child: OutlinedButton.icon(
                    onPressed: onOpenTrips,
                    icon: const Icon(Icons.directions_bus),
                    label: const Text('Xem chuyến'),
                  ),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async => onRefresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            children: [
              Text(
                'Chuyến đang chạy',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              for (final trip in activeTrips)
                Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.play_circle,
                          color: Colors.green,
                        ),
                        title: Text(_text(trip, 'ten_tuyen')),
                        subtitle: Text(
                          '${_text(trip, 'bien_so')} • ${_tripDirection(trip)} • ${_tripStatusLabel(trip)}',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: FilledButton.icon(
                          onPressed: _tripId(trip) == null
                              ? null
                              : () => onOpenNavigation(_tripId(trip)!),
                          icon: const Icon(Icons.navigation),
                          label: const Text('Mở bản đồ và dẫn đường'),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DriverAccountTab extends StatelessWidget {
  final VoidCallback onLogout;
  final VoidCallback onOpenTrips;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode mode)? onThemeModeChanged;

  const _DriverAccountTab({
    required this.onLogout,
    required this.onOpenTrips,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text('Tài khoản tài xế', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.directions_bus_outlined),
            title: const Text('Ca và chuyến được phân công'),
            subtitle: const Text(
              'Xem trạng thái chuyến, checklist và học sinh',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: onOpenTrips,
          ),
        ),
        Card(
          child: ExpansionTile(
            leading: const Icon(Icons.person_off_outlined),
            title: const Text('Khi bảo mẫu vắng mặt'),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  'Mở chi tiết chuyến và gửi báo vắng trước khi xuất phát. '
                  'Chờ Quản lý thay người hoặc duyệt chế độ tài xế tự vận hành; '
                  'đơn nghỉ đang chờ duyệt cũng chặn bắt đầu chuyến.',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.open_in_new),
                title: const Text('Mở danh sách chuyến'),
                onTap: onOpenTrips,
              ),
            ],
          ),
        ),
        if (onThemeModeChanged != null)
          _themeSettingsTile(context, themeMode, onThemeModeChanged!),
        Card(
          child: ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Thông báo'),
            subtitle: const Text('Xem thông báo từ quản lý'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StaffInboxScreen()),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.event_busy_outlined),
            title: const Text('Đơn nghỉ phép'),
            subtitle: const Text('Gửi và theo dõi đơn nghỉ'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StaffLeaveScreen()),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.location_searching),
            title: const Text('Định vị chuyến xe'),
            subtitle: const Text(
              'GPS chính xác được dùng khi dẫn đường và đang chạy chuyến',
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.security_outlined),
            title: const Text('Lịch sử đăng nhập'),
            subtitle: const Text('Xem thiết bị và đăng xuất mọi nơi'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => LoginHistoryScreen(
                  onLogout: () async {
                    await ApiService.logout();
                    onLogout();
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onLogout,
          icon: const Icon(Icons.logout),
          label: const Text('Đăng xuất'),
        ),
      ],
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

class CaregiverHomeScreen extends StatefulWidget {
  final VoidCallback onLogout;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode mode)? onThemeModeChanged;

  const CaregiverHomeScreen({
    super.key,
    required this.onLogout,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
  });

  @override
  State<CaregiverHomeScreen> createState() => _CaregiverHomeScreenState();
}

class _CaregiverHomeScreenState extends State<CaregiverHomeScreen>
    with WidgetsBindingObserver {
  late Future<List<dynamic>> _tripsFuture;
  late final _StaffInboxWatcher _inboxWatcher;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tripsFuture = ApiService.getTodayTrips();
    _inboxWatcher = _StaffInboxWatcher(
      onInboxChanged: () {
        if (mounted) _reloadTrips();
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _inboxWatcher.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _inboxWatcher.refresh(announceNew: true);
      _reloadTrips();
    }
  }

  void _reloadTrips() {
    setState(() {
      _tripsFuture = ApiService.getTodayTrips();
    });
  }

  Future<void> _openTrip(int id) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => StaffTripDetailScreen(tripId: id, role: 'BAO_MAU'),
      ),
    );
    if (mounted) _reloadTrips();
  }

  @override
  Widget build(BuildContext context) {
    return CaregiverShell(
      selectedIndex: _selectedTab,
      onTabSelected: (index) => setState(() => _selectedTab = index),
      pages: [
        _CaregiverTodayTab(
          tripsFuture: _tripsFuture,
          onRefresh: _reloadTrips,
          onOpenTrip: _openTrip,
          onOpenStudents: () => setState(() => _selectedTab = 1),
          onOpenAccount: () => setState(() => _selectedTab = 3),
        ),
        _CaregiverStudentsTab(
          tripsFuture: _tripsFuture,
          onRefresh: _reloadTrips,
          onOpenTrip: _openTrip,
        ),
        _CaregiverRoutesTab(tripsFuture: _tripsFuture, onRefresh: _reloadTrips),
        _CaregiverAccountTab(
          onLogout: widget.onLogout,
          onOpenTrips: () => setState(() => _selectedTab = 0),
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
        ),
      ],
    );
  }
}

List<Map<String, dynamic>> _caregiverTrips(List<dynamic> trips) => trips
    .whereType<Map>()
    .map((trip) => Map<String, dynamic>.from(trip))
    .toList();

int? _caregiverTripId(Map<String, dynamic> trip) =>
    int.tryParse(trip['id']?.toString() ?? '');

String _caregiverDirection(Map<String, dynamic> trip) {
  final direction = _text(trip, 'chieu');
  return switch (direction) {
    'DON_SANG' => 'Đón buổi sáng',
    'TRA_CHIEU' => 'Trả buổi chiều',
    _ => direction,
  };
}

String _caregiverTripStatus(Map<String, dynamic> trip) {
  final status = _text(trip, 'trang_thai');
  return switch (status) {
    'CHUA_CHAY' => 'Chưa bắt đầu',
    'DANG_CHAY' => 'Đang chạy',
    'HOAN_THANH' => 'Đã hoàn thành',
    _ => status.isEmpty ? 'Chưa rõ trạng thái' : status,
  };
}

Widget _caregiverLoading() => ListView(
  physics: const AlwaysScrollableScrollPhysics(),
  children: const [
    SizedBox(height: 180),
    Center(child: CircularProgressIndicator()),
  ],
);

Widget _caregiverError(Object error, VoidCallback onRetry) => ListView(
  physics: const AlwaysScrollableScrollPhysics(),
  padding: const EdgeInsets.all(24),
  children: [
    const SizedBox(height: 80),
    const Icon(Icons.cloud_off_outlined, size: 48),
    const SizedBox(height: 12),
    const Text('Chưa tải được thông tin chuyến', textAlign: TextAlign.center),
    const SizedBox(height: 8),
    Text(error.toString(), textAlign: TextAlign.center),
    const SizedBox(height: 12),
    Center(
      child: OutlinedButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: const Text('Thử lại'),
      ),
    ),
  ],
);

class _CaregiverShiftCount extends StatelessWidget {
  const _CaregiverShiftCount({
    required this.value,
    required this.label,
    required this.color,
  });

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    ),
  );
}

class _CaregiverTodayTab extends StatelessWidget {
  final Future<List<dynamic>> tripsFuture;
  final VoidCallback onRefresh;
  final ValueChanged<int> onOpenTrip;
  final VoidCallback onOpenStudents;
  final VoidCallback onOpenAccount;

  const _CaregiverTodayTab({
    required this.tripsFuture,
    required this.onRefresh,
    required this.onOpenTrip,
    required this.onOpenStudents,
    required this.onOpenAccount,
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
    future: tripsFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return RefreshIndicator(
          onRefresh: () async => onRefresh(),
          child: _caregiverLoading(),
        );
      }
      if (snapshot.hasError) {
        return RefreshIndicator(
          onRefresh: () async => onRefresh(),
          child: _caregiverError(snapshot.error!, onRefresh),
        );
      }
      final trips = _caregiverTrips(snapshot.data ?? const []);
      final active = trips.where((trip) => trip['trang_thai'] == 'DANG_CHAY');
      final upcoming = trips.where((trip) => trip['trang_thai'] == 'CHUA_CHAY');
      final done = trips.where((trip) => trip['trang_thai'] == 'HOAN_THANH');
      final scheme = Theme.of(context).colorScheme;
      final caregiverAccent = scheme.brightness == Brightness.light
          ? AppTheme.caregiverAccent
          : AppTheme.warmOrangeLight;
      return RefreshIndicator(
        onRefresh: () async => onRefresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 25,
                    backgroundColor: caregiverAccent.withValues(alpha: .12),
                    child: Icon(
                      Icons.child_care_outlined,
                      color: caregiverAccent,
                    ),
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
            ),
            const SizedBox(height: 12),
            Text(
              'CA HÔM NAY',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _CaregiverShiftCount(
                  value: active.length,
                  label: 'Đang chạy',
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                _CaregiverShiftCount(
                  value: upcoming.length,
                  label: 'Sắp tới',
                  color: caregiverAccent,
                ),
                const SizedBox(width: 8),
                _CaregiverShiftCount(
                  value: done.length,
                  label: 'Hoàn tất',
                  color: scheme.tertiary,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (trips.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.event_available_outlined,
                            color: caregiverAccent,
                            size: 26,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Chưa có ca được phân công',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  'Ca xe sẽ xuất hiện tại đây sau khi quản lý cập nhật. Bạn vẫn có thể mở danh sách học sinh hoặc xem thông báo.',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: onOpenStudents,
                            icon: const Icon(Icons.people_outline),
                            label: const Text('Danh sách học sinh'),
                          ),
                          OutlinedButton.icon(
                            onPressed: onRefresh,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Kiểm tra lại'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              for (final trip in active)
                _CaregiverTripCard(
                  trip: trip,
                  onTap: _caregiverTripId(trip) == null
                      ? null
                      : () => onOpenTrip(_caregiverTripId(trip)!),
                ),
              if (active.isEmpty && upcoming.isNotEmpty)
                _CaregiverTripCard(
                  trip: upcoming.first,
                  contextLabel: 'Chuyến tiếp theo',
                  onTap: _caregiverTripId(upcoming.first) == null
                      ? null
                      : () => onOpenTrip(_caregiverTripId(upcoming.first)!),
                ),
              if (active.isEmpty && upcoming.isEmpty)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.task_alt),
                    title: Text('Các chuyến hôm nay đã hoàn thành'),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Text(
              'Việc cần làm',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.people_outline),
                title: const Text('Danh sách học sinh và điểm danh'),
                subtitle: const Text(
                  'Xem roster theo điểm dừng, quét QR hoặc ghi nhận thủ công',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: onOpenStudents,
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: const Text('Thông báo và đơn nghỉ'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onOpenAccount,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _CaregiverStudentsTab extends StatelessWidget {
  final Future<List<dynamic>> tripsFuture;
  final VoidCallback onRefresh;
  final ValueChanged<int> onOpenTrip;

  const _CaregiverStudentsTab({
    required this.tripsFuture,
    required this.onRefresh,
    required this.onOpenTrip,
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
    future: tripsFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return RefreshIndicator(
          onRefresh: () async => onRefresh(),
          child: _caregiverLoading(),
        );
      }
      if (snapshot.hasError) {
        return RefreshIndicator(
          onRefresh: () async => onRefresh(),
          child: _caregiverError(snapshot.error!, onRefresh),
        );
      }
      final trips = _caregiverTrips(snapshot.data ?? const []);
      return RefreshIndicator(
        onRefresh: () async => onRefresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(12),
          children: [
            Text(
              'Học sinh theo chuyến',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            const Text(
              'Chọn chuyến để xem roster theo điểm dừng, điểm danh và xác nhận bàn giao.',
            ),
            const SizedBox(height: 8),
            if (trips.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Text(
                  'Chưa có chuyến để hiển thị danh sách học sinh.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              for (final trip in trips)
                _CaregiverTripCard(
                  trip: trip,
                  onTap: _caregiverTripId(trip) == null
                      ? null
                      : () => onOpenTrip(_caregiverTripId(trip)!),
                ),
          ],
        ),
      );
    },
  );
}

class _CaregiverRoutesTab extends StatelessWidget {
  final Future<List<dynamic>> tripsFuture;
  final VoidCallback onRefresh;

  const _CaregiverRoutesTab({
    required this.tripsFuture,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
    future: tripsFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return RefreshIndicator(
          onRefresh: () async => onRefresh(),
          child: _caregiverLoading(),
        );
      }
      if (snapshot.hasError) {
        return RefreshIndicator(
          onRefresh: () async => onRefresh(),
          child: _caregiverError(snapshot.error!, onRefresh),
        );
      }
      final trips = _caregiverTrips(snapshot.data ?? const []);
      return RefreshIndicator(
        onRefresh: () async => onRefresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(12),
          children: [
            Text(
              'Tuyến và điểm dừng',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            const Text(
              'Mở tuyến để xem thứ tự và giờ dự kiến tại các điểm dừng. Màn hình này không thu thập vị trí của bảo mẫu.',
            ),
            const SizedBox(height: 8),
            if (trips.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Text(
                  'Chưa có tuyến được phân công hôm nay.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              for (final trip in trips)
                _CaregiverRouteTripCard(
                  key: ValueKey(_caregiverTripId(trip)),
                  trip: trip,
                ),
          ],
        ),
      );
    },
  );
}

class _CaregiverRouteTripCard extends StatefulWidget {
  final Map<String, dynamic> trip;
  const _CaregiverRouteTripCard({super.key, required this.trip});

  @override
  State<_CaregiverRouteTripCard> createState() =>
      _CaregiverRouteTripCardState();
}

class _CaregiverRouteTripCardState extends State<_CaregiverRouteTripCard> {
  Future<Map<String, dynamic>>? _detailFuture;

  void _loadRoute() {
    final id = _caregiverTripId(widget.trip);
    if (id == null) return;
    setState(() {
      _detailFuture = ApiService.getTripDetail(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final id = _caregiverTripId(widget.trip);
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.route_outlined),
        title: Text(_text(widget.trip, 'ten_tuyen')),
        subtitle: Text(
          '${_text(widget.trip, 'bien_so')} • ${_caregiverDirection(widget.trip)} • ${_caregiverTripStatus(widget.trip)}',
        ),
        onExpansionChanged: (expanded) {
          if (expanded && _detailFuture == null) _loadRoute();
        },
        children: [
          if (id == null)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('Không xác định được chuyến.'),
            )
          else if (_detailFuture == null)
            const SizedBox.shrink()
          else
            FutureBuilder<Map<String, dynamic>>(
              future: _detailFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  );
                }
                if (snapshot.hasError) {
                  return ListTile(
                    title: const Text('Chưa tải được các điểm dừng'),
                    trailing: IconButton(
                      tooltip: 'Thử tải lại điểm dừng',
                      onPressed: _loadRoute,
                      icon: const Icon(Icons.refresh),
                    ),
                  );
                }
                final stops =
                    ((snapshot.data?['diemDung'] as List?) ?? const [])
                        .whereType<Map>()
                        .map((item) => Map<String, dynamic>.from(item))
                        .toList()
                      ..sort(
                        (a, b) =>
                            (int.tryParse(a['thu_tu']?.toString() ?? '') ?? 0)
                                .compareTo(
                                  int.tryParse(b['thu_tu']?.toString() ?? '') ??
                                      0,
                                ),
                      );
                if (stops.isEmpty) {
                  return const ListTile(
                    title: Text('Tuyến này chưa có điểm dừng.'),
                  );
                }
                return Column(
                  children: [
                    for (var index = 0; index < stops.length; index++)
                      ListTile(
                        leading: CircleAvatar(
                          radius: 16,
                          child: Text(
                            _text(stops[index], 'thu_tu', '${index + 1}'),
                          ),
                        ),
                        title: Text(
                          _text(
                            stops[index],
                            'ten_diem_dung',
                            _text(stops[index], 'ten', 'Điểm dừng'),
                          ),
                        ),
                        subtitle: _text(stops[index], 'gio_du_kien').isEmpty
                            ? null
                            : Text(
                                'Dự kiến ${_text(stops[index], 'gio_du_kien')}',
                              ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _CaregiverAccountTab extends StatelessWidget {
  final VoidCallback onLogout;
  final VoidCallback onOpenTrips;
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode mode)? onThemeModeChanged;

  const _CaregiverAccountTab({
    required this.onLogout,
    required this.onOpenTrips,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      Text('Tài khoản bảo mẫu', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      Card(
        child: ListTile(
          leading: const Icon(Icons.route_outlined),
          title: const Text('Chuyến và học sinh'),
          subtitle: const Text('Mở ca hôm nay để xem điểm danh và bàn giao'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onOpenTrips,
        ),
      ),
      Card(
        child: ExpansionTile(
          leading: const Icon(Icons.qr_code_2),
          title: const Text('Hướng dẫn QR và bàn giao'),
          children: const [
            Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'QR điểm danh của phụ huynh có hiệu lực 2 phút. Nếu mã hết hạn '
                'hoặc không hợp lệ, phụ huynh cần mở lại thẻ để lấy mã mới. '
                'QR bàn giao là mã riêng, chỉ dùng một lần; hãy xác nhận đúng '
                'người đón sau khi học sinh đã xuống xe.',
              ),
            ),
          ],
        ),
      ),
      if (onThemeModeChanged != null)
        _themeSettingsTile(context, themeMode, onThemeModeChanged!),
      Card(
        child: ListTile(
          leading: const Icon(Icons.notifications_outlined),
          title: const Text('Thông báo'),
          subtitle: const Text('Xem cập nhật từ quản lý'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const StaffInboxScreen()),
          ),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.event_busy_outlined),
          title: const Text('Đơn nghỉ phép'),
          subtitle: const Text('Gửi và theo dõi đơn nghỉ'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const StaffLeaveScreen()),
          ),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.security_outlined),
          title: const Text('Lịch sử đăng nhập'),
          subtitle: const Text('Xem thiết bị và đăng xuất mọi nơi'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => LoginHistoryScreen(
                onLogout: () async {
                  await ApiService.logout();
                  onLogout();
                },
              ),
            ),
          ),
        ),
      ),
      const Card(
        child: ListTile(
          leading: Icon(Icons.sync),
          title: Text('Điểm danh khi mất mạng'),
          subtitle: Text(
            'Điểm danh thủ công chưa có mạng sẽ hiển thị chờ đồng bộ trong chi tiết chuyến.',
          ),
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: onLogout,
        icon: const Icon(Icons.logout),
        label: const Text('Đăng xuất'),
      ),
    ],
  );
}

class _CaregiverTripCard extends StatelessWidget {
  final Map<String, dynamic> trip;
  final VoidCallback? onTap;
  final String? contextLabel;

  const _CaregiverTripCard({
    required this.trip,
    required this.onTap,
    this.contextLabel,
  });

  @override
  Widget build(BuildContext context) {
    final running = trip['trang_thai'] == 'DANG_CHAY';
    return Card(
      child: ListTile(
        leading: Icon(
          running ? Icons.play_circle : Icons.directions_bus,
          color: running ? Colors.green : Colors.teal,
        ),
        title: Text(_text(trip, 'ten_tuyen')),
        subtitle: Text(
          [
            if (contextLabel != null) contextLabel,
            _text(trip, 'bien_so'),
            _caregiverDirection(trip),
            _caregiverTripStatus(trip),
          ].where((part) => part != null && part.isNotEmpty).join(' • '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

class _HandoffCodeDialog extends StatefulWidget {
  const _HandoffCodeDialog();

  @override
  State<_HandoffCodeDialog> createState() => _HandoffCodeDialogState();
}

class _HandoffCodeDialogState extends State<_HandoffCodeDialog> {
  final TextEditingController _controller = TextEditingController();
  bool _isValid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _updateValidity(String value) {
    final trimmed = value.trim();
    final valid = RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(trimmed);
    if (_isValid != valid) setState(() => _isValid = valid);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nhập mã xác minh'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLength: 32,
      textCapitalization: TextCapitalization.none,
      onChanged: _updateValidity,
      decoration: const InputDecoration(
        labelText: 'Mã 32 ký tự do phụ huynh cung cấp',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: _isValid
            ? () => Navigator.of(context).pop(_controller.text.trim())
            : null,
        child: const Text('Xác nhận'),
      ),
    ],
  );
}

class StaffTripDetailScreen extends StatefulWidget {
  final int tripId;
  final String role;
  final bool openNavigationInitially;
  const StaffTripDetailScreen({
    super.key,
    required this.tripId,
    required this.role,
    this.openNavigationInitially = false,
  });

  @override
  State<StaffTripDetailScreen> createState() => _StaffTripDetailScreenState();
}

class _StaffTripDetailScreenState extends State<StaffTripDetailScreen>
    with WidgetsBindingObserver {
  final OfflineAttendanceQueue _offlineAttendanceQueue =
      OfflineAttendanceQueue();
  late Future<Map<String, dynamic>> _future;
  late final GpsStreamReporter _gps;
  Timer? _heartbeatTimer;
  bool _busy = false;
  bool _isForeground = true;
  String _tripStatus = '';
  String? _tenTuyen;
  String? _bienSo;
  int _gpsSequence = 0;
  bool _didAutoOpenNavigation = false;
  List<PendingAttendance> _pendingAttendance = [];
  String? _pendingSyncError;
  bool _syncingAttendance = false;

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
    unawaited(_syncPendingAttendance());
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
      unawaited(_syncPendingAttendance());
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
    if (widget.openNavigationInitially &&
        _tripStatus == 'DANG_CHAY' &&
        !_didAutoOpenNavigation) {
      _didAutoOpenNavigation = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openNavigation());
      });
    }
    return data;
  }

  void _reload() {
    setState(() {
      _future = _loadDetail();
    });
  }

  Future<void> _syncPendingAttendance() async {
    if (_syncingAttendance) return;
    _syncingAttendance = true;
    var savedAny = false;
    try {
      final items = await _offlineAttendanceQueue.readAll();
      for (final item in items.where((item) => item.tripId == widget.tripId)) {
        try {
          await ApiService.submitAttendance(
            item.tripId,
            hocSinhId: item.studentId,
            diemDungId: item.stopId,
            suKien: item.event,
          );
          await _offlineAttendanceQueue.remove(item.key);
          savedAny = true;
        } on ApiException catch (error) {
          if (!mounted) return;
          setState(() {
            _pendingSyncError = error.statusCode == null
                ? 'Chưa có kết nối. Điểm danh vẫn đang chờ đồng bộ.'
                : 'Máy chủ chưa nhận điểm danh chờ: ${error.message}';
          });
          break;
        }
      }
      final refreshed = await _offlineAttendanceQueue.readAll();
      if (!mounted) return;
      setState(() {
        _pendingAttendance = refreshed
            .where((item) => item.tripId == widget.tripId)
            .toList();
        if (_pendingAttendance.isEmpty) _pendingSyncError = null;
      });
      if (savedAny) _reload();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      _syncingAttendance = false;
    }
  }

  Future<void> _recordAttendance({
    required int studentId,
    required int stopId,
    required String event,
  }) async {
    final attendance = PendingAttendance(
      tripId: widget.tripId,
      studentId: studentId,
      stopId: stopId,
      event: event,
    );
    if (_pendingAttendance.any((item) => item.key == attendance.key)) return;
    setState(() => _busy = true);
    try {
      await ApiService.submitAttendance(
        widget.tripId,
        hocSinhId: studentId,
        diemDungId: stopId,
        suKien: event,
      );
      await _offlineAttendanceQueue.remove(attendance.key);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            event == 'LEN_XE' ? 'Đã điểm danh lên xe' : 'Đã điểm danh xuống xe',
          ),
          backgroundColor: Colors.green,
        ),
      );
      _reload();
      unawaited(_syncPendingAttendance());
    } on ApiException catch (error) {
      if (error.statusCode != null) {
        if (mounted) showError(context, error);
        return;
      }
      try {
        await _offlineAttendanceQueue.add(attendance);
        final items = await _offlineAttendanceQueue.readAll();
        if (!mounted) return;
        setState(() {
          _pendingAttendance = items
              .where((item) => item.tripId == widget.tripId)
              .toList();
          _pendingSyncError = 'Chưa có kết nối. Điểm danh đang chờ đồng bộ.';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Đã lưu điểm danh trên thiết bị, chưa được máy chủ xác nhận.',
            ),
          ),
        );
      } catch (queueError) {
        if (mounted) showError(context, queueError);
      }
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
    } on ApiException catch (e) {
      if (mounted) showError(context, e);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startTripWithInspection() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _VehicleInspectionDialog(),
    );
    if (result == null || !mounted) return;
    final checks = Map<String, bool>.from(result['cacMuc'] as Map);
    final passed = checks.values.every((value) => value);
    await _run(
      () async {
        await ApiService.saveVehicleInspection(
          widget.tripId,
          cacMuc: checks,
          ghiChu: result['ghiChu']?.toString(),
        );
        if (passed) await ApiService.startTrip(widget.tripId);
      },
      passed
          ? 'Checklist đạt yêu cầu, đã bắt đầu chuyến'
          : 'Đã lưu checklist chưa đạt; cần quản lý duyệt trước khi chạy',
      openNavigation: passed,
    );
  }

  Future<void> _reportIncident() async {
    final report = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _TripIncidentDialog(),
    );
    if (report == null || !mounted) return;
    await _run(
      () => ApiService.reportTripIncident(
        widget.tripId,
        loai: report['loai'] as String,
        mucDo: report['mucDo'] as String,
        noiDung: report['noiDung'] as String,
      ),
      'Đã gửi báo cáo cho quản lý',
    );
  }

  Future<void> _reportCaregiverAbsence() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Báo bảo mẫu vắng mặt'),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          decoration: const InputDecoration(
            labelText: 'Lý do / tình hình',
            hintText: 'Mô tả tình trạng để quản lý xử lý',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().length < 10) return;
              Navigator.pop(context, controller.text.trim());
            },
            child: const Text('Gửi báo cáo'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || !mounted) return;
    await _run(
      () => ApiService.reportCaregiverAbsence(widget.tripId, lyDo: reason),
      'Đã gửi báo cáo; chờ quản lý quyết định trước khi bắt đầu chuyến',
    );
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

  Future<void> _scanAndAttend(String suKien) async {
    final token = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const QrAttendanceScannerScreen()),
    );
    if (!mounted || token == null) return;
    await _run(
      () => ApiService.submitAttendanceQr(
        widget.tripId,
        qrToken: token,
        suKien: suKien,
      ),
      suKien == 'LEN_XE'
          ? 'Đã điểm danh lên xe bằng QR'
          : 'Đã điểm danh xuống xe bằng QR',
    );
  }

  Future<void> _scanAndConfirmHandoff(int hocSinhId) async {
    final token = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrAttendanceScannerScreen(allowHandoffCode: true),
      ),
    );
    if (!mounted || token == null) return;
    await _run(
      () => ApiService.confirmStudentHandoff(
        widget.tripId,
        hocSinhId: hocSinhId,
        maXacNhan: token,
      ),
      'Đã xác nhận bàn giao học sinh',
    );
  }

  Future<void> _enterHandoffCode(int hocSinhId) async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _HandoffCodeDialog(),
    );
    if (code == null || !mounted) return;
    await _run(
      () => ApiService.confirmStudentHandoff(
        widget.tripId,
        hocSinhId: hocSinhId,
        maXacNhan: code,
      ),
      'Đã xác nhận bàn giao học sinh',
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
      appBar: AppBar(
        title: const Text('Chi tiết chuyến'),
        actions: [
          IconButton(
            tooltip: 'Làm mới chuyến',
            onPressed: _busy ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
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
          final staffingDecision =
              data['quyetDinhNhanSu'] as Map<String, dynamic>?;
          final isDriverOnly = staffingDecision?['trang_thai'] == 'DRIVER_ONLY';
          final students = (data['hocSinh'] as List?) ?? const [];
          final status = _text(trip, 'trang_thai');
          final isDriver = widget.role == 'TAI_XE';
          final sweepData =
              (data['xacNhanQuetXe'] as Map<String, dynamic>?) ?? {};
          final requiredRoles = ((sweepData['vaiTroBatBuoc'] as List?) ?? [])
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          final sweepConfirmations = ((sweepData['daXacNhan'] as List?) ?? [])
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          final allSweepsConfirmed =
              requiredRoles.isNotEmpty &&
              requiredRoles.every(
                (item) => _isSweepConfirmed(
                  requiredRoles,
                  sweepConfirmations,
                  item['vai_tro']?.toString() ?? '',
                ),
              );
          final stops = ((data['diemDung'] as List?) ?? const [])
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          final handedOverStudentIds = ((data['banGiao'] as List?) ?? const [])
              .whereType<Map>()
              .map(
                (item) => int.tryParse(item['hoc_sinh_id']?.toString() ?? ''),
              )
              .whereType<int>()
              .toSet();
          final isReturnTrip = [
            'TRA',
            'TRA_CHIEU',
          ].contains(_text(trip, 'chieu'));
          final studentMaps = students
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();

          Widget buildStudentCard(Map<String, dynamic> student) {
            final boarded = student['da_len_xe'] == true;
            final dropped = student['da_xuong_xe'] == true;
            final stopId = int.tryParse(
              student['diem_dung_id']?.toString() ?? '',
            );
            final studentId = int.tryParse(student['id']?.toString() ?? '');
            final boardingPending = _pendingAttendance.any(
              (item) => item.studentId == studentId && item.event == 'LEN_XE',
            );
            final alightingPending = _pendingAttendance.any(
              (item) => item.studentId == studentId && item.event == 'XUONG_XE',
            );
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
                  '${_text(student, 'ten_lop')} • ${boarded
                      ? 'Đã lên'
                      : boardingPending
                      ? 'Lên xe chờ đồng bộ'
                      : 'Chưa lên'} • ${dropped
                      ? 'Đã xuống'
                      : alightingPending
                      ? 'Xuống xe chờ đồng bộ'
                      : 'Chưa xuống'}',
                ),
                trailing: isDriver && !isDriverOnly
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Lên xe',
                            onPressed:
                                (!boarded &&
                                    status == 'DANG_CHAY' &&
                                    stopId != null &&
                                    studentId != null &&
                                    !boardingPending)
                                ? () => _recordAttendance(
                                    studentId: studentId,
                                    stopId: stopId,
                                    event: 'LEN_XE',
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
                                    stopId != null &&
                                    studentId != null &&
                                    !alightingPending)
                                ? () => _recordAttendance(
                                    studentId: studentId,
                                    stopId: stopId,
                                    event: 'XUONG_XE',
                                  )
                                : null,
                            icon: const Icon(Icons.logout),
                          ),
                          if ((widget.role == 'BAO_MAU' || isDriverOnly) &&
                              isReturnTrip &&
                              status == 'DANG_CHAY' &&
                              dropped &&
                              studentId != null &&
                              !handedOverStudentIds.contains(studentId))
                            IconButton(
                              tooltip: 'Xác nhận người đón',
                              onPressed: _busy
                                  ? null
                                  : () => _scanAndConfirmHandoff(studentId),
                              icon: const Icon(Icons.verified_user_outlined),
                            ),
                          if ((widget.role == 'BAO_MAU' || isDriverOnly) &&
                              isReturnTrip &&
                              status == 'DANG_CHAY' &&
                              dropped &&
                              studentId != null &&
                              !handedOverStudentIds.contains(studentId))
                            IconButton(
                              tooltip: 'Nhập mã xác minh người đón',
                              onPressed: _busy
                                  ? null
                                  : () => _enterHandoffCode(studentId),
                              icon: const Icon(Icons.keyboard_alt_outlined),
                            ),
                          if (handedOverStudentIds.contains(studentId))
                            const Icon(
                              Icons.verified_user,
                              color: Colors.green,
                              semanticLabel: 'Đã xác nhận bàn giao',
                            ),
                        ],
                      ),
              ),
            );
          }

          final stopRoster = <Widget>[];
          final assignedStudents = <int>{};
          for (var index = 0; index < stops.length; index++) {
            final stop = stops[index];
            final stopId = int.tryParse(stop['id']?.toString() ?? '');
            if (stopId == null) continue;
            final stopStudents = studentMaps
                .where(
                  (student) =>
                      int.tryParse(student['diem_dung_id']?.toString() ?? '') ==
                      stopId,
                )
                .toList();
            for (final student in stopStudents) {
              final studentId = int.tryParse(student['id']?.toString() ?? '');
              if (studentId != null) assignedStudents.add(studentId);
            }
            final boardedCount = stopStudents
                .where((student) => student['da_len_xe'] == true)
                .length;
            final droppedCount = stopStudents
                .where((student) => student['da_xuong_xe'] == true)
                .length;
            final order = _text(stop, 'thu_tu', '${index + 1}');
            final name = _text(
              stop,
              'ten_diem_dung',
              _text(stop, 'ten', 'Điểm dừng'),
            );
            stopRoster.add(
              Card(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: ListTile(
                  leading: CircleAvatar(radius: 16, child: Text(order)),
                  title: Text(name),
                  subtitle: Text(
                    '${stopStudents.length} học sinh • lên xe $boardedCount • xuống xe $droppedCount',
                  ),
                ),
              ),
            );
            stopRoster.addAll(stopStudents.map(buildStudentCard));
          }
          final unassignedStudents = studentMaps.where((student) {
            final id = int.tryParse(student['id']?.toString() ?? '');
            return id == null || !assignedStudents.contains(id);
          }).toList();
          if (unassignedStudents.isNotEmpty) {
            stopRoster.add(
              const ListTile(title: Text('Học sinh chưa gắn với điểm dừng')),
            );
            stopRoster.addAll(unassignedStudents.map(buildStudentCard));
          }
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
                        if (_pendingAttendance.isNotEmpty) ...[
                          Text(
                            _pendingSyncError ??
                                '${_pendingAttendance.length} điểm danh đang chờ máy chủ xác nhận.',
                          ),
                          OutlinedButton.icon(
                            onPressed: _syncingAttendance
                                ? null
                                : _syncPendingAttendance,
                            icon: const Icon(Icons.sync),
                            label: const Text('Đồng bộ điểm danh chờ'),
                          ),
                        ],
                        if (status == 'DANG_CHAY' && requiredRoles.isNotEmpty)
                          _TripSweepCard(
                            requiredRoles: requiredRoles,
                            confirmations: sweepConfirmations,
                            role: widget.role,
                            busy: _busy,
                            onConfirm: () => _run(
                              () =>
                                  ApiService.confirmVehicleSweep(widget.tripId),
                              isDriver
                                  ? 'Đã xác nhận quét kiểm tra xe'
                                  : 'Đã xác nhận đối soát học sinh',
                            ),
                          ),
                        if (isDriver && status == 'CHUA_CHAY')
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed:
                                      _busy ||
                                          staffingDecision?['trang_thai'] ==
                                              'PENDING'
                                      ? null
                                      : _startTripWithInspection,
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
                        if (isDriver &&
                            status == 'CHUA_CHAY' &&
                            staffingDecision?['trang_thai'] != 'PENDING')
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _reportCaregiverAbsence,
                            icon: const Icon(Icons.person_off_outlined),
                            label: const Text('Báo bảo mẫu vắng mặt'),
                          ),
                        if (staffingDecision?['trang_thai'] == 'PENDING')
                          const Card(
                            child: ListTile(
                              leading: Icon(Icons.hourglass_top),
                              title: Text(
                                'Đang chờ quản lý xử lý báo cáo vắng mặt',
                              ),
                              subtitle: Text(
                                'Chưa thể bắt đầu chuyến cho tới khi quản lý quyết định.',
                              ),
                            ),
                          ),
                        if (isDriver &&
                            status == 'CHUA_CHAY' &&
                            trip['bao_mau_id'] == null &&
                            !isDriverOnly)
                          const Text(
                            'Chuyến không có bảo mẫu cần quản lý duyệt chế độ tài xế tự vận hành.',
                            textAlign: TextAlign.center,
                          ),
                        if (isDriver && status == 'DANG_CHAY') ...[
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _busy || !allSweepsConfirmed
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
                        if (status != 'HOAN_THANH') ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _reportIncident,
                            icon: const Icon(Icons.report_outlined),
                            label: const Text('Báo cáo sự cố / trễ giờ'),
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
                if ((!isDriver || isDriverOnly) && status == 'DANG_CHAY') ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _scanAndAttend('LEN_XE'),
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Quét QR lên xe'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _scanAndAttend('XUONG_XE'),
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Quét QR xuống xe'),
                      ),
                    ],
                  ),
                ],
                ...stopRoster,
              ],
            ),
          );
        },
      ),
    );
  }
}

class QrAttendanceScannerScreen extends StatefulWidget {
  final bool allowHandoffCode;
  const QrAttendanceScannerScreen({super.key, this.allowHandoffCode = false});

  @override
  State<QrAttendanceScannerScreen> createState() =>
      _QrAttendanceScannerScreenState();
}

class _QrAttendanceScannerScreenState extends State<QrAttendanceScannerScreen> {
  bool _handled = false;
  bool _invalidReported = false;
  String? _error;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final token = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .firstOrNull;
    if (token == null) return;
    final validQrAttendance = RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token);
    final validHandoffCode =
        widget.allowHandoffCode &&
        RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(token);
    if (!validQrAttendance && !validHandoffCode) {
      if (!_invalidReported) {
        _invalidReported = true;
        setState(() => _error = 'Mã QR không hợp lệ. Hãy quét thẻ BusCare.');
      }
      return;
    }
    _handled = true;
    Navigator.of(context).pop(token);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Quét mã QR học sinh')),
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(onDetect: _onDetect),
        Center(
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 3),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        ),
        if (_error != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_error!),
                ),
              ),
            ),
          ),
      ],
    ),
  );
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
      if (mounted) showError(context, e);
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
          showError(context, e);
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
        SelectableText(error.toString(), textAlign: TextAlign.center),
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
