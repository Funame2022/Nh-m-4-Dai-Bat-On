import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/route_monitor_socket.dart';
import 'gps_trip_replay_screen.dart';
import '../widgets/route_incident_map.dart';
import 'common.dart';

class MonitorScreen extends StatefulWidget {
  const MonitorScreen({super.key});

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> {
  int _refreshTick = 0;
  RouteMonitorSocket? _socket;

  @override
  void initState() {
    super.initState();
    final socket = RouteMonitorSocket(
      onEvent: (event) {
        if (!mounted) return;
        final type = event['type']?.toString();
        if (type == 'gps_updated' ||
            type == 'su_vu_cap_nhat' ||
            type == 'su_vu_da_ket_thuc' ||
            type == 'yeu_cau_thay_the' ||
            type == 'yeu_cau_da_quyet_dinh' ||
            type == 'bao_cao_van_hanh_moi' ||
            type == 'bao_cao_van_hanh_cap_nhat' ||
            type == 'reconnected') {
          setState(() => _refreshTick += 1);
        }
      },
    );
    _socket = socket;
    socket.start();
  }

  @override
  void dispose() {
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Chuyến & GPS'),
              Tab(text: 'Hộp thư phân công'),
              Tab(text: 'Sự vụ lệch tuyến'),
              Tab(text: 'Báo cáo vận hành'),
              Tab(text: 'Duyệt checklist xe'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _TripMonitor(key: ValueKey('trip-$_refreshTick')),
                const _StaffInbox(),
                _RouteIncidents(
                  key: ValueKey('incident-$_refreshTick'),
                  onRefreshRequested: () {
                    if (mounted) setState(() => _refreshTick += 1);
                  },
                ),
                _OperationalReports(key: ValueKey('reports-$_refreshTick')),
                _VehicleInspectionExceptions(
                  key: ValueKey('inspection-$_refreshTick'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OperationalReports extends StatefulWidget {
  const _OperationalReports({super.key});

  @override
  State<_OperationalReports> createState() => _OperationalReportsState();
}

class _OperationalReportsState extends State<_OperationalReports> {
  late Future<List<dynamic>> _future;
  bool _busy = false;

  String _reportLabel(dynamic value) {
    const labels = {
      'TRE_GIO': 'Trễ giờ',
      'CHUONG_NGAI': 'Chướng ngại đường',
      'HU_HONG_XE': 'Hư hỏng xe',
      'KHAN_CAP': 'Khẩn cấp',
      'KHAC': 'Khác',
      'THAP': 'Thấp',
      'TRUNG_BINH': 'Trung bình',
      'CAO': 'Cao',
      'MOI': 'Mới',
      'DANG_XU_LY': 'Đang xử lý',
      'DA_GIAI_QUYET': 'Đã giải quyết',
      'TAI_XE': 'Tài xế',
      'BAO_MAU': 'Bảo mẫu',
    };
    final text = value?.toString() ?? '';
    return labels[text] ?? text;
  }

  @override
  void initState() {
    super.initState();
    _future = ApiService.operationalIncidentReports();
  }

  void _reload() {
    if (!mounted) return;
    setState(() => _future = ApiService.operationalIncidentReports());
  }

  Future<void> _resolve(Map<String, dynamic> report) async {
    final id = int.tryParse(report['id']?.toString() ?? '');
    if (id == null || _busy) return;
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cập nhật báo cáo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              maxLength: 1000,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(
                labelText: 'Ghi chú xử lý',
                hintText: 'Nêu cách xử lý hoặc kết quả giải quyết',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('DANG_XU_LY'),
            child: const Text('Nhận xử lý'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().length < 5) return;
              Navigator.of(context).pop('DA_GIAI_QUYET');
            },
            child: const Text('Đã giải quyết'),
          ),
        ],
      ),
    );
    final note = controller.text.trim();
    controller.dispose();
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ApiService.updateOperationalIncidentReport(
        id,
        trangThai: result,
        ketQua: note.isEmpty ? null : note,
      );
      _reload();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _formatTime(dynamic value) {
    if (value == null) return '—';
    final text = value.toString();
    return text.length >= 16
        ? text.substring(0, 16).replaceFirst('T', ' ')
        : text;
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () {
        _reload();
        return finishRefresh(context, _future);
      },
      child: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorState(error: snapshot.error!, onRetry: _reload);
          }
          final reports = (snapshot.data ?? const [])
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          if (reports.isEmpty) {
            return emptyScrollableState('Chưa có báo cáo vận hành');
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (_busy) const LinearProgressIndicator(),
              ...reports.map((report) {
                final unresolved = report['trang_thai'] != 'DA_GIAI_QUYET';
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              report['muc_do'] == 'KHAN_CAP'
                                  ? Icons.warning_rounded
                                  : Icons.report_gmailerrorred_outlined,
                              color: report['muc_do'] == 'KHAN_CAP'
                                  ? Colors.red
                                  : null,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${_reportLabel(report['loai'])} • ${_reportLabel(report['muc_do'])}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Chip(
                              label: Text(_reportLabel(report['trang_thai'])),
                            ),
                          ],
                        ),
                        Text(
                          '${textOf(report, 'ten_tuyen')} • ${textOf(report, 'bien_so')} • chuyến ${textOf(report, 'chuyen_di_id')}',
                        ),
                        Text(
                          '${textOf(report, 'ten_nguoi_bao_cao')} (${_reportLabel(report['vai_tro'])}) • ${_formatTime(report['tao_luc'])}',
                        ),
                        const SizedBox(height: 6),
                        Text(textOf(report, 'noi_dung')),
                        if ((report['ket_qua_xu_ly']?.toString() ?? '')
                            .isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('Xử lý: ${report['ket_qua_xu_ly']}'),
                          ),
                        if (unresolved)
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.tonalIcon(
                              onPressed: _busy ? null : () => _resolve(report),
                              icon: const Icon(Icons.task_alt),
                              label: Text(
                                report['trang_thai'] == 'MOI'
                                    ? 'Nhận xử lý'
                                    : 'Cập nhật xử lý',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}

class _TripMonitor extends StatefulWidget {
  const _TripMonitor({super.key});

  @override
  State<_TripMonitor> createState() => _TripMonitorState();
}

class _TripMonitorState extends State<_TripMonitor> {
  DateTime? _selectedDate;
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _loadTrips();
  }

  String _dateValue(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String _dateLabel() {
    final date = _selectedDate;
    if (date == null) return 'Hôm nay';
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  Future<List<dynamic>> _loadTrips() => ApiService.monitor(
    ngay: _selectedDate == null ? null : _dateValue(_selectedDate!),
  );

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = _loadTrips();
    });
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (selected == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(selected.year, selected.month, selected.day);
      _future = _loadTrips();
    });
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () {
        _reload();
        return finishRefresh(context, _future);
      },
      child: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorState(error: snapshot.error!, onRetry: _reload);
          }
          final items = snapshot.data!;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _chooseDate,
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(_dateLabel()),
                    ),
                    if (_selectedDate != null) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _selectedDate = null;
                            _future = _loadTrips();
                          });
                        },
                        child: const Text('Hôm nay'),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? emptyScrollableState('Ngày này chưa có chuyến')
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(12),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final trip = items[index] as Map<String, dynamic>;
                          final viDo = trip['vi_do'];
                          final kinhDo = trip['kinh_do'];
                          final gps = viDo == null || kinhDo == null
                              ? 'Chưa có GPS'
                              : '$viDo, $kinhDo • ${textOf(trip, 'vi_tri_cap_nhat_luc', '—')}';
                          final tripId = int.tryParse(
                            trip['id']?.toString() ?? '',
                          );
                          final completed = trip['trang_thai'] == 'HOAN_THANH';
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                trip['trang_thai'] == 'DANG_CHAY'
                                    ? Icons.play_circle
                                    : completed
                                    ? Icons.check_circle
                                    : Icons.schedule,
                                color: trip['trang_thai'] == 'DANG_CHAY'
                                    ? Colors.green
                                    : null,
                              ),
                              title: Text(textOf(trip, 'ten_tuyen')),
                              subtitle: Text(
                                '${textOf(trip, 'bien_so')} • ${textOf(trip, 'chieu')} • ${textOf(trip, 'trang_thai')}\nBắt đầu: ${textOf(trip, 'bat_dau_luc', '—')} • Kết thúc: ${textOf(trip, 'ket_thuc_luc', '—')}\nGPS: $gps',
                              ),
                              isThreeLine: true,
                              trailing: completed && tripId != null
                                  ? IconButton(
                                      tooltip: 'Phát lại lộ trình GPS',
                                      icon: const Icon(Icons.route),
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => GpsTripReplayScreen(
                                              tripId: tripId,
                                              routeName: textOf(
                                                trip,
                                                'ten_tuyen',
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StaffInbox extends StatefulWidget {
  const _StaffInbox();

  @override
  State<_StaffInbox> createState() => _StaffInboxState();
}

class _StaffInboxState extends State<_StaffInbox> {
  late Future<List<dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = ApiService.staffNotifications();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.staffNotifications();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return ErrorState(error: snapshot.error!, onRetry: _reload);
        }
        final items = snapshot.data!;
        if (items.isEmpty) {
          return RefreshIndicator(
            onRefresh: () {
              _reload();
              return finishRefresh(context, _future);
            },
            child: emptyScrollableState('Chưa có thông báo phân công'),
          );
        }
        return RefreshIndicator(
          onRefresh: () {
            _reload();
            return finishRefresh(context, _future);
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index] as Map<String, dynamic>;
              return Card(
                child: ListTile(
                  leading: Icon(
                    item['loai_su_kien'] == 'ASSIGNMENT_CREATED'
                        ? Icons.person_add
                        : Icons.sync_alt,
                  ),
                  title: Text(textOf(item, 'tieu_de')),
                  subtitle: Text(
                    '${textOf(item, 'ten_nguoi_nhan')} • ${textOf(item, 'ten_tuyen')}\n${textOf(item, 'noi_dung')}',
                  ),
                  isThreeLine: true,
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _RouteBoard {
  final List<dynamic> incidents;
  final List<dynamic> pendingRequests;
  const _RouteBoard({required this.incidents, required this.pendingRequests});
}

class _RouteIncidents extends StatefulWidget {
  final VoidCallback onRefreshRequested;
  const _RouteIncidents({super.key, required this.onRefreshRequested});

  @override
  State<_RouteIncidents> createState() => _RouteIncidentsState();
}

class _RouteIncidentsState extends State<_RouteIncidents> {
  late Future<_RouteBoard> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_RouteBoard> _load() async {
    final results = await Future.wait([
      ApiService.routeIncidents(),
      ApiService.routeRequests(),
    ]);
    return _RouteBoard(incidents: results[0], pendingRequests: results[1]);
  }

  void _reload() {
    if (!mounted) return;
    setState(() => _future = _load());
  }

  String _formatTime(dynamic value) {
    if (value == null) return '—';
    final text = value.toString();
    return text.length >= 16
        ? text.substring(0, 16).replaceFirst('T', ' ')
        : text;
  }

  String _scopeLabel(dynamic value) {
    switch (value?.toString()) {
      case 'DEN_HET_CHUYEN':
        return 'Đến hết chuyến';
      case 'DEN_THOI_DIEM':
        return 'Theo thời gian';
      case 'DEN_DIEM_DUNG_KE_TIEP':
        return 'Đến điểm dừng kế tiếp';
      default:
        return '—';
    }
  }

  Future<void> _openRequest(int requestId) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _RouteRequestDialog(
        requestId: requestId,
        formatTime: _formatTime,
        scopeLabel: _scopeLabel,
      ),
    );
    if (mounted) widget.onRefreshRequested();
  }

  Future<void> _openIncident(int incidentId) async {
    try {
      final data = await ApiService.routeIncidentDetail(incidentId);
      if (!mounted) return;
      final request = data['yeuCau'];
      if (request is Map && request['id'] != null) {
        final id = int.tryParse(request['id'].toString());
        if (id != null) {
          await _openRequest(id);
          return;
        }
      }
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Chi tiết sự vụ lệch tuyến'),
          content: SingleChildScrollView(
            child: Text(
              'Trạng thái: ${textOf(data['suVu'] as Map<String, dynamic>? ?? const {}, 'trang_thai')}\n'
              'Mức độ: ${textOf(data['suVu'] as Map<String, dynamic>? ?? const {}, 'muc_do')}\n'
              'Khoảng cách lệch: ${textOf(data['suVu'] as Map<String, dynamic>? ?? const {}, 'cross_track_m')} m\n'
              'Bắt đầu: ${_formatTime(data['suVu']?['bat_dau_luc'])}\n'
              'Tài xế chưa gửi yêu cầu tuyến thay thế.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
    }
  }

  Widget _requestCard(Map<String, dynamic> item) {
    final scope = _scopeLabel(item['pham_vi_duyet']);
    return Card(
      child: InkWell(
        onTap: () {
          final id = int.tryParse(item['id']?.toString() ?? '');
          if (id != null) _openRequest(id);
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.alt_route, color: Colors.orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      textOf(item, 'ten_tuyen', 'Tuyến chưa đặt tên'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Chip(label: Text(textOf(item, 'trang_thai'))),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${textOf(item, 'bien_so')} • ${textOf(item, 'ten_tai_xe')} • ${textOf(item, 'chieu')}',
              ),
              const SizedBox(height: 4),
              Text('Lý do: ${textOf(item, 'ly_do')}'),
              if ((item['ghi_chu']?.toString() ?? '').isNotEmpty)
                Text('Ghi chú: ${item['ghi_chu']}'),
              const SizedBox(height: 4),
              Text(
                'Phạm vi đề xuất: $scope • Gửi: ${_formatTime(item['tao_luc'])}',
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () {
                  final id = int.tryParse(item['id']?.toString() ?? '');
                  if (id != null) _openRequest(id);
                },
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Xem và quyết định'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _incidentCard(Map<String, dynamic> item) {
    final active = ![
      'DA_HET_LECH',
      'DA_DONG',
    ].contains(item['trang_thai']?.toString());
    return Card(
      child: ListTile(
        onTap: () {
          final id = int.tryParse(item['id']?.toString() ?? '');
          if (id != null) _openIncident(id);
        },
        leading: Icon(
          active ? Icons.warning_amber_rounded : Icons.check_circle_outline,
          color: active ? Colors.redAccent : Colors.green,
        ),
        title: Text(
          '${textOf(item, 'ten_tuyen')} • ${textOf(item, 'bien_so')}',
        ),
        subtitle: Text(
          '${textOf(item, 'loai')} • ${textOf(item, 'muc_do')} • ${textOf(item, 'trang_thai')}\n'
          'Lệch ${textOf(item, 'cross_track_m')} m • Bắt đầu ${_formatTime(item['bat_dau_luc'])}\n'
          'Tài xế: ${textOf(item, 'ten_tai_xe')}',
        ),
        isThreeLine: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () {
        _reload();
        return finishRefresh(context, _future);
      },
      child: FutureBuilder<_RouteBoard>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorState(error: snapshot.error!, onRetry: _reload);
          }
          final board = snapshot.data!;
          final requests = board.pendingRequests
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          final incidents = board.incidents
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          if (requests.isEmpty && incidents.isEmpty) {
            return emptyScrollableState(
              'Chưa có sự vụ lệch tuyến hoặc yêu cầu thay thế',
            );
          }
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            children: [
              if (requests.isNotEmpty) ...[
                Text(
                  'Yêu cầu tuyến thay thế chờ duyệt (${requests.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ...requests.map(_requestCard),
              ],
              if (incidents.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Sự vụ gần đây',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ...incidents.map(_incidentCard),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _RouteRequestDialog extends StatefulWidget {
  final int requestId;
  final String Function(dynamic) formatTime;
  final String Function(dynamic) scopeLabel;

  const _RouteRequestDialog({
    required this.requestId,
    required this.formatTime,
    required this.scopeLabel,
  });

  @override
  State<_RouteRequestDialog> createState() => _RouteRequestDialogState();
}

class _RouteRequestDialogState extends State<_RouteRequestDialog> {
  late Future<Map<String, dynamic>> _future;
  final _reasonController = TextEditingController();
  String _scope = 'DEN_DIEM_DUNG_KE_TIEP';
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _load() async {
    final data = await ApiService.routeRequestDetail(widget.requestId);
    final request = data['yeuCau'];
    if (request is Map) {
      final scope = request['pham_vi_duyet']?.toString();
      if ([
        'DEN_DIEM_DUNG_KE_TIEP',
        'DEN_HET_CHUYEN',
        'DEN_THOI_DIEM',
      ].contains(scope)) {
        _scope = scope!;
      }
    }

    return data;
  }

  Future<void> _markSeen() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ApiService.markRouteRequestSeen(widget.requestId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã đánh dấu quản lý đã xem yêu cầu')),
      );
      setState(() => _future = _load());
    } catch (e) {
      if (mounted) setState(() => _error = formatErrorDetails(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decide(String action) async {
    if (_busy) return;
    if (action != 'DUYET' && _reasonController.text.trim().isEmpty) {
      setState(
        () =>
            _error = 'Vui lòng nhập lý do khi từ chối hoặc yêu cầu giải trình.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ApiService.decideRouteRequest(
        widget.requestId,
        hanhDong: action,
        phamVi: action == 'DUYET' ? _scope : null,
        hieuLucDen: action == 'DUYET' && _scope == 'DEN_THOI_DIEM'
            ? DateTime.now().add(const Duration(minutes: 30))
            : null,
        lyDo: _reasonController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = formatErrorDetails(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 760),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 220,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Không tải được chi tiết: ${snapshot.error}'),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Đóng'),
                    ),
                  ],
                );
              }
              final data = snapshot.data!;
              final request = Map<String, dynamic>.from(
                (data['yeuCau'] as Map?) ?? const {},
              );
              final current = Map<String, dynamic>.from(
                (data['phienBanHienTai'] as Map?) ?? const {},
              );
              final proposed = Map<String, dynamic>.from(
                (data['phienBanDeXuat'] as Map?) ?? const {},
              );
              final pending = request['trang_thai'] == 'CHO_DUYET';
              final baselineSegments =
                  (current['segments'] as List?) ?? const [];
              final proposedSegments =
                  (proposed['segments'] as List?) ?? const [];
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.alt_route),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Yêu cầu tuyến thay thế #${widget.requestId}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Đóng',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    if (baselineSegments.isNotEmpty ||
                        proposedSegments.isNotEmpty)
                      RouteIncidentMap(
                        baselineSegments: baselineSegments,
                        proposedSegments: proposedSegments,
                      ),
                    const SizedBox(height: 10),
                    Text(
                      '${request['ten_tuyen'] ?? ''} • ${request['bien_so'] ?? ''}\n'
                      'Tài xế: ${request['ten_tai_xe'] ?? '—'} • Trạng thái: ${request['trang_thai'] ?? '—'}\n'
                      'Lý do: ${request['ly_do'] ?? '—'}',
                    ),
                    if ((request['ghi_chu']?.toString() ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('Ghi chú: ${request['ghi_chu']}'),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      'Tuyến đề xuất: ${((proposed['tong_khoang_cach_m'] as num?) ?? 0).round()} m • '
                      '${((proposed['tong_thoi_gian_s'] as num?) ?? 0).round()} giây\n'
                      'Phạm vi: ${widget.scopeLabel(request['pham_vi_duyet'])} • '
                      'Gửi lúc: ${widget.formatTime(request['tao_luc'])}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (pending) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _scope,
                        decoration: const InputDecoration(
                          labelText: 'Phạm vi duyệt',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'DEN_DIEM_DUNG_KE_TIEP',
                            child: Text('Đến điểm dừng kế tiếp'),
                          ),
                          DropdownMenuItem(
                            value: 'DEN_HET_CHUYEN',
                            child: Text('Đến hết chuyến'),
                          ),
                          DropdownMenuItem(
                            value: 'DEN_THOI_DIEM',
                            child: Text('Trong 30 phút'),
                          ),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) =>
                                  setState(() => _scope = value ?? _scope),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _reasonController,
                        enabled: !_busy,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Lý do / ghi chú quyết định',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      if (_busy) const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: _busy ? null : _markSeen,
                            child: const Text('Đã xem'),
                          ),
                          FilledButton(
                            onPressed: _busy ? null : () => _decide('DUYET'),
                            child: const Text('Duyệt'),
                          ),
                          FilledButton.tonal(
                            onPressed: _busy ? null : () => _decide('TU_CHOI'),
                            child: const Text('Từ chối'),
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => _decide('YEU_CAU_GIAI_TRINH'),
                            child: const Text('Yêu cầu giải trình'),
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 10),
                      Text(
                        'Yêu cầu đã được xử lý: ${request['trang_thai'] ?? '—'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if ((data['quyetDinh'] as List?)?.isNotEmpty == true)
                        ...(data['quyetDinh'] as List).whereType<Map>().map(
                          (item) => Text(
                            '• ${item['hanh_dong']} • ${widget.formatTime(item['tao_luc'])}${item['ly_do'] == null ? '' : ' • ${item['ly_do']}'}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _VehicleInspectionExceptions extends StatefulWidget {
  const _VehicleInspectionExceptions({super.key});

  @override
  State<_VehicleInspectionExceptions> createState() =>
      _VehicleInspectionExceptionsState();
}

class _VehicleInspectionExceptionsState
    extends State<_VehicleInspectionExceptions> {
  late Future<List<dynamic>> _future;
  bool _busy = false;

  String _checkLabel(Object? key) {
    const labels = {
      'lop_xe': 'Lốp xe',
      'den_xe': 'Đèn xe',
      'phanh': 'Phanh',
      'day_an_toan': 'Dây an toàn',
      'cua_xe': 'Cửa xe',
      'thiet_bi_khan_cap': 'Thiết bị khẩn cấp',
    };
    final text = key?.toString() ?? '';
    return labels[text] ?? text;
  }

  @override
  void initState() {
    super.initState();
    _future = ApiService.vehicleInspectionExceptions();
  }

  void _reload() {
    if (mounted) {
      setState(() => _future = ApiService.vehicleInspectionExceptions());
    }
  }

  Future<void> _approve(int tripId) async {
    final controller = TextEditingController();
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Duyệt ngoại lệ checklist'),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          maxLength: 500,
          decoration: const InputDecoration(
            labelText: 'Lý do duyệt (tối thiểu 10 ký tự)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().length < 10) return;
              Navigator.of(context).pop(true);
            },
            child: const Text('Duyệt ngoại lệ'),
          ),
        ],
      ),
    );
    final reason = controller.text.trim();
    controller.dispose();
    if (approved != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await ApiService.approveVehicleInspectionException(tripId, lyDo: reason);
      _reload();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () {
      _reload();
      return finishRefresh(context, _future);
    },
    child: FutureBuilder<List<dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return ErrorState(error: snapshot.error!, onRetry: _reload);
        }
        final inspections = (snapshot.data ?? const [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        if (inspections.isEmpty) {
          return emptyScrollableState('Chưa có checklist cần duyệt');
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (_busy) const LinearProgressIndicator(),
            ...inspections.map((inspection) {
              final items = inspection['cac_muc'];
              final checks = items is Map
                  ? items.entries.toList()
                  : const <MapEntry<dynamic, dynamic>>[];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${textOf(inspection, 'ten_tuyen')} • ${textOf(inspection, 'bien_so')}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Chuyến ${textOf(inspection, 'chuyen_di_id')} • tài xế ${textOf(inspection, 'ten_tai_xe')} • ${textOf(inspection, 'trang_thai_chuyen')}',
                      ),
                      if ((inspection['ghi_chu']?.toString() ?? '').isNotEmpty)
                        Text('Ghi chú: ${inspection['ghi_chu']}'),
                      for (final item in checks)
                        Text(
                          '${_checkLabel(item.key)}: ${item.value == true ? 'Đạt' : 'Chưa đạt'}',
                          style: TextStyle(
                            color: item.value == true
                                ? Colors.green
                                : Colors.red,
                          ),
                        ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonalIcon(
                          onPressed: _busy
                              ? null
                              : () {
                                  final id = int.tryParse(
                                    inspection['chuyen_di_id'].toString(),
                                  );
                                  if (id != null) _approve(id);
                                },
                          icon: const Icon(Icons.verified_outlined),
                          label: const Text('Duyệt có lý do'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    ),
  );
}
