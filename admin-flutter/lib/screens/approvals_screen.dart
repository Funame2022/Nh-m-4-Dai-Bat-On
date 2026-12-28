import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import 'common.dart';

String _formatVnDate(String raw) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw.trim());
  if (m == null) return raw;
  return '${m.group(3)}/${m.group(2)}/${m.group(1)}';
}

class ApprovalsScreen extends StatelessWidget {
  const ApprovalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Nghỉ phép'),
              Tab(text: 'Học sinh nghỉ'),
            ],
          ),
          Expanded(child: TabBarView(children: [_LeaveTab(), _AbsenceTab()])),
        ],
      ),
    );
  }
}

class _LeaveTab extends StatefulWidget {
  @override
  State<_LeaveTab> createState() => _LeaveTabState();
}

class _LeaveTabState extends State<_LeaveTab> {
  late Future<List<dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = ApiService.leaveRequests(status: 'PENDING');
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.leaveRequests(status: 'PENDING');
    });
  }

  Future<void> _decide(Map<String, dynamic> item, String status) async {
    try {
      await ApiService.decideLeave(intOf(item, 'id')!, status);
      if (!mounted) return;
      showSuccess(context, status == 'APPROVED' ? 'Đã duyệt' : 'Đã từ chối');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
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
            child: emptyScrollableState('Không có đơn chờ duyệt'),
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
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${textOf(item, 'ho_ten')} • ${textOf(item, 'vai_tro')}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_formatVnDate(textOf(item, 'tu_ngay'))} → ${_formatVnDate(textOf(item, 'den_ngay'))}',
                      ),
                      if (textOf(item, 'ly_do').isNotEmpty)
                        Text('Lý do: ${textOf(item, 'ly_do')}'),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: () => _decide(item, 'APPROVED'),
                              child: const Text('Duyệt'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _decide(item, 'REJECTED'),
                              child: const Text('Từ chối'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _AbsenceTab extends StatefulWidget {
  @override
  State<_AbsenceTab> createState() => _AbsenceTabState();
}

class _AbsenceTabState extends State<_AbsenceTab> {
  late Future<List<dynamic>> _future;
  final Set<int> _dangXuLy = {};
  @override
  void initState() {
    super.initState();
    _future = ApiService.studentAbsences();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.studentAbsences();
    });
  }

  String _trangThai(Map<String, dynamic> item) {
    final raw = textOf(item, 'trang_thai').toUpperCase();
    if (raw == 'PENDING' || raw == 'APPROVED' || raw == 'REJECTED') return raw;
    return boolOf(item, 'da_chap_nhan') ? 'APPROVED' : 'PENDING';
  }

  Future<void> _decide(Map<String, dynamic> item, bool approved) async {
    final id = intOf(item, 'id');
    if (id == null || _dangXuLy.contains(id)) return;
    setState(() {
      _dangXuLy.add(id);
    });
    try {
      await ApiService.decideAbsence(id, approved);
      if (!mounted) return;
      showSuccess(
        context,
        approved ? 'Đã chấp nhận báo nghỉ' : 'Đã từ chối báo nghỉ',
      );
      _reload();
    } catch (e) {
      if (mounted) {
        showError(context, e);
        if (e is ApiException && e.statusCode == 409) _reload();
      }
    } finally {
      if (mounted) {
        setState(() {
          _dangXuLy.remove(id);
        });
      }
    }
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
            child: emptyScrollableState('Không có báo nghỉ'),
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
              final trangThai = _trangThai(item);
              final approved = trangThai == 'APPROVED';
              final rejected = trangThai == 'REJECTED';
              final dangXuLy = _dangXuLy.contains(intOf(item, 'id'));
              final mau = approved
                  ? Colors.green
                  : rejected
                  ? Colors.red
                  : Colors.orange;
              return Card(
                child: ListTile(
                  leading: Icon(
                    approved
                        ? Icons.check_circle
                        : rejected
                        ? Icons.cancel
                        : Icons.pending_actions,
                    color: mau,
                  ),
                  title: Text(
                    '${textOf(item, 'ho_ten')} • ${textOf(item, 'ten_lop')}',
                  ),
                  subtitle: Text(
                    '${_formatVnDate(textOf(item, 'ngay'))} • ${textOf(item, 'ly_do', 'Không lý do')}',
                  ),
                  trailing: approved
                      ? const Text('Đã chấp nhận')
                      : rejected
                      ? const Text('Đã từ chối')
                      : dangXuLy
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Chấp nhận',
                              onPressed: () => _decide(item, true),
                              icon: const Icon(Icons.check),
                            ),
                            IconButton(
                              tooltip: 'Từ chối',
                              onPressed: () => _decide(item, false),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
