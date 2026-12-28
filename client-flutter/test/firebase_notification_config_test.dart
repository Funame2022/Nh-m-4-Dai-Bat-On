import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:school_bus_client/services/api_service.dart';
import 'package:school_bus_client/services/firebase_options.dart';
import 'package:school_bus_client/services/notification_service.dart';

void main() {
  test('cấu hình Firebase Android mặc định đủ để bật push nền', () {
    const options = DefaultFirebaseOptions.android;
    expect(options.projectId, 'user-accounts-5672e');
    expect(options.apiKey, isNotEmpty);
    expect(options.appId, isNotEmpty);
    expect(options.messagingSenderId, isNotEmpty);
    expect(NotificationService.instance.isConfigured, isTrue);
  });

  test('không khởi tạo Firebase iOS bằng App ID Android', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(NotificationService.instance.isConfigured, isFalse);
  });

  test('đăng ký thiết bị gửi đúng nền tảng tới backend', () {
    expect(notificationPlatformName(TargetPlatform.android), 'ANDROID');
    expect(notificationPlatformName(TargetPlatform.iOS), 'IOS');
    expect(
      () => notificationPlatformName(TargetPlatform.windows),
      throwsUnsupportedError,
    );
  });

  test('mở đúng thông báo từ ID trong payload FCM hoặc inbox', () {
    expect(notificationIdFromData({'id': 18}), 18);
    expect(notificationIdFromData({'nguonId': '27'}), 27);
    expect(notificationIdFromData({'nguonId': '-1'}), isNull);
  });
}
