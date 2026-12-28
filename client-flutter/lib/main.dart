import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/staff/staff_screens.dart';
import 'services/api_service.dart';
import 'services/goong_map_config.dart';
import 'services/inbox_realtime_socket.dart';
import 'services/notification_service.dart';
import 'services/session_policy.dart';
import 'services/session_store.dart';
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
    ungDung: 'CLIENT',
    register: ApiService.registerNotificationDevice,
    unregister: ApiService.removeNotificationDevice,
    onOpen: _dispatchNotificationTap,
  );
  runApp(const BusCareParentApp());
}

class BusCareParentApp extends StatefulWidget {
  const BusCareParentApp({super.key});

  @override
  State<BusCareParentApp> createState() => _BusCareParentAppState();
}

class _BusCareParentAppState extends State<BusCareParentApp>
    with WidgetsBindingObserver {
  ThemeMode _themeMode = ThemeMode.system;
  bool _checkingSession = true;
  bool _loggedIn = false;
  bool _handlingSessionExpired = false;
  String? _vaiTro;
  Timer? _heartbeat;
  bool _isForeground = true;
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
    _heartbeat = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_loggedIn && _isForeground) {
        SessionStore().markActive();
      }
    });
    _initApp();
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _stopRealtime();
    WidgetsBinding.instance.removeObserver(this);
    ApiService.onSessionExpired = null;
    if (_notificationTapHandler == _handleNotificationTap) {
      _notificationTapHandler = null;
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isForeground = true;
      _checkIdle();
    } else {
      _isForeground = false;
      if (_loggedIn) {
        SessionStore().markActive();
      }
    }
  }

  Future<void> _handleSessionExpired() async {
    if (_handlingSessionExpired) return;
    _handlingSessionExpired = true;
    try {
      _stopRealtime();
      await NotificationService.instance.unregisterDevice();
      await ApiService.logout(keepRemembered: true);
      if (!mounted) return;
      setState(() {
        _loggedIn = false;
        _vaiTro = null;
      });
    } finally {
      _handlingSessionExpired = false;
    }
  }

  Future<void> _checkIdle() async {
    if (!_loggedIn || !SessionPolicy.isStaff(_vaiTro)) return;
    final lastActive = await SessionStore().lastActive();
    if (SessionPolicy.shouldExpireStaff(
      role: _vaiTro,
      lastActive: lastActive,
      now: DateTime.now().toUtc(),
    )) {
      _stopRealtime();
      await ApiService.logout(keepRemembered: true);
      if (!mounted) return;
      setState(() => _loggedIn = false);
    } else {
      await SessionStore().markActive();
    }
  }

  Future<void> _initApp() async {
    var savedTheme = ThemeMode.system;
    try {
      savedTheme = await ThemePreference.load();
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
    final hasToken = await ApiService.hasToken();
    bool sessionValid = false;
    if (hasToken) {
      final cached = await ApiService.getNguoiDungHienTai();
      final cachedRole = cached?['vaiTro']?.toString();
      final lastActive = await SessionStore().lastActive();
      if (SessionPolicy.shouldExpireStaff(
        role: cachedRole,
        lastActive: lastActive,
        now: DateTime.now().toUtc(),
      )) {
        await ApiService.logout(keepRemembered: true);
      } else {
        try {
          final profile = await ApiService.fetchProfile();
          sessionValid = profile != null;
          if (sessionValid) {
            _vaiTro = profile['vai_tro']?.toString();
            if (!['PHU_HUYNH', 'TAI_XE', 'BAO_MAU'].contains(_vaiTro)) {
              await ApiService.logout(keepRemembered: true);
              sessionValid = false;
            } else {
              await SessionStore().markActive();
            }
          }
        } on SessionExpiredException {
          await ApiService.logout(keepRemembered: true);
          sessionValid = false;
        } catch (_) {
          sessionValid = [
            'PHU_HUYNH',
            'TAI_XE',
            'BAO_MAU',
          ].contains(cachedRole);
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _themeMode = savedTheme;
      _loggedIn = sessionValid;
      _checkingSession = false;
    });
    if (sessionValid) {
      _startRealtime();
      _flushQueuedNotificationTap();
      await _setupPush();
    }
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

  Future<void> _setThemeMode(ThemeMode next) async {
    await ThemePreference.save(next);
    if (mounted) setState(() => _themeMode = next);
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
    if (_vaiTro == 'TAI_XE' || _vaiTro == 'BAO_MAU') {
      navigator.push(
        MaterialPageRoute(
          builder: (_) =>
              StaffInboxScreen(initialNotificationId: notificationId),
        ),
      );
    } else if (_vaiTro == 'PHU_HUYNH') {
      navigator.push(
        MaterialPageRoute(
          builder: (_) => NotificationsScreen(
            isActive: true,
            initialNotificationId: notificationId,
            onSessionExpired: _handleSessionExpired,
          ),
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

  Future<void> _logout() async {
    _stopRealtime();
    await NotificationService.instance.unregisterDevice();
    await ApiService.logout();
    if (!mounted) return;
    setState(() => _loggedIn = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'BusCare Phụ Huynh — Nhóm 09',
      theme: AppTheme.build(Brightness.light),
      darkTheme: AppTheme.build(Brightness.dark),
      themeMode: _themeMode,
      debugShowCheckedModeBanner: false,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        child: _checkingSession
            ? Scaffold(
                key: const ValueKey('splash'),
                body: Container(
                  decoration: const BoxDecoration(
                    gradient: AppTheme.emeraldGradient,
                  ),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.directions_bus_rounded,
                          size: 64,
                          color: Colors.white,
                        ),
                        SizedBox(height: 16),
                        CircularProgressIndicator(color: Colors.white),
                        SizedBox(height: 14),
                        Text(
                          'Đang kết nối BusCare...',
                          style: TextStyle(color: Colors.white, fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : _loggedIn
            ? _buildHome()
            : LoginScreen(
                key: const ValueKey('login'),
                onLoginSuccess: () async {
                  final vaiTro = await ApiService.getVaiTro();
                  if (!mounted) return;
                  setState(() {
                    _vaiTro = vaiTro;
                    _loggedIn = true;
                  });
                  _startRealtime();
                  _flushQueuedNotificationTap();
                  await _setupPush();
                },
              ),
      ),
    );
  }

  Widget _buildHome() {
    if (_vaiTro == 'TAI_XE') {
      return DriverHomeScreen(
        key: const ValueKey('driver'),
        themeMode: _themeMode,
        onThemeModeChanged: _setThemeMode,
        onLogout: () async {
          await _logout();
        },
      );
    }
    if (_vaiTro == 'BAO_MAU') {
      return CaregiverHomeScreen(
        key: const ValueKey('caregiver'),
        themeMode: _themeMode,
        onThemeModeChanged: _setThemeMode,
        onLogout: () async {
          await _logout();
        },
      );
    }
    return HomeScreen(
      key: const ValueKey('home'),
      themeMode: _themeMode,
      onThemeModeChanged: _setThemeMode,
      onLogout: () => setState(() => _loggedIn = false),
    );
  }
}
