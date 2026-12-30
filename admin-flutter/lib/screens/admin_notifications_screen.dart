import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/notification_service.dart';
import 'common.dart';
import 'notification_delivery_screen.dart';

enum _AdminNotificationAction { deliveryReport, settings }

class AdminNotificationsScreen extends StatefulWidget {
  final int? initialNotificationId;

  const AdminNotificationsScreen({super.key, this.initialNotificationId});

  @override
  State<AdminNotificationsScreen> createState() =>
      _AdminNotificationsScreenState();
}

class _AdminNotificationsScreenState extends State<AdminNotificationsScreen>
    with WidgetsBindingObserver {
  late Future<Map<String, dynamic>> _future;
  List<Map<String, dynamic>> _items = [];
  int _unreadCount = 0;
  bool _loaded = false;
  bool _initialNotificationOpened = false;
  bool _polling = false;
  bool _pollAgain = false;
  final Set<int> _knownNotificationIds = {};
  late final Timer _pollTimer;
  late final StreamSubscription<Map<String, dynamic>> _inboxSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _future = _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _pollForUpdates();
    });
    _inboxSubscription = NotificationService.instance.inboxChanges.listen((_) {
      _pollForUpdates();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer.cancel();
    unawaited(_inboxSubscription.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pollForUpdates();
    }
  }

  Future<Map<String, dynamic>> _load({bool announceNew = false}) async {
    final data = await ApiService.notifications();
    if (!mounted) return data;
    final raw = (data['notifications'] as List?) ?? [];
    final notifications = raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final newNotifications = <Map<String, dynamic>>[];
    for (final item in notifications) {
      final id = int.tryParse(item['id']?.toString() ?? '');
      if (id == null) continue;
      if (announceNew && _loaded && !_knownNotificationIds.contains(id)) {
        newNotifications.add(item);
      }
      _knownNotificationIds.add(id);
    }
    setState(() {
      _items = notifications;
      _unreadCount = int.tryParse(data['unreadCount']?.toString() ?? '') ?? 0;
      _loaded = true;
    });
    _openInitialNotificationIfAvailable();
    for (final item in newNotifications) {
      final id = int.tryParse(item['id']?.toString() ?? '');
      if (id == null) continue;
      await NotificationService.instance.showInboxNotification(
        id: id,
        title: textOf(item, 'tieu_de'),
        body: textOf(item, 'noi_dung'),
        data: Map<String, dynamic>.from(item),
      );
    }
    return data;
  }

  void _openInitialNotificationIfAvailable() {
    final targetId = widget.initialNotificationId;
    if (_initialNotificationOpened || targetId == null) return;
    final index = _items.indexWhere(
      (item) => int.tryParse(item['id']?.toString() ?? '') == targetId,
    );
    _initialNotificationOpened = true;
    if (index < 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadAndOpenNotification(targetId));
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openDetail(index));
    });
  }

  Future<void> _loadAndOpenNotification(int id) async {
    try {
      final item = await ApiService.notificationById(id);
      if (!mounted) return;
      setState(() => _items = [item, ..._items]);
      await _openDetail(0);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _pollForUpdates() async {
    if (_polling) {
      _pollAgain = true;
      return;
    }
    _polling = true;
    try {
      await _load(announceNew: true);
    } catch (_) {
      // Mạng tạm thời gián đoạn; lần poll tiếp theo sẽ thử lại.
    } finally {
      _polling = false;
      if (_pollAgain && mounted) {
        _pollAgain = false;
        unawaited(_pollForUpdates());
      }
    }
  }

  Future<void> _reload() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  Future<void> _markRead(int index) async {
    final item = _items[index];
    if (item['da_doc_luc'] != null) return;
    final id = intOf(item, 'id');
    if (id == null) return;
    try {
      await ApiService.markNotificationRead(id);
      if (!mounted) return;
      setState(() {
        _items[index] = {
          ..._items[index],
          'da_doc_luc': DateTime.now().toIso8601String(),
        };
        _unreadCount = _unreadCount > 0 ? _unreadCount - 1 : 0;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _openDetail(int index) async {
    final item = _items[index];
    if (item['da_doc_luc'] == null) {
      await _markRead(index);
    }
    if (!mounted) return;
    final current = _items[index];
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AdminNotificationDetailScreen(item: current),
      ),
    );
  }

  Future<void> _openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AdminNotificationSettingsSheet(),
    );
  }

  Future<void> _openDeliveryReport() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NotificationDeliveryScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _reload,
            icon: Badge(
              isLabelVisible: _unreadCount > 0,
              label: Text(_unreadCount > 99 ? '99+' : '$_unreadCount'),
              child: const Icon(Icons.refresh_rounded),
            ),
          ),
          PopupMenuButton<_AdminNotificationAction>(
            tooltip: 'Tùy chọn thông báo',
            onSelected: (action) async {
              switch (action) {
                case _AdminNotificationAction.deliveryReport:
                  await _openDeliveryReport();
                case _AdminNotificationAction.settings:
                  await _openSettings();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _AdminNotificationAction.deliveryReport,
                child: ListTile(
                  leading: Icon(Icons.monitor_heart_outlined),
                  title: Text('Tình trạng gửi push'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AdminNotificationAction.settings,
                child: ListTile(
                  leading: Icon(Icons.tune_rounded),
                  title: Text('Cài đặt thông báo'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snapshot) {
          if (!_loaded && snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && _items.isEmpty) {
            return ErrorState(error: snapshot.error!, onRetry: _reload);
          }
          if (_items.isEmpty) {
            return RefreshIndicator(
              onRefresh: _reload,
              child: emptyScrollableState('Chưa có thông báo'),
            );
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: _items.length,
              itemBuilder: (context, index) {
                final item = _items[index];
                final read = item['da_doc_luc'] != null;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .primaryContainer,
                      child: Icon(
                        Icons.mail_outline_rounded,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                    title: Text(
                      textOf(item, 'tieu_de'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: read ? FontWeight.normal : FontWeight.bold,
                      ),
                    ),
                    subtitle: Text(
                      'BusCare • ${_formatNotificationDate(textOf(item, 'tao_luc'))}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!read)
                          const Icon(Icons.circle, color: Colors.red, size: 10),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () => _openDetail(index),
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

String _formatNotificationDate(String iso) {
  final dt = DateTime.tryParse(iso);
  if (dt == null) return iso;
  final local = dt.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)} ${two(local.day)}/${two(local.month)}/${local.year}';
}

class AdminNotificationDetailScreen extends StatelessWidget {
  final Map<String, dynamic> item;
  const AdminNotificationDetailScreen({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = textOf(item, 'tieu_de');
    final content = textOf(item, 'noi_dung');
    final date = _formatNotificationDate(textOf(item, 'tao_luc'));
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết thông báo')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Text(
                  'THÔNG BÁO',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  title.isEmpty ? 'Thông báo' : title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.mail_outline_rounded,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Người gửi: BusCare',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(date, style: theme.textTheme.bodySmall),
                ],
              ),
              const Divider(height: 28),
              Text(
                'Nội dung',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              SelectableText(
                content.isEmpty ? 'Không có nội dung.' : content,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminNotificationSettingsSheet extends StatefulWidget {
  const _AdminNotificationSettingsSheet();

  @override
  State<_AdminNotificationSettingsSheet> createState() =>
      _AdminNotificationSettingsSheetState();
}

class _AdminNotificationSettingsSheetState
    extends State<_AdminNotificationSettingsSheet> {
  static const _labels = {
    'LEAVE_REQUEST_CREATED': 'Nhân viên gửi đơn nghỉ phép',
    'ABSENCE_REPORT_CREATED': 'Phụ huynh báo nghỉ học sinh',
  };

  bool _loading = true;
  bool _permissionEnabled = false;
  String? _error;
  Map<String, bool> _prefs = {
    'LEAVE_REQUEST_CREATED': true,
    'ABSENCE_REPORT_CREATED': true,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await NotificationService.instance
        .areNotificationsEnabled();
    Map<String, bool> prefs = Map.of(_prefs);
    try {
      final remote = await ApiService.notificationSettings();
      if (remote.isNotEmpty) prefs = remote;
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is ApiException ? error.message : error.toString();
        _loading = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _permissionEnabled = enabled;
      _prefs = prefs;
      _error = null;
      _loading = false;
    });
  }

  Future<void> _toggle(String key, bool value) async {
    final previous = _prefs;
    final updated = {..._prefs, key: value};
    setState(() => _prefs = updated);
    try {
      await ApiService.updateNotificationSettings(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _prefs = previous);
      showError(context, e);
    }
  }

  Future<void> _enable() async {
    final granted = await NotificationService.instance.requestPermission();
    if (granted) {
      await NotificationService.instance.syncDevice();
    }
    if (!mounted) return;
    setState(() => _permissionEnabled = granted);
    if (!granted) {
      await NotificationService.instance.openSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Cài đặt thông báo',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _load,
                      child: const Text('Thử tải lại'),
                    ),
                  ] else ...[
                    const SizedBox(height: 8),
                    Card(
                      child: ListTile(
                        leading: Icon(
                          _permissionEnabled
                              ? Icons.notifications_active_rounded
                              : Icons.notifications_off_outlined,
                        ),
                        title: const Text('Quyền thông báo trên thiết bị'),
                        subtitle: Text(
                          _permissionEnabled
                              ? 'Đang bật băng rôn và âm thanh BusCare'
                              : 'Đang tắt, ứng dụng chưa thể hiện thông báo',
                        ),
                        trailing: _permissionEnabled
                            ? null
                            : TextButton(
                                onPressed: _enable,
                                child: const Text('Bật'),
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Tắt một loại chỉ tắt thông báo đẩy; lịch sử vẫn được lưu trong hộp thư.',
                    ),
                    const SizedBox(height: 8),
                    Card(
                      child: Column(
                        children: _labels.entries.map((entry) {
                          return SwitchListTile(
                            title: Text(entry.value),
                            value: _prefs[entry.key] ?? true,
                            onChanged: (value) => _toggle(entry.key, value),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
