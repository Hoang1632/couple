import 'dart:async';

import 'package:nearby_book/nearby_book.dart';

import '../protocol/book_protocol_messages.dart';

/// Event stream emitted by a Book Mode transport (either physical BLE or Simulation).
sealed class BookTransportEvent {
  const BookTransportEvent();
}

class TransportStateEvent extends BookTransportEvent {
  const TransportStateEvent(this.status, this.message);

  final String status;
  final String message;
}

class TransportPeerFoundEvent extends BookTransportEvent {
  const TransportPeerFoundEvent(this.peerHandle, this.rssi);

  final String peerHandle;
  final int rssi;
}

class TransportConnectionEvent extends BookTransportEvent {
  const TransportConnectionEvent({
    required this.connected,
    required this.reason,
  });

  final bool connected;
  final String reason;
}

class TransportPacketEvent extends BookTransportEvent {
  const TransportPacketEvent(this.packet);

  final BookProtocolPacket packet;
}

class TransportRssiEvent extends BookTransportEvent {
  const TransportRssiEvent(this.rssi);

  final int rssi;
}

class TransportErrorEvent extends BookTransportEvent {
  const TransportErrorEvent(this.code, this.message);

  final String code;
  final String message;
}

/// Abstract transport allowing identical handshake & sync protocol over real BLE and mock/simulation.
abstract class BookTransport {
  Stream<BookTransportEvent> get events;

  Future<bool> start({required NearbyBookRole role});

  Future<bool> connectToPeer(String peerHandle);

  Future<bool> sendPacket(BookProtocolPacket packet);

  Future<void> requestRssi();

  Future<void> stop();

  void dispose();
}
