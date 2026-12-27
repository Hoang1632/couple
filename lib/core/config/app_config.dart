/// Global G0 PoC constants and safety boundaries aligned with Architecture V1.1.
class AppConfig {
  const AppConfig._();

  static const String appDisplayName = 'Album cặp đôi';
  static const String designVersion = 'V1.1 · G0 Android PoC';

  /// Hard cap per Book Mode session (not an album storage quota).
  static const int maxBookSessionPhotos = 30;

  /// Dedicated 128-bit BLE Service UUID broadcast during foreground discovery.
  /// Contains NO user ID, NO secret, and NO personal metadata.
  static const String bleServiceUuid = '7c3a1d20-8b9f-4e6a-9d12-4a8e310c0001';

  /// Dedicated 128-bit GATT characteristic UUID for framed challenge/sync packets.
  static const String bleCharacteristicUuid =
      '7c3a1d20-8b9f-4e6a-9d12-4a8e310c0002';

  /// Default consent validity window before re-confirmation is required.
  static const Duration consentTtl = Duration(minutes: 5);

  /// Soft RSSI proximity heuristic (dBm). Estimate only — never a touch/NFC guarantee.
  static const int defaultProximityRssiThresholdDbm = -75;

  /// Prefetch window radius around current spread (keeps RAM bounded).
  static const int prefetchBackwardPhotos = 2;
  static const int prefetchForwardPhotos = 4;
}
