import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'screens/admin_notifications_screen.dart';
import 'screens/admin_shell.dart';
import 'screens/login_screen.dart';
import 'screens/staff/staff_screens.dart';
import 'services/api_service.dart';
import 'services/goong_map_config.dart';
import 'services/inbox_realtime_socket.dart';
import 'services/notification_service.dart';
import 'services/staff_session.dart';
import 'services/theme_mode_store.dart';
import 'services/user_preferences.dart';
import 'theme/app_theme.dart';

final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
void Function(Map<String, dynamic> data)? _notificationTapHandler;
Map<String, dynamic>? _pendingNotificationBeforeApp;

void _dispatchNotificationTap(Map<String, dynamic> data) {
  final handler = _notificationTapHandler;
  if (handler == null) {
    _pendingNotificationBeforeApp = Map<String, dynamic>.from(data);
    return;
  }
  handler(data);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await GoongMapConfig.load();
  await NotificationService.instance.init(
    ungDung: 'ADMIN',
    register: ApiService.registerNotificationDevice,
    unregister: ApiService.removeNotificationDevice,
    onOpen: _dispatchNotificationTap,
    channelName: 'Thông báo BusCare Admin',
    channelDescription: 'Đơn nghỉ, báo nghỉ và cập nhật quản lý',
    color: const Color(0xFF2563EB),
  );
  runApp(const BusCareAdminApp());
}

class BusCareAdminApp extends StatefulWidget {
  const BusCareAdminApp({super.key});

  @override
  State<BusCareAdminApp> createState() => _BusCareAdminAppState();
}

class _BusCareAdminAppState extends State<BusCareAdminApp>
    with WidgetsBindingObserver {
  ThemeMode _themeMode = ThemeMode.light;
  bool _checking = true;
  bool _loggedIn = false;
  bool _loadingPreferences = false;
  bool _handlingSessionExpired = false;
  String? _role;
  bool _isForeground = true;
  Timer? _staffSessionHeartbeat;
  UserPreferences? _preferences;
  InboxRealtimeSocket? _inboxSocket;
  Map<String, dynamic>? _queuedNotificationData;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ApiService.onSessionExpired = _handleSessionExpired;
    _notificationTapHandler = _handleNotificationTap;
    final pending = _pendingNotificationBeforeApp;
    _pendingNotificationBeforeApp = null;
    if (pending != null) _handleNotificationTap(pending);
    _staffSessionHeartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isForeground && _loggedIn && _isStaff(_role)) {
        unawaited(StaffSession.markActive());
      }
    });
    _restore();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkStaffSession());
    } else if (_loggedIn && _isStaff(_role)) {
      unawaited(StaffSession.markActive());
    }
  }

  bool _isStaff(String? role) => role == 'TAI_XE' || role == 'BAO_MAU';

  Future<void> _checkStaffSession() async {
    if (!_loggedIn || !_isStaff(_role)) return;
    final expired = StaffSession.shouldExpire(
      lastActive: await StaffSession.lastActive(),
      now: DateTime.now().toUtc(),
    );
    if (expired) {
      await _logout();
      return;
    }
    await StaffSession.markActive();
  }

  Future<void> _handleSessionExpired() async {
    if (_handlingSessionExpired) return;
    _handlingSessionExpired = true;
    try {
      if (await ApiService.hasToken()) {
        await NotificationService.instance.unregisterDevice();
      }
      _stopRealtime();
      await StaffSession.clear();
      if (!mounted || !_loggedIn) return;
      setState(() {
        _loggedIn = false;
        _role = null;
        _preferences = null;
      });
    } finally {
      _handlingSessionExpired = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _staffSessionHeartbeat?.cancel();
    _stopRealtime();
    ApiService.onSessionExpired = null;
    if (_notificationTapHandler == _handleNotificationTap) {
      _notificationTapHandler = null;
    }
    super.dispose();
  }

  Future<void> _setupPush() async {
    if (!_loggedIn) return;
    if (!await NotificationService.instance.areNotificationsEnabled()) {
      final granted = await NotificationService.instance.requestPermission();
      if (!granted) return;
    }
    if (!NotificationService.instance.isConfigured) return;
    await NotificationService.instance.syncDevice();
  }

  void _startRealtime() {
    if (_inboxSocket != null) return;
    final socket = InboxRealtimeSocket(
      onChanged: NotificationService.instance.notifyInboxChanged,
    );
    _inboxSocket = socket;
    socket.start();
  }

  void _stopRealtime() {
    final socket = _inboxSocket;
    _inboxSocket = null;
    if (socket != null) {
      unawaited(socket.dispose());
    }
  }

  void _handleNotificationTap(Map<String, dynamic> data) {
    if (!_loggedIn) {
      _queuedNotificationData = Map<String, dynamic>.from(data);
      return;
    }
    final navigator = _navigatorKey.currentState;
    if (navigator == null) {
      _queuedNotificationData = Map<String, dynamic>.from(data);
      return;
    }
    final notificationId = notificationIdFromData(data);
    if (_role == 'TAI_XE' || _role == 'BAO_MAU') {
      navigator.push(
        MaterialPageRoute(
          builder: (_) =>
              StaffInboxScreen(initialNotificationId: notificationId),
        ),
      );
    } else if (_role == 'QUAN_LY') {
      navigator.push(
        MaterialPageRoute(
          builder: (_) =>
              AdminNotificationsScreen(initialNotificationId: notificationId),
        ),
      );
    }
  }

  void _flushQueuedNotificationTap() {
    final data = _queuedNotificationData;
    if (!_loggedIn || data == null) return;
    _queuedNotificationData = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _handleNotificationTap(data);
    });
  }

  Future<void> _restore() async {
    var loggedIn = false;
    ThemeMode? savedThemeMode;
    try {
      savedThemeMode = await ThemeModeStore.readSaved();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'BusCare theme settings',
          context: ErrorDescription('while restoring the theme preference'),
        ),
      );
    }
    try {
      if (await ApiService.hasToken()) {
        final cachedUser = await ApiService.currentUser();
        final cachedRole = cachedUser?['vaiTro']?.toString();
        final idleExpired =
            _isStaff(cachedRole) &&
            StaffSession.shouldExpire(
              lastActive: await StaffSession.lastActive(),
              now: DateTime.now().toUtc(),
            );
        if (idleExpired) {
          await ApiService.logout();
          await StaffSession.clear();
        } else {
          await ApiService.restoreSession();
          loggedIn = true;
        }
      }
    } on ApiException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await ApiService.logout();
      } else {
        loggedIn = await ApiService.hasToken();
      }
    } catch (_) {
      loggedIn = await ApiService.hasToken();
    }
    if (!mounted) return;
    await _finishAuthentication(loggedIn, savedThemeMode);
  }

  Future<void> _finishAuthentication(
    bool loggedIn,
    ThemeMode? savedThemeMode,
  ) async {
    UserPreferences? preferences;
    var themeMode = savedThemeMode ?? ThemeMode.system;
    var authenticated = loggedIn;
    String? role;
    if (authenticated) {
      try {
        final user = await ApiService.currentUser();
        role = user?['vaiTro']?.toString();
        if (!const ['QUAN_LY', 'TAI_XE', 'BAO_MAU'].contains(role)) {
          await ApiService.logout();
          authenticated = false;
          role = null;
        }
        final id = user?['id']?.toString();
        if (role == 'QUAN_LY' && id != null && id.isNotEmpty) {
          preferences = UserPreferences(id);
          if (savedThemeMode == null) {
            final legacyMode = await _readLegacyThemeMode(preferences);
            if (legacyMode != null) {
              themeMode = legacyMode;
              await _saveMigratedThemeMode(legacyMode);
            }
          }
        }
      } catch (_) {
        // Mất dữ liệu hồ sơ cục bộ thì vẫn cho vào bằng phiên hiện có.
      }
    }
    if (!mounted) return;
    setState(() {
      _loggedIn = authenticated;
      _role = role;
      _preferences = preferences;
      _themeMode = themeMode;
      _checking = false;
    });
    if (authenticated) {
      if (_isStaff(role)) await StaffSession.markActive();
      _startRealtime();
      _flushQueuedNotificationTap();
      await _setupPush();
    }
  }

  Future<void> _handleLoginSuccess() async {
    if (!mounted) return;
    setState(() {
      _loadingPreferences = true;
    });
    try {
      final user = await ApiService.currentUser();
      final role = user?['vaiTro']?.toString();
      if (!const ['QUAN_LY', 'TAI_XE', 'BAO_MAU'].contains(role)) {
        await ApiService.logout();
        if (mounted) {
          setState(() {
            _loggedIn = false;
            _role = null;
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _loggedIn = true;
          _role = role;
          _preferences = null;
        });
      }
      if (_isStaff(role)) await StaffSession.markActive();
      final id = user?['id']?.toString();
      if (role != 'QUAN_LY' || id == null || id.isEmpty) return;
      final preferences = UserPreferences(id);
      final savedThemeMode = await ThemeModeStore.readSaved();
      if (savedThemeMode != null) {
        if (mounted) setState(() => _themeMode = savedThemeMode);
      } else {
        final legacyMode = await _readLegacyThemeMode(preferences);
        if (legacyMode != null) {
          await _saveMigratedThemeMode(legacyMode);
          if (mounted) setState(() => _themeMode = legacyMode);
        }
      }
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
      });
    } catch (_) {
      // Không có cấu hình đã lưu thì giữ giao diện mặc định.
    } finally {
      if (mounted) setState(() => _loadingPreferences = false);
      if (_loggedIn) {
        _startRealtime();
        _flushQueuedNotificationTap();
        await _setupPush();
      }
    }
  }

  Future<void> _logout() async {
    _stopRealtime();
    await NotificationService.instance.unregisterDevice();
    await ApiService.logout();
    await StaffSession.clear();
    if (!mounted) return;
    setState(() {
      _loggedIn = false;
      _role = null;
      _preferences = null;
    });
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    await ThemeModeStore.write(mode);
    if (mounted) setState(() => _themeMode = mode);
  }

  Future<ThemeMode?> _readLegacyThemeMode(UserPreferences preferences) async {
    final saved = await preferences.getInt('themeMode');
    if (saved == ThemeMode.light.index) return ThemeMode.light;
    if (saved == ThemeMode.dark.index) return ThemeMode.dark;
    return null;
  }

  Future<void> _saveMigratedThemeMode(ThemeMode mode) async {
    try {
      await ThemeModeStore.write(mode);
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'BusCare theme settings',
          context: ErrorDescription('while migrating the saved theme'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'BusCare Admin',
      theme: AppTheme.build(Brightness.light),
      darkTheme: AppTheme.build(Brightness.dark),
      themeMode: _themeMode,
      debugShowCheckedModeBanner: false,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: _checking || _loadingPreferences
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : _loggedIn && _role == 'QUAN_LY'
            ? AdminShell(
                key: const ValueKey('admin'),
                themeMode: _themeMode,
                onThemeModeChanged: _setThemeMode,
                preferences: _preferences,
                onLogout: _logout,
              )
            : _loggedIn && _role == 'TAI_XE'
            ? DriverHomeScreen(
                key: const ValueKey('driver'),
                themeMode: _themeMode,
                onThemeModeChanged: _setThemeMode,
                onLogout: () => unawaited(_logout()),
              )
            : _loggedIn && _role == 'BAO_MAU'
            ? CaregiverHomeScreen(
                key: const ValueKey('caregiver'),
                themeMode: _themeMode,
                onThemeModeChanged: _setThemeMode,
                onLogout: () => unawaited(_logout()),
              )
            : LoginScreen(
                key: const ValueKey('login'),
                onLoginSuccess: _handleLoginSuccess,
              ),
      ),
    );
  }
}
