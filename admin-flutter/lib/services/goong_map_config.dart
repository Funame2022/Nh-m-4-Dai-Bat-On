import 'dart:convert';

import 'package:flutter/services.dart';

class GoongMapConfig {
  static const String _maptilesKeyTuBuild = String.fromEnvironment(
    'GOONG_MAPTILES_KEY',
  );
  static const String _duongDanKeyCucBo = 'assets/goong_secret.local.json';
  static String _maptilesKeyCucBo = '';

  /// Nạp key đã lưu cục bộ (file không commit) để build thường vẫn có bản đồ.
  static Future<void> load() async {
    if (_maptilesKeyTuBuild.trim().isNotEmpty) return;
    try {
      final raw = await rootBundle.loadString(_duongDanKeyCucBo);
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['goong_maptiles_key'] is String) {
        _maptilesKeyCucBo = (decoded['goong_maptiles_key'] as String).trim();
      }
    } catch (_) {
      _maptilesKeyCucBo = '';
    }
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
