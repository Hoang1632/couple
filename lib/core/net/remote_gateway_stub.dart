/// Placeholder gateway interface for Supabase Auth / PostgreSQL / Storage / Realtime
/// planned for milestones G1–G6 (Architecture V1.1 Diagram 1 & Page 7).
///
/// Intentionally NOT connected to any remote backend in G0 PoC.
abstract class RemoteGateway {
  bool get isConnected;
}

class OfflinePocRemoteGateway implements RemoteGateway {
  const OfflinePocRemoteGateway();

  @override
  bool get isConnected => false;
}
