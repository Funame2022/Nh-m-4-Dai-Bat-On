import 'package:flutter/material.dart';

import '../services/api_service.dart';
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
  const RouteDetailScreen({super.key, required this.route});

  @override
  State<RouteDetailScreen> createState() => _RouteDetailScreenState();
}

class _RouteDetailScreenState extends State<RouteDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  late Future<List<dynamic>> _stops;
  late Future<List<dynamic>> _roster;
  String _direction = 'DON_SANG';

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
    _stops = ApiService.list('/api/quan-ly/tuyen/$_routeId/diem-dung');
    _roster = ApiService.list('/api/quan-ly/dang-ky-tuyen?tuyenId=$_routeId');
  }

  Future<void> _refreshDetails() {
    setState(_reload);
    return finishRefresh(Future.wait([_stops, _roster]));
  }

  Future<void> _addStop() async {
    final data = await showInputDialog(context, 'Thêm điểm dừng', const [
      InputField('thuTu', 'Thứ tự', keyboard: TextInputType.number),
      InputField('ten', 'Tên điểm dừng'),
      InputField('viDo', 'Vĩ độ', keyboard: TextInputType.number),
      InputField('kinhDo', 'Kinh độ', keyboard: TextInputType.number),
      InputField('gioDuKien', 'Giờ dự kiến (HH:mm)'),
    ]);
    if (data == null) return;
    try {
      await ApiService.request(
        'POST',
        '/api/quan-ly/tuyen/$_routeId/diem-dung',
        body: {
          'thuTu': int.tryParse(data['thuTu'] ?? ''),
          'ten': data['ten'],
          'viDo': double.tryParse(data['viDo'] ?? ''),
          'kinhDo': double.tryParse(data['kinhDo'] ?? ''),
          'gioDuKien': data['gioDuKien']!.isEmpty ? null : data['gioDuKien'],
        },
      );
      if (!mounted) return;
      showSuccess(context, 'Đã thêm điểm dừng');
      setState(_reload);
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
    try {
      await ApiService.request(
        'POST',
        '/api/quan-ly/chuyen-di',
        body: {
          'tuyenId': _routeId,
          'ngay': data['ngay']!.isEmpty ? null : data['ngay'],
          'chieu': _direction,
        },
      );
      if (!mounted) return;
      showSuccess(context, 'Đã tạo chuyến');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(textOf(widget.route, 'ten_tuyen')),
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

  Widget _stopList() {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-route-stops',
        onPressed: _addStop,
        child: const Icon(Icons.add_location_alt),
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _stops,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError)
            return ErrorState(
              error: snapshot.error!,
              onRetry: () => setState(_reload),
            );
          final items = snapshot.data!;
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refreshDetails,
              child: emptyScrollableState('Chưa có điểm dừng'),
            );
          }
          return RefreshIndicator(
            onRefresh: _refreshDetails,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 90),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index] as Map<String, dynamic>;
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text(textOf(item, 'thu_tu'))),
                    title: Text(textOf(item, 'ten')),
                    subtitle: Text(
                      '${textOf(item, 'gio_du_kien', '—')} • ${textOf(item, 'vi_do')}, ${textOf(item, 'kinh_do')}',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        if (!await confirmAction(
                          context,
                          title: 'Xóa điểm dừng',
                          message: textOf(item, 'ten'),
                        ))
                          return;
                        try {
                          await ApiService.request(
                            'DELETE',
                            '/api/quan-ly/tuyen/$_routeId/diem-dung/${item['id']}',
                          );
                          setState(_reload);
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      },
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.today, size: 64, color: Colors.teal),
            const SizedBox(height: 12),
            Text(
              'Tạo chuyến cho ${textOf(widget.route, 'ten_tuyen')}',
              textAlign: TextAlign.center,
            ),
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
              onPressed: _createTrip,
              icon: const Icon(Icons.add),
              label: const Text('Tạo chuyến'),
            ),
          ],
        ),
      ),
    );
  }
}
