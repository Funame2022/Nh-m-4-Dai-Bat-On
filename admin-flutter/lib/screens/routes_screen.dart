import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../widgets/scheduled_time_field.dart';
import '../widgets/stop_map_picker.dart';
import 'common.dart';
import 'fleet_screen.dart' show InputField, showInputDialog;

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
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError)
            return ErrorState(error: snapshot.error!, onRetry: _reload);
          final items = snapshot.data!;
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: () {
                _reload();
                return finishRefresh(_future);
              },
              child: emptyScrollableState('Chưa có tuyến'),
            );
          }
          return RefreshIndicator(
            onRefresh: () {
              _reload();
              return finishRefresh(_future);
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
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Sửa tuyến',
                          onPressed: () => _openRouteForm(item),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        const Icon(Icons.chevron_right),
                      ],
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
  }

  @override
  void dispose() {
    _ten.dispose();
    super.dispose();
  }

  void _submit() {
    if (_ten.text.trim().isEmpty || _xeId == null || _taiXeId == null) {
      showError(context, 'Nhập tên tuyến, chọn xe và tài xế');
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
              decoration: const InputDecoration(labelText: 'Tên tuyến'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _xeId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Xe'),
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
              onChanged: (v) => setState(() => _xeId = v),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: _taiXeId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Tài xế đang hoạt động',
              ),
              items: widget.taiXe.map((e) {
                final item = e as Map<String, dynamic>;
                final active = boolOf(item, 'dang_hoat_dong', true);
                return DropdownMenuItem<int>(
                  value: item['id'] as int,
                  child: Text(
                    '${textOf(item, 'ho_ten')}${active ? '' : ' (đã khóa)'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (v) => setState(() => _taiXeId = v),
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
  List<Map<String, dynamic>> _stopItems = [];
  String _stopDirection = 'DON_SANG';
  String _direction = 'DON_SANG';
  String? _tripDay;

  int get _routeId => intOf(widget.route, 'id')!;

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
    _stops = _loadStops();
    _roster = ApiService.list('/api/quan-ly/dang-ky-tuyen?tuyenId=$_routeId');
    _trips = ApiService.tripsToday(_tripDay);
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
    return finishRefresh(Future.wait([_stops, _roster, _trips]));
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

  Future<void> _showRouteMap() async {
    try {
      final stops = await _stops;
      if (!mounted) return;
      await showRouteStopsMap(context, stops);
    } catch (e) {
      if (mounted) showError(context, e);
    }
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
                  onChanged: (v) => setDialogState(() => hocSinhId = v),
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
                  onChanged: (v) => setDialogState(() => diemDungId = v),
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
                  showError(context, 'Chọn học sinh và điểm dừng');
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

  Future<void> _createTrip() async {
    final data = await showInputDialog(context, 'Tạo chuyến', const [
      InputField('ngay', 'Ngày (YYYY-MM-DD, trống = hôm nay)'),
    ]);
    if (data == null) return;
    final ngay = data['ngay']!.trim();
    _tripDay = ngay.isEmpty ? null : ngay;
    try {
      await ApiService.request(
        'POST',
        '/api/quan-ly/chuyen-di',
        body: {
          'tuyenId': _routeId,
          'ngay': ngay.isEmpty ? null : ngay,
          'chieu': _direction,
        },
      );
      if (!mounted) return;
      showSuccess(context, 'Đã tạo chuyến');
      setState(_reload);
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.statusCode == 409) {
        setState(_reload);
        return;
      }
      showError(context, e);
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
      _stopItems = _stopItems.asMap().entries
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
                                          icon: const Icon(Icons.edit_outlined),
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
                    'Danh sách phân công được khóa khi tuyến đang có chuyến chạy.',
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
              if (snapshot.connectionState == ConnectionState.waiting)
                return const Center(child: CircularProgressIndicator());
              if (snapshot.hasError)
                return ErrorState(
                  error: snapshot.error!,
                  onRetry: () => setState(_reload),
                );
              final items = snapshot.data!;
              if (items.isEmpty)
                return const EmptyState(message: 'Chưa phân công học sinh');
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
                          ))
                            return;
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
        final chuyens = snapshot.data!.where((raw) {
          final trip = raw as Map<String, dynamic>;
          return intOf(trip, 'tuyen_id') == _routeId &&
              textOf(trip, 'chieu') == _direction;
        }).toList();
        final daCoChuyen = chuyens.isNotEmpty;
        final chuyen = daCoChuyen
            ? chuyens.first as Map<String, dynamic>
            : null;
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  daCoChuyen ? Icons.directions_bus : Icons.today,
                  size: 64,
                  color: Colors.teal,
                ),
                const SizedBox(height: 12),
                Text(
                  'Chuyến ${_direction == 'DON_SANG' ? 'đón sáng' : 'trả chiều'} '
                  'cho ${textOf(widget.route, 'ten_tuyen')}',
                  textAlign: TextAlign.center,
                ),
                if (chuyen != null) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_available),
                      title: Text(textOf(chuyen, 'trang_thai')),
                      subtitle: Text(
                        'Ngày ${textOf(chuyen, 'ngay')} • ${textOf(chuyen, 'chieu')}',
                      ),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 8),
                  const Text('Chưa có chuyến cho ngày đang xem.'),
                ],
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _direction,
                  decoration: const InputDecoration(labelText: 'Chiều'),
                  items: const [
                    DropdownMenuItem(value: 'DON_SANG', child: Text('Đón sáng')),
                    DropdownMenuItem(value: 'TRA_CHIEU', child: Text('Trả chiều')),
                  ],
                  onChanged: (v) => setState(() => _direction = v ?? 'DON_SANG'),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: daCoChuyen ? null : _createTrip,
                  icon: const Icon(Icons.add),
                  label: const Text('Tạo chuyến'),
                ),
              ],
            ),
          ),
        );
      },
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
    final selected = await widget.pickLocation(
      context,
      initialLat: _selection?.position.latitude ??
          double.tryParse(_stopText('vi_do')),
      initialLng: _selection?.position.longitude ??
          double.tryParse(_stopText('kinh_do')),
    );
    if (selected == null || !mounted) return;
    setState(() => _selection = selected);
  }

  void _submit() {
    if (_name.text.trim().isEmpty) {
      showError(context, 'Vui lòng nhập tên điểm dừng.');
      return;
    }
    final stop = widget.stop;
    final selection = _selection;
    final viDo = selection?.position.latitude ??
        double.tryParse(_stopText('vi_do'));
    final kinhDo = selection?.position.longitude ??
        double.tryParse(_stopText('kinh_do'));
    if ((selection == null && stop == null) || viDo == null || kinhDo == null) {
      showError(context, 'Vui lòng chọn vị trí trên bản đồ.');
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
      'viDo': viDo.toStringAsFixed(6),
      'kinhDo': kinhDo.toStringAsFixed(6),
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
    final address = _selection?.displayText ??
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
                decoration: const InputDecoration(labelText: 'Tên điểm dừng'),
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
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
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
