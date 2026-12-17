import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';

void main() {
  group('ShakeDetectorMath', () {
    test('validates constructor arguments with assertions', () {
      expect(
        () => ShakeDetectorMath(thresholdMetersPerSecSq: 0),
        throwsAssertionError,
      );
      expect(
        () => ShakeDetectorMath(thresholdMetersPerSecSq: -5),
        throwsAssertionError,
      );
      expect(
        () => ShakeDetectorMath(thresholdMetersPerSecSq: double.nan),
        throwsAssertionError,
      );
      expect(
        () => ShakeDetectorMath(thresholdMetersPerSecSq: double.infinity),
        throwsAssertionError,
      );
      expect(
        () => ShakeDetectorMath(cooldownMs: -1),
        throwsAssertionError,
      );
    });

    test('triggers above 14.0 m/s^2 and debounces within 800ms window', () {
      final detector = ShakeDetectorMath();

      // Gentle motion below threshold -> false
      expect(
        detector.evaluateSample(ax: 3, ay: 4, az: 2, timestampMs: 1000),
        isFalse,
      );

      // Sharp wrist flick sqrt(10^2 + 11^2 + 2^2) = 15.0 -> true
      expect(
        detector.evaluateSample(ax: 10, ay: 11, az: 2, timestampMs: 1200),
        isTrue,
      );

      // Second spike 400ms later (inside 800ms cooldown) -> false
      expect(
        detector.evaluateSample(ax: 12, ay: 12, az: 3, timestampMs: 1600),
        isFalse,
      );

      // Spike after 800ms cooldown (1200 + 850 = 2050) -> true
      expect(
        detector.evaluateSample(ax: 12, ay: 12, az: 3, timestampMs: 2050),
        isTrue,
      );
    });

    test('triggers at exact threshold 14.0 and supports negative axes', () {
      final detector = ShakeDetectorMath();

      // Exact threshold (14, 0, 0) -> true
      expect(
        detector.evaluateSample(ax: 14, ay: 0, az: 0, timestampMs: 1000),
        isTrue,
      );

      // Negative axes after cooldown: sqrt((-10)^2 + (-11)^2 + (-2)^2) = 15.0 -> true
      expect(
        detector.evaluateSample(ax: -10, ay: -11, az: -2, timestampMs: 1800),
        isTrue,
      );
    });

    test('enforces exact cooldown boundaries (799ms false, 800ms true)', () {
      final detector = ShakeDetectorMath();

      expect(
        detector.evaluateSample(ax: 15, ay: 0, az: 0, timestampMs: 1000),
        isTrue,
      );

      // 799ms elapsed -> still inside cooldown
      expect(
        detector.evaluateSample(ax: 15, ay: 0, az: 0, timestampMs: 1799),
        isFalse,
      );

      // 800ms elapsed -> cooldown expired
      expect(
        detector.evaluateSample(ax: 15, ay: 0, az: 0, timestampMs: 1800),
        isTrue,
      );
    });

    test('ignores NaN and Infinity samples without corrupting cooldown', () {
      final detector = ShakeDetectorMath();

      // Non-finite samples before any trigger return false and do not set cooldown
      expect(
        detector.evaluateSample(ax: double.nan, ay: 0, az: 0, timestampMs: 500),
        isFalse,
      );
      expect(
        detector.evaluateSample(
          ax: 0,
          ay: double.infinity,
          az: 0,
          timestampMs: 600,
        ),
        isFalse,
      );
      expect(
        detector.evaluateSample(
          ax: 0,
          ay: 0,
          az: double.negativeInfinity,
          timestampMs: 700,
        ),
        isFalse,
      );

      // Valid trigger immediately after non-finite samples still succeeds
      expect(
        detector.evaluateSample(ax: 14, ay: 0, az: 0, timestampMs: 1000),
        isTrue,
      );

      // Non-finite samples during cooldown do not shift cooldown anchor
      expect(
        detector.evaluateSample(
          ax: double.nan,
          ay: 15,
          az: 0,
          timestampMs: 1700,
        ),
        isFalse,
      );

      // Trigger at 1000 + 800 = 1800 still succeeds
      expect(
        detector.evaluateSample(ax: 14, ay: 0, az: 0, timestampMs: 1800),
        isTrue,
      );
    });

    test('handles out-of-order timestampMs without corrupting cooldown', () {
      final detector = ShakeDetectorMath();

      expect(
        detector.evaluateSample(ax: 15, ay: 0, az: 0, timestampMs: 2000),
        isTrue,
      );

      // Stale out-of-order timestamp is ignored and does not overwrite last trigger
      expect(
        detector.evaluateSample(ax: 15, ay: 0, az: 0, timestampMs: 1500),
        isFalse,
      );

      // Next trigger at 2000 + 800 = 2800 still succeeds
      expect(
        detector.evaluateSample(ax: 15, ay: 0, az: 0, timestampMs: 2800),
        isTrue,
      );
    });
  });
}
