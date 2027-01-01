import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import 'account_detail_screen.dart';
import 'common.dart';
import 'driver_documents_screen.dart';

String _gplxStatus(String? status) => switch (status) {
  'DAT' => 'mẫu được ghi nhận',
  'TU_CHOI' => 'mẫu bị từ chối',
  'BI_THU_HOI' => 'mẫu bị thu hồi',
  _ => 'chưa ghi nhận mẫu',
};

enum _FleetVehicleAction { edit, delete }

enum _FleetAccountAction {
  edit,
  toggleStatus,
  resetPassword,
  copyEmail,
  documents,
  verifyLicense,
  rejectLicense,
  revokeLicense,
  details,
}

class _FleetMenuItem extends StatelessWidget {
  const _FleetMenuItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20),
      const SizedBox(width: 12),
      Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );
}

class _FleetStatusChip extends StatelessWidget {
  const _FleetStatusChip({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = color ?? scheme.onSurfaceVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: foreground, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class InputField {
  final String key;
  final String label;
  final String? initial;
  final bool obscure;
  final TextInputType keyboard;
  final List<String>? options;
  const InputField(
    this.key,
    this.label, {
    this.initial,
    this.obscure = false,
    this.keyboard = TextInputType.text,
    this.options,
  });
}

Future<Map<String, String>?> showInputDialog(
  BuildContext context,
  String title,
  List<InputField> fields,
) {
  return showDialog<Map<String, String>>(
    context: context,
    builder: (context) => _InputDialog(title: title, fields: fields),
  );
}

class _InputDialog extends StatefulWidget {
  final String title;
  final List<InputField> fields;
  const _InputDialog({required this.title, required this.fields});

  @override
  State<_InputDialog> createState() => _InputDialogState();
}

class _InputDialogState extends State<_InputDialog> {
  late final Map<String, TextEditingController> _controllers;
  late final Map<String, String> _values;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final field in widget.fields)
        field.key: TextEditingController(text: field.initial ?? ''),
    };
    _values = {
      for (final field in widget.fields) field.key: field.initial ?? '',
    };
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: widget.fields
              .map(
                (field) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: field.options == null
                      ? TextField(
                          controller: _controllers[field.key],
                          obscureText: field.obscure,
                          keyboardType: field.keyboard,
                          decoration: InputDecoration(labelText: field.label),
                        )
                      : DropdownButtonFormField<String>(
                          initialValue:
                              field.options!.contains(_values[field.key])
                              ? _values[field.key]
                              : field.options!.first,
                          decoration: InputDecoration(labelText: field.label),
                          items: [
                            for (final value in field.options!)
                              DropdownMenuItem(
                                value: value,
                                child: Text(
                                  value.isEmpty ? 'Chưa chọn' : value,
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _values[field.key] = value);
                            }
                          },
                        ),
                ),
              )
              .toList(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, {
            for (final field in widget.fields)
              field.key: field.options == null
                  ? _controllers[field.key]!.text.trim()
                  : _values[field.key]!,
          }),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

class FleetScreen extends StatelessWidget {
  const FleetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Xe'),
              Tab(text: 'Tài xế'),
              Tab(text: 'Bảo mẫu'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [_VehicleTab(), _DriverTab(), _CaregiverTab()],
            ),
          ),
        ],
      ),
    );
  }
}

class _VehicleTab extends StatefulWidget {
  @override
  State<_VehicleTab> createState() => _VehicleTabState();
}

class _VehicleTabState extends State<_VehicleTab> {
  late Future<List<dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = ApiService.list('/api/quan-ly/xe');
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.list('/api/quan-ly/xe');
    });
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final data = await showInputDialog(
      context,
      item == null ? 'Thêm xe' : 'Sửa xe',
      [
        InputField(
          'bienSo',
          'Biển số',
          initial: item == null ? null : textOf(item, 'bien_so'),
        ),
        InputField(
          'sucChua',
          'Sức chứa',
          initial: item == null ? '29' : textOf(item, 'suc_chua'),
          keyboard: TextInputType.number,
        ),
        InputField(
          'hanDangKiem',
          'Hạn đăng kiểm (YYYY-MM-DD)',
          initial: item == null ? null : textOf(item, 'han_dang_kiem'),
        ),
        InputField(
          'hangGplxYeuCau',
          'Hạng GPLX yêu cầu theo hồ sơ xe',
          initial: item == null ? '' : textOf(item, 'hang_gplx_yeu_cau'),
          options: const [
            '',
            'B',
            'C1',
            'C',
            'D1',
            'D2',
            'D',
            'BE',
            'C1E',
            'CE',
            'D1E',
            'D2E',
            'DE',
          ],
        ),
      ],
    );
    if (data == null) return;
    try {
      if (item == null) {
        await ApiService.request(
          'POST',
          '/api/quan-ly/xe',
          body: {
            'bienSo': data['bienSo'],
            'sucChua': int.tryParse(data['sucChua'] ?? '') ?? 29,
            'hanDangKiem': data['hanDangKiem']!.isEmpty
                ? null
                : data['hanDangKiem'],
            'hangGplxYeuCau': data['hangGplxYeuCau']!.isEmpty
                ? null
                : data['hangGplxYeuCau'],
          },
        );
      } else {
        await ApiService.request(
          'PUT',
          '/api/quan-ly/xe/${item['id']}',
          body: {
            'bienSo': data['bienSo'],
            'sucChua': int.tryParse(data['sucChua'] ?? '') ?? 29,
            'hanDangKiem': data['hanDangKiem']!.isEmpty
                ? null
                : data['hanDangKiem'],
            'hangGplxYeuCau': data['hangGplxYeuCau']!.isEmpty
                ? null
                : data['hangGplxYeuCau'],
          },
        );
      }
      if (!mounted) return;
      showSuccess(context, 'Đã lưu xe');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-fleet-vehicle',
        onPressed: () => _edit(),
        child: const Icon(Icons.add),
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
              child: emptyScrollableState('Chưa có xe'),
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
                final scheme = Theme.of(context).colorScheme;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: scheme.primaryContainer,
                          foregroundColor: scheme.onPrimaryContainer,
                          child: const Icon(Icons.directions_bus),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                textOf(item, 'bien_so'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 7),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _FleetStatusChip(
                                    label: '${textOf(item, 'suc_chua')} chỗ',
                                    color: scheme.secondary,
                                  ),
                                  _FleetStatusChip(
                                    label:
                                        'GPLX ${textOf(item, 'hang_gplx_yeu_cau', 'chưa khai báo')}',
                                  ),
                                  _FleetStatusChip(
                                    label:
                                        'Đăng kiểm ${textOf(item, 'han_dang_kiem', '—')}',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<_FleetVehicleAction>(
                          tooltip: 'Thao tác xe',
                          onSelected: (action) async {
                            switch (action) {
                              case _FleetVehicleAction.edit:
                                await _edit(item);
                              case _FleetVehicleAction.delete:
                                if (!await confirmAction(
                                  context,
                                  title: 'Xóa xe',
                                  message: 'Xóa ${textOf(item, 'bien_so')}?',
                                )) {
                                  return;
                                }
                                try {
                                  await ApiService.request(
                                    'DELETE',
                                    '/api/quan-ly/xe/${item['id']}',
                                  );
                                  _reload();
                                } catch (e) {
                                  if (context.mounted) showError(context, e);
                                }
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: _FleetVehicleAction.edit,
                              child: _FleetMenuItem(
                                icon: Icons.edit_outlined,
                                label: 'Sửa xe',
                              ),
                            ),
                            PopupMenuItem(
                              value: _FleetVehicleAction.delete,
                              child: _FleetMenuItem(
                                icon: Icons.delete_outline,
                                label: 'Xóa xe',
                              ),
                            ),
                          ],
                          icon: const Icon(Icons.more_vert_rounded),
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
    );
  }
}

class _DriverTab extends StatefulWidget {
  @override
  State<_DriverTab> createState() => _DriverTabState();
}

class _DriverTabState extends State<_DriverTab> {
  late Future<List<dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = ApiService.list('/api/quan-ly/tai-xe');
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.list('/api/quan-ly/tai-xe');
    });
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final data = await showInputDialog(
      context,
      item == null ? 'Thêm tài xế' : 'Sửa tài xế',
      [
        if (item == null)
          InputField('email', 'Email', keyboard: TextInputType.emailAddress),
        if (item == null)
          InputField('matKhau', 'Mật khẩu (8-72 ký tự)', obscure: true),
        InputField(
          'hoTen',
          item == null ? 'Họ tên (có thể để trống để quét CCCD)' : 'Họ tên',
          initial: item == null ? null : textOf(item, 'ho_ten'),
        ),
        InputField(
          'sdt',
          'Số điện thoại',
          initial: item == null ? null : textOf(item, 'sdt'),
        ),
        InputField(
          'soGplx',
          'Số GPLX',
          initial: item == null ? null : textOf(item, 'so_gplx'),
        ),
        InputField(
          'hangGplx',
          'Hạng GPLX',
          initial: item == null ? '' : textOf(item, 'hang_gplx'),
          options: const [
            '',
            'B',
            'C1',
            'C',
            'D1',
            'D2',
            'D',
            'BE',
            'C1E',
            'CE',
            'D1E',
            'D2E',
            'DE',
          ],
        ),
        InputField(
          'ngayCapGplx',
          'Ngày cấp GPLX (YYYY-MM-DD)',
          initial: item == null ? null : textOf(item, 'ngay_cap_gplx'),
        ),
        InputField(
          'hanGplx',
          'Hạn GPLX (YYYY-MM-DD)',
          initial: item == null ? null : textOf(item, 'han_gplx'),
        ),
      ],
    );
    if (data == null) return;
    try {
      if (item == null) {
        await ApiService.request(
          'POST',
          '/api/quan-ly/tai-xe',
          body: {
            'email': data['email'],
            'matKhau': data['matKhau'],
            'hoTen': data['hoTen'],
            'sdt': data['sdt'],
            'soGplx': data['soGplx'],
            'hanGplx': data['hanGplx']!.isEmpty ? null : data['hanGplx'],
            'hangGplx': data['hangGplx']!.isEmpty ? null : data['hangGplx'],
            'ngayCapGplx': data['ngayCapGplx']!.isEmpty
                ? null
                : data['ngayCapGplx'],
          },
        );
      } else {
        await ApiService.request(
          'PUT',
          '/api/quan-ly/tai-xe/${item['id']}',
          body: {
            'hoTen': data['hoTen'],
            'sdt': data['sdt'],
            'soGplx': data['soGplx'],
            'hanGplx': data['hanGplx']!.isEmpty ? null : data['hanGplx'],
            'hangGplx': data['hangGplx']!.isEmpty ? null : data['hangGplx'],
            'ngayCapGplx': data['ngayCapGplx']!.isEmpty
                ? null
                : data['ngayCapGplx'],
          },
        );
      }
      if (!mounted) return;
      showSuccess(context, 'Đã lưu tài xế');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _setLicenseStatus(
    Map<String, dynamic> item,
    String status,
  ) async {
    final note = switch (status) {
      'DAT' => 'Đã ghi nhận giấy phép mẫu.',
      _ => null,
    };
    if (status == 'DAT' &&
        !await confirmAction(
          context,
          title: 'Ghi nhận GPLX mẫu',
          message: 'Giấy phép mẫu được chấp nhận; xác minh này không ảnh hưởng điều kiện phân công.',
        )) {
      return;
    }
    if (!mounted) return;
    final reason =
        note ??
        (await showInputDialog(
          context,
          status == 'TU_CHOI' ? 'Từ chối GPLX mẫu' : 'Thu hồi trạng thái GPLX mẫu',
          [
            InputField(
              'ghiChu',
              status == 'TU_CHOI'
                  ? 'Lý do từ chối (tối thiểu 10 ký tự)'
                  : 'Lý do thu hồi (tối thiểu 10 ký tự)',
            ),
          ],
        ))?['ghiChu']?.trim();
    if (!mounted) return;
    if (reason == null) return;
    if (reason.length < 10) {
      if (mounted) {
        showError(context, 'Lý do phải có ít nhất 10 ký tự.');
      }
      return;
    }
    try {
      await ApiService.request(
        'POST',
        '/api/quan-ly/tai-xe/${item['id']}/xac-minh-gplx',
        body: {'trangThai': status, 'ghiChu': reason},
      );
      if (!mounted) return;
      showSuccess(context, switch (status) {
        'DAT' => 'Đã ghi nhận GPLX mẫu',
        'TU_CHOI' => 'Đã cập nhật trạng thái GPLX mẫu',
        _ => 'Đã cập nhật trạng thái GPLX mẫu',
      });
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-fleet-driver',
        onPressed: () => _edit(),
        child: const Icon(Icons.person_add),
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
              child: emptyScrollableState('Chưa có tài xế'),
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
                final active = boolOf(item, 'dang_hoat_dong', true);
                final licenseStatus = item['trang_thai_gplx']?.toString();
                final scheme = Theme.of(context).colorScheme;
                final licenseColor = licenseStatus == 'DAT'
                    ? scheme.primary
                    : licenseStatus == 'TU_CHOI' ||
                          licenseStatus == 'BI_THU_HOI'
                    ? scheme.error
                    : scheme.tertiary;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: scheme.primaryContainer,
                          foregroundColor: scheme.onPrimaryContainer,
                          child: const Icon(Icons.person_outline_rounded),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                textOf(item, 'ho_ten'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                textOf(item, 'email'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 7),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _FleetStatusChip(
                                    label: active ? 'Hoạt động' : 'Đã khóa',
                                    color: active
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                  ),
                                  _FleetStatusChip(
                                    label:
                                        'GPLX ${textOf(item, 'hang_gplx', 'chưa khai báo')} · ${_gplxStatus(licenseStatus)}',
                                    color: licenseColor,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<_FleetAccountAction>(
                          tooltip: 'Thao tác tài khoản',
                          onSelected: (action) async {
                            switch (action) {
                              case _FleetAccountAction.edit:
                                await _edit(item);
                              case _FleetAccountAction.toggleStatus:
                                await toggleAccountLock(
                                  context: context,
                                  account: item,
                                  active: active,
                                  lockPath: '/api/quan-ly/tai-xe/${item['id']}',
                                  unlockPath:
                                      '/api/quan-ly/tai-xe/${item['id']}/mo-khoa',
                                  onChanged: _reload,
                                );
                              case _FleetAccountAction.resetPassword:
                                await resetAccountPassword(context, item);
                              case _FleetAccountAction.copyEmail:
                                await copyAccountEmail(context, item);
                              case _FleetAccountAction.documents:
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        DriverDocumentsScreen(driver: item),
                                  ),
                                );
                              case _FleetAccountAction.verifyLicense:
                                await _setLicenseStatus(item, 'DAT');
                              case _FleetAccountAction.rejectLicense:
                                await _setLicenseStatus(item, 'TU_CHOI');
                              case _FleetAccountAction.revokeLicense:
                                await _setLicenseStatus(item, 'BI_THU_HOI');
                              case _FleetAccountAction.details:
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AccountDetailScreen(
                                      type: AccountType.driver,
                                      account: item,
                                    ),
                                  ),
                                );
                                _reload();
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: _FleetAccountAction.details,
                              child: _FleetMenuItem(
                                icon: Icons.badge_outlined,
                                label: 'Chi tiết tài khoản',
                              ),
                            ),
                            const PopupMenuItem(
                              value: _FleetAccountAction.edit,
                              child: _FleetMenuItem(
                                icon: Icons.edit_outlined,
                                label: 'Sửa thông tin',
                              ),
                            ),
                            PopupMenuItem(
                              value: _FleetAccountAction.toggleStatus,
                              child: _FleetMenuItem(
                                icon: active ? Icons.block : Icons.lock_open,
                                label: active
                                    ? 'Khóa tài khoản'
                                    : 'Mở khóa tài khoản',
                              ),
                            ),
                            const PopupMenuItem(
                              value: _FleetAccountAction.resetPassword,
                              child: _FleetMenuItem(
                                icon: Icons.password,
                                label: 'Đặt lại mật khẩu',
                              ),
                            ),
                            const PopupMenuItem(
                              value: _FleetAccountAction.copyEmail,
                              child: _FleetMenuItem(
                                icon: Icons.content_copy,
                                label: 'Sao chép email',
                              ),
                            ),
                            const PopupMenuItem(
                              value: _FleetAccountAction.documents,
                              child: _FleetMenuItem(
                                icon: Icons.folder_copy_outlined,
                                label: 'Hồ sơ giấy tờ & OCR',
                              ),
                            ),
                            if (licenseStatus != 'DAT')
                              const PopupMenuItem(
                                value: _FleetAccountAction.verifyLicense,
                                child: _FleetMenuItem(
                                  icon: Icons.verified_outlined,
                                  label: 'Ghi nhận mẫu đạt',
                                ),
                              ),
                            if (licenseStatus != 'TU_CHOI')
                              const PopupMenuItem(
                                value: _FleetAccountAction.rejectLicense,
                                child: _FleetMenuItem(
                                  icon: Icons.gpp_bad_outlined,
                                  label: 'Từ chối GPLX mẫu',
                                ),
                              ),
                            if (licenseStatus == 'DAT')
                              const PopupMenuItem(
                                value: _FleetAccountAction.revokeLicense,
                                child: _FleetMenuItem(
                                  icon: Icons.remove_moderator_outlined,
                                  label: 'Thu hồi trạng thái mẫu',
                                ),
                              ),
                          ],
                          icon: const Icon(Icons.more_vert_rounded),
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
    );
  }
}

class _CaregiverTab extends StatefulWidget {
  @override
  State<_CaregiverTab> createState() => _CaregiverTabState();
}

class _CaregiverTabState extends State<_CaregiverTab> {
  late Future<List<dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = ApiService.list('/api/quan-ly/bao-mau');
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.list('/api/quan-ly/bao-mau');
    });
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final data = await showInputDialog(
      context,
      item == null ? 'Thêm bảo mẫu' : 'Sửa bảo mẫu',
      [
        if (item == null)
          InputField('email', 'Email', keyboard: TextInputType.emailAddress),
        if (item == null)
          InputField('matKhau', 'Mật khẩu (8-72 ký tự)', obscure: true),
        InputField(
          'hoTen',
          'Họ tên',
          initial: item == null ? null : textOf(item, 'ho_ten'),
        ),
        InputField(
          'sdt',
          'Số điện thoại',
          initial: item == null ? null : textOf(item, 'sdt'),
        ),
      ],
    );
    if (data == null) return;
    try {
      if (item == null) {
        await ApiService.request(
          'POST',
          '/api/quan-ly/bao-mau',
          body: {
            'email': data['email'],
            'matKhau': data['matKhau'],
            'hoTen': data['hoTen'],
            'sdt': data['sdt'],
          },
        );
      } else {
        await ApiService.request(
          'PUT',
          '/api/quan-ly/bao-mau/${item['id']}',
          body: {'hoTen': data['hoTen'], 'sdt': data['sdt']},
        );
      }
      if (!mounted) return;
      showSuccess(context, 'Đã lưu bảo mẫu');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-fleet-caregiver',
        onPressed: () => _edit(),
        child: const Icon(Icons.person_add),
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
              child: emptyScrollableState('Chưa có bảo mẫu'),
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
                final active = boolOf(item, 'dang_hoat_dong', true);
                final scheme = Theme.of(context).colorScheme;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: scheme.tertiaryContainer,
                          foregroundColor: scheme.onTertiaryContainer,
                          child: const Icon(Icons.support_agent_outlined),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                textOf(item, 'ho_ten'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                textOf(item, 'email'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 7),
                              _FleetStatusChip(
                                label: active ? 'Hoạt động' : 'Đã khóa',
                                color: active
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<_FleetAccountAction>(
                          tooltip: 'Thao tác tài khoản',
                          onSelected: (action) async {
                            switch (action) {
                              case _FleetAccountAction.edit:
                                await _edit(item);
                              case _FleetAccountAction.toggleStatus:
                                await toggleAccountLock(
                                  context: context,
                                  account: item,
                                  active: active,
                                  lockPath:
                                      '/api/quan-ly/bao-mau/${item['id']}',
                                  unlockPath:
                                      '/api/quan-ly/bao-mau/${item['id']}/mo-khoa',
                                  onChanged: _reload,
                                );
                              case _FleetAccountAction.resetPassword:
                                await resetAccountPassword(context, item);
                              case _FleetAccountAction.copyEmail:
                                await copyAccountEmail(context, item);
                              case _FleetAccountAction.details:
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AccountDetailScreen(
                                      type: AccountType.caregiver,
                                      account: item,
                                    ),
                                  ),
                                );
                              case _:
                                return;
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: _FleetAccountAction.details,
                              child: _FleetMenuItem(
                                icon: Icons.badge_outlined,
                                label: 'Chi tiết tài khoản',
                              ),
                            ),
                            const PopupMenuItem(
                              value: _FleetAccountAction.edit,
                              child: _FleetMenuItem(
                                icon: Icons.edit_outlined,
                                label: 'Sửa thông tin',
                              ),
                            ),
                            PopupMenuItem(
                              value: _FleetAccountAction.toggleStatus,
                              child: _FleetMenuItem(
                                icon: active ? Icons.block : Icons.lock_open,
                                label: active
                                    ? 'Khóa tài khoản'
                                    : 'Mở khóa tài khoản',
                              ),
                            ),
                            const PopupMenuItem(
                              value: _FleetAccountAction.resetPassword,
                              child: _FleetMenuItem(
                                icon: Icons.password,
                                label: 'Đặt lại mật khẩu',
                              ),
                            ),
                            const PopupMenuItem(
                              value: _FleetAccountAction.copyEmail,
                              child: _FleetMenuItem(
                                icon: Icons.content_copy,
                                label: 'Sao chép email',
                              ),
                            ),
                          ],
                          icon: const Icon(Icons.more_vert_rounded),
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
    );
  }
}
