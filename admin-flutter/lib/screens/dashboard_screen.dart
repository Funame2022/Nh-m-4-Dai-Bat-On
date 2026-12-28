import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import 'common.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<dynamic>> _load() async {
    return Future.wait([
      ApiService.dashboard(),
      ApiService.tripsToday(),
      ApiService.staffNotifications(),
    ]);
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = _load();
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
          final stats = snapshot.data![0] as Map<String, dynamic>;
          final trips = snapshot.data![1] as List<dynamic>;
          final inbox = snapshot.data![2] as List<dynamic>;
          return LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 720
                  ? 3
                  : constraints.maxWidth >= 520
                  ? 3
                  : 2;
              final cardWidth =
                  (constraints.maxWidth - 32 - 10 * (columns - 1)) / columns;
              final scheme = Theme.of(context).colorScheme;
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    color: scheme.primaryContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 25,
                            backgroundColor: scheme.primary.withValues(
                              alpha: .12,
                            ),
                            child: Icon(
                              Icons.analytics_outlined,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Điều hành vận hành',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Tổng quan hoạt động trong ngày',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Tổng quan hôm nay',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final card in [
                        _StatCard('Xe', stats['tong_xe'], Icons.directions_bus),
                        _StatCard('Tuyến', stats['tong_tuyen'], Icons.route),
                        _StatCard(
                          'Học sinh',
                          stats['tong_hoc_sinh'],
                          Icons.school,
                        ),
                        _StatCard(
                          'Chuyến hôm nay',
                          stats['tong_chuyen_ngay'],
                          Icons.today,
                        ),
                        _StatCard(
                          'Hoàn thành',
                          stats['chuyen_hoan_thanh'],
                          Icons.check_circle,
                        ),
                        _StatCard(
                          'Đã lên xe',
                          stats['so_da_len_xe'],
                          Icons.groups,
                        ),
                      ])
                        SizedBox(width: cardWidth, child: card),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Chuyến hôm nay (${trips.length})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        onPressed: _reload,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  if (trips.isEmpty)
                    const EmptyState(message: 'Chưa có chuyến nào hôm nay')
                  else
                    ...trips.map((e) {
                      final trip = e as Map<String, dynamic>;
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.directions_bus),
                          title: Text(textOf(trip, 'ten_tuyen', 'Tuyến')),
                          subtitle: Text(
                            '${textOf(trip, 'bien_so')} • ${textOf(trip, 'trang_thai')} • ${textOf(trip, 'chieu')}',
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 18),
                  Text(
                    'Hộp thư phân công (${inbox.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  if (inbox.isEmpty)
                    const Text('Chưa có thông báo phân công')
                  else
                    ...inbox.take(5).map((e) {
                      final item = e as Map<String, dynamic>;
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.mark_email_unread_outlined),
                        title: Text(textOf(item, 'tieu_de')),
                        subtitle: Text(
                          '${textOf(item, 'ten_nguoi_nhan')} • ${textOf(item, 'ten_tuyen')}',
                        ),
                      );
                    }),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final dynamic value;
  final IconData icon;
  const _StatCard(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${value ?? 0}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
