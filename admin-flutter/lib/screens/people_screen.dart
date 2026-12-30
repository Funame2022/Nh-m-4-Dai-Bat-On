import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import 'account_detail_screen.dart';
import 'common.dart';

class PeopleScreen extends StatelessWidget {
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Phụ huynh'),
              Tab(text: 'Học sinh'),
            ],
          ),
          Expanded(child: TabBarView(children: [_ParentTab(), _StudentTab()])),
        ],
      ),
    );
  }
}

class _ParentTab extends StatefulWidget {
  @override
  State<_ParentTab> createState() => _ParentTabState();
}

class _ParentTabState extends State<_ParentTab> {
  final _search = TextEditingController();
  late Future<List<dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<dynamic>> _load() => ApiService.list(
    '/api/quan-ly/phu-huynh${_search.text.trim().isEmpty ? '' : '?q=${Uri.encodeQueryComponent(_search.text.trim())}'}',
  );

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = _load();
    });
  }

  Future<void> _edit([Map<String, dynamic>? item]) async {
    List<dynamic> students;
    try {
      students = await ApiService.list('/api/quan-ly/hoc-sinh');
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (!mounted) return;
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _ParentFormDialog(item: item, students: students),
    );
    if (data == null) return;
    try {
      if (item == null) {
        await ApiService.request(
          'POST',
          '/api/quan-ly/phu-huynh',
          body: {
            'email': data['email'],
            'matKhau': data['matKhau'],
            'hoTen': data['hoTen'],
            'sdt': data['sdt'],
            'hocSinhIds': data['hocSinhIds'],
          },
        );
      } else {
        await ApiService.request(
          'PUT',
          '/api/quan-ly/phu-huynh/${item['id']}',
          body: {
            'hoTen': data['hoTen'],
            'sdt': data['sdt'],
            'hocSinhIds': data['hocSinhIds'],
          },
        );
      }
      if (!mounted) return;
      showSuccess(context, 'Đã lưu phụ huynh');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-people-parent',
        onPressed: () => _edit(),
        child: const Icon(Icons.person_add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                labelText: 'Tìm theo email / tên / SĐT',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                ),
              ),
              onSubmitted: (_) => _reload(),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<dynamic>>(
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
                    child: emptyScrollableState('Không có phụ huynh'),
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
                      final linked = (item['hoc_sinh_ids'] as List? ?? []).join(
                        ', ',
                      );
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            Icons.family_restroom,
                            color: active ? Colors.green : Colors.grey,
                          ),
                          title: Text(textOf(item, 'ho_ten')),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                textOf(item, 'email'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                children: [
                                  Chip(
                                    label: Text(
                                      active ? 'Hoạt động' : 'Đã khóa',
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  Text(
                                    'Học sinh: ${linked.isEmpty ? '—' : linked}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ],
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
                                            '/api/quan-ly/phu-huynh/${item['id']}',
                                        unlockPath:
                                            '/api/quan-ly/tai-khoan/${intOf(item, 'nguoi_dung_id') ?? intOf(item, 'id')}/mo-khoa',
                                        onChanged: _reload,
                                      );
                                    case AccountMenuAction.resetPassword:
                                      await resetAccountPassword(context, item);
                                    case AccountMenuAction.copyEmail:
                                      await copyAccountEmail(context, item);
                                  }
                                },
                              ),
                            ],
                          ),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AccountDetailScreen(
                                type: AccountType.parent,
                                account: item,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ParentFormDialog extends StatefulWidget {
  final Map<String, dynamic>? item;
  final List<dynamic> students;

  const _ParentFormDialog({this.item, required this.students});

  @override
  State<_ParentFormDialog> createState() => _ParentFormDialogState();
}

class _ParentFormDialogState extends State<_ParentFormDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final Set<int> _selected;
  String? _emailError;
  String? _passwordError;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _name = TextEditingController(
      text: item == null ? '' : textOf(item, 'ho_ten'),
    );
    _phone = TextEditingController(
      text: item == null ? '' : textOf(item, 'sdt'),
    );
    _selected = <int>{
      if (item != null)
        ...(item['hoc_sinh_ids'] as List? ?? []).map((e) => int.parse('$e')),
    };
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() {
      _nameError = _name.text.trim().isEmpty ? 'Nhập họ tên.' : null;
      _emailError = widget.item == null && _email.text.trim().isEmpty
          ? 'Nhập email.'
          : null;
      _passwordError = widget.item == null && _password.text.isEmpty
          ? 'Nhập mật khẩu.'
          : null;
    });
    if (_nameError != null || _emailError != null || _passwordError != null) {
      return;
    }
    Navigator.pop(context, {
      'email': _email.text.trim(),
      'matKhau': _password.text,
      'hoTen': _name.text.trim(),
      'sdt': _phone.text.trim(),
      'hocSinhIds': _selected.toList(),
    });
  }

  int? _ownerId(Map<String, dynamic> student) {
    final value = student['phu_huynh_id'];
    if (value == null) return null;
    return int.tryParse(value.toString());
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final currentParentId = item == null ? null : intOf(item, 'id');
    final sortedStudents = List<dynamic>.from(widget.students)
      ..sort((a, b) {
        final studentA = a as Map<String, dynamic>;
        final studentB = b as Map<String, dynamic>;
        final aOwner = _ownerId(studentA);
        final bOwner = _ownerId(studentB);
        final aDisabled = aOwner != null && aOwner != currentParentId;
        final bDisabled = bOwner != null && bOwner != currentParentId;
        if (aDisabled != bDisabled) return aDisabled ? 1 : -1;
        return 0;
      });
    return AlertDialog(
      title: Text(item == null ? 'Thêm phụ huynh' : 'Sửa phụ huynh'),
      content: SizedBox(
        width: (MediaQuery.sizeOf(context).width - 80).clamp(0, 420).toDouble(),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item == null)
                TextField(
                  controller: _email,
                  onChanged: (_) {
                    if (_emailError != null) {
                      setState(() => _emailError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Email',
                    errorText: _emailError,
                  ),
                ),
              if (item == null)
                TextField(
                  controller: _password,
                  obscureText: true,
                  onChanged: (_) {
                    if (_passwordError != null) {
                      setState(() => _passwordError = null);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu (8-72 ký tự)',
                    errorText: _passwordError,
                  ),
                ),
              TextField(
                controller: _name,
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
                decoration: InputDecoration(
                  labelText: 'Họ tên',
                  errorText: _nameError,
                ),
              ),
              TextField(
                controller: _phone,
                decoration: const InputDecoration(labelText: 'Số điện thoại'),
              ),
              const SizedBox(height: 8),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Học sinh liên kết'),
              ),
              SizedBox(
                height: (MediaQuery.sizeOf(context).height * 0.28)
                    .clamp(120, 190)
                    .toDouble(),
                child: sortedStudents.isEmpty
                    ? const Center(child: Text('Chưa có học sinh'))
                    : ListView(
                        children: sortedStudents.map((e) {
                          final student = e as Map<String, dynamic>;
                          final id = student['id'] as int;
                          final ownerId = _ownerId(student);
                          final locked =
                              ownerId != null && ownerId != currentParentId;
                          final ownerName = textOf(
                            student,
                            'phu_huynh_ho_ten',
                            'tài khoản khác',
                          );
                          return CheckboxListTile(
                            enabled: !locked,
                            value: _selected.contains(id),
                            secondary: locked
                                ? const Icon(Icons.lock_outline)
                                : null,
                            title: Text(textOf(student, 'ho_ten')),
                            subtitle: Text(
                              locked
                                  ? '${textOf(student, 'ma_hs')} • Đã liên kết với $ownerName'
                                  : '${textOf(student, 'ma_hs')} • ${textOf(student, 'ten_lop')}',
                            ),
                            onChanged: locked
                                ? null
                                : (checked) => setState(() {
                                    if (checked == true) {
                                      _selected.add(id);
                                    } else {
                                      _selected.remove(id);
                                    }
                                  }),
                          );
                        }).toList(),
                      ),
              ),
            ],
          ),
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

class _StudentTab extends StatefulWidget {
  @override
  State<_StudentTab> createState() => _StudentTabState();
}

class _StudentTabState extends State<_StudentTab> {
  late Future<List<dynamic>> _future;
  @override
  void initState() {
    super.initState();
    _future = ApiService.list('/api/quan-ly/hoc-sinh');
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _future = ApiService.list('/api/quan-ly/hoc-sinh');
    });
  }

  Future<void> _add() async {
    List<dynamic> classes;
    try {
      classes = await ApiService.list('/api/quan-ly/lop');
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (!mounted) return;
    if (classes.isEmpty) {
      showError(context, 'Chưa có lớp để chọn');
      return;
    }
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _StudentFormDialog(classes: classes),
    );
    if (data == null) return;
    try {
      await ApiService.request(
        'POST',
        '/api/quan-ly/hoc-sinh',
        body: {
          'maHs': data['maHs'],
          'hoTen': data['hoTen'],
          'lopId': data['lopId'],
        },
      );
      if (!mounted) return;
      showSuccess(context, 'Đã thêm học sinh');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab-people-student',
        onPressed: _add,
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
              child: emptyScrollableState('Chưa có học sinh'),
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
                    leading: const Icon(Icons.school),
                    title: Text(textOf(item, 'ho_ten')),
                    subtitle: Text(
                      '${textOf(item, 'ma_hs')} • ${textOf(item, 'ten_lop')} • ${textOf(item, 'ten_truong')}',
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

class _StudentFormDialog extends StatefulWidget {
  const _StudentFormDialog({required this.classes});

  final List<dynamic> classes;

  @override
  State<_StudentFormDialog> createState() => _StudentFormDialogState();
}

class _StudentFormDialogState extends State<_StudentFormDialog> {
  final _maHs = TextEditingController();
  final _hoTen = TextEditingController();
  int? _lopId;
  String? _studentIdError;
  String? _nameError;
  String? _classError;

  @override
  void initState() {
    super.initState();
    _lopId = (widget.classes.first as Map<String, dynamic>)['id'] as int;
  }

  @override
  void dispose() {
    _maHs.dispose();
    _hoTen.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() {
      _studentIdError = _maHs.text.trim().isEmpty ? 'Nhập mã học sinh.' : null;
      _nameError = _hoTen.text.trim().isEmpty ? 'Nhập họ tên.' : null;
      _classError = _lopId == null ? 'Chọn lớp.' : null;
    });
    if (_studentIdError != null || _nameError != null || _classError != null) {
      return;
    }
    Navigator.pop(context, {
      'maHs': _maHs.text.trim(),
      'hoTen': _hoTen.text.trim(),
      'lopId': _lopId,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thêm học sinh'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _maHs,
              onChanged: (_) {
                if (_studentIdError != null) {
                  setState(() => _studentIdError = null);
                }
              },
              decoration: InputDecoration(
                labelText: 'Mã học sinh',
                errorText: _studentIdError,
              ),
            ),
            TextField(
              controller: _hoTen,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
              decoration: InputDecoration(
                labelText: 'Họ tên',
                errorText: _nameError,
              ),
            ),
            DropdownButtonFormField<int>(
              initialValue: _lopId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Lớp',
                errorText: _classError,
              ),
              items: widget.classes.map((e) {
                final item = e as Map<String, dynamic>;
                return DropdownMenuItem<int>(
                  value: item['id'] as int,
                  child: Text(
                    '${textOf(item, 'ten_lop')} • ${textOf(item, 'ten_truong')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (v) => setState(() {
                _lopId = v;
                _classError = null;
              }),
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
