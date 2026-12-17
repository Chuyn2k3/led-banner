import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';

void main() {
  group('ShakeDetectorMath', () {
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
  });
}
