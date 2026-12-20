import 'package:flutter_test/flutter_test.dart';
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
}
