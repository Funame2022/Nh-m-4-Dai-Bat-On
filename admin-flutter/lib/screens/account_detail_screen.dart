import 'package:material_ui/material_ui.dart';

import 'common.dart';

enum AccountType { driver, caregiver, parent }

class AccountDetailScreen extends StatelessWidget {
  final AccountType type;
  final Map<String, dynamic> account;

  const AccountDetailScreen({
    super.key,
    required this.type,
    required this.account,
  });

  String get _roleLabel => switch (type) {
    AccountType.driver => 'Tài xế',
    AccountType.caregiver => 'Bảo mẫu',
    AccountType.parent => 'Phụ huynh',
  };

  List<(String, String)> get _details {
    final rows = <(String, String)>[
      ('Email', textOf(account, 'email')),
      ('Số điện thoại', textOf(account, 'sdt')),
    ];
    if (type == AccountType.driver) {
      rows
        ..add(('Số GPLX', textOf(account, 'so_gplx')))
        ..add(('Hạng GPLX', textOf(account, 'hang_gplx')))
        ..add(('Ngày cấp GPLX', textOf(account, 'ngay_cap_gplx')))
        ..add(('Hạn GPLX', textOf(account, 'han_gplx')));
    }
    if (type == AccountType.parent) {
      final ids = account['hoc_sinh_ids'] as List? ?? const [];
      rows.add(('Học sinh liên kết', ids.isEmpty ? '' : ids.join(', ')));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final active = boolOf(account, 'dang_hoat_dong', true);
    final name = textOf(account, 'ho_ten', 'Tài khoản');
    return Scaffold(
      appBar: AppBar(title: Text('Chi tiết $_roleLabel')),
      body: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              child: Icon(switch (type) {
                                AccountType.driver => Icons.person,
                                AccountType.caregiver => Icons.support_agent,
                                AccountType.parent => Icons.family_restroom,
                              }),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                name,
                                key: const Key('account-detail-name'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Chip(
                          avatar: Icon(
                            active
                                ? Icons.check_circle_outline
                                : Icons.lock_outline,
                            size: 18,
                          ),
                          label: Text(active ? 'Hoạt động' : 'Đã khóa'),
                        ),
                        if (type == AccountType.driver) ...[
                          const SizedBox(height: 8),
                          _DriverLicenseStatus(
                            status: textOf(account, 'trang_thai_gplx'),
                            reason: textOf(account, 'gplx_ly_do_tu_choi'),
                          ),
                        ],
                        const Divider(height: 28),
                        for (final (label, value) in _details)
                          _DetailRow(label: label, value: value),
                        if (type == AccountType.driver)
                          _DriverLicenseHistory(
                            entries:
                                account['gplx_lich_su'] as List? ?? const [],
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
  }
}

class _DriverLicenseStatus extends StatelessWidget {
  final String status;
  final String reason;

  const _DriverLicenseStatus({required this.status, required this.reason});

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (status) {
      'DAT' => ('GPLX mẫu được ghi nhận', Icons.verified_outlined, Colors.green),
      'TU_CHOI' => ('GPLX mẫu bị từ chối', Icons.error_outline, Colors.red),
      'BI_THU_HOI' => ('GPLX mẫu đã thu hồi', Icons.block_outlined, Colors.red),
      _ => ('GPLX mẫu chưa ghi nhận', Icons.pending_outlined, Colors.orange),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Chip(
          avatar: Icon(icon, size: 18, color: color),
          label: Text(label),
        ),
        if (reason.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Lý do: $reason'),
          ),
      ],
    );
  }
}

class _DriverLicenseHistory extends StatelessWidget {
  final List entries;

  const _DriverLicenseHistory({required this.entries});

  String _statusLabel(String? status) => switch (status) {
    'DAT' => 'Mẫu được ghi nhận',
    'TU_CHOI' => 'Từ chối mẫu',
    'BI_THU_HOI' => 'Thu hồi trạng thái mẫu',
    _ => 'Chờ ghi nhận mẫu',
  };

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Lịch sử trạng thái GPLX mẫu'),
      subtitle: Text('${entries.length} lần cập nhật'),
      children: [
        if (entries.isEmpty)
          const ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Chưa có lịch sử xác minh'),
          ),
        for (final raw in entries)
          if (raw is Map)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${_statusLabel(raw['trang_thai']?.toString())} · ${raw['tao_luc']?.toString() ?? '—'}',
              ),
              subtitle: Text(
                [
                  if (raw['hang_gplx'] != null) 'Hạng ${raw['hang_gplx']}',
                  if (raw['nguoi_thuc_hien'] != null)
                    'Thực hiện: ${raw['nguoi_thuc_hien']}',
                  if (raw['ghi_chu'] != null &&
                      raw['ghi_chu'].toString().isNotEmpty)
                    raw['ghi_chu'].toString(),
                ].join(' • '),
              ),
            ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final labelStyle = Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
      final valueWidget = Text(
        value.isEmpty ? 'Chưa cập nhật' : value,
        key: Key('account-detail-$label'),
      );
      if (constraints.maxWidth < 360) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: labelStyle),
              const SizedBox(height: 4),
              valueWidget,
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 145, child: Text(label, style: labelStyle)),
            Expanded(child: valueWidget),
          ],
        ),
      );
    },
  );
}
