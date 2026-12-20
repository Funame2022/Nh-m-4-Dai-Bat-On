import 'dart:convert';

import 'package:flutter/services.dart';

class GoongMapConfig {
  static const String _maptilesKeyTuBuild = String.fromEnvironment(
    'GOONG_MAPTILES_KEY',
  );
  static const String _duongDanKeyCucBo = 'assets/goong_secret.local.json';
  static const String _duongDanKeyMacDinh = 'assets/goong_map_config.json';
  static String _maptilesKeyCucBo = '';

  /// Ưu tiên key riêng trên máy, rồi dùng key Maptiles mặc định của dự án.
  static Future<void> load() async {
    if (_maptilesKeyTuBuild.trim().isNotEmpty) return;
    for (final asset in [_duongDanKeyCucBo, _duongDanKeyMacDinh]) {
      try {
        final raw = await rootBundle.loadString(asset);
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['goong_maptiles_key'] is String) {
          final key = (decoded['goong_maptiles_key'] as String).trim();
          if (key.isNotEmpty) {
            _maptilesKeyCucBo = key;
            return;
          }
        }
      } catch (_) {
        continue;
      }
    }
    _maptilesKeyCucBo = '';
  }

  static String get _maptilesKey {
    final tuBuild = _maptilesKeyTuBuild.trim();
    return tuBuild.isNotEmpty ? tuBuild : _maptilesKeyCucBo.trim();
  }

  static bool get isConfigured => _maptilesKey.isNotEmpty;

  static String get styleUrl => styleUrlFor(_maptilesKey);

  static String styleUrlFor(String key) {
    final apiKey = Uri.encodeQueryComponent(key.trim());
    return 'https://tiles.goong.io/assets/goong_map_web.json?api_key=$apiKey';
  }
}
