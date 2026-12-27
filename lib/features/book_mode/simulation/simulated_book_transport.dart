import 'dart:async';

import 'package:nearby_book/nearby_book.dart';

import '../data/book_transport.dart';
import '../domain/entities/book_state.dart';
import '../protocol/book_consent_validator.dart';
import '../protocol/book_protocol_messages.dart';
import '../protocol/book_sync_protocol.dart';

/// Single-device simulation transport for UI & state-machine testing ONLY.
/// Runs a genuine virtual peer protocol instance (including fresh-nonce
/// re-authentication on reconnect, manifest hash agreement, and opposite page side).
class SimulatedBookTransport implements BookTransport {
  SimulatedBookTransport({
    required this.sessionId,
    required this.coupleId,
    required this.albumId,
    required this.albumVersion,
    required this.membershipVersion,
    required this.manifestHash,
    required this.photoCount,
    required this.localSide,
    required this.pairCode,
    required this.totalSpreads,
    this.virtualPeerUserId = 'user_b_sim',
    this.virtualPeerDeviceId = 'device_b_sim',
    this.simulatedLatency = const Duration(milliseconds: 60),
  });

  final String sessionId;
  final String coupleId;
  final String albumId;
  final int albumVersion;
  final int membershipVersion;
  final String manifestHash;
  final int photoCount;
  final BookPageSide localSide;
  final String pairCode;
  final int totalSpreads;
  final String virtualPeerUserId;
  final String virtualPeerDeviceId;
  final Duration simulatedLatency;

  final StreamController<BookTransportEvent> _controller =
      StreamController<BookTransportEvent>.broadcast();

  BookSyncProtocol? _peerProtocol;
  bool _connected = false;
  bool _disposed = false;
  final List<Timer> _timers = <Timer>[];

  @override
  Stream<BookTransportEvent> get events => _controller.stream;

  @override
  Future<bool> start({required NearbyBookRole role}) async {
    if (_disposed) return false;
    _peerProtocol = BookSyncProtocol(
      sessionId: sessionId,
      albumVersion: albumVersion,
      totalSpreads: totalSpreads,
      isLeader: false,
    );
    _schedule(() {
      if (_disposed) return;
      _connected = true;
      _controller.add(
        const TransportConnectionEvent(
          connected: true,
          reason: 'simulation_virtual_peer_connected',
        ),
      );
      _controller.add(const TransportRssiEvent(-48));
    });
    return true;
  }

  @override
  Future<bool> connectToPeer(String peerHandle) async => true;

  @override
  Future<bool> sendPacket(BookProtocolPacket packet) async {
    if (_disposed || !_connected) return false;
    _schedule(() {
      if (_disposed || !_connected) return;
      _handleAsVirtualPeer(packet);
    });
    return true;
  }

  /// Simulates a link drop to test PAUSED -> freeze last spread -> reconnect.
  void simulateDisconnect() {
    if (_disposed || !_connected) return;
    _connected = false;
    _peerProtocol?.onDisconnected();
    _controller.add(
      const TransportConnectionEvent(
        connected: false,
        reason: 'simulated_disconnect',
      ),
    );
  }

  /// Simulates link recovery; controller will re-authenticate with a fresh nonce
  /// before exchanging RESYNC_REQ/RESYNC_ACK.
  void simulateReconnect() {
    if (_disposed || _connected) return;
    _connected = true;
    _peerProtocol?.onReconnected();
    _controller.add(
      const TransportConnectionEvent(
        connected: true,
        reason: 'simulated_reconnect',
      ),
    );
  }

  void _handleAsVirtualPeer(BookProtocolPacket packet) {
    switch (packet.type) {
      case BookPacketType.hello:
        final localChallengeNonce = packet.body['nonce']?.toString() ?? '';
        final incomingSide = packet.body['side']?.toString();
        final virtualSide = incomingSide == BookPageSide.right.name
            ? BookPageSide.left.name
            : BookPageSide.right.name;
        // Always mint a brand-new peer nonce on every handshake (including reconnect).
        final peerNonce = BookConsentValidator.generateNonce();
        final proof = BookConsentValidator.computeChallengeProof(
          pairCode: pairCode,
          sessionId: packet.sessionId,
          coupleId: coupleId,
          albumId: albumId,
          albumVersion: albumVersion,
          membershipVersion: membershipVersion,
          manifestHash: manifestHash,
          challengeNonce: localChallengeNonce,
          responderUserId: virtualPeerUserId,
          responderDeviceId: virtualPeerDeviceId,
        );
        final expiresAtMs = DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 5))
            .millisecondsSinceEpoch;
        _controller.add(
          TransportPacketEvent(
            BookProtocolPacket(
              type: BookPacketType.challengeResponse,
              sessionId: packet.sessionId,
              body: <String, Object?>{
                'coupleId': coupleId,
                'albumId': albumId,
                'av': albumVersion,
                'mv': membershipVersion,
                'mh': manifestHash,
                'cnt': photoCount,
                'side': virtualSide,
                'uid': virtualPeerUserId,
                'did': virtualPeerDeviceId,
                'nonce': peerNonce,
                'exp': expiresAtMs,
                'consented': true,
                'proof': proof,
              },
            ),
          ),
        );
      case BookPacketType.prepare:
      case BookPacketType.commit:
      case BookPacketType.resyncRequest:
      case BookPacketType.resyncAck:
        final res = _peerProtocol?.handlePacket(packet);
        if (res != null) {
          for (final out in res.outboundPackets) {
            _controller.add(TransportPacketEvent(out));
          }
        }
      default:
        break;
    }
  }

  void _schedule(void Function() fn) {
    if (_disposed) return;
    late final Timer timer;
    timer = Timer(simulatedLatency, () {
      _timers.remove(timer);
      if (!_disposed) fn();
    });
    _timers.add(timer);
  }

  @override
  Future<void> requestRssi() async {
    if (!_disposed && _connected) {
      _controller.add(const TransportRssiEvent(-48));
    }
  }

  @override
  Future<void> stop() async {
    _connected = false;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    _controller.close();
  }
}
