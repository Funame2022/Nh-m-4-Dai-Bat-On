import 'package:flutter/material.dart';

import 'screens/admin_shell.dart';
import 'screens/login_screen.dart';
import 'services/api_service.dart';
import 'services/user_preferences.dart';
import 'theme/app_theme.dart';

void main() => runApp(const BusCareAdminApp());

class BusCareAdminApp extends StatefulWidget {
  const BusCareAdminApp({super.key});

  @override
  State<BusCareAdminApp> createState() => _BusCareAdminAppState();
}

class _BusCareAdminAppState extends State<BusCareAdminApp> {
  ThemeMode _themeMode = ThemeMode.light;
  bool _checking = true;
  bool _loggedIn = false;
  bool _loadingPreferences = false;
  UserPreferences? _preferences;

  @override
  void initState() {
    super.initState();
    ApiService.onSessionExpired = _handleSessionExpired;
    _restore();
  }

  void _handleSessionExpired() {
    if (!mounted || !_loggedIn) return;
    setState(() {
      _loggedIn = false;
      _preferences = null;
      _themeMode = ThemeMode.light;
    });
  }

  @override
  void dispose() {
    ApiService.onSessionExpired = null;
    super.dispose();
  }

  Future<void> _restore() async {
    var loggedIn = false;
    try {
      if (await ApiService.hasToken()) {
        await ApiService.restoreSession();
        loggedIn = true;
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
    await _finishAuthentication(loggedIn);
  }

  Future<void> _finishAuthentication(bool loggedIn) async {
    UserPreferences? preferences;
    var themeMode = ThemeMode.light;
    if (loggedIn) {
      try {
        final user = await ApiService.currentUser();
        final id = user?['id']?.toString();
        if (id != null && id.isNotEmpty) {
          preferences = UserPreferences(id);
          final saved = await preferences.getInt('themeMode');
          if (saved == ThemeMode.light.index || saved == ThemeMode.dark.index) {
            themeMode = saved == ThemeMode.dark.index
                ? ThemeMode.dark
                : ThemeMode.light;
          }
        }
      } catch (_) {
        // Mất dữ liệu hồ sơ cục bộ thì vẫn cho vào bằng phiên hiện có.
      }
    }
    if (!mounted) return;
    setState(() {
      _loggedIn = loggedIn;
      _preferences = preferences;
      _themeMode = themeMode;
      _checking = false;
    });
  }

  Future<void> _handleLoginSuccess() async {
    if (!mounted) return;
    setState(() {
      _loggedIn = true;
      _preferences = null;
      _loadingPreferences = true;
    });
    try {
      final user = await ApiService.currentUser();
      final id = user?['id']?.toString();
      if (id == null || id.isEmpty) return;
      final preferences = UserPreferences(id);
      final saved = await preferences.getInt('themeMode');
      final themeMode = saved == ThemeMode.dark.index
          ? ThemeMode.dark
          : ThemeMode.light;
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
        _themeMode = themeMode;
      });
    } catch (_) {
      // Không có cấu hình đã lưu thì giữ giao diện mặc định.
    } finally {
      if (mounted) setState(() => _loadingPreferences = false);
    }
  }

  void _toggleTheme() {
    final next = _themeMode == ThemeMode.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    setState(() => _themeMode = next);
    _preferences?.setInt('themeMode', next.index);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BusCare Admin',
      theme: AppTheme.build(Brightness.light),
      darkTheme: AppTheme.build(Brightness.dark),
      themeMode: _themeMode,
      debugShowCheckedModeBanner: false,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: _checking || _loadingPreferences
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : _loggedIn
            ? AdminShell(
                key: const ValueKey('admin'),
                isDark: _themeMode == ThemeMode.dark,
                preferences: _preferences,
                onToggleTheme: _toggleTheme,
                onLogout: () async {
                  await ApiService.logout();
                  if (!mounted) return;
                  setState(() {
                    _loggedIn = false;
                    _preferences = null;
                    _themeMode = ThemeMode.light;
                  });
                },
              )
            : LoginScreen(
                key: const ValueKey('login'),
                onLoginSuccess: _handleLoginSuccess,
              ),
      ),
    );
  }
}
