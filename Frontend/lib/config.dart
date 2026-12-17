import 'package:flutter/foundation.dart';

class AppConfig {
  /// شغّل بـ:  flutter run --dart-define=API_URL=http://192.168.1.10:3000
  static const String _env = String.fromEnvironment('API_URL');

  static String get baseUrl {
    if (_env.isNotEmpty) return _env;

    // على الويب:
    if (kIsWeb) {
      // إذا كان التطبيق يعمل عبر سيرفر تطوير Flutter (بورت مختلف عن بورت السيرفر 3000)
      // يتم توجيه الطلبات تلقائياً إلى سيرفر Express على البورت 3000
      final isLocalDev = Uri.base.scheme == 'http' &&
          (Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1') &&
          Uri.base.port != 3000 &&
          Uri.base.port != 80 &&
          Uri.base.port != 0;
      if (isLocalDev) {
        return 'http://${Uri.base.host}:3000';
      }
      return Uri.base.origin;
    }

    // على محاكي أندرويد
    if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:3000';

    // على ويندوز / سطح المكتب
    return 'http://localhost:3000';
  }

  static const double taxRate = 0.10;
  static const String cafeName = 'ASCS Cafe';
  static const String mainAdmin = 'abosamir';

  static String mediaUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://') || trimmed.startsWith('data:')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '$baseUrl$trimmed';
    }
    return '$baseUrl/$trimmed';
  }
}

class ReceiptSettings {
  static const String lockedCopyright = 'Powered by ASCS Cafe POS © 2026';
}
