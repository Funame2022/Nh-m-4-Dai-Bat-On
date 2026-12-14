import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'common.dart';

class MonitorScreen extends StatelessWidget {
  const MonitorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Chuyến & GPS'),
              Tab(text: 'Hộp thư phân công'),
            ],
          ),
          Expanded(
            child: TabBarView(children: [_TripMonitor(), _StaffInbox()]),
          ),
        ],
      ),
    );
  }
}

class _TripMonitor extends StatefulWidget {
  @override
  State<_TripMonitor> createState() => _TripMonitorState();
}

class _TripMonitorState extends State<_TripMonitor> {
  late Future<List<dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = ApiService.monitor();
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.monitor();
    });
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () {
        _reload();
        return finishRefresh(_future);
      },
      child: FutureBuilder<List<dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError)
            return ErrorState(error: snapshot.error!, onRetry: _reload);
          final items = snapshot.data!;
          if (items.isEmpty)
            return emptyScrollableState('Chưa có chuyến hôm nay');
          return ListView.builder(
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
              return Card(
                child: ListTile(
                  leading: Icon(
                    trip['trang_thai'] == 'DANG_CHAY'
                        ? Icons.play_circle
                        : trip['trang_thai'] == 'HOAN_THANH'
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
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _StaffInbox extends StatefulWidget {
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
            child: emptyScrollableState('Chưa có thông báo phân công'),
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
