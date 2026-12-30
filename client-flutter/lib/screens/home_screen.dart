import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ui_effects.dart';
import 'bao_nghi_screen.dart';
import 'children_screen.dart';
import 'note_bao_mau_screen.dart';
import 'notification_settings_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'student_pass_screen.dart';

class HomeScreen extends StatefulWidget {
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode)? onThemeModeChanged;
  final bool? isDark;
  final Future<void> Function()? onToggleTheme;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
    this.isDark,
    this.onToggleTheme,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _currentIndex = 0;
  int _unreadCount = 0;
  int _profileRefreshKey = 0;
  final Set<int> _knownNotificationIds = {};
  Timer? _notificationPollTimer;
  bool _hasNotificationSnapshot = false;
  bool _pollingNotifications = false;
  bool _refreshPending = false;
  late final StreamSubscription<Map<String, dynamic>> _inboxSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUnreadCount();
    _inboxSubscription = NotificationService.instance.inboxChanges.listen((_) {
      _loadUnreadCount(announceNew: true);
    });
    _notificationPollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _loadUnreadCount(announceNew: true),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationPollTimer?.cancel();
    unawaited(_inboxSubscription.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadUnreadCount(announceNew: true);
    }
  }

  Future<void> _handleSessionExpired() async {
    await ApiService.logout(keepRemembered: true);
    if (!mounted) return;
    showAppError(context, const SessionExpiredException());
    widget.onLogout();
  }

  Future<void> _loadUnreadCount({bool announceNew = false}) async {
    if (_pollingNotifications) {
      _refreshPending = true;
      return;
    }
    _pollingNotifications = true;
    try {
      final data = await ApiService.getThongBao(limit: 50);
      if (!mounted) return;
      final items = (data['notifications'] as List?) ?? [];
      final newItems = <Map<String, dynamic>>[];
      for (final raw in items) {
        if (raw is! Map) continue;
        final item = Map<String, dynamic>.from(raw);
        final id = int.tryParse(item['id']?.toString() ?? '');
        if (id == null) continue;
        if (announceNew &&
            _hasNotificationSnapshot &&
            !_knownNotificationIds.contains(id)) {
          newItems.add(item);
        }
        _knownNotificationIds.add(id);
      }
      _hasNotificationSnapshot = true;
      setState(() {
        _unreadCount = int.tryParse(data['unreadCount']?.toString() ?? '') ?? 0;
      });
      for (final item in newItems) {
        final id = int.tryParse(item['id']?.toString() ?? '');
        if (id == null) continue;
        await NotificationService.instance.showInboxNotification(
          id: id,
          title: item['tieu_de']?.toString() ?? 'BusCare',
          body: item['noi_dung']?.toString() ?? '',
          data: item,
        );
      }
    } on SessionExpiredException {
      await _handleSessionExpired();
    } catch (_) {
    } finally {
      _pollingNotifications = false;
      if (_refreshPending) {
        _refreshPending = false;
        unawaited(_loadUnreadCount(announceNew: true));
      }
    }
  }

  Future<void> _openQuickActions() async {
    late final List<dynamic> children;
    try {
      children = await ApiService.getChildren();
    } catch (error) {
      if (mounted) showAppError(context, error);
      return;
    }
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final first = children.isNotEmpty
            ? children.first as Map<String, dynamic>
            : null;
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Thao tác nhanh',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  if (first == null)
                    const ListTile(
                      leading: Icon(Icons.info_outline_rounded),
                      title: Text('Chưa có học sinh được liên kết'),
                      subtitle: Text(
                        'Hãy liên hệ nhà trường để cập nhật hồ sơ học sinh.',
                      ),
                    ),
                  ListTile(
                    enabled: first != null,
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.warmOrange.withValues(
                        alpha: 0.16,
                      ),
                      child: const Icon(
                        Icons.event_busy_rounded,
                        color: AppTheme.warmOrange,
                      ),
                    ),
                    title: const Text('Đăng ký báo nghỉ học'),
                    subtitle: Text(
                      first != null
                          ? 'Cho bé ${first['ho_ten']}'
                          : 'Báo nghỉ cho con',
                    ),
                    onTap: first == null
                        ? null
                        : () async {
                            Navigator.pop(ctx);
                            final ok = await Navigator.push<bool>(
                              context,
                              SmoothPageRoute(
                                page: BaoNghiScreen(
                                  hocSinhId:
                                      int.tryParse(
                                        first['id']?.toString() ?? '',
                                      ) ??
                                      0,
                                  hoTen: first['ho_ten']?.toString() ?? '',
                                ),
                              ),
                            );
                            if (ok == true && mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Đã gửi đơn báo nghỉ thành công!',
                                  ),
                                  backgroundColor: AppTheme.emerald,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          },
                  ),
                  ListTile(
                    enabled: first != null,
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.emerald.withValues(alpha: 0.16),
                      child: const Icon(
                        Icons.chat_outlined,
                        color: AppTheme.emerald,
                      ),
                    ),
                    title: const Text('Nhắn ghi chú tới bảo mẫu'),
                    subtitle: const Text('Dặn dò cho chuyến xe hôm nay'),
                    onTap: first == null
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              SmoothPageRoute(
                                page: NoteBaoMauScreen(
                                  hocSinhId:
                                      int.tryParse(
                                        first['id']?.toString() ?? '',
                                      ) ??
                                      0,
                                  hoTen: first['ho_ten']?.toString() ?? '',
                                ),
                              ),
                            );
                          },
                  ),
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.blue.withValues(alpha: 0.16),
                      child: const Icon(Icons.tune_rounded, color: Colors.blue),
                    ),
                    title: const Text('Cài đặt nhận thông báo'),
                    subtitle: const Text('Bật/tắt cảnh báo lên xuống xe'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      final saved = await Navigator.push<bool>(
                        context,
                        SmoothPageRoute(
                          page: NotificationSettingsScreen(
                            onSessionExpired: _handleSessionExpired,
                          ),
                        ),
                      );
                      if (saved == true && mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Đã lưu cài đặt thông báo'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final useNavigationRail = MediaQuery.sizeOf(context).width >= 720;
    final screens = [
      ChildrenScreen(
        key: ValueKey('dash_$_profileRefreshKey'),
        unreadCount: _unreadCount,
        onSessionExpired: _handleSessionExpired,
        onRefreshUnread: _loadUnreadCount,
        onOpenQrTab: () => setState(() => _currentIndex = 1),
        onOpenNotifTab: () {
          setState(() => _currentIndex = 2);
          _loadUnreadCount();
        },
        onOpenProfileTab: () => setState(() => _currentIndex = 3),
      ),
      StudentPassScreen(onSessionExpired: _handleSessionExpired),
      NotificationsScreen(
        isActive: _currentIndex == 2,
        onSessionExpired: _handleSessionExpired,
        onUnreadChanged: (count) {
          if (mounted) setState(() => _unreadCount = count);
        },
      ),
      ProfileScreen(
        themeMode: widget.themeMode,
        onThemeModeChanged: widget.onThemeModeChanged,
        isDark: widget.isDark,
        onToggleTheme: widget.onToggleTheme,
        onLogout: widget.onLogout,
        onSessionExpired: _handleSessionExpired,
        onProfileChanged: () => setState(() => _profileRefreshKey++),
      ),
    ];

    return Scaffold(
      body: Row(
        children: [
          if (useNavigationRail)
            SafeArea(
              top: true,
              bottom: true,
              child: NavigationRail(
                selectedIndex: _currentIndex,
                onDestinationSelected: (index) =>
                    setState(() => _currentIndex = index),
                labelType: NavigationRailLabelType.all,
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: Text('Trang chủ'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.qr_code_2_rounded),
                    selectedIcon: Icon(Icons.qr_code_rounded),
                    label: Text('Thẻ QR'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.notifications_outlined),
                    selectedIcon: Icon(Icons.notifications_rounded),
                    label: Text('Thông báo'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.person_outline_rounded),
                    selectedIcon: Icon(Icons.person_rounded),
                    label: Text('Cá nhân'),
                  ),
                ],
                trailing: Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: IconButton(
                        tooltip: 'Thao tác nhanh',
                        onPressed: _openQuickActions,
                        icon: const Icon(Icons.add_circle_outline_rounded),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: IndexedStack(index: _currentIndex, children: screens),
          ),
        ],
      ),
      bottomNavigationBar: useNavigationRail
          ? null
          : BottomAppBar(
              height: 68,
              padding: EdgeInsets.zero,
              child: Row(
                children: [
                  Expanded(
                    child: _NavItem(
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home_rounded,
                      label: 'Trang chủ',
                      selected: _currentIndex == 0,
                      onTap: () => setState(() => _currentIndex = 0),
                    ),
                  ),
                  Expanded(
                    child: _NavItem(
                      icon: Icons.qr_code_2_rounded,
                      activeIcon: Icons.qr_code_rounded,
                      label: 'Thẻ QR',
                      selected: _currentIndex == 1,
                      onTap: () => setState(() => _currentIndex = 1),
                    ),
                  ),
                  Expanded(
                    child: _NavItem(
                      icon: Icons.notifications_outlined,
                      activeIcon: Icons.notifications_rounded,
                      label: 'Thông báo',
                      badgeCount: _unreadCount,
                      selected: _currentIndex == 2,
                      onTap: () {
                        setState(() => _currentIndex = 2);
                      },
                    ),
                  ),
                  Expanded(
                    child: _NavItem(
                      icon: Icons.person_outline_rounded,
                      activeIcon: Icons.person_rounded,
                      label: 'Cá nhân',
                      selected: _currentIndex == 3,
                      onTap: () => setState(() => _currentIndex = 3),
                    ),
                  ),
                  Expanded(
                    child: _NavItem(
                      icon: Icons.add_circle_outline_rounded,
                      activeIcon: Icons.add_circle_rounded,
                      label: 'Thêm',
                      tooltip: 'Thao tác nhanh',
                      selected: false,
                      onTap: _openQuickActions,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String? tooltip;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.tooltip,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      label: tooltip ?? label,
      child: Tooltip(
        message: tooltip ?? label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Badge(
                    isLabelVisible: badgeCount > 0,
                    label: Text('$badgeCount'),
                    child: Icon(
                      selected ? activeIcon : icon,
                      color: color,
                      size: 24,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
