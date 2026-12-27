import 'package:flutter/foundation.dart';

/// Minimal ring-buffer logger for G0 diagnostics.
/// Privacy rule (V1.1): never log photo bytes, GPS coordinates, pair codes,
/// challenge nonces, MAC addresses, or raw continuous sensor history.
class PrivacySafeLogger {
  PrivacySafeLogger({this.maxEntries = 120});

  final int maxEntries;
  final List<String> _entries = <String>[];

  List<String> get entries => List<String>.unmodifiable(_entries);

  static final RegExp _sensitivePattern = RegExp(
    r'\b(nonce|secret|token|pair_code|gps|lat|lng|mac)\b',
    caseSensitive: false,
  );

  void info(String scope, String message) {
    final sanitized = _sanitize(message);
    final stamp = DateTime.now().toIso8601String().substring(11, 19);
    final line = '[$stamp][$scope] $sanitized';
    _entries.add(line);
    if (_entries.length > maxEntries) {
      _entries.removeAt(0);
    }
    if (kDebugMode) {
      debugPrint(line);
    }
  }

  void clear() => _entries.clear();

  String _sanitize(String raw) {
    if (_sensitivePattern.hasMatch(raw)) {
      return '[redacted-sensitive-field]';
    }
    return raw;
  }
}
