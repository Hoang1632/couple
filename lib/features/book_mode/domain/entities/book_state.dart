/// Book Mode state machine aligned with Architecture V1.1 (PDF p.5):
/// IDLE -> BOTH_CONSENT -> DISCOVERING -> MUTUAL_AUTH -> CALIBRATING
/// -> READY -> CLOSED -> OPEN_FLIPPING -> READY.
/// Disconnect path: PAUSED -> RECONNECTING / EXITED.
enum BookModeStage {
  idle,
  bothConsent,
  discovering,
  mutualAuth,
  calibrating,
  ready,
  closed,
  openFlipping,
  paused,
  reconnecting,
  exited,
}

/// Which physical half of the two-phone book this device displays.
enum BookPageSide {
  left,
  right,
}

extension BookPageSideX on BookPageSide {
  BookPageSide get opposite =>
      this == BookPageSide.left ? BookPageSide.right : BookPageSide.left;

  String get labelVi =>
      this == BookPageSide.left ? 'Trang trái' : 'Trang phải';
}

/// Distinguishes physical 2-phone BLE from single-device UI/state-machine simulation.
enum BookSessionMode {
  realBle,
  singleDeviceSimulation,
}

enum PageTurnDirection {
  next,
  previous,
}
