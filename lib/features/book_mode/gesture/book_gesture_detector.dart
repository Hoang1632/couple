import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:nearby_book/events.dart';

import 'package:album_cap_doi/core/config/app_config.dart';

enum GesturePhase {
  uncalibrated,
  ready,
  closed,
  openFlipping,
  cooldown,
}

@immutable
class GestureEvaluation {
  const GestureEvaluation({
    required this.phase,
    required this.filteredFoldAngleDeg,
    required this.didTriggerFlip,
    this.ignoredReason,
  });

  final GesturePhase phase;
  final double filteredFoldAngleDeg;
  final bool didTriggerFlip;
  final String? ignoredReason;
}

/// Relative orientation fold-close / open gesture detector (PDF p.5 & Prompt 3).
///
/// Design invariants:
/// - Calibrates a per-device baseline quaternion (`q_baseline`); NEVER subtracts
///   raw absolute compass/Euler angles.
/// - Applies exponential low-pass filtering + hold debounce + cooldown to block
///   jitters, accidental tilts, and duplicate flips.
/// - Checks optional BLE RSSI as a soft proximity hint (estimate only, not touch).
/// - Strictly refuses to trigger outside an active READY session.
class BookGestureDetector {
  BookGestureDetector({
    this.closeAngleThresholdDeg = 52.0,
    this.openAngleThresholdDeg = 22.0,
    this.closeHoldDebounceMs = 140,
    this.cooldownMs = 900,
    this.maxClosedWindowMs = 4500,
    this.lowPassAlpha = 0.55,
    this.minGyroPeakRadPerSec = 0.35,
    this.proximityRssiThresholdDbm = AppConfig.defaultProximityRssiThresholdDbm,
  });

  final double closeAngleThresholdDeg;
  final double openAngleThresholdDeg;
  final int closeHoldDebounceMs;
  final int cooldownMs;
  final int maxClosedWindowMs;
  final double lowPassAlpha;
  final double minGyroPeakRadPerSec;
  final int proximityRssiThresholdDbm;

  _Quat? _baselineInverse;
  GesturePhase _phase = GesturePhase.uncalibrated;
  double _filteredAngleDeg = 0.0;
  int? _closeCandidateSinceMs;
  int? _closedConfirmedAtMs;
  int? _cooldownUntilMs;
  double _peakGyroDuringCycle = 0.0;

  GesturePhase get phase => _phase;
  bool get isCalibrated => _baselineInverse != null;
  double get filteredFoldAngleDeg => _filteredAngleDeg;

  /// Records this phone's neutral resting orientation in Book Mode.
  void calibrate(MotionSampleEvent sample) {
    final q = _Quat.normalized(sample.qx, sample.qy, sample.qz, sample.qw);
    _baselineInverse = q.conjugate();
    _phase = GesturePhase.ready;
    _filteredAngleDeg = 0.0;
    _closeCandidateSinceMs = null;
    _closedConfirmedAtMs = null;
    _cooldownUntilMs = null;
    _peakGyroDuringCycle = 0.0;
  }

  /// Resets detector when session pauses, exits, or recalibrates.
  void reset() {
    _baselineInverse = null;
    _phase = GesturePhase.uncalibrated;
    _filteredAngleDeg = 0.0;
    _closeCandidateSinceMs = null;
    _closedConfirmedAtMs = null;
    _cooldownUntilMs = null;
    _peakGyroDuringCycle = 0.0;
  }

  /// Processes a single motion sample.
  /// [isSessionReady] MUST be true only when both devices are mutually authenticated,
  /// calibrated, and connected in READY/CLOSED state.
  GestureEvaluation processSample({
    required MotionSampleEvent sample,
    required bool isSessionReady,
    int? currentRssiDbm,
    bool enforceRssiProximity = true,
  }) {
    if (!isSessionReady) {
      _closeCandidateSinceMs = null;
      _closedConfirmedAtMs = null;
      return GestureEvaluation(
        phase: _baselineInverse == null
            ? GesturePhase.uncalibrated
            : GesturePhase.ready,
        filteredFoldAngleDeg: _filteredAngleDeg,
        didTriggerFlip: false,
        ignoredReason: 'Phiên Book chưa ở trạng thái READY hợp lệ.',
      );
    }

    final baseInv = _baselineInverse;
    if (baseInv == null) {
      return const GestureEvaluation(
        phase: GesturePhase.uncalibrated,
        filteredFoldAngleDeg: 0.0,
        didTriggerFlip: false,
        ignoredReason: 'Chưa hiệu chỉnh góc nghỉ cho thiết bị.',
      );
    }

    // Soft proximity check: BLE RSSI is an approximation, not a touch guarantee.
    if (enforceRssiProximity &&
        currentRssiDbm != null &&
        currentRssiDbm < proximityRssiThresholdDbm) {
      _closeCandidateSinceMs = null;
      _closedConfirmedAtMs = null;
      _phase = GesturePhase.ready;
      return GestureEvaluation(
        phase: _phase,
        filteredFoldAngleDeg: _filteredAngleDeg,
        didTriggerFlip: false,
        ignoredReason:
            'Tín hiệu BLE yếu ($currentRssiDbm dBm < $proximityRssiThresholdDbm dBm); chưa đủ gần.',
      );
    }

    final nowMs = sample.timestampMs;
    final current = _Quat.normalized(sample.qx, sample.qy, sample.qz, sample.qw);
    final rel = baseInv.multiply(current);

    // Relative rotation angle in degrees from baseline: 2 * acos(|w|).
    final clampedW = rel.w.abs().clamp(0.0, 1.0);
    final rawAngleDeg = 2.0 * math.acos(clampedW) * (180.0 / math.pi);

    // Low-pass filter to remove sensor jitter.
    _filteredAngleDeg =
        lowPassAlpha * rawAngleDeg + (1.0 - lowPassAlpha) * _filteredAngleDeg;

    final gyroMag = math.sqrt(
      sample.gx * sample.gx + sample.gy * sample.gy + sample.gz * sample.gz,
    );

    // Cooldown gate against bounce / duplicate flip triggers.
    if (_cooldownUntilMs != null) {
      if (nowMs < _cooldownUntilMs!) {
        _phase = GesturePhase.cooldown;
        return GestureEvaluation(
          phase: _phase,
          filteredFoldAngleDeg: _filteredAngleDeg,
          didTriggerFlip: false,
          ignoredReason: 'Đang trong thời gian chống lặp (cooldown).',
        );
      }
      _cooldownUntilMs = null;
      _phase = GesturePhase.ready;
    }

    if (_phase == GesturePhase.ready || _phase == GesturePhase.openFlipping) {
      _phase = GesturePhase.ready;
      if (_filteredAngleDeg >= closeAngleThresholdDeg) {
        _closeCandidateSinceMs ??= nowMs;
        if (gyroMag > _peakGyroDuringCycle) _peakGyroDuringCycle = gyroMag;
        if (nowMs - _closeCandidateSinceMs! >= closeHoldDebounceMs) {
          _phase = GesturePhase.closed;
          _closedConfirmedAtMs = nowMs;
        }
      } else {
        _closeCandidateSinceMs = null;
        _peakGyroDuringCycle = 0.0;
      }
      return GestureEvaluation(
        phase: _phase,
        filteredFoldAngleDeg: _filteredAngleDeg,
        didTriggerFlip: false,
      );
    }

    if (_phase == GesturePhase.closed) {
      if (gyroMag > _peakGyroDuringCycle) _peakGyroDuringCycle = gyroMag;
      final closedElapsed =
          _closedConfirmedAtMs == null ? 0 : nowMs - _closedConfirmedAtMs!;
      if (closedElapsed > maxClosedWindowMs) {
        // Held closed too long (e.g. user put phone down): cancel gesture cleanly.
        _phase = GesturePhase.ready;
        _closeCandidateSinceMs = null;
        _closedConfirmedAtMs = null;
        _peakGyroDuringCycle = 0.0;
        return GestureEvaluation(
          phase: _phase,
          filteredFoldAngleDeg: _filteredAngleDeg,
          didTriggerFlip: false,
          ignoredReason: 'Giữ úp quá lâu; hủy cử chỉ để tránh lật nhầm.',
        );
      }

      if (_filteredAngleDeg <= openAngleThresholdDeg) {
        final hasEnoughMotion = !sample.hasGyroscope ||
            _peakGyroDuringCycle >= minGyroPeakRadPerSec;
        _closeCandidateSinceMs = null;
        _closedConfirmedAtMs = null;
        _peakGyroDuringCycle = 0.0;

        if (!hasEnoughMotion) {
          _phase = GesturePhase.ready;
          return GestureEvaluation(
            phase: _phase,
            filteredFoldAngleDeg: _filteredAngleDeg,
            didTriggerFlip: false,
            ignoredReason: 'Tốc độ xoay quá thấp; không phải cử chỉ úp–mở chủ động.',
          );
        }

        _phase = GesturePhase.openFlipping;
        _cooldownUntilMs = nowMs + cooldownMs;
        return GestureEvaluation(
          phase: GesturePhase.openFlipping,
          filteredFoldAngleDeg: _filteredAngleDeg,
          didTriggerFlip: true,
        );
      }
    }

    return GestureEvaluation(
      phase: _phase,
      filteredFoldAngleDeg: _filteredAngleDeg,
      didTriggerFlip: false,
    );
  }

  /// Helper for tests & simulation: constructs a quaternion rotated by [angleDeg] around Y axis.
  static MotionSampleEvent sampleAtFoldAngle({
    required int timestampMs,
    required double angleDeg,
    double gyroYRadPerSec = 1.4,
    bool hasGyroscope = true,
  }) {
    final halfRad = (angleDeg * math.pi / 180.0) / 2.0;
    return MotionSampleEvent(
      timestampMs: timestampMs,
      qx: 0.0,
      qy: math.sin(halfRad),
      qz: 0.0,
      qw: math.cos(halfRad),
      gx: 0.0,
      gy: gyroYRadPerSec,
      gz: 0.0,
      ax: 0.0,
      ay: 0.0,
      az: 0.0,
      hasRotationVector: true,
      hasGyroscope: hasGyroscope,
    );
  }
}

class _Quat {
  const _Quat(this.x, this.y, this.z, this.w);

  final double x;
  final double y;
  final double z;
  final double w;

  factory _Quat.normalized(double x, double y, double z, double w) {
    final norm = math.sqrt(x * x + y * y + z * z + w * w);
    if (norm < 1e-6) return const _Quat(0, 0, 0, 1);
    return _Quat(x / norm, y / norm, z / norm, w / norm);
  }

  _Quat conjugate() => _Quat(-x, -y, -z, w);

  _Quat multiply(_Quat o) {
    return _Quat(
      w * o.x + x * o.w + y * o.z - z * o.y,
      w * o.y - x * o.z + y * o.w + z * o.x,
      w * o.z + x * o.y - y * o.x + z * o.w,
      w * o.w - x * o.x - y * o.y - z * o.z,
    );
  }
}
