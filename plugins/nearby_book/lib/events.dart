import 'dart:typed_data';

import 'package:meta/meta.dart';

/// Role chosen by a device in a foreground BLE Book Mode session.
enum NearbyBookRole {
  central,
  peripheral,
}

/// Hardware & permission snapshot returned by Android native layer.
@immutable
class BleCapabilityStatus {
  const BleCapabilityStatus({
    required this.bluetoothSupported,
    required this.bluetoothEnabled,
    required this.bleSupported,
    required this.canScan,
    required this.canAdvertise,
    required this.androidSdkInt,
    required this.permissionGranted,
    required this.missingPermissions,
  });

  final bool bluetoothSupported;
  final bool bluetoothEnabled;
  final bool bleSupported;
  final bool canScan;
  final bool canAdvertise;
  final int androidSdkInt;
  final bool permissionGranted;
  final List<String> missingPermissions;

  bool get isReadyForBle =>
      bluetoothSupported &&
      bluetoothEnabled &&
      bleSupported &&
      permissionGranted &&
      (canScan || canAdvertise);

  factory BleCapabilityStatus.fromMap(Map<Object?, Object?> raw) {
    final missingRaw = raw['missingPermissions'];
    final missing = missingRaw is List
        ? missingRaw.map((e) => e.toString()).toList(growable: false)
        : const <String>[];
    return BleCapabilityStatus(
      bluetoothSupported: raw['bluetoothSupported'] == true,
      bluetoothEnabled: raw['bluetoothEnabled'] == true,
      bleSupported: raw['bleSupported'] == true,
      canScan: raw['canScan'] == true,
      canAdvertise: raw['canAdvertise'] == true,
      androidSdkInt: (raw['androidSdkInt'] as num?)?.toInt() ?? 0,
      permissionGranted: raw['permissionGranted'] == true,
      missingPermissions: missing,
    );
  }
}

/// Base class for events emitted from the native BLE channel.
@immutable
sealed class NearbyBleEvent {
  const NearbyBleEvent();

  static NearbyBleEvent? fromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final type = raw['type']?.toString();
    final ts = (raw['timestampMs'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch;
    switch (type) {
      case 'state':
        return BleStateChangedEvent(
          status: raw['status']?.toString() ?? 'unknown',
          message: raw['message']?.toString() ?? '',
          timestampMs: ts,
        );
      case 'peer_discovered':
        return BlePeerDiscoveredEvent(
          peerHandle: raw['peerHandle']?.toString() ?? '',
          rssi: (raw['rssi'] as num?)?.toInt() ?? -100,
          timestampMs: ts,
        );
      case 'connection':
        final roleRaw = raw['role']?.toString();
        final role = roleRaw == 'peripheral'
            ? NearbyBookRole.peripheral
            : NearbyBookRole.central;
        return BleConnectionChangedEvent(
          connected: raw['connected'] == true,
          role: role,
          reason: raw['reason']?.toString() ?? '',
          timestampMs: ts,
        );
      case 'packet':
        final bytesRaw = raw['payload'];
        Uint8List bytes;
        if (bytesRaw is Uint8List) {
          bytes = bytesRaw;
        } else if (bytesRaw is List) {
          bytes = Uint8List.fromList(
            bytesRaw.map((e) => (e as num).toInt()).toList(growable: false),
          );
        } else {
          bytes = Uint8List(0);
        }
        return BlePacketReceivedEvent(
          payload: bytes,
          receivedAtMs: ts,
        );
      case 'rssi':
        return BleRssiUpdatedEvent(
          rssi: (raw['rssi'] as num?)?.toInt() ?? -100,
          timestampMs: ts,
        );
      case 'error':
        return BleErrorEvent(
          code: raw['code']?.toString() ?? 'UNKNOWN',
          message: raw['message']?.toString() ?? '',
          timestampMs: ts,
        );
      default:
        return null;
    }
  }
}

class BleStateChangedEvent extends NearbyBleEvent {
  const BleStateChangedEvent({
    required this.status,
    required this.message,
    required this.timestampMs,
  });

  final String status;
  final String message;
  final int timestampMs;
}

class BlePeerDiscoveredEvent extends NearbyBleEvent {
  const BlePeerDiscoveredEvent({
    required this.peerHandle,
    required this.rssi,
    required this.timestampMs,
  });

  /// Ephemeral opaque handle mapped inside native plugin (never raw PII).
  final String peerHandle;
  final int rssi;
  final int timestampMs;
}

class BleConnectionChangedEvent extends NearbyBleEvent {
  const BleConnectionChangedEvent({
    required this.connected,
    required this.role,
    required this.reason,
    required this.timestampMs,
  });

  final bool connected;
  final NearbyBookRole role;
  final String reason;
  final int timestampMs;
}

class BlePacketReceivedEvent extends NearbyBleEvent {
  const BlePacketReceivedEvent({
    required this.payload,
    required this.receivedAtMs,
  });

  final Uint8List payload;
  final int receivedAtMs;
}

class BleRssiUpdatedEvent extends NearbyBleEvent {
  const BleRssiUpdatedEvent({
    required this.rssi,
    required this.timestampMs,
  });

  final int rssi;
  final int timestampMs;
}

class BleErrorEvent extends NearbyBleEvent {
  const BleErrorEvent({
    required this.code,
    required this.message,
    required this.timestampMs,
  });

  final String code;
  final String message;
  final int timestampMs;
}

/// Relative motion sample fused from Android rotation vector, gyroscope, and linear acceleration.
@immutable
class MotionSampleEvent {
  const MotionSampleEvent({
    required this.timestampMs,
    required this.qx,
    required this.qy,
    required this.qz,
    required this.qw,
    required this.gx,
    required this.gy,
    required this.gz,
    required this.ax,
    required this.ay,
    required this.az,
    required this.hasRotationVector,
    required this.hasGyroscope,
  });

  final int timestampMs;
  final double qx;
  final double qy;
  final double qz;
  final double qw;
  final double gx;
  final double gy;
  final double gz;
  final double ax;
  final double ay;
  final double az;
  final bool hasRotationVector;
  final bool hasGyroscope;

  factory MotionSampleEvent.fromMap(Map<Object?, Object?> raw) {
    double d(String k, [double fallback = 0.0]) =>
        (raw[k] as num?)?.toDouble() ?? fallback;
    return MotionSampleEvent(
      timestampMs: (raw['timestampMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      qx: d('qx'),
      qy: d('qy'),
      qz: d('qz'),
      qw: d('qw', 1.0),
      gx: d('gx'),
      gy: d('gy'),
      gz: d('gz'),
      ax: d('ax'),
      ay: d('ay'),
      az: d('az'),
      hasRotationVector: raw['hasRotationVector'] == true,
      hasGyroscope: raw['hasGyroscope'] == true,
    );
  }
}
