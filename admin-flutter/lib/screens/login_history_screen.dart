import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';

class LoginHistoryScreen extends StatefulWidget {
  final Future<void> Function() onLogout;

  const LoginHistoryScreen({super.key, required this.onLogout});

  @override
  State<LoginHistoryScreen> createState() => _LoginHistoryScreenState();
}

class _LoginHistoryScreenState extends State<LoginHistoryScreen> {
  final List<Map<String, dynamic>> _sessions = [];
  int _page = 1;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _revoking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSessions(reset: true);
  }

  Future<void> _loadSessions({required bool reset}) async {
    if (_loadingMore || (!reset && !_hasMore)) return;
    setState(() {
      if (reset) {
        _loading = true;
        _error = null;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final page = reset ? 1 : _page + 1;
      final response = await ApiService.getLoginSessions(page: page);
      final items = (response['items'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      if (!mounted) return;
      setState(() {
        if (reset) _sessions.clear();
        _sessions.addAll(items);
        _page = page;
        _hasMore = response['hasMore'] == true;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  Future<void> _revokeAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất tất cả thiết bị?'),
        content: const Text(
          'BusCare sẽ kết thúc phiên trên mọi thiết bị, kể cả thiết bị này. '
          'Bạn cần đăng nhập lại để tiếp tục.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Đăng xuất tất cả'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _revoking = true);
    try {
      await ApiService.revokeAllLoginSessions();
      await ApiService.logout();
      await widget.onLogout();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể đăng xuất thiết bị: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _revoking = false);
    }
  }

  Future<void> _changePassword() async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _ChangePasswordDialog(),
    );
    if (changed != true || !mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Đổi mật khẩu thành công'),
        content: const Text(
          'Các phiên đăng nhập trên mọi thiết bị đã kết thúc. '
          'Hãy đăng nhập lại bằng mật khẩu mới.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Về đăng nhập'),
          ),
        ],
      ),
    );
    await ApiService.logout();
    if (mounted) await widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lịch sử đăng nhập')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => _loadSessions(reset: true),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: const ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text(
                        'Thiết bị và hoạt động đăng nhập 90 ngày gần đây',
                      ),
                      subtitle: Text(
                        'Đăng xuất tất cả thiết bị sẽ yêu cầu đăng nhập lại ở mọi nơi.',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_error != null)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.error_outline),
                        title: const Text('Không thể tải lịch sử đăng nhập'),
                        subtitle: Text(_error!),
                        trailing: IconButton(
                          tooltip: 'Thử lại',
                          onPressed: () => _loadSessions(reset: true),
                          icon: const Icon(Icons.refresh),
                        ),
                      ),
                    )
                  else if (_sessions.isEmpty)
                    const Card(
                      child: ListTile(
                        leading: Icon(Icons.devices_other),
                        title: Text('Chưa có lịch sử đăng nhập'),
                      ),
                    )
                  else
                    ..._sessions.map(_sessionTile),
                  if (_hasMore)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: OutlinedButton(
                        onPressed: _loadingMore
                            ? null
                            : () => _loadSessions(reset: false),
                        child: _loadingMore
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Tải thêm'),
                      ),
                    ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _changePassword,
                    icon: const Icon(Icons.lock_reset),
                    label: const Text('Đổi mật khẩu'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: _revoking ? null : _revokeAll,
                    icon: const Icon(Icons.logout),
                    label: Text(
                      _revoking
                          ? 'Đang đăng xuất...'
                          : 'Đăng xuất tất cả thiết bị',
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _sessionTile(Map<String, dynamic> session) {
    final isCurrent = session['hien_tai'] == true;
    final active = session['dang_hoat_dong'] == true;
    final platform = _platformName(session['nen_tang']?.toString());
    final app = session['ung_dung'] == 'ADMIN' ? 'BusCare Admin' : 'BusCare';
    final title = session['ten_thiet_bi']?.toString().trim();
    final version = session['phien_ban_app']?.toString().trim();
    final createdAt = _dateLabel(session['tao_luc']?.toString());
    return Card(
      child: ListTile(
        leading: Icon(
          _platformIcon(session['nen_tang']?.toString()),
          color: active ? Theme.of(context).colorScheme.primary : null,
        ),
        title: Text(title?.isNotEmpty == true ? title! : '$platform · $app'),
        subtitle: Text(
          [
            '$platform · $app',
            if (version?.isNotEmpty == true) 'Phiên bản $version',
            if (createdAt.isNotEmpty) 'Đăng nhập $createdAt',
          ].join('\n'),
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isCurrent)
              const Text(
                'Thiết bị này',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            Text(
              active ? 'Đang hoạt động' : 'Đã kết thúc',
              style: TextStyle(
                fontSize: 12,
                color: active ? Colors.green : Theme.of(context).hintColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _platformName(String? platform) => switch (platform) {
    'android' => 'Android',
    'ios' => 'iOS',
    'web' => 'Web',
    'windows' => 'Windows',
    'macos' => 'macOS',
    'linux' => 'Linux',
    _ => 'Thiết bị',
  };

  IconData _platformIcon(String? platform) => switch (platform) {
    'android' => Icons.phone_android,
    'ios' => Icons.phone_iphone,
    'web' => Icons.language,
    'windows' || 'macos' || 'linux' => Icons.laptop_mac,
    _ => Icons.devices_other,
  };

  String _dateLabel(String? value) {
    final date = DateTime.tryParse(value ?? '')?.toLocal();
    if (date == null) return '';
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} $hour:$minute';
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _currentPassword.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_currentPassword.text.isEmpty || _newPassword.text.length < 8) {
      setState(
        () => _error = 'Nhập mật khẩu hiện tại và mật khẩu mới từ 8 ký tự.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService.changePassword(_currentPassword.text, _newPassword.text);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Đổi mật khẩu'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _currentPassword,
            obscureText: true,
            enabled: !_saving,
            decoration: const InputDecoration(labelText: 'Mật khẩu hiện tại'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _newPassword,
            obscureText: true,
            enabled: !_saving,
            decoration: const InputDecoration(
              labelText: 'Mật khẩu mới (tối thiểu 8 ký tự)',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context, false),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: _saving ? null : _submit,
        child: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Đổi mật khẩu'),
      ),
    ],
  );
}
