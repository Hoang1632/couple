import 'dart:math' as math;

import 'package:album_cap_doi/features/book_mode/gesture/book_gesture_detector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nearby_book/events.dart';

void main() {
  group('BookGestureDetector (relative orientation + debounce + cooldown)', () {
    test('ignores motion when uncalibrated or session is not READY', () {
      final detector = BookGestureDetector();
      final s1 = BookGestureDetector.sampleAtFoldAngle(timestampMs: 1000, angleDeg: 75);
      final evalUncal = detector.processSample(
        sample: s1,
        isSessionReady: true,
        currentRssiDbm: -55,
      );
      expect(evalUncal.didTriggerFlip, isFalse);
      expect(evalUncal.phase, GesturePhase.uncalibrated);

      detector.calibrate(
        BookGestureDetector.sampleAtFoldAngle(timestampMs: 1050, angleDeg: 0),
      );
      final evalNotReady = detector.processSample(
        sample: BookGestureDetector.sampleAtFoldAngle(timestampMs: 1200, angleDeg: 80),
        isSessionReady: false,
        currentRssiDbm: -55,
      );
      expect(evalNotReady.didTriggerFlip, isFalse);
    });

    test('completes READY -> CLOSED -> OPEN_FLIPPING once and blocks duplicates during cooldown', () {
      final detector = BookGestureDetector(
        closeAngleThresholdDeg: 50,
        openAngleThresholdDeg: 22,
        closeHoldDebounceMs: 120,
        cooldownMs: 900,
      );
      detector.calibrate(
        BookGestureDetector.sampleAtFoldAngle(
          timestampMs: 1000,
          angleDeg: 0,
          gyroYRadPerSec: 0,
        ),
      );

      // Fold closed and hold across debounce window
      final closeSequence = [
        (1050, 62.0),
        (1120, 74.0),
        (1200, 78.0),
        (1280, 80.0),
        (1340, 80.0),
      ];
      GestureEvaluation? last;
      for (final (ts, angle) in closeSequence) {
        last = detector.processSample(
          sample: BookGestureDetector.sampleAtFoldAngle(
            timestampMs: ts,
            angleDeg: angle,
          ),
          isSessionReady: true,
          currentRssiDbm: -52,
        );
        expect(last.didTriggerFlip, isFalse);
      }
      expect(last?.phase, GesturePhase.closed);

      // Open back to flat -> triggers flip once
      final openSequence = [
        (1420, 42.0),
        (1480, 14.0),
        (1540, 4.0),
      ];
      var triggerCount = 0;
      for (final (ts, angle) in openSequence) {
        final ev = detector.processSample(
          sample: BookGestureDetector.sampleAtFoldAngle(
            timestampMs: ts,
            angleDeg: angle,
          ),
          isSessionReady: true,
          currentRssiDbm: -52,
        );
        if (ev.didTriggerFlip) triggerCount++;
      }
      expect(triggerCount, 1);

      // Immediate second fold/open inside 900ms cooldown MUST NOT trigger duplicate flip
      final bounceSequence = [
        (1600, 75.0),
        (1760, 78.0),
        (1880, 5.0),
      ];
      for (final (ts, angle) in bounceSequence) {
        final ev = detector.processSample(
          sample: BookGestureDetector.sampleAtFoldAngle(
            timestampMs: ts,
            angleDeg: angle,
          ),
          isSessionReady: true,
          currentRssiDbm: -52,
        );
        expect(ev.didTriggerFlip, isFalse);
      }
    });

    test('uses relative baseline quaternion (works when phone starts tilted 35 deg)', () {
      final detector = BookGestureDetector(closeHoldDebounceMs: 100);
      // Baseline tilted at 35 deg around X axis
      const baseHalf = (35.0 * math.pi / 180.0) / 2.0;
      final baseline = MotionSampleEvent(
        timestampMs: 1000,
        qx: math.sin(baseHalf),
        qy: 0,
        qz: 0,
        qw: math.cos(baseHalf),
        gx: 0,
        gy: 0,
        gz: 0,
        ax: 0,
        ay: 0,
        az: 0,
        hasRotationVector: true,
        hasGyroscope: true,
      );
      detector.calibrate(baseline);

      // Staying at exact baseline orientation reports ~0 deg relative angle
      final evalSame = detector.processSample(
        sample: MotionSampleEvent(
          timestampMs: 1050,
          qx: baseline.qx,
          qy: 0,
          qz: 0,
          qw: baseline.qw,
          gx: 0,
          gy: 0,
          gz: 0,
          ax: 0,
          ay: 0,
          az: 0,
          hasRotationVector: true,
          hasGyroscope: true,
        ),
        isSessionReady: true,
        currentRssiDbm: -50,
      );
      expect(evalSame.filteredFoldAngleDeg, closeTo(0.0, 0.5));
      expect(evalSame.phase, GesturePhase.ready);
    });

    test('suppresses gesture when BLE RSSI proximity hint is too weak', () {
      final detector = BookGestureDetector(
        closeHoldDebounceMs: 100,
        proximityRssiThresholdDbm: -75,
      );
      detector.calibrate(
        BookGestureDetector.sampleAtFoldAngle(timestampMs: 1000, angleDeg: 0),
      );
      final evalFar = detector.processSample(
        sample: BookGestureDetector.sampleAtFoldAngle(timestampMs: 1200, angleDeg: 80),
        isSessionReady: true,
        currentRssiDbm: -92,
      );
      expect(evalFar.didTriggerFlip, isFalse);
      expect(evalFar.phase, GesturePhase.ready);
    });
  });
}
