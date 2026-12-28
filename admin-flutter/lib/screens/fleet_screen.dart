import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';

import '../services/api_service.dart';
import 'account_detail_screen.dart';
import 'common.dart';

String _gplxStatus(String? status) => switch (status) {
  'DAT' => 'đã xác minh',
  'TU_CHOI' => 'bị từ chối',
  'BI_THU_HOI' => 'đã thu hồi',
  _ => 'chờ xác minh',
};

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
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.directions_bus),
                    title: Text(textOf(item, 'bien_so')),
                    subtitle: Text(
                      'Sức chứa ${textOf(item, 'suc_chua')} • GPLX ${textOf(item, 'hang_gplx_yeu_cau', 'chưa khai báo')} • Đăng kiểm ${textOf(item, 'han_dang_kiem', '—')}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: () => _edit(item),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          onPressed: () async {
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
                          },
                          icon: const Icon(Icons.delete_outline),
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
          'Họ tên',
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

  Future<void> _uploadDriverDocument(Map<String, dynamic> item) async {
    final documentType = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Chọn loại tài liệu'),
        children: [
          for (final entry in const {
            'CCCD_TREN': 'CCCD mặt trước',
            'CCCD_DUOI': 'CCCD mặt sau',
            'GPLX_TREN': 'GPLX mặt trước',
            'GPLX_DUOI': 'GPLX mặt sau',
            'KHAM_SUCKHOE': 'Giấy khám sức khỏe',
            'NGHIEPVU_VANTAI': 'Chứng chỉ nghiệp vụ',
          }.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, entry.key),
              child: Text(entry.value),
            ),
        ],
      ),
    );
    if (documentType == null) return;

    final pickedFiles = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'heic', 'pdf'],
      compressionQuality: 82,
    );
    if (pickedFiles.isEmpty) return;
    final file = pickedFiles.single;
    final bytes = await file.readAsBytes();
    if (bytes.length > 10 * 1024 * 1024) {
      if (mounted) showError(context, 'File vượt quá dung lượng 10 MB.');
      return;
    }
    final extension = file.extension?.toLowerCase() ?? '';
    final contentType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'heic' => 'image/heic',
      'pdf' => 'application/pdf',
      _ => '',
    };
    if (contentType.isEmpty) {
      if (mounted) showError(context, 'Định dạng file không được hỗ trợ.');
      return;
    }
    try {
      await ApiService.uploadDriverCredential(
        driverId: int.parse(item['id'].toString()),
        documentType: documentType,
        fileName: file.name,
        contentType: contentType,
        bytes: bytes,
      );
      if (!mounted) return;
      showSuccess(context, 'Đã tải tài liệu và gửi chờ xác minh');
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
      'DAT' => 'Đã đối chiếu với giấy tờ gốc hoặc nguồn xác minh hợp lệ.',
      _ => null,
    };
    if (status == 'DAT' &&
        !await confirmAction(
          context,
          title: 'Xác minh GPLX',
          message: 'Chỉ xác nhận sau khi đã đối chiếu GPLX với giấy tờ gốc hoặc nguồn xác minh hợp lệ.',
        )) {
      return;
    }
    if (!mounted) return;
    final reason =
        note ??
        (await showInputDialog(
          context,
          status == 'TU_CHOI' ? 'Từ chối GPLX' : 'Thu hồi xác minh GPLX',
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
        'DAT' => 'Đã xác minh GPLX',
        'TU_CHOI' => 'Đã từ chối GPLX',
        _ => 'Đã thu hồi xác minh GPLX',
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
                return Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.person,
                      color: active ? Colors.green : Colors.grey,
                    ),
                    title: Text(textOf(item, 'ho_ten')),
                    subtitle: Text(
                      '${textOf(item, 'email')} • ${active ? 'Hoạt động' : 'Đã khóa'} • GPLX ${textOf(item, 'hang_gplx', 'chưa khai báo')} · ${_gplxStatus(item['trang_thai_gplx']?.toString())}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Tải tài liệu hồ sơ',
                          onPressed: () => _uploadDriverDocument(item),
                          icon: const Icon(Icons.upload_file_outlined),
                        ),
                        AccountActionsMenu(
                          active: active,
                          onSelected: (action) async {
                            switch (action) {
                              case AccountMenuAction.edit:
                                await _edit(item);
                              case AccountMenuAction.toggleStatus:
                                await toggleAccountLock(
                                  context: context,
                                  account: item,
                                  active: active,
                                  lockPath: '/api/quan-ly/tai-xe/${item['id']}',
                                  unlockPath:
                                      '/api/quan-ly/tai-xe/${item['id']}/mo-khoa',
                                  onChanged: _reload,
                                );
                              case AccountMenuAction.resetPassword:
                                await resetAccountPassword(context, item);
                              case AccountMenuAction.copyEmail:
                                await copyAccountEmail(context, item);
                            }
                          },
                        ),
                        const SizedBox(width: 4),
                        PopupMenuButton<String>(
                          tooltip: 'Cập nhật trạng thái GPLX',
                          onSelected: (status) =>
                              _setLicenseStatus(item, status),
                          itemBuilder: (context) => [
                            if (item['trang_thai_gplx'] != 'DAT')
                              const PopupMenuItem(
                                value: 'DAT',
                                child: Text('Xác minh đạt'),
                              ),
                            if (item['trang_thai_gplx'] != 'TU_CHOI')
                              const PopupMenuItem(
                                value: 'TU_CHOI',
                                child: Text('Từ chối'),
                              ),
                            if (item['trang_thai_gplx'] == 'DAT')
                              const PopupMenuItem(
                                value: 'BI_THU_HOI',
                                child: Text('Thu hồi xác minh'),
                              ),
                          ],
                        ),
                        IconButton(
                          tooltip: 'Chi tiết tài khoản',
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AccountDetailScreen(
                                type: AccountType.driver,
                                account: item,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.chevron_right),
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
                return Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.support_agent,
                      color: active ? Colors.green : Colors.grey,
                    ),
                    title: Text(textOf(item, 'ho_ten')),
                    subtitle: Text(
                      '${textOf(item, 'email')} • ${active ? 'Hoạt động' : 'Đã khóa'}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AccountActionsMenu(
                          active: active,
                          onSelected: (action) async {
                            switch (action) {
                              case AccountMenuAction.edit:
                                await _edit(item);
                              case AccountMenuAction.toggleStatus:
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
                              case AccountMenuAction.resetPassword:
                                await resetAccountPassword(context, item);
                              case AccountMenuAction.copyEmail:
                                await copyAccountEmail(context, item);
                            }
                          },
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Chi tiết tài khoản',
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AccountDetailScreen(
                                type: AccountType.caregiver,
                                account: item,
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.chevron_right),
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
