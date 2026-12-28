import 'package:buscare_admin/services/firebase_options.dart';
import 'package:buscare_admin/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cấu hình Firebase Android mặc định đủ để bật push nền', () {
    const options = DefaultFirebaseOptions.android;
    expect(options.projectId, 'user-accounts-5672e');
    expect(options.apiKey, isNotEmpty);
    expect(options.appId, isNotEmpty);
    expect(options.messagingSenderId, isNotEmpty);
    expect(NotificationService.instance.isConfigured, isTrue);
  });

  test('mở đúng thông báo từ ID trong payload FCM hoặc inbox', () {
    expect(notificationIdFromData({'id': 18}), 18);
    expect(notificationIdFromData({'nguonId': '27'}), 27);
    expect(notificationIdFromData({'nguonId': '-1'}), isNull);
  });
}
