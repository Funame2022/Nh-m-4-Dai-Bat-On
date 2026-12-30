import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../services/user_preferences.dart';
import 'admin_notifications_screen.dart';
import 'login_history_screen.dart';
import 'approvals_screen.dart';
import 'dashboard_screen.dart';
import 'fleet_screen.dart';
import 'monitor_screen.dart';
import 'people_screen.dart';
import 'routes_screen.dart';
import '../widgets/theme_mode_selector.dart';

class AdminDestination {
  const AdminDestination({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const adminDestinations = [
  AdminDestination(
    id: 'dashboard',
    label: 'Tổng quan',
    icon: Icons.dashboard_outlined,
    selectedIcon: Icons.dashboard,
  ),
  AdminDestination(
    id: 'fleet',
    label: 'Đội xe',
    icon: Icons.directions_bus_outlined,
    selectedIcon: Icons.directions_bus,
  ),
  AdminDestination(
    id: 'people',
    label: 'Con người',
    icon: Icons.groups_outlined,
    selectedIcon: Icons.groups,
  ),
  AdminDestination(
    id: 'routes',
    label: 'Tuyến',
    icon: Icons.route_outlined,
    selectedIcon: Icons.route,
  ),
  AdminDestination(
    id: 'approvals',
    label: 'Duyệt',
    icon: Icons.fact_check_outlined,
    selectedIcon: Icons.fact_check,
  ),
  AdminDestination(
    id: 'monitor',
    label: 'Giám sát',
    icon: Icons.location_on_outlined,
    selectedIcon: Icons.location_on,
  ),
];

enum _AdminAccountAction { theme, loginHistory, logout }

class _AdminAccountMenuItem extends StatelessWidget {
  const _AdminAccountMenuItem({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20),
      const SizedBox(width: 12),
      Expanded(
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ],
  );
}

const defaultQuickDestinationIds = ['dashboard', 'fleet', 'people', 'routes'];

class AdminShell extends StatefulWidget {
  final ThemeMode themeMode;
  final Future<void> Function(ThemeMode mode) onThemeModeChanged;
  final Future<void> Function() onLogout;
  final UserPreferences? preferences;

  const AdminShell({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.onLogout,
    this.preferences,
  });

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> with WidgetsBindingObserver {
  static const _shortcutKey = 'quickDestinations';

  int _index = 0;
  int _unreadCount = 0;
  List<String> _shortcuts = List.of(defaultQuickDestinationIds);
  final Set<int> _knownNotificationIds = {};
  Timer? _notificationPollTimer;
  bool _hasNotificationSnapshot = false;
  bool _pollingNotifications = false;
  bool _refreshPending = false;
  late final StreamSubscription<Map<String, dynamic>> _inboxSubscription;

  AdminDestination get _current => adminDestinations[_index];

  List<AdminDestination> get _quickDestinations =>
      _shortcuts.map(_destinationById).whereType<AdminDestination>().toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreShortcuts();
    _refreshUnread();
    _inboxSubscription = NotificationService.instance.inboxChanges.listen((_) {
      _refreshUnread(announceNew: true);
    });
    _notificationPollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshUnread(announceNew: true),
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
      _refreshUnread(announceNew: true);
    }
  }

  Future<void> _refreshUnread({bool announceNew = false}) async {
    if (_pollingNotifications) {
      _refreshPending = true;
      return;
    }
    _pollingNotifications = true;
    try {
      final data = await ApiService.notifications();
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
    } catch (_) {
    } finally {
      _pollingNotifications = false;
      if (_refreshPending) {
        _refreshPending = false;
        unawaited(_refreshUnread(announceNew: true));
      }
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AdminNotificationsScreen()),
    );
    if (mounted) await _refreshUnread();
  }

  Future<void> _openLoginHistory() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LoginHistoryScreen(onLogout: widget.onLogout),
    ),
  );

  Future<void> _openThemeSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ThemeModeSettingsScreen(
        mode: widget.themeMode,
        onChanged: widget.onThemeModeChanged,
      ),
    ),
  );

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: const Text(
          'Bạn có chắc muốn đăng xuất khỏi tài khoản quản trị?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.onLogout();
  }

  Future<void> _restoreShortcuts() async {
    final saved = await widget.preferences?.getStringList(_shortcutKey);
    if (!mounted || saved == null) return;
    final valid = _validateShortcuts(saved);
    if (valid == null) return;
    setState(() => _shortcuts = valid);
  }

  List<String>? _validateShortcuts(List<String> ids) {
    if (ids.length != 4) return null;
    final known = adminDestinations.map((item) => item.id).toSet();
    if (!ids.every(known.contains) || ids.toSet().length != ids.length) {
      return null;
    }
    return List.of(ids);
  }

  AdminDestination _destinationById(String id) =>
      adminDestinations.firstWhere((item) => item.id == id);

  Future<void> _saveShortcuts(List<String> values) async {
    final valid = _validateShortcuts(values);
    if (valid == null) return;
    setState(() => _shortcuts = valid);
    await widget.preferences?.setStringList(_shortcutKey, valid);
  }

  Future<void> _openFunctions() async {
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) =>
          _FunctionsSheet(currentId: _current.id, shortcuts: _shortcuts),
    );
    if (!mounted || result == null) return;
    if (result is List<String>) {
      await _saveShortcuts(result);
      return;
    }
    if (result is! String) return;
    final index = adminDestinations.indexWhere((item) => item.id == result);
    if (index >= 0) setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final useNavigationRail = MediaQuery.sizeOf(context).width >= 720;
    final screens = [
      const DashboardScreen(),
      const FleetScreen(),
      const PeopleScreen(),
      const RoutesScreen(),
      const ApprovalsScreen(),
      const MonitorScreen(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('BusCare Admin'),
        ),
        actions: [
          IconButton(
            tooltip: 'Thông báo',
            onPressed: _openNotifications,
            icon: Badge(
              isLabelVisible: _unreadCount > 0,
              label: Text(_unreadCount > 99 ? '99+' : '$_unreadCount'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          PopupMenuButton<_AdminAccountAction>(
            tooltip: 'Tài khoản và cài đặt',
            onSelected: (action) async {
              switch (action) {
                case _AdminAccountAction.theme:
                  await _openThemeSettings();
                case _AdminAccountAction.loginHistory:
                  await _openLoginHistory();
                case _AdminAccountAction.logout:
                  await _confirmLogout();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _AdminAccountAction.theme,
                child: _AdminAccountMenuItem(
                  icon: Icons.palette_outlined,
                  label: 'Giao diện',
                ),
              ),
              PopupMenuItem(
                value: _AdminAccountAction.loginHistory,
                child: _AdminAccountMenuItem(
                  icon: Icons.security_outlined,
                  label: 'Lịch sử đăng nhập',
                ),
              ),
              PopupMenuItem(
                value: _AdminAccountAction.logout,
                child: _AdminAccountMenuItem(
                  icon: Icons.logout,
                  label: 'Đăng xuất',
                ),
              ),
            ],
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Row(
          children: [
            if (useNavigationRail)
              NavigationRail(
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .surfaceContainerLow,
                selectedIndex: _index,
                onDestinationSelected: (index) =>
                    setState(() => _index = index),
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final destination in adminDestinations)
                    NavigationRailDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.selectedIcon),
                      label: Text(destination.label),
                    ),
                ],
                trailing: Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: IconButton(
                        tooltip: 'Chức năng',
                        onPressed: _openFunctions,
                        icon: const Icon(Icons.apps),
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: IndexedStack(index: _index, children: screens),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: useNavigationRail
          ? null
          : _QuickNavigationBar(
              destinations: _quickDestinations,
              selectedId: _current.id,
              onSelected: (id) {
                final index = adminDestinations.indexWhere(
                  (item) => item.id == id,
                );
                if (index >= 0) setState(() => _index = index);
              },
              onFunctions: _openFunctions,
            ),
    );
  }
}

class _QuickNavigationBar extends StatelessWidget {
  const _QuickNavigationBar({
    required this.destinations,
    required this.selectedId,
    required this.onSelected,
    required this.onFunctions,
  });

  final List<AdminDestination> destinations;
  final String selectedId;
  final ValueChanged<String> onSelected;
  final VoidCallback onFunctions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final functionsSelected = !destinations.any(
      (item) => item.id == selectedId,
    );
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      elevation: 3,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 74,
          child: Row(
            children: [
              for (final destination in destinations)
                Expanded(
                  child: _NavSlot(
                    destination: destination,
                    selected: destination.id == selectedId,
                    onTap: () => onSelected(destination.id),
                  ),
                ),
              Expanded(
                child: _FunctionsSlot(
                  selected: functionsSelected,
                  onTap: onFunctions,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavSlot extends StatelessWidget {
  const _NavSlot({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final AdminDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: Tooltip(
        message: destination.label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: _NavItemContent(
            icon: destination.icon,
            selectedIcon: destination.selectedIcon,
            label: destination.label,
            selected: selected,
          ),
        ),
      ),
    );
  }
}

class _FunctionsSlot extends StatelessWidget {
  const _FunctionsSlot({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Chức năng',
      child: Tooltip(
        message: 'Chức năng',
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: _NavItemContent(
            icon: Icons.apps,
            selectedIcon: Icons.apps,
            label: 'Chức năng',
            selected: selected,
          ),
        ),
      ),
    );
  }
}

class _NavItemContent extends StatelessWidget {
  const _NavItemContent({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            width: 52,
            height: 30,
            decoration: BoxDecoration(
              color: selected
                  ? theme.colorScheme.primary.withValues(alpha: 0.14)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(selected ? selectedIcon : icon, color: color, size: 22),
          ),
          const SizedBox(height: 3),
          SizedBox(
            width: double.infinity,
            height: 16,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                style: (theme.textTheme.labelSmall ?? const TextStyle())
                    .copyWith(
                      color: color,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                child: Text(label, maxLines: 1, softWrap: false),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FunctionsSheet extends StatefulWidget {
  const _FunctionsSheet({required this.currentId, required this.shortcuts});

  final String currentId;
  final List<String> shortcuts;

  @override
  State<_FunctionsSheet> createState() => _FunctionsSheetState();
}

class _FunctionsSheetState extends State<_FunctionsSheet> {
  late final List<String> _values = List.of(widget.shortcuts);
  bool _editing = false;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: _editing ? _editor(context) : _functions(context),
        ),
      ),
    );
  }

  Widget _functions(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Chức năng', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Tất cả chức năng quản trị. Bốn mục đang ghim vẫn có trên thanh nhanh.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (final destination in adminDestinations)
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            selected: destination.id == widget.currentId,
            leading: Icon(
              destination.id == widget.currentId
                  ? destination.selectedIcon
                  : destination.icon,
            ),
            title: Text(destination.label),
            trailing: destination.id == widget.currentId
                ? const Icon(Icons.check_circle_outline)
                : widget.shortcuts.contains(destination.id)
                ? const Icon(Icons.push_pin_outlined, size: 18)
                : null,
            onTap: () => Navigator.pop(context, destination.id),
          ),
        const Divider(height: 24),
        OutlinedButton.icon(
          onPressed: () => setState(() => _editing = true),
          icon: const Icon(Icons.tune),
          label: const Text('Tùy chỉnh thanh nhanh'),
        ),
      ],
    );
  }

  Widget _editor(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Tùy chỉnh thanh nhanh', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Chọn bốn chức năng cho thanh dưới. Chọn chức năng đã có ở vị trí khác sẽ hoán đổi hai vị trí.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        for (var slot = 0; slot < 4; slot++) ...[
          Padding(
            key: ValueKey('shortcut-slot-$slot'),
            padding: EdgeInsets.zero,
            child: DropdownButtonFormField<String>(
              key: ValueKey('$slot-${_values[slot]}'),
              initialValue: _values[slot],
              isExpanded: true,
              decoration: InputDecoration(labelText: 'Vị trí ${slot + 1}'),
              items: [
                for (final destination in adminDestinations)
                  DropdownMenuItem(
                    value: destination.id,
                    child: Text(destination.label),
                  ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  final otherSlot = _values.indexOf(value);
                  if (otherSlot >= 0 && otherSlot != slot) {
                    final current = _values[slot];
                    _values[slot] = value;
                    _values[otherSlot] = current;
                  } else {
                    _values[slot] = value;
                  }
                });
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('shortcut-defaults'),
            onPressed: () => setState(
              () => _values
                ..clear()
                ..addAll(defaultQuickDestinationIds),
            ),
            icon: const Icon(Icons.restore_rounded, size: 18),
            label: const Text('Mặc định'),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() => _editing = false),
                child: const Text('Hủy'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: () =>
                    Navigator.pop(context, List<String>.of(_values)),
                child: const Text('Lưu'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
