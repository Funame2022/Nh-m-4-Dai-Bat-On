import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'common.dart';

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
            child: emptyScrollableState('Không có đơn chờ duyệt'),
          );
        }
        return RefreshIndicator(
          onRefresh: () {
            _reload();
            return finishRefresh(_future);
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
                        '${textOf(item, 'tu_ngay')} → ${textOf(item, 'den_ngay')}',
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

  Future<void> _decide(Map<String, dynamic> item, bool approved) async {
    try {
      await ApiService.decideAbsence(intOf(item, 'id')!, approved);
      if (!mounted) return;
      showSuccess(
        context,
        approved ? 'Đã chấp nhận báo nghỉ' : 'Đã từ chối báo nghỉ',
      );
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
            child: emptyScrollableState('Không có báo nghỉ'),
          );
        }
        return RefreshIndicator(
          onRefresh: () {
            _reload();
            return finishRefresh(_future);
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index] as Map<String, dynamic>;
              final approved = boolOf(item, 'da_chap_nhan');
              return Card(
                child: ListTile(
                  leading: Icon(
                    approved ? Icons.check_circle : Icons.pending_actions,
                    color: approved ? Colors.green : Colors.orange,
                  ),
                  title: Text(
                    '${textOf(item, 'ho_ten')} • ${textOf(item, 'ten_lop')}',
                  ),
                  subtitle: Text(
                    '${textOf(item, 'ngay')} • ${textOf(item, 'ly_do', 'Không lý do')}',
                  ),
                  trailing: approved
                      ? const Text('Đã chấp nhận')
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              onPressed: () => _decide(item, true),
                              icon: const Icon(Icons.check),
                            ),
                            IconButton(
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
