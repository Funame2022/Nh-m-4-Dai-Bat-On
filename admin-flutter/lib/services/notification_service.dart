import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'firebase_options.dart';
import 'notification_device_unregistration.dart';

const String buscareAlertChannelId = 'buscare_alerts_v1';
const String buscareAlertSound = 'buscare_alert';

int? notificationIdFromData(Map<String, dynamic> data) {
  for (final key in ['id', 'nguonId']) {
    final id = int.tryParse(data[key]?.toString() ?? '');
    if (id != null && id > 0) return id;
  }
  return null;
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const String _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const String _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String _senderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );
  static const String _projectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
  );

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  final StreamController<Map<String, dynamic>> _inboxChanges =
      StreamController<Map<String, dynamic>>.broadcast();
  FirebaseMessaging? _messaging;
  StreamSubscription<RemoteMessage>? _onMessage;
  StreamSubscription<RemoteMessage>? _onOpened;
  StreamSubscription<String>? _onRegistered;
  Future<void> Function(String fid)? _register;
  Future<void> Function(String fid)? _unregister;
  final NotificationDeviceUnregistration _deviceUnregistration =
      NotificationDeviceUnregistration();
  void Function(Map<String, dynamic> data)? _onOpen;
  String _ungDung = 'ADMIN';
  String _channelName = 'Thông báo BusCare';
  String _channelDescription = 'Thông báo chuyến xe và cập nhật từ BusCare';
  Color _color = const Color(0xFF12A76A);
  Completer<String>? _fidCompleter;
  bool _initialized = false;
  bool _localInitialized = false;
  final Set<int> _shownInboxNotificationIds = {};

  Stream<Map<String, dynamic>> get inboxChanges => _inboxChanges.stream;

  /// Báo cho các màn hình đang mở rằng hộp thư vừa có thay đổi (từ WebSocket
  /// hoặc FCM) để tải lại ngay lập tức.
  void notifyInboxChanged() {
    if (!_inboxChanges.isClosed) _inboxChanges.add(const {});
  }

  bool get _hasEnvOptions =>
      _apiKey.isNotEmpty &&
      _appId.isNotEmpty &&
      _senderId.isNotEmpty &&
      _projectId.isNotEmpty;

  FirebaseOptions get _options => _hasEnvOptions
      ? FirebaseOptions(
          apiKey: _apiKey,
          appId: _appId,
          messagingSenderId: _senderId,
          projectId: _projectId,
        )
      : DefaultFirebaseOptions.android;

  bool get isConfigured =>
      _options.apiKey.isNotEmpty &&
      _options.appId.isNotEmpty &&
      _options.messagingSenderId.isNotEmpty &&
      _options.projectId.isNotEmpty;

  Future<void> init({
    required String ungDung,
    required Future<void> Function(String fid) register,
    required Future<void> Function(String fid) unregister,
    required void Function(Map<String, dynamic> data) onOpen,
    String channelName = 'Thông báo BusCare',
    String channelDescription = 'Thông báo chuyến xe và cập nhật từ BusCare',
    Color color = const Color(0xFF12A76A),
  }) async {
    if (_initialized) return;
    _initialized = true;
    _ungDung = ungDung;
    _register = register;
    _unregister = unregister;
    _onOpen = onOpen;
    _channelName = channelName;
    _channelDescription = channelDescription;
    _color = color;

    try {
      await _local.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        onDidReceiveNotificationResponse: (response) {
          _openLocalPayload(response.payload);
        },
      );
      _localInitialized = true;
      try {
        final launchDetails = await _local.getNotificationAppLaunchDetails();
        if (launchDetails?.didNotificationLaunchApp == true) {
          _openLocalPayload(launchDetails?.notificationResponse?.payload);
        }
      } catch (error) {
        debugPrint('Không đọc được thông báo mở ứng dụng: $error');
      }
      final android = _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(
        AndroidNotificationChannel(
          buscareAlertChannelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.max,
          playSound: true,
          sound: const RawResourceAndroidNotificationSound(buscareAlertSound),
          enableVibration: true,
        ),
      );
    } catch (error) {
      debugPrint('Không khởi tạo được thông báo cục bộ: $error');
    }

    if (!isConfigured) {
      debugPrint('Firebase chưa được cấu hình; push sẽ tắt.');
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: _options);
      }
      final messaging = FirebaseMessaging.instance;
      _messaging = messaging;
      _onMessage = FirebaseMessaging.onMessage.listen(_showForeground);
      _onOpened = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _onOpen?.call(Map<String, dynamic>.from(message.data));
      });
      _onRegistered = messaging.onRegistered.listen(_dangKyFid);
      await messaging.register();
      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        _onOpen?.call(Map<String, dynamic>.from(initial.data));
      }
    } catch (error) {
      debugPrint('Không khởi tạo được Firebase Messaging: $error');
    }
  }

  void _openLocalPayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        _onOpen?.call(Map<String, dynamic>.from(decoded));
      }
    } catch (error) {
      debugPrint('Payload thông báo cục bộ không hợp lệ: $error');
    }
  }

  Future<bool> areNotificationsEnabled() async {
    try {
      final android = _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    try {
      if (_messaging != null) {
        final settings = await _messaging!.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        return settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
      }
      final android = _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (error) {
      debugPrint('Không xin được quyền thông báo: $error');
      return false;
    }
  }

  Future<void> openSettings() async {
    try {
      final android = _local
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.openAppNotificationSettings();
    } catch (error) {
      debugPrint('Không mở được cài đặt thông báo: $error');
    }
  }

  Future<void> syncDevice() async {
    if (_messaging == null) return;
    if (!await areNotificationsEnabled()) return;
    try {
      var fid = _deviceUnregistration.fid;
      if (fid == null || fid.isEmpty) {
        _fidCompleter = Completer<String>();
        await _messaging!.register();
        fid = await _fidCompleter!.future.timeout(
          const Duration(seconds: 10),
          onTimeout: () => '',
        );
      }
      if (fid.isNotEmpty) {
        _deviceUnregistration.updateFid(fid);
        await _register?.call(fid);
      }
    } catch (error) {
      debugPrint('Không lấy được FID: $error');
    }
  }

  Future<void> _dangKyFid(String fid) async {
    if (fid.isEmpty) return;
    _deviceUnregistration.updateFid(fid);
    if (_fidCompleter != null && !_fidCompleter!.isCompleted) {
      _fidCompleter!.complete(fid);
    }
    try {
      await _register?.call(fid);
    } catch (error) {
      debugPrint('Không đồng bộ được FID: $error');
    }
  }

  Future<void> unregisterDevice() async {
    await _deviceUnregistration.unregister(
      send: (fid) async => _unregister?.call(fid),
      onError: (error) => debugPrint('Không hủy đăng ký thiết bị: $error'),
    );
  }

  String get ungDung => _ungDung;

  Future<void> dispose() async {
    await _onMessage?.cancel();
    await _onOpened?.cancel();
    await _onRegistered?.cancel();
    _onMessage = null;
    _onOpened = null;
    _onRegistered = null;
  }

  Future<void> _showForeground(RemoteMessage message) async {
    final notification = message.notification;
    final title =
        notification?.title ?? message.data['title']?.toString() ?? 'BusCare';
    final body = notification?.body ?? message.data['body']?.toString() ?? '';
    final sourceId = int.tryParse(message.data['nguonId']?.toString() ?? '');
    final notificationId =
        sourceId ??
        ((message.messageId?.hashCode ??
                DateTime.now().millisecondsSinceEpoch) &
            0x7fffffff);
    await showInboxNotification(
      id: notificationId,
      title: title,
      body: body,
      data: Map<String, dynamic>.from(message.data),
    );
    notifyInboxChanged();
  }

  Future<void> showInboxNotification({
    required int id,
    required String title,
    required String body,
    Map<String, dynamic> data = const {},
  }) async {
    if (!_localInitialized || (title.isEmpty && body.isEmpty)) return;
    final notificationId = id.abs() & 0x7fffffff;
    if (!_shownInboxNotificationIds.add(notificationId)) return;
    if (_shownInboxNotificationIds.length > 512) {
      _shownInboxNotificationIds.remove(_shownInboxNotificationIds.first);
    }
    try {
      await _local.show(
        id: notificationId,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            buscareAlertChannelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.max,
            priority: Priority.high,
            playSound: true,
            sound: const RawResourceAndroidNotificationSound(buscareAlertSound),
            color: _color,
            ticker: title,
            styleInformation: BigTextStyleInformation(body),
          ),
        ),
        payload: jsonEncode(data),
      );
    } catch (error) {
      _shownInboxNotificationIds.remove(notificationId);
      debugPrint('Không hiển thị được băng rôn thông báo: $error');
    }
  }
}
