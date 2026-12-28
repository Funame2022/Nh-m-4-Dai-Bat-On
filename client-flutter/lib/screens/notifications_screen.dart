import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ui_effects.dart';
import 'child_detail_screen.dart';
import 'notification_settings_screen.dart';

/// Màn hình Thông báo — ListView.builder + AlertDialog xác nhận xóa + SnackBar Hoàn tác
class NotificationsScreen extends StatefulWidget {
  final bool isActive;
  final int? initialNotificationId;
  final Future<void> Function() onSessionExpired;
  final ValueChanged<int>? onUnreadChanged;

  const NotificationsScreen({
    super.key,
    this.isActive = false,
    this.initialNotificationId,
    required this.onSessionExpired,
    this.onUnreadChanged,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with WidgetsBindingObserver {
  late Future<Map<String, dynamic>> _futureThongBao;
  List<dynamic> _notifications = [];
  bool _loaded = false;
  bool _initialNotificationOpened = false;
  bool _polling = false;
  bool _pollAgain = false;
  Timer? _pollTimer;
  final Set<int> _knownNotificationIds = {};
  StreamSubscription<Map<String, dynamic>>? _inboxSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _futureThongBao = _fetchAndStore();
    _inboxSubscription = NotificationService.instance.inboxChanges.listen((_) {
      _pollForUpdates();
    });
    if (widget.isActive) _startPolling();
  }

  @override
  void didUpdateWidget(covariant NotificationsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _futureThongBao = _fetchAndStore();
      _startPolling();
    } else if (!widget.isActive && oldWidget.isActive) {
      _stopPolling();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopPolling();
    unawaited(_inboxSubscription?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.isActive) {
      _pollForUpdates();
    }
  }

  void _startPolling() {
    _pollTimer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      _pollForUpdates();
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<Map<String, dynamic>> _fetchAndStore({
    bool announceNew = false,
  }) async {
    try {
      final data = await ApiService.getThongBao(limit: 50);
      if (!mounted) return data;
      final list = (data['notifications'] as List?) ?? [];
      final newNotifications = <Map<String, dynamic>>[];
      for (final raw in list) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final id = int.tryParse(item['id']?.toString() ?? '');
        if (id == null) continue;
        if (announceNew && _loaded && !_knownNotificationIds.contains(id)) {
          newNotifications.add(item);
        }
        _knownNotificationIds.add(id);
      }
      final serverUnread =
          int.tryParse(data['unreadCount']?.toString() ?? '') ?? 0;

      setState(() {
        _notifications = list;
        _loaded = true;
      });
      _openInitialNotificationIfAvailable();

      widget.onUnreadChanged?.call(serverUnread);
      for (final item in newNotifications) {
        final id = int.tryParse(item['id']?.toString() ?? '');
        if (id == null) continue;
        await NotificationService.instance.showInboxNotification(
          id: id,
          title: item['tieu_de']?.toString() ?? 'BusCare',
          body: item['noi_dung']?.toString() ?? '',
          data: item,
        );
      }
      return data;
    } on SessionExpiredException {
      await widget.onSessionExpired();
      return {'notifications': [], 'unreadCount': 0};
    }
  }

  void _openInitialNotificationIfAvailable() {
    final targetId = widget.initialNotificationId;
    if (_initialNotificationOpened || targetId == null) return;
    final index = _notifications.indexWhere(
      (item) => int.tryParse(item['id']?.toString() ?? '') == targetId,
    );
    _initialNotificationOpened = true;
    if (index < 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadAndOpenNotification(targetId));
      });
      return;
    }
    final item = Map<String, dynamic>.from(_notifications[index] as Map);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        _openNotificationTarget(
          index,
          item,
          targetId,
          item['da_doc_luc'] != null,
        ),
      );
    });
  }

  Future<void> _loadAndOpenNotification(int id) async {
    try {
      final item = await ApiService.getThongBaoById(id);
      if (!mounted) return;
      setState(() {
        _notifications = [item, ..._notifications];
        _knownNotificationIds.add(id);
      });
      await _openNotificationTarget(0, item, id, item['da_doc_luc'] != null);
    } on SessionExpiredException {
      await widget.onSessionExpired();
    } catch (e) {
      if (!mounted) return;
      showAppError(context, e);
    }
  }

  Future<void> _pollForUpdates() async {
    if (!widget.isActive) return;
    if (_polling) {
      _pollAgain = true;
      return;
    }
    _polling = true;
    try {
      await _fetchAndStore(announceNew: true);
    } catch (_) {
      // Mạng tạm thời gián đoạn; lần poll tiếp theo sẽ thử lại.
    } finally {
      _polling = false;
      if (_pollAgain && mounted) {
        _pollAgain = false;
        if (widget.isActive) unawaited(_pollForUpdates());
      }
    }
  }

  void _refresh() {
    setState(() {
      _futureThongBao = _fetchAndStore();
    });
  }

  Future<void> _markOneRead(int index, int id) async {
    try {
      await ApiService.docThongBao(id);
      if (!mounted) return;
      setState(() {
        _notifications[index] = <String, dynamic>{
          ...Map<String, dynamic>.from(_notifications[index] as Map),
          'da_doc_luc': DateTime.now().toIso8601String(),
        };
      });
      final unread = _notifications
          .where((tb) => tb['da_doc_luc'] == null)
          .length;
      widget.onUnreadChanged?.call(unread);
    } on SessionExpiredException {
      await widget.onSessionExpired();
    } catch (e) {
      if (!mounted) return;
      showAppError(context, e);
    }
  }

  Future<void> _openNotificationTarget(
    int index,
    Map<String, dynamic> tb,
    int id,
    bool daDoc,
  ) async {
    if (!daDoc) {
      await _markOneRead(index, id);
    }
    try {
      final children = await ApiService.getChildren();
      if (!mounted || children.isEmpty) return;

      final targetHsId = int.tryParse(tb['hoc_sinh_id']?.toString() ?? '');
      Map<String, dynamic>? child;
      if (targetHsId != null) {
        for (final c in children) {
          final m = Map<String, dynamic>.from(c as Map);
          if (int.tryParse(m['id']?.toString() ?? '') == targetHsId) {
            child = m;
            break;
          }
        }
        if (child == null) {
          showAppError(
            context,
            'Không tìm thấy hồ sơ học sinh liên quan đến thông báo này.',
          );
          return;
        }
      } else {
        child = Map<String, dynamic>.from(children.first as Map);
      }

      if (!mounted) return;
      Navigator.push(
        context,
        SmoothPageRoute(
          page: ChildDetailScreen(
            hocSinhId: int.tryParse(child['id']?.toString() ?? '') ?? 0,
            hoTen: child['ho_ten']?.toString() ?? 'Học sinh',
            anhUrl: child['anh_url']?.toString(),
            tenLop: child['ten_lop']?.toString(),
            tenTruong: child['ten_truong']?.toString(),
            onSessionExpired: widget.onSessionExpired,
          ),
        ),
      );
    } on SessionExpiredException {
      await widget.onSessionExpired();
    } catch (e) {
      if (!mounted) return;
      showAppError(context, e);
    }
  }

  void _deleteNotification(int index, int id) {
    final removed = _notifications[index];
    setState(() {
      _notifications.removeAt(index);
    });
    final unread = _notifications
        .where((tb) => tb['da_doc_luc'] == null)
        .length;
    widget.onUnreadChanged?.call(unread);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Đã xóa thông báo'),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () async {
            try {
              await ApiService.khoiPhucThongBao(id);
              if (!mounted) return;
              setState(() {
                _notifications.insert(
                  index.clamp(0, _notifications.length),
                  removed,
                );
              });
              final restoredUnread = _notifications
                  .where((tb) => tb['da_doc_luc'] == null)
                  .length;
              widget.onUnreadChanged?.call(restoredUnread);
            } on SessionExpiredException {
              await widget.onSessionExpired();
            } catch (e) {
              if (!mounted) return;
              showAppError(context, e);
            }
          },
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationSettingsScreen(
          onSessionExpired: widget.onSessionExpired,
        ),
      ),
    );
    if (!mounted) return;
    if (saved == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã lưu cài đặt nhận thông báo'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final unreadCount = _notifications
        .where((tb) => tb['da_doc_luc'] == null)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: Text('Thông báo${unreadCount > 0 ? ' ($unreadCount)' : ''}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Cài đặt thông báo',
            onPressed: _openSettings,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Làm mới',
            onPressed: _refresh,
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _futureThongBao,
        builder: (context, snapshot) {
          if (!_loaded && snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.only(top: 12),
              child: ShimmerListPlaceholder(itemCount: 5),
            );
          }
          if (snapshot.hasError && _notifications.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.wifi_off_rounded, size: 48, color: scheme.outline),
                  const SizedBox(height: 8),
                  const Text('Không tải được thông báo'),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _refresh,
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            );
          }

          if (_notifications.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    size: 64,
                    color: scheme.outline,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Chưa có thông báo nào.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => _refresh(),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              itemCount: _notifications.length,
              itemBuilder: (context, index) {
                final tb = Map<String, dynamic>.from(
                  _notifications[index] as Map,
                );
                final int id = int.tryParse(tb['id']?.toString() ?? '') ?? 0;
                final String loai = tb['loai_su_kien']?.toString() ?? '';
                final String tieuDe = tb['tieu_de']?.toString() ?? '';
                final String noiDung = tb['noi_dung']?.toString() ?? '';
                final String? taoLuc = tb['tao_luc']?.toString();
                final bool daDoc = tb['da_doc_luc'] != null;
                return Dismissible(
                  key: Key('tb_$id'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(
                      Icons.delete_outline,
                      color: Colors.white,
                    ),
                  ),
                  confirmDismiss: (_) async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Xác nhận xóa'),
                        content: const Text(
                          'Bạn có chắc muốn xóa thông báo này không?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Hủy'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.redAccent,
                            ),
                            child: const Text('Xóa'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true) return false;
                    try {
                      await ApiService.xoaThongBao(id);
                      return true;
                    } on SessionExpiredException {
                      await widget.onSessionExpired();
                      return false;
                    } catch (e) {
                      if (!mounted) return false;
                      showAppError(this.context, e);
                      return false;
                    }
                  },
                  onDismissed: (_) => _deleteNotification(index, id),
                  child: Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    color: daDoc
                        ? null
                        : scheme.primaryContainer.withValues(alpha: 0.35),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: _colorForLoai(loai)
                            .withValues(alpha: 0.14),
                        child: Icon(
                          _iconForLoai(loai),
                          color: _colorForLoai(loai),
                        ),
                      ),
                      title: Text(
                        tieuDe,
                        style: TextStyle(
                          fontWeight: daDoc
                              ? FontWeight.normal
                              : FontWeight.bold,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (noiDung.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(noiDung),
                          ],
                          if (taoLuc != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              _formatTime(taoLuc),
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!daDoc)
                            const Icon(
                              Icons.circle,
                              color: Colors.red,
                              size: 10,
                            ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.outline,
                          ),
                        ],
                      ),
                      onTap: () =>
                          _openNotificationTarget(index, tb, id, daDoc),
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

  IconData _iconForLoai(String loai) {
    switch (loai) {
      case 'STUDENT_BOARDED':
        return Icons.login_rounded;
      case 'STUDENT_DROPPED_OFF':
        return Icons.logout_rounded;
      case 'TRIP_STARTED':
        return Icons.play_arrow_rounded;
      case 'BUS_NEAR_STOP':
        return Icons.near_me_rounded;
      case 'TRIP_COMPLETED':
        return Icons.check_circle_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _colorForLoai(String loai) {
    switch (loai) {
      case 'STUDENT_BOARDED':
        return Colors.green;
      case 'STUDENT_DROPPED_OFF':
        return Colors.orange;
      case 'TRIP_STARTED':
        return Colors.blue;
      case 'BUS_NEAR_STOP':
        return Colors.teal;
      case 'TRIP_COMPLETED':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  String _formatTime(String iso) {
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} '
          '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
    } catch (_) {
      return iso;
    }
  }
}
