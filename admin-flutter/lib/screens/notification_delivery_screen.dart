import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';

class NotificationDeliveryScreen extends StatefulWidget {
  const NotificationDeliveryScreen({super.key});

  @override
  State<NotificationDeliveryScreen> createState() =>
      _NotificationDeliveryScreenState();
}

class _NotificationDeliveryScreenState
    extends State<NotificationDeliveryScreen> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = ApiService.notificationDeliveryReport();
  }

  Future<void> _reload() async {
    setState(() => _future = ApiService.notificationDeliveryReport());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tình trạng gửi push'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      snapshot.error.toString(),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _reload,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            );
          }

          final data = snapshot.data ?? const {};
          final summary = (data['summary'] as List? ?? [])
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          final failures = (data['failures'] as List? ?? [])
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Tổng quan 7 ngày gần nhất',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: summary.map((item) {
                    final status = item['trang_thai']?.toString() ?? '';
                    return Chip(
                      label: Text(
                        '${_statusLabel(status)}: ${item['so_luong'] ?? 0}',
                      ),
                      avatar: Icon(
                        status == 'FAILED'
                            ? Icons.error_outline
                            : status == 'PARTIAL'
                            ? Icons.warning_amber_rounded
                            : Icons.notifications_outlined,
                        size: 18,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                Text(
                  'Gửi lỗi trong 30 ngày gần nhất',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (failures.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.check_circle_outline),
                      title: Text('Không có lần gửi lỗi hoặc gửi một phần.'),
                    ),
                  )
                else
                  ...failures.map((item) {
                    final status = item['trang_thai']?.toString() ?? '';
                    final error = item['loi_cuoi']?.toString() ?? '';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: Icon(
                          status == 'PARTIAL'
                              ? Icons.warning_amber_rounded
                              : Icons.error_outline,
                          color: status == 'PARTIAL'
                              ? Colors.orange
                              : Theme.of(context).colorScheme.error,
                        ),
                        title: Text(
                          '${_statusLabel(status)} · ${item['loai_su_kien'] ?? 'Thông báo'}',
                        ),
                        subtitle: Text(
                          'Người nhận: ${item['ten_nguoi_nhan'] ?? item['nguoi_nhan_id'] ?? '—'}'
                          ' · ${item['ung_dung'] ?? '—'}'
                          '\nThiết bị: ${item['da_gui'] ?? 0}/${item['tong_thiet_bi'] ?? 0} thành công, '
                          '${item['that_bai'] ?? 0} lỗi'
                          '${error.isEmpty ? '' : '\nLỗi gần nhất: $error'}',
                        ),
                        isThreeLine: true,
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

  String _statusLabel(String status) => switch (status) {
    'PENDING' => 'Đang chờ',
    'PROCESSING' => 'Đang xử lý',
    'DISPATCHED' => 'Đang gửi',
    'SENT' => 'Đã gửi',
    'PARTIAL' => 'Gửi một phần',
    'FAILED' => 'Thất bại',
    _ => status,
  };
}
