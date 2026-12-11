import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'thong_bao_service.dart';

class PushNotificationService {
  PushNotificationService._({
    required FirebaseMessaging messaging,
    required ThongBaoService thongBaoService,
    required VoidCallback onMessageOpened,
    required ValueChanged<RemoteMessage> onForeground,
  }) : _messaging = messaging,
       _thongBaoService = thongBaoService,
       _onMessageOpened = onMessageOpened,
       _onForeground = onForeground;

  final FirebaseMessaging _messaging;
  final ThongBaoService _thongBaoService;
  final VoidCallback _onMessageOpened;
  final ValueChanged<RemoteMessage> _onForeground;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  String? _token;

  static Future<PushNotificationService?> start({
    required ThongBaoService thongBaoService,
    required VoidCallback onMessageOpened,
    required ValueChanged<RemoteMessage> onForeground,
  }) async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      final service = PushNotificationService._(
        messaging: messaging,
        thongBaoService: thongBaoService,
        onMessageOpened: onMessageOpened,
        onForeground: onForeground,
      );
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return service;
      }
      service._token = await messaging.getToken();
      await service._register(service._token);
      service._tokenSub = messaging.onTokenRefresh.listen(service._register);
      service._openedSub = FirebaseMessaging.onMessageOpenedApp.listen((_) {
        service._onMessageOpened();
      });
      service._foregroundSub = FirebaseMessaging.onMessage.listen(
        service._onForeground,
      );
      if (await messaging.getInitialMessage() != null) onMessageOpened();
      return service;
    } catch (_) {
      return null;
    }
  }

  Future<void> _register(String? token) async {
    if (token == null || token.isEmpty) return;
    _token = token;
    try {
      await _thongBaoService.dangKyThietBi(
        fcmToken: token,
        nenTang: defaultTargetPlatform == TargetPlatform.iOS
            ? 'IOS'
            : 'ANDROID',
      );
    } catch (_) {}
  }

  Future<void> unregister() async {
    final token = _token;
    if (token == null) return;
    try {
      await _thongBaoService.goThietBi(token);
      await _messaging.deleteToken();
      _token = null;
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _tokenSub?.cancel();
    await _openedSub?.cancel();
    await _foregroundSub?.cancel();
  }
}
