import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nearby_book/nearby_book.dart';

void main() {
  test('BleCapabilityStatus.fromMap parses capabilities accurately', () {
    final status = BleCapabilityStatus.fromMap(const {
      'bluetoothSupported': true,
      'bluetoothEnabled': true,
      'bleSupported': true,
      'canScan': true,
      'canAdvertise': false,
      'androidSdkInt': 34,
      'permissionGranted': true,
      'missingPermissions': <String>[],
    });
    expect(status.isReadyForBle, isTrue);
    expect(status.canAdvertise, isFalse);
    expect(status.androidSdkInt, 34);
  });

  test('NearbyBleEvent.fromMap decodes packet and connection events', () {
    final pkt = NearbyBleEvent.fromMap({
      'type': 'packet',
      'payload': Uint8List.fromList([1, 2, 3]),
      'timestampMs': 12345,
    });
    expect(pkt, isA<BlePacketReceivedEvent>());
    expect((pkt as BlePacketReceivedEvent).payload, Uint8List.fromList([1, 2, 3]));

    final conn = NearbyBleEvent.fromMap(const {
      'type': 'connection',
      'connected': true,
      'role': 'peripheral',
      'reason': 'central_connected',
      'timestampMs': 12346,
    });
    expect(conn, isA<BleConnectionChangedEvent>());
    expect((conn as BleConnectionChangedEvent).role, NearbyBookRole.peripheral);
  });
}
