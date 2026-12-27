import 'dart:async';

import 'package:flutter/services.dart';

import 'events.dart';

export 'events.dart';

/// Platform contract for foreground BLE/GATT and motion sensor streaming.
/// Implemented via Android MethodChannel/EventChannel and mockable in tests.
abstract class NearbyBookPlatform {
  Stream<NearbyBleEvent> get bleEvents;

  Stream<MotionSampleEvent> get motionEvents;

  Future<BleCapabilityStatus> checkCapabilities();

  Future<BleCapabilityStatus> requestBlePermissions();

  Future<bool> startAdvertising({
    required String serviceUuid,
    required String charUuid,
  });

  Future<bool> startScanning({
    required String serviceUuid,
    required String charUuid,
  });

  Future<bool> connectToPeer({
    required String peerHandle,
    required String serviceUuid,
    required String charUuid,
  });

  Future<bool> sendPacket(Uint8List payload);

  Future<bool> requestRssi();

  Future<void> stopBle();

  Future<bool> startMotionSensors({int samplingPeriodUs = 20000});

  Future<void> stopMotionSensors();

  Future<void> stopAll();
}

/// Default MethodChannel + EventChannel implementation backed by Kotlin on Android.
class NearbyBookPluginClient implements NearbyBookPlatform {
  NearbyBookPluginClient({
    MethodChannel? methodChannel,
    EventChannel? bleEventChannel,
    EventChannel? motionEventChannel,
  })  : _methodChannel = methodChannel ??
            const MethodChannel('com.albumcapdoi.poc/nearby_book/methods'),
        _bleEventChannel = bleEventChannel ??
            const EventChannel('com.albumcapdoi.poc/nearby_book/ble_events'),
        _motionEventChannel = motionEventChannel ??
            const EventChannel('com.albumcapdoi.poc/nearby_book/motion_events');

  final MethodChannel _methodChannel;
  final EventChannel _bleEventChannel;
  final EventChannel _motionEventChannel;

  Stream<NearbyBleEvent>? _bleStream;
  Stream<MotionSampleEvent>? _motionStream;

  @override
  Stream<NearbyBleEvent> get bleEvents {
    _bleStream ??= _bleEventChannel
        .receiveBroadcastStream()
        .map(NearbyBleEvent.fromMap)
        .where((e) => e != null)
        .cast<NearbyBleEvent>();
    return _bleStream!;
  }

  @override
  Stream<MotionSampleEvent> get motionEvents {
    _motionStream ??= _motionEventChannel
        .receiveBroadcastStream()
        .where((raw) => raw is Map<Object?, Object?>)
        .map((raw) => MotionSampleEvent.fromMap(raw as Map<Object?, Object?>));
    return _motionStream!;
  }

  @override
  Future<BleCapabilityStatus> checkCapabilities() async {
    final result = await _methodChannel
        .invokeMapMethod<Object?, Object?>('checkCapabilities');
    return BleCapabilityStatus.fromMap(result ?? const <Object?, Object?>{});
  }

  @override
  Future<BleCapabilityStatus> requestBlePermissions() async {
    final result = await _methodChannel
        .invokeMapMethod<Object?, Object?>('requestBlePermissions');
    return BleCapabilityStatus.fromMap(result ?? const <Object?, Object?>{});
  }

  @override
  Future<bool> startAdvertising({
    required String serviceUuid,
    required String charUuid,
  }) async {
    final ok = await _methodChannel.invokeMethod<bool>(
      'startAdvertising',
      <String, Object>{
        'serviceUuid': serviceUuid,
        'charUuid': charUuid,
      },
    );
    return ok == true;
  }

  @override
  Future<bool> startScanning({
    required String serviceUuid,
    required String charUuid,
  }) async {
    final ok = await _methodChannel.invokeMethod<bool>(
      'startScanning',
      <String, Object>{
        'serviceUuid': serviceUuid,
        'charUuid': charUuid,
      },
    );
    return ok == true;
  }

  @override
  Future<bool> connectToPeer({
    required String peerHandle,
    required String serviceUuid,
    required String charUuid,
  }) async {
    final ok = await _methodChannel.invokeMethod<bool>(
      'connectToPeer',
      <String, Object>{
        'peerHandle': peerHandle,
        'serviceUuid': serviceUuid,
        'charUuid': charUuid,
      },
    );
    return ok == true;
  }

  @override
  Future<bool> sendPacket(Uint8List payload) async {
    final ok = await _methodChannel.invokeMethod<bool>(
      'sendPacket',
      <String, Object>{'payload': payload},
    );
    return ok == true;
  }

  @override
  Future<bool> requestRssi() async {
    final ok = await _methodChannel.invokeMethod<bool>('requestRssi');
    return ok == true;
  }

  @override
  Future<void> stopBle() async {
    await _methodChannel.invokeMethod<void>('stopBle');
  }

  @override
  Future<bool> startMotionSensors({int samplingPeriodUs = 20000}) async {
    final ok = await _methodChannel.invokeMethod<bool>(
      'startMotionSensors',
      <String, Object>{'samplingPeriodUs': samplingPeriodUs},
    );
    return ok == true;
  }

  @override
  Future<void> stopMotionSensors() async {
    await _methodChannel.invokeMethod<void>('stopMotionSensors');
  }

  @override
  Future<void> stopAll() async {
    await _methodChannel.invokeMethod<void>('stopAll');
  }
}
