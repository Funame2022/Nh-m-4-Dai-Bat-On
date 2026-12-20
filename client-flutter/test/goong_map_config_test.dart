import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_bus_client/services/goong_map_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('GoongMapConfig tạo style URL Goong với Maptiles key', () {
    expect(
      GoongMapConfig.styleUrlFor('maptiles-key-123'),
      'https://tiles.goong.io/assets/goong_map_web.json?api_key=maptiles-key-123',
    );
  });

  test(
    'GoongMapConfig đọc key Maptiles mặc định từ asset khi thiếu dart-define',
    () async {
      const key = String.fromEnvironment('GOONG_MAPTILES_KEY');
      if (key.trim().isNotEmpty) return;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', (message) async {
            final asset = utf8.decode(message!.buffer.asUint8List());
            if (asset == 'assets/goong_secret.local.json') {
              return null;
            }
            if (asset == 'assets/goong_map_config.json') {
              return ByteData.sublistView(
                utf8.encode('{"goong_maptiles_key":"repo-maptiles-key"}'),
              );
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMessageHandler('flutter/assets', null);
      });

      await GoongMapConfig.load();

      expect(GoongMapConfig.isConfigured, isTrue);
      expect(
        GoongMapConfig.styleUrl,
        'https://tiles.goong.io/assets/goong_map_web.json?api_key=repo-maptiles-key',
      );
    },
  );
}
