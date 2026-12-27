import 'dart:async';

import 'package:nearby_book/nearby_book.dart';

import '../../../core/config/app_config.dart';
import '../protocol/book_protocol_messages.dart';
import 'book_transport.dart';

/// Physical Android BLE/GATT transport backed by [NearbyBookPlatform].
class BleBookTransport implements BookTransport {
  BleBookTransport(this._platform) {
    _sub = _platform.bleEvents.listen(_onNativeEvent);
  }

  final NearbyBookPlatform _platform;
  final StreamController<BookTransportEvent> _controller =
      StreamController<BookTransportEvent>.broadcast();
  StreamSubscription<NearbyBleEvent>? _sub;
  bool _disposed = false;

  @override
  Stream<BookTransportEvent> get events => _controller.stream;

  void _onNativeEvent(NearbyBleEvent event) {
    if (_disposed || _controller.isClosed) return;
    switch (event) {
      case BleStateChangedEvent(:final status, :final message):
        _controller.add(TransportStateEvent(status, message));
      case BlePeerDiscoveredEvent(:final peerHandle, :final rssi):
        _controller.add(TransportPeerFoundEvent(peerHandle, rssi));
      case BleConnectionChangedEvent(:final connected, :final reason):
        _controller.add(
          TransportConnectionEvent(connected: connected, reason: reason),
        );
      case BlePacketReceivedEvent(:final payload):
        final packet = BookProtocolPacket.decode(payload);
        if (packet != null) {
          _controller.add(TransportPacketEvent(packet));
        }
      case BleRssiUpdatedEvent(:final rssi):
        _controller.add(TransportRssiEvent(rssi));
      case BleErrorEvent(:final code, :final message):
        _controller.add(TransportErrorEvent(code, message));
    }
  }

  @override
  Future<bool> start({required NearbyBookRole role}) {
    if (role == NearbyBookRole.peripheral) {
      return _platform.startAdvertising(
        serviceUuid: AppConfig.bleServiceUuid,
        charUuid: AppConfig.bleCharacteristicUuid,
      );
    }
    return _platform.startScanning(
      serviceUuid: AppConfig.bleServiceUuid,
      charUuid: AppConfig.bleCharacteristicUuid,
    );
  }

  @override
  Future<bool> connectToPeer(String peerHandle) {
    return _platform.connectToPeer(
      peerHandle: peerHandle,
      serviceUuid: AppConfig.bleServiceUuid,
      charUuid: AppConfig.bleCharacteristicUuid,
    );
  }

  @override
  Future<bool> sendPacket(BookProtocolPacket packet) {
    return _platform.sendPacket(packet.encode());
  }

  @override
  Future<void> requestRssi() async {
    await _platform.requestRssi();
  }

  @override
  Future<void> stop() => _platform.stopBle();

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _sub?.cancel();
    _sub = null;
    _controller.close();
  }
}
