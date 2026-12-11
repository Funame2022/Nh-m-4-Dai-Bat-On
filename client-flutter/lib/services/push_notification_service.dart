import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'api_service.dart';

class PushNotificationService {
  PushNotificationService._(this._messaging);

  final FirebaseMessaging _messaging;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  String? _token;

  static Future<PushNotificationService?> start({
    required VoidCallback onMessageOpened,
    required ValueChanged<RemoteMessage> onForeground,
  }) async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      final service = PushNotificationService._(messaging);
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return service;
      }
      service._token = await messaging.getToken();
      await service._register(service._token);
      service._tokenSub = messaging.onTokenRefresh.listen(service._register);
      service._openedSub = FirebaseMessaging.onMessageOpenedApp.listen((_) {
        onMessageOpened();
      });
      service._foregroundSub = FirebaseMessaging.onMessage.listen(onForeground);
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
      await ApiService.registerNotificationDevice(
        token,
        defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID',
      );
    } catch (_) {}
  }

  Future<void> unregister() async {
    final token = _token;
    if (token == null) return;
    try {
      await ApiService.removeNotificationDevice(token);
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
