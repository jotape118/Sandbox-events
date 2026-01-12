import 'package:flutter/foundation.dart';

class AppConfig {
  /// Se puede sobreescribir con:
  /// flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
  static const String _definedBaseUrl =
      String.fromEnvironment('API_BASE_URL', defaultValue: '');

  static String get apiBaseUrl {
    if (_definedBaseUrl.trim().isNotEmpty) return _definedBaseUrl.trim();

    // Defaults “inteligentes”
    if (kIsWeb) return 'http://localhost:8080';
    // Android emulator -> host machine
    return 'http://10.0.2.2:8080';
  }
}
