import 'package:flutter/material.dart';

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
                        const Divider(height: 28),
                        for (final (label, value) in _details)
                          _DetailRow(label: label, value: value),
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
