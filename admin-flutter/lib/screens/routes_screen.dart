import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../widgets/scheduled_time_field.dart';
import '../widgets/stop_map_picker.dart';
import '../widgets/route_stops_map_screen.dart';
import '../widgets/trip_date_field.dart';
import 'common.dart';

List<dynamic> _uniqueById(List<dynamic> items) {
  final ids = <int>{};
  return items.where((value) {
    final id = intOf(value as Map<String, dynamic>, 'id');
    return id != null && ids.add(id);
  }).toList();
}

int? _availableId(List<dynamic> items, int? id) {
  if (id == null) return null;
  return items.any((value) {
        final item = value as Map<String, dynamic>;
        return intOf(item, 'id') == id;
      })
      ? id
      : null;
}

class RoutesScreen extends StatefulWidget {
  const RoutesScreen({super.key});

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.list('/api/quan-ly/tuyen');
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.list('/api/quan-ly/tuyen');
    });
  }

  Future<void> _openRouteForm([Map<String, dynamic>? route]) async {
    List<dynamic> lists;
    try {
      lists = await Future.wait([
        ApiService.list('/api/quan-ly/xe'),
        ApiService.list('/api/quan-ly/tai-xe'),
        ApiService.list('/api/quan-ly/bao-mau'),
      ]);
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    final xe = _uniqueById(lists[0] as List<dynamic>);
    final currentTaiXeId = route == null ? null : intOf(route, 'tai_xe_id');
    final currentBaoMauId = route == null ? null : intOf(route, 'bao_mau_id');
    final taiXe = _uniqueById(lists[1] as List<dynamic>).where((e) {
      final item = e as Map<String, dynamic>;
      return boolOf(item, 'dang_hoat_dong', true) ||
          intOf(item, 'id') == currentTaiXeId;
    }).toList();
    final baoMau = _uniqueById(lists[2] as List<dynamic>).where((e) {
      final item = e as Map<String, dynamic>;
      return boolOf(item, 'dang_hoat_dong', true) ||
          intOf(item, 'id') == currentBaoMauId;
    }).toList();
    if (!mounted) return;

    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) =>
          _RouteFormDialog(route: route, xe: xe, taiXe: taiXe, baoMau: baoMau),
    );
    if (data == null) return;
    try {
      if (route == null) {
        await ApiService.request('POST', '/api/quan-ly/tuyen', body: data);
      } else {
        await ApiService.request(
          'PUT',
          '/api/quan-ly/tuyen/${route['id']}',
          body: data,
        );
      }
      if (!mounted) return;
      showSuccess(
        context,
        route == null ? 'Đã thêm tuyến' : 'Đã cập nhật tuyến',
      );
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-routes-list',
        onPressed: () => _openRouteForm(),
        child: const Icon(Icons.add_road),
      ),
      body: FutureBuilder<List<dynamic>>(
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
              child: emptyScrollableState('Chưa có tuyến'),
            );
          }
          return RefreshIndicator(
            onRefresh: () {
              _reload();
              return finishRefresh(context, _future);
            },
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 90),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index] as Map<String, dynamic>;
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.route),
                    title: Text(textOf(item, 'ten_tuyen')),
                    subtitle: Text(
                      'Xe ${textOf(item, 'bien_so')} • TX ${textOf(item, 'ten_tai_xe')} • BM ${textOf(item, 'ten_bao_mau', '—')}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Sửa tuyến',
                      onPressed: () => _openRouteForm(item),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RouteDetailScreen(route: item),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _RouteFormDialog extends StatefulWidget {
  final Map<String, dynamic>? route;
  final List<dynamic> xe;
  final List<dynamic> taiXe;
  final List<dynamic> baoMau;

  const _RouteFormDialog({
    this.route,
    required this.xe,
    required this.taiXe,
    required this.baoMau,
  });

  @override
  State<_RouteFormDialog> createState() => _RouteFormDialogState();
}

class _RouteFormDialogState extends State<_RouteFormDialog> {
  late final TextEditingController _ten;
  int? _xeId;
  int? _taiXeId;
  int? _baoMauId;
  String? _nameError;
  String? _vehicleError;
  String? _driverError;
  Map<int, Map<String, dynamic>> _driverEligibility = {};
  bool _loadingDriverEligibility = false;
  Object? _driverEligibilityLoadError;
  int _driverEligibilityRequest = 0;

  @override
  void initState() {
    super.initState();
    final route = widget.route;
    _ten = TextEditingController(
      text: route == null ? '' : textOf(route, 'ten_tuyen'),
    );
    _xeId = _availableId(
      widget.xe,
      route == null ? null : intOf(route, 'xe_id'),
    );
    _taiXeId = _availableId(
      widget.taiXe,
      route == null ? null : intOf(route, 'tai_xe_id'),
    );
    _baoMauId = _availableId(
      widget.baoMau,
      route == null ? null : intOf(route, 'bao_mau_id'),
    );
    if (_xeId != null) {
      _loadingDriverEligibility = true;
      _loadDriverEligibility();
    }
  }

  @override
  void dispose() {
    _ten.dispose();
    super.dispose();
  }

  String _driverEligibilityErrorMessage(Object error) {
    if (error is ApiException && error.statusCode == 404) {
      return 'Backend chưa có API kiểm tra điều kiện tài xế. '
          'Hãy cập nhật backend và kiểm tra API_BASE_URL của app.';
    }
    return 'Không thể kiểm tra điều kiện tài xế: $error';
  }

  Future<void> _loadDriverEligibility() async {
    final xeId = _xeId;
    final requestId = ++_driverEligibilityRequest;
    if (xeId == null) {
      setState(() {
        _driverEligibility = {};
        _loadingDriverEligibility = false;
        _driverEligibilityLoadError = null;
      });
      return;
    }
    setState(() {
      _driverEligibility = {};
      _loadingDriverEligibility = true;
      _driverEligibilityLoadError = null;
    });
    try {
      final items = await ApiService.list(
        '/api/quan-ly/tai-xe/dieu-kien-phan-cong?xeId=$xeId',
      );
      if (!mounted || requestId != _driverEligibilityRequest) return;
      setState(() {
        _driverEligibility = {
          for (final value in items)
            if (value is Map<String, dynamic>)
              if (intOf(value, 'id') case final int id) id: value,
        };
        _loadingDriverEligibility = false;
      });
    } catch (error) {
      if (!mounted || requestId != _driverEligibilityRequest) return;
      setState(() {
        _loadingDriverEligibility = false;
        _driverEligibilityLoadError = error;
      });
    }
  }

  void _submit() {
    final route = widget.route;
    final assignmentChanged =
        route == null ||
        _xeId != intOf(route, 'xe_id') ||
        _taiXeId != intOf(route, 'tai_xe_id');
    final driverStatus = _taiXeId == null
        ? null
        : _driverEligibility[_taiXeId]?['du_dieu_kien'] == true;
    setState(() {
      _nameError = _ten.text.trim().isEmpty ? 'Nhập tên tuyến.' : null;
      _vehicleError = _xeId == null ? 'Chọn xe.' : null;
      _driverError = _taiXeId == null
          ? 'Chọn tài xế.'
          : assignmentChanged && _loadingDriverEligibility
          ? 'Đang kiểm tra điều kiện phân công.'
          : assignmentChanged && _driverEligibilityLoadError != null
          ? 'Không thể xác minh điều kiện tài xế. Vui lòng thử lại.'
          : assignmentChanged && driverStatus != true
          ? 'Chọn tài xế đủ điều kiện với xe này.'
          : null;
    });
    if (_nameError != null || _vehicleError != null || _driverError != null) {
      return;
    }
    Navigator.pop(context, {
      'tenTuyen': _ten.text.trim(),
      'xeId': _xeId,
      'taiXeId': _taiXeId,
      'baoMauId': _baoMauId,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.route == null ? 'Thêm tuyến' : 'Sửa tuyến'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _ten,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              decoration: InputDecoration(
                labelText: 'Tên tuyến',
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _xeId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Xe',
                errorText: _vehicleError,
              ),
              items: widget.xe.map((e) {
                final item = e as Map<String, dynamic>;
                return DropdownMenuItem<int>(
                  value: item['id'] as int,
                  child: Text(
                    textOf(item, 'bien_so'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (v) {
                setState(() {
                  _xeId = v;
                  _vehicleError = null;
                  _driverError = null;
                });
                _loadDriverEligibility();
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _taiXeId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Tài xế đủ điều kiện với xe',
                errorText: _driverError,
              ),
              items: widget.taiXe.map((e) {
                final item = e as Map<String, dynamic>;
                final active = boolOf(item, 'dang_hoat_dong', true);
                final eligibility = _driverEligibility[intOf(item, 'id')];
                final eligible = eligibility?['du_dieu_kien'] == true;
                final currentlyAssigned =
                    intOf(item, 'id') == intOf(widget.route ?? {}, 'tai_xe_id');
                return DropdownMenuItem<int>(
                  value: item['id'] as int,
                  enabled: eligible || currentlyAssigned,
                  child: Text(
                    '${textOf(item, 'ho_ten')}${active ? '' : ' (đã khóa)'}${eligibility != null && !eligible ? ' (chưa đủ điều kiện)' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (v) => setState(() {
                _taiXeId = v;
                _driverError = null;
              }),
            ),
            if (_loadingDriverEligibility)
              const Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(),
                ),
              )
            else if (_driverEligibilityLoadError != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _driverEligibilityErrorMessage(
                          _driverEligibilityLoadError!,
                        ),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _loadingDriverEligibility
                            ? null
                            : _loadDriverEligibility,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Thử kiểm tra lại'),
                      ),
                    ],
                  ),
                ),
              )
            else if (_taiXeId != null &&
                _driverEligibility[_taiXeId]?['du_dieu_kien'] == false)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Tài xế chưa đủ điều kiện phân công: '
                    '${((_driverEligibility[_taiXeId]?['ly_do'] as List?) ?? const []).join(' ')}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              )
            else if (_xeId != null &&
                _driverEligibility.isNotEmpty &&
                !_driverEligibility.values.any(
                  (driver) => driver['du_dieu_kien'] == true,
                ))
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Không có tài xế đủ điều kiện cho xe này. '
                    'Mở mục Tài xế để xem và hoàn thiện hồ sơ.\n'
                    '${_driverEligibility.values.where((driver) => driver['du_dieu_kien'] != true).map((driver) {
                      final reasons = ((driver['ly_do'] as List?) ?? const []).join(' ');
                      return '${textOf(driver, 'ho_ten')}: $reasons';
                    }).join('\n')}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int?>(
              initialValue: _baoMauId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Bảo mẫu (không bắt buộc)',
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Không có'),
                ),
                ...widget.baoMau.map((e) {
                  final item = e as Map<String, dynamic>;
                  final active = boolOf(item, 'dang_hoat_dong', true);
                  return DropdownMenuItem<int?>(
                    value: item['id'] as int,
                    child: Text(
                      '${textOf(item, 'ho_ten')}${active ? '' : ' (đã khóa)'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
              ],
              onChanged: (v) => setState(() => _baoMauId = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Lưu')),
      ],
    );
  }
}

class RouteDetailScreen extends StatefulWidget {
  final Map<String, dynamic> route;
  final StopMapPicker? stopMapPicker;
  const RouteDetailScreen({super.key, required this.route, this.stopMapPicker});

  @override
  State<RouteDetailScreen> createState() => _RouteDetailScreenState();
}

class _RouteDetailScreenState extends State<RouteDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late Future<List<dynamic>> _stops;
  late Future<List<dynamic>> _roster;
  late Future<List<dynamic>> _trips;
  Future<Map<String, dynamic>>? _routeDirectionsFuture;
  List<Map<String, dynamic>> _stopItems = [];
  String _stopDirection = 'DON_SANG';
  String _direction = 'DON_SANG';
  DateTime _tripDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  Map<String, dynamic>? _preview;
  bool _loadingPreview = false;
  bool _creatingTrip = false;

  int get _routeId => intOf(widget.route, 'id')!;
  String get _tripDay => formatIsoDate(_tripDate);

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _reload() {
    _routeDirectionsFuture = null;
    _stops = _loadStops();
    _roster = ApiService.list('/api/quan-ly/dang-ky-tuyen?tuyenId=$_routeId');
    _trips = ApiService.tripsToday(_tripDay);
    _loadingPreview = true;
    _loadPreview(_tripDay, _direction);
  }

  Future<void> _loadPreview(String ngay, String chieu) async {
    try {
      final data = await ApiService.tripReadiness(
        _routeId,
        ngay: ngay,
        chieu: chieu,
      );
      if (!mounted || ngay != _tripDay || chieu != _direction) return;
      setState(() {
        _preview = data;
        _loadingPreview = false;
      });
    } catch (_) {
      if (!mounted || ngay != _tripDay || chieu != _direction) return;
      setState(() {
        _preview = null;
        _loadingPreview = false;
      });
    }
  }

  Future<List<dynamic>> _loadStops() async {
    final data = await ApiService.list(
      '/api/quan-ly/tuyen/$_routeId/diem-dung?chieu=$_stopDirection',
    );
    if (mounted) {
      setState(() {
        _stopItems = data
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      });
    }
    return data;
  }

  Future<void> _refreshDetails() {
    setState(_reload);
    return finishRefresh(context, Future.wait([_stops, _roster, _trips]));
  }

  Future<void> _addStop() async {
    await _openStopForm();
  }

  Future<void> _openStopForm({Map<String, dynamic>? stop}) async {
    final nextOrder = _stopItems.isEmpty
        ? 1
        : (_stopItems
                  .map((item) => intOf(item, 'thu_tu') ?? 0)
                  .fold<int>(0, (a, b) => a > b ? a : b) +
              1);
    final data = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _AddStopDialog(
        pickLocation: widget.stopMapPicker ?? showStopMapPicker,
        stop: stop,
        nextOrder: nextOrder,
        direction: _stopDirection,
      ),
    );
    if (data == null) return;
    try {
      final placeId = data['placeId'];
      final diaChi = data['diaChi'];
      final payload = <String, dynamic>{
        'ten': data['ten'],
        'viDo': double.tryParse(data['viDo'] ?? ''),
        'kinhDo': double.tryParse(data['kinhDo'] ?? ''),
        if (placeId != null && placeId.isNotEmpty) 'placeId': placeId,
        if (diaChi != null && diaChi.isNotEmpty) 'diaChi': diaChi,
        'gioDuKienDonSang': data['gioDon']!.isEmpty ? null : data['gioDon'],
        'gioDuKienTraChieu': data['gioTra']!.isEmpty ? null : data['gioTra'],
        'chieu': _stopDirection,
      };
      if (stop == null) {
        await ApiService.request(
          'POST',
          '/api/quan-ly/tuyen/$_routeId/diem-dung',
          body: payload,
        );
      } else {
        payload['thuTu'] = intOf(stop, 'thu_tu');
        await ApiService.request(
          'PUT',
          '/api/quan-ly/tuyen/$_routeId/diem-dung/${stop['id']}',
          body: payload,
        );
      }
      if (!mounted) return;
      showSuccess(
        context,
        stop == null ? 'Đã thêm điểm dừng' : 'Đã cập nhật điểm dừng',
      );
      setState(_reload);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<Map<String, dynamic>> _loadRouteDirections({bool force = false}) {
    if (force || _routeDirectionsFuture == null) {
      _routeDirectionsFuture = ApiService.routeDirections(_routeId);
    }
    return _routeDirectionsFuture!;
  }

  Future<void> _showRouteMap() async {
    if (!mounted) return;
    await showRouteStopsMap(
      context,
      routeId: _routeId,
      routeName: textOf(widget.route, 'ten_tuyen'),
      stopsFuture: _stops,
      loadDirections: _loadRouteDirections,
      reloadStops: () => ApiService.list(
        '/api/quan-ly/tuyen/$_routeId/diem-dung?chieu=$_stopDirection',
      ),
      tripsFuture: _trips,
      direction: _direction,
      stopDirection: _stopDirection,
    );
  }

  Future<void> _openAssign() async {
    List<dynamic> lists;
    try {
      lists = await Future.wait([
        ApiService.list('/api/quan-ly/hoc-sinh'),
        ApiService.list('/api/quan-ly/tuyen/$_routeId/diem-dung'),
      ]);
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (!mounted) return;
    final students = _uniqueById(lists[0] as List<dynamic>);
    final stops = _uniqueById(lists[1] as List<dynamic>);
    if (students.isEmpty || stops.isEmpty) {
      showError(context, 'Cần có học sinh và điểm dừng trước khi phân công');
      return;
    }
    int? hocSinhId;
    int? diemDungId = (stops.first as Map<String, dynamic>)['id'] as int;
    String direction = _direction;
    String? assignmentError;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Phân công học sinh'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: hocSinhId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Học sinh'),
                  items: students.map((e) {
                    final item = e as Map<String, dynamic>;
                    return DropdownMenuItem<int>(
                      value: item['id'] as int,
                      child: Text(
                        '${textOf(item, 'ho_ten')} (${textOf(item, 'ma_hs')})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (v) => setDialogState(() {
                    hocSinhId = v;
                    assignmentError = null;
                  }),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: diemDungId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Điểm dừng'),
                  items: stops.map((e) {
                    final item = e as Map<String, dynamic>;
                    return DropdownMenuItem<int>(
                      value: item['id'] as int,
                      child: Text(
                        '${textOf(item, 'thu_tu')}. ${textOf(item, 'ten')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (v) => setDialogState(() {
                    diemDungId = v;
                    assignmentError = null;
                  }),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: direction,
                  decoration: const InputDecoration(labelText: 'Chiều'),
                  items: const [
                    DropdownMenuItem(
                      value: 'DON_SANG',
                      child: Text('Đón sáng'),
                    ),
                    DropdownMenuItem(
                      value: 'TRA_CHIEU',
                      child: Text('Trả chiều'),
                    ),
                  ],
                  onChanged: (v) =>
                      setDialogState(() => direction = v ?? 'DON_SANG'),
                ),
                if (assignmentError != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        assignmentError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () {
                if (hocSinhId == null || diemDungId == null) {
                  setDialogState(
                    () => assignmentError = 'Chọn học sinh và điểm dừng.',
                  );
                  return;
                }
                _direction = direction;
                Navigator.pop(context, true);
              },
              child: const Text('Phân công'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || hocSinhId == null || diemDungId == null) return;
    try {
      await ApiService.request(
        'POST',
        '/api/quan-ly/dang-ky-tuyen',
        body: {
          'hocSinhId': hocSinhId,
          'tuyenId': _routeId,
          'diemDungId': diemDungId,
          'chieu': direction,
        },
      );
      if (!mounted) return;
      showSuccess(context, 'Đã phân công');
      setState(_reload);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _setTripDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    if (normalized == _tripDate) return;
    setState(() {
      _tripDate = normalized;
      _reload();
    });
  }

  Future<void> _pickTripDate() async {
    final picked = await showTripDatePickerDialog(
      context,
      initialDate: _tripDate,
    );
    if (picked != null) _setTripDate(picked);
  }

  Future<void> _resolveTripStaffing(Map<String, dynamic> trip) async {
    final tripId = intOf(trip, 'id');
    if (tripId == null) return;
    List<dynamic> results;
    try {
      results = await Future.wait([
        ApiService.tripStaffingHistory(tripId),
        ApiService.list('/api/quan-ly/bao-mau'),
      ]);
    } catch (error) {
      if (mounted) showError(context, error);
      return;
    }
    if (!mounted) return;
    final history = results[0] as List<dynamic>;
    final caregivers = (results[1] as List<dynamic>)
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) => boolOf(item, 'dang_hoat_dong', true))
        .toList();
    final latest = history.isEmpty
        ? null
        : Map<String, dynamic>.from(history.first as Map);
    final reasonController = TextEditingController();
    var mode = 'DRIVER_ONLY';
    int? caregiverId;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Xử lý nhân sự chuyến'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (latest?['trang_thai'] == 'PENDING') ...[
                  const Text(
                    'Báo cáo đang chờ xử lý',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(latest?['ly_do']?.toString() ?? ''),
                  const SizedBox(height: 12),
                ],
                DropdownButton<String>(
                  value: mode,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(
                      value: 'DRIVER_ONLY',
                      child: Text('Duyệt tài xế tự vận hành'),
                    ),
                    DropdownMenuItem(
                      value: 'REPLACE',
                      child: Text('Thay bảo mẫu cho chuyến này'),
                    ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => mode = value ?? 'DRIVER_ONLY'),
                ),
                if (mode == 'REPLACE') ...[
                  const SizedBox(height: 8),
                  DropdownButton<int?>(
                    value: caregiverId,
                    isExpanded: true,
                    hint: const Text('Chọn bảo mẫu thay thế'),
                    items: caregivers
                        .map(
                          (item) => DropdownMenuItem<int?>(
                            value: intOf(item, 'id'),
                            child: Text(
                              textOf(item, 'ho_ten'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => caregiverId = value),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: reasonController,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 500,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Lý do quyết định (ít nhất 10 ký tự)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed:
                  reasonController.text.trim().length < 10 ||
                      (mode == 'REPLACE' &&
                          (caregiverId == null || caregivers.isEmpty))
                  ? null
                  : () => Navigator.pop(context, {
                      'mode': mode,
                      'baoMauId': caregiverId,
                      'lyDo': reasonController.text.trim(),
                    }),
              child: const Text('Lưu quyết định'),
            ),
          ],
        ),
      ),
    );
    reasonController.dispose();
    if (result == null || !mounted) return;
    try {
      await ApiService.resolveTripStaffing(
        tripId,
        mode: result['mode'] as String,
        baoMauId: result['baoMauId'] as int?,
        lyDo: result['lyDo'] as String,
      );
      if (!mounted) return;
      showSuccess(context, 'Đã lưu quyết định nhân sự cho chuyến');
      setState(_reload);
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  Future<void> _createTrip() async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => _CreateTripDialog(
        initialDate: _tripDate,
        routeName: textOf(widget.route, 'ten_tuyen'),
        direction: _direction,
      ),
    );
    if (picked == null || !mounted) return;
    final ngay = formatIsoDate(picked);
    setState(() {
      _tripDate = picked;
      _creatingTrip = true;
      _reload();
    });
    try {
      await ApiService.request(
        'POST',
        '/api/quan-ly/chuyen-di',
        body: {'tuyenId': _routeId, 'ngay': ngay, 'chieu': _direction},
      );
      if (!mounted) return;
      setState(() {
        _creatingTrip = false;
        _reload();
      });
      showSuccess(context, 'Đã tạo chuyến');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _creatingTrip = false;
        _reload();
      });
      showError(context, e);
    }
  }

  Future<void> _finalizeTrip(Map<String, dynamic> trip) async {
    final ok = await confirmAction(
      context,
      title: 'Chốt chuyến',
      message:
          'Lưu cố định thứ tự điểm dừng và danh sách học sinh của chuyến này. '
          'Cấu hình chỉ được mở lại để chỉnh cho các chuyến sau khi chuyến hoàn tất.',
    );
    if (ok != true) return;
    final id = intOf(trip, 'id');
    if (id == null) return;
    try {
      await ApiService.finalizeTrip(id);
      if (!mounted) return;
      showSuccess(context, 'Đã chốt chuyến và khóa cấu hình');
      setState(_reload);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(textOf(widget.route, 'ten_tuyen')),
        actions: [
          IconButton(
            tooltip: 'Bản đồ tuyến',
            onPressed: _showRouteMap,
            icon: const Icon(Icons.map_outlined),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(text: 'Điểm dừng'),
            Tab(text: 'Phân công'),
            Tab(text: 'Chuyến'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [_stopList(), _rosterTab(), _tripTab()],
      ),
    );
  }

  String _gioDiemDung(Map<String, dynamic> item) {
    final don = textOf(item, 'gio_du_kien_don_sang');
    final tra = textOf(item, 'gio_du_kien_tra_chieu');
    final legacy = textOf(item, 'gio_du_kien');
    return _stopDirection == 'TRA_CHIEU'
        ? (tra.isNotEmpty ? tra : (legacy.isNotEmpty ? legacy : don))
        : (don.isNotEmpty ? don : (legacy.isNotEmpty ? legacy : tra));
  }

  Future<void> _onReorderStop(int oldIndex, int newIndex) async {
    if (oldIndex == newIndex) return;
    final previous = List<Map<String, dynamic>>.of(_stopItems);
    final moved = _stopItems.removeAt(oldIndex);
    _stopItems.insert(newIndex, moved);
    setState(() {
      _stopItems = _stopItems
          .asMap()
          .entries
          .map((entry) => {...entry.value, 'thu_tu': entry.key + 1})
          .toList();
    });
    try {
      await ApiService.request(
        'PUT',
        '/api/quan-ly/tuyen/$_routeId/diem-dung-thu-tu',
        body: {
          'danhSachIds': _stopItems.map((item) => intOf(item, 'id')).toList(),
          'chieu': _stopDirection,
        },
      );
      if (mounted) setState(_reload);
    } catch (e) {
      if (!mounted) return;
      setState(() => _stopItems = previous);
      showError(context, e);
    }
  }

  Widget _directionPicker() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'DON_SANG',
                  label: Text('Đón sáng'),
                  icon: Icon(Icons.wb_twilight),
                ),
                ButtonSegment(
                  value: 'TRA_CHIEU',
                  label: Text('Trả chiều'),
                  icon: Icon(Icons.wb_sunny_outlined),
                ),
              ],
              selected: {_stopDirection},
              onSelectionChanged: (value) {
                setState(() {
                  _stopDirection = value.first;
                  _stops = _loadStops();
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _stopList() {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-route-stops',
        onPressed: _addStop,
        icon: const Icon(Icons.add_location_alt),
        label: const Text('Thêm điểm dừng'),
      ),
      body: Column(
        children: [
          _directionPicker(),
          Expanded(
            child: FutureBuilder<List<dynamic>>(
              future: _stops,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return ErrorState(
                    error: snapshot.error!,
                    onRetry: () => setState(_reload),
                  );
                }
                if (_stopItems.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: _refreshDetails,
                    child: emptyScrollableState('Chưa có điểm dừng'),
                  );
                }
                return RefreshIndicator(
                  onRefresh: _refreshDetails,
                  child: ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 110),
                    itemCount: _stopItems.length,
                    onReorderItem: _onReorderStop,
                    itemBuilder: (context, index) {
                      final item = _stopItems[index];
                      final diaChi = textOf(item, 'dia_chi');
                      final toaDo =
                          '${textOf(item, 'vi_do')}, ${textOf(item, 'kinh_do')}';
                      final nhanViTri = diaChi.isNotEmpty
                          ? diaChi
                          : 'Chưa xác định địa chỉ • $toaDo';
                      final gio = _gioDiemDung(item);
                      return Container(
                        key: ValueKey('stop-${item['id']}-$index'),
                        margin: const EdgeInsets.only(bottom: 8),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: 30,
                                child: Column(
                                  children: [
                                    Container(
                                      width: 12,
                                      height: 12,
                                      margin: const EdgeInsets.only(top: 18),
                                      decoration: BoxDecoration(
                                        color: index == 0
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                            : Theme.of(context)
                                                  .colorScheme
                                                  .primaryContainer,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Container(
                                        width: 2,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: 0.35),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Card(
                                  margin: EdgeInsets.zero,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () => _openStopForm(stop: item),
                                    child: Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        10,
                                        4,
                                        10,
                                      ),
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 15,
                                            child: Text(
                                              '${index + 1}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  textOf(item, 'ten'),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall,
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  gio.isEmpty
                                                      ? 'Chưa có giờ dự kiến'
                                                      : 'Giờ dự kiến: $gio',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodyMedium,
                                                ),
                                                Text(
                                                  nhanViTri,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Sửa điểm dừng',
                                            onPressed: () =>
                                                _openStopForm(stop: item),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                            ),
                                          ),
                                          ReorderableDragStartListener(
                                            index: index,
                                            child: const Padding(
                                              padding: EdgeInsets.all(8),
                                              child: Icon(Icons.drag_handle),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Xóa điểm dừng',
                                            icon: const Icon(
                                              Icons.delete_outline,
                                            ),
                                            onPressed: () async {
                                              if (!await confirmAction(
                                                context,
                                                title: 'Xóa điểm dừng',
                                                message: textOf(item, 'ten'),
                                              )) {
                                                return;
                                              }
                                              try {
                                                await ApiService.request(
                                                  'DELETE',
                                                  '/api/quan-ly/tuyen/$_routeId/diem-dung/${item['id']}',
                                                );
                                                setState(_reload);
                                              } catch (e) {
                                                if (context.mounted) {
                                                  showError(context, e);
                                                }
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _rosterTab() {
    return RefreshIndicator(
      onRefresh: _refreshDetails,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _direction,
                    decoration: const InputDecoration(labelText: 'Chiều'),
                    items: const [
                      DropdownMenuItem(
                        value: 'DON_SANG',
                        child: Text('Đón sáng'),
                      ),
                      DropdownMenuItem(
                        value: 'TRA_CHIEU',
                        child: Text('Trả chiều'),
                      ),
                    ],
                    onChanged: (v) =>
                        setState(() => _direction = v ?? 'DON_SANG'),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _openAssign,
                      icon: const Icon(Icons.person_add_alt),
                      label: const Text(
                        'Chọn học sinh và điểm dừng để phân công',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Sau khi quản lý chốt chuyến, không thể đổi phân công, '
                    'điểm dừng hoặc thứ tự cho tới khi chuyến hoàn tất.',
                    textAlign: TextAlign.start,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<dynamic>>(
            future: _roster,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return ErrorState(
                  error: snapshot.error!,
                  onRetry: () => setState(_reload),
                );
              }
              final items = snapshot.data!;
              if (items.isEmpty) {
                return const EmptyState(message: 'Chưa phân công học sinh');
              }
              return Column(
                children: items.map((e) {
                  final item = e as Map<String, dynamic>;
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.school),
                      title: Text(textOf(item, 'ho_ten')),
                      subtitle: Text(
                        '${textOf(item, 'ten_diem_dung')} • ${textOf(item, 'chieu')}',
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.person_remove_outlined),
                        onPressed: () async {
                          if (!await confirmAction(
                            context,
                            title: 'Bỏ phân công',
                            message: textOf(item, 'ho_ten'),
                          )) {
                            return;
                          }
                          try {
                            await ApiService.request(
                              'DELETE',
                              '/api/quan-ly/dang-ky-tuyen/${item['hoc_sinh_id']}/$_routeId/${item['chieu']}',
                            );
                            setState(_reload);
                          } catch (e) {
                            if (context.mounted) showError(context, e);
                          }
                        },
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

  String _directionLabel(String direction) =>
      direction == 'TRA_CHIEU' ? 'Trả chiều' : 'Đón sáng';

  String _tripStatusLabel(Map<String, dynamic>? trip) {
    if (trip == null) return 'Chưa tạo';
    if (trip['chot_luc'] != null) return 'Đã chốt';
    switch (textOf(trip, 'trang_thai')) {
      case 'CHUA_CHAY':
        return 'Chưa chốt';
      case 'DANG_CHAY':
        return 'Đang chạy';
      case 'HOAN_THANH':
        return 'Hoàn thành';
      default:
        return textOf(trip, 'trang_thai');
    }
  }

  Widget _tripCalendarHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Ngày trước',
            onPressed: () =>
                _setTripDate(_tripDate.subtract(const Duration(days: 1))),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _pickTripDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                formatVnDate(_tripDate),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Ngày sau',
            onPressed: () =>
                _setTripDate(_tripDate.add(const Duration(days: 1))),
            icon: const Icon(Icons.chevron_right),
          ),
          TextButton(
            onPressed: () {
              final now = DateTime.now();
              _setTripDate(DateTime(now.year, now.month, now.day));
            },
            child: const Text('Hôm nay'),
          ),
        ],
      ),
    );
  }

  Widget _previewMessages(List<dynamic> items, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final raw in items)
          if (raw is Map)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: TextStyle(color: color)),
                  Expanded(
                    child: Text(
                      raw['thongDiep']?.toString() ?? '',
                      style: TextStyle(color: color),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _tripTab() {
    return FutureBuilder<List<dynamic>>(
      future: _trips,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return ErrorState(
            error: snapshot.error!,
            onRetry: () => setState(_reload),
          );
        }
        final chuyens = (snapshot.data ?? []).where((raw) {
          final trip = raw as Map<String, dynamic>;
          return intOf(trip, 'tuyen_id') == _routeId &&
              textOf(trip, 'chieu') == _direction;
        }).toList();
        final chuyen = chuyens.isEmpty
            ? null
            : Map<String, dynamic>.from(chuyens.first as Map);
        final daCoChuyen = chuyen != null;
        final preview = _preview;
        final coTheTao = preview?['coTheTao'] != false;
        final lyDo = (preview?['lyDo'] as List?) ?? const [];
        final canhBao = (preview?['canhBao'] as List?) ?? const [];
        final thongTin = preview?['thongTin'] is Map
            ? Map<String, dynamic>.from(
                (preview?['thongTin'] as Map?) ?? const {},
              )
            : null;
        final colors = Theme.of(context).colorScheme;

        return Column(
          children: [
            _tripCalendarHeader(),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'DON_SANG', label: Text('Đón sáng')),
                  ButtonSegment(value: 'TRA_CHIEU', label: Text('Trả chiều')),
                ],
                selected: {_direction},
                onSelectionChanged: (selected) {
                  if (selected.isEmpty) return;
                  final next = selected.first;
                  if (next == _direction) return;
                  setState(() {
                    _direction = next;
                    _reload();
                  });
                },
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Chuyến ${_directionLabel(_direction)} cho '
                      '${textOf(widget.route, 'ten_tuyen')}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: ListTile(
                        leading: Icon(
                          daCoChuyen ? Icons.directions_bus : Icons.today,
                        ),
                        title: Text(
                          daCoChuyen
                              ? _tripStatusLabel(chuyen)
                              : 'Chưa tạo chuyến',
                        ),
                        subtitle: Text(
                          chuyen != null
                              ? 'Ngày ${textOf(chuyen, 'ngay')} • '
                                    '${_directionLabel(textOf(chuyen, 'chieu'))} • '
                                    '${textOf(chuyen, 'trang_thai')}'
                              : 'Chưa có chuyến cho ${formatVnDate(_tripDate)}.',
                        ),
                      ),
                    ),
                    if (chuyen != null) ...[
                      const SizedBox(height: 8),
                      if (chuyen['chot_luc'] == null &&
                          textOf(chuyen, 'trang_thai') == 'CHUA_CHAY')
                        FilledButton.icon(
                          onPressed: () => _finalizeTrip(chuyen),
                          icon: const Icon(Icons.lock_outline),
                          label: const Text('Chốt chuyến và khóa cấu hình'),
                        )
                      else if (chuyen['chot_luc'] != null)
                        const Text(
                          'Chuyến đã chốt; cấu hình và phân công đang bị khóa.',
                          textAlign: TextAlign.center,
                        ),
                      if (chuyen['chot_luc'] != null &&
                          textOf(chuyen, 'trang_thai') == 'CHUA_CHAY')
                        OutlinedButton.icon(
                          onPressed: () => _resolveTripStaffing(chuyen),
                          icon: const Icon(Icons.manage_accounts_outlined),
                          label: const Text('Xử lý vắng / thay bảo mẫu'),
                        ),
                    ],
                    const SizedBox(height: 12),
                    if (!daCoChuyen && _loadingPreview)
                      const LinearProgressIndicator()
                    else if (!daCoChuyen && preview != null) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    coTheTao
                                        ? Icons.fact_check_outlined
                                        : Icons.warning_amber_rounded,
                                    color: coTheTao
                                        ? colors.primary
                                        : colors.error,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      coTheTao
                                          ? 'Sẵn sàng tạo chuyến'
                                          : 'Chưa thể tạo chuyến',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                  ),
                                ],
                              ),
                              if (thongTin != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'Xe ${textOf(thongTin, 'bienSo', '—')} • '
                                  'Tài xế ${textOf(thongTin, 'tenTaiXe', '—')}',
                                ),
                                Text(
                                  'Bảo mẫu ${textOf(thongTin, 'tenBaoMau', '—')} • '
                                  '${thongTin['soDiemDung'] ?? 0} điểm dừng'
                                  ' (${thongTin['soDiemDungCoToaDo'] ?? 0} có tọa độ) • '
                                  '${thongTin['soHocSinh'] ?? 0} học sinh',
                                ),
                              ],
                              _previewMessages(lyDo, colors.error),
                              _previewMessages(canhBao, colors.tertiary),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    FilledButton.icon(
                      onPressed: _creatingTrip || daCoChuyen || !coTheTao
                          ? null
                          : _createTrip,
                      icon: _creatingTrip
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.add),
                      label: Text(
                        _creatingTrip ? 'Đang tạo chuyến...' : 'Tạo chuyến',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CreateTripDialog extends StatefulWidget {
  final DateTime initialDate;
  final String routeName;
  final String direction;

  const _CreateTripDialog({
    required this.initialDate,
    required this.routeName,
    required this.direction,
  });

  @override
  State<_CreateTripDialog> createState() => _CreateTripDialogState();
}

class _CreateTripDialogState extends State<_CreateTripDialog> {
  late final TextEditingController _dateController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _dateController = TextEditingController(
      text: formatVnDate(widget.initialDate),
    );
  }

  @override
  void dispose() {
    _dateController.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = parseVnDate(_dateController.text);
    if (parsed == null) {
      setState(() {
        _error = 'Nhập ngày theo định dạng DD/MM/YYYY hợp lệ.';
      });
      return;
    }
    Navigator.pop(context, parsed);
  }

  @override
  Widget build(BuildContext context) {
    final direction = widget.direction == 'TRA_CHIEU'
        ? 'Trả chiều'
        : 'Đón sáng';
    return AlertDialog(
      title: const Text('Tạo chuyến'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.routeName} • $direction',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            TripDateField(
              controller: _dateController,
              errorText: _error,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onPicked: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 8),
            Text(
              'Nhập DD/MM/YYYY hoặc chọn lịch ở biểu tượng bên phải.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Tạo chuyến')),
      ],
    );
  }
}

class _AddStopDialog extends StatefulWidget {
  final StopMapPicker pickLocation;
  final Map<String, dynamic>? stop;
  final int nextOrder;
  final String direction;

  const _AddStopDialog({
    required this.pickLocation,
    this.stop,
    required this.nextOrder,
    required this.direction,
  });

  @override
  State<_AddStopDialog> createState() => _AddStopDialogState();
}

class _AddStopDialogState extends State<_AddStopDialog> {
  final _name = TextEditingController();
  final _donController = ScheduledTimeFieldController();
  final _traController = ScheduledTimeFieldController();
  StopMapSelection? _selection;
  TimeOfDay? _gioDon;
  TimeOfDay? _gioTra;
  String? _nameError;
  String? _locationError;

  @override
  void initState() {
    super.initState();
    final stop = widget.stop;
    if (stop == null) return;
    _name.text = textOf(stop, 'ten');
    _gioDon = _parseTime(
      textOf(stop, 'gio_du_kien_don_sang').isNotEmpty
          ? textOf(stop, 'gio_du_kien_don_sang')
          : textOf(stop, 'gio_du_kien'),
    );
    _gioTra = _parseTime(
      textOf(stop, 'gio_du_kien_tra_chieu').isNotEmpty
          ? textOf(stop, 'gio_du_kien_tra_chieu')
          : textOf(stop, 'gio_du_kien'),
    );
  }

  TimeOfDay? _parseTime(String value) {
    final match = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(value);
    if (match == null) return null;
    return TimeOfDay(
      hour: int.parse(match.group(1)!),
      minute: int.parse(match.group(2)!),
    );
  }

  String _timeText(TimeOfDay? time) {
    if (time == null) return '';
    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
  }

  String _stopText(String key) {
    final stop = widget.stop;
    return stop == null ? '' : textOf(stop, key);
  }

  @override
  void dispose() {
    _name.dispose();
    _donController.dispose();
    _traController.dispose();
    super.dispose();
  }

  Future<void> _pickOnMap() async {
    try {
      final selected = await widget.pickLocation(
        context,
        initialLat:
            _selection?.position.latitude ??
            double.tryParse(_stopText('vi_do')),
        initialLng:
            _selection?.position.longitude ??
            double.tryParse(_stopText('kinh_do')),
      );
      if (selected == null || !mounted) return;
      setState(() {
        _selection = selected;
        _locationError = null;
      });
    } catch (error) {
      if (mounted) showError(context, error);
    }
  }

  void _submit() {
    final stop = widget.stop;
    final selection = _selection;
    final latitude =
        selection?.position.latitude ?? double.tryParse(_stopText('vi_do'));
    final longitude =
        selection?.position.longitude ?? double.tryParse(_stopText('kinh_do'));
    final nameError = _name.text.trim().isEmpty
        ? 'Vui lòng nhập tên điểm dừng.'
        : null;
    final locationError =
        (selection == null && stop == null) ||
            latitude == null ||
            longitude == null
        ? 'Vui lòng chọn vị trí trên bản đồ.'
        : null;
    if (nameError != null || locationError != null) {
      setState(() {
        _nameError = nameError;
        _locationError = locationError;
      });
      return;
    }
    final placeId = selection?.placeId?.trim().isNotEmpty == true
        ? selection!.placeId!.trim()
        : _stopText('goong_place_id');
    final diaChi = selection?.address?.trim().isNotEmpty == true
        ? selection!.address!.trim()
        : _stopText('dia_chi');
    final data = <String, String>{
      'thuTu': stop == null ? '' : (intOf(stop, 'thu_tu')?.toString() ?? ''),
      'ten': _name.text.trim(),
      'viDo': latitude!.toStringAsFixed(6),
      'kinhDo': longitude!.toStringAsFixed(6),
      'gioDon': _timeText(_gioDon),
      'gioTra': _timeText(_gioTra),
    };
    if (placeId.isNotEmpty) data['placeId'] = placeId;
    if (diaChi.isNotEmpty) data['diaChi'] = diaChi;
    Navigator.pop(context, data);
  }

  @override
  Widget build(BuildContext context) {
    final stop = widget.stop;
    final address =
        _selection?.displayText ??
        (_stopText('dia_chi').isNotEmpty
            ? _stopText('dia_chi')
            : 'Chưa chọn vị trí trên bản đồ');
    return AlertDialog(
      title: Text(stop == null ? 'Thêm điểm dừng mới' : 'Sửa điểm dừng'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Thứ tự',
                  helperText: 'Thứ tự được điền tự động; kéo thả để sắp xếp',
                ),
                child: Text(
                  stop == null
                      ? '${widget.nextOrder}'
                      : '${intOf(stop, 'thu_tu') ?? widget.nextOrder}',
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: _name,
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Tên điểm dừng',
                  errorText: _nameError,
                ),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _pickOnMap,
                icon: const Icon(Icons.map_outlined),
                label: const Text('Chọn trên bản đồ'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  address,
                  key: const ValueKey('selected-stop-address'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _locationError == null
                        ? Theme.of(context).colorScheme.onSurfaceVariant
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            ),
            if (_locationError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 16,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _locationError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ScheduledTimeField(
              controller: _donController,
              initialTime: _gioDon,
              label: 'Giờ đón sáng (HH:mm)',
              onChanged: (value) => _gioDon = value,
            ),
            const SizedBox(height: 10),
            ScheduledTimeField(
              controller: _traController,
              initialTime: _gioTra,
              label: 'Giờ trả chiều (HH:mm)',
              onChanged: (value) => _gioTra = value,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Lưu')),
      ],
    );
  }
}
