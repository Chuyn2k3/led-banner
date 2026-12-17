import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';

void main() {
  group('SmartDistanceCalculator', () {
    test(
        'maps near3m, medium15m, and far40m to deterministic matrix rows and speeds',
        () {
      final base = BannerConfig.initial();

      final near = SmartDistanceCalculator.resolve(
        base.copyWith(distancePreset: DistancePreset.near3m),
      );
      expect(near.matrixRows, 32);
      expect(near.velocityDpPerSec, 140);
      expect(near.effectiveBackgroundColor, base.backgroundColor);

      final medium = SmartDistanceCalculator.resolve(
        base.copyWith(distancePreset: DistancePreset.medium15m),
      );
      expect(medium.matrixRows, 20);
      expect(medium.velocityDpPerSec, 220);

      final far = SmartDistanceCalculator.resolve(
        base.copyWith(
          distancePreset: DistancePreset.far40m,
          backgroundColor: const Color(0xFF1A1A24),
        ),
      );
      expect(far.matrixRows, 12);
      expect(far.velocityDpPerSec, 300);
      expect(far.effectiveBackgroundColor, const Color(0xFF000000));
    });

    test('forces pure black OLED background whenever isMirrored is true', () {
      final mirrored = BannerConfig.initial().copyWith(
        distancePreset: DistancePreset.near3m,
        backgroundColor: const Color(0xFF202030),
        isMirrored: true,
      );

      final metrics = SmartDistanceCalculator.resolve(mirrored);
      expect(metrics.effectiveBackgroundColor, const Color(0xFF000000));
    });

    test('uses customMatrixRows and customVelocityDpPerSec in custom preset',
        () {
      final custom = BannerConfig.initial().copyWith(
        distancePreset: DistancePreset.custom,
        customMatrixRows: 26,
        customVelocityDpPerSec: 185,
      );

      final metrics = SmartDistanceCalculator.resolve(custom);
      expect(metrics.matrixRows, 26);
      expect(metrics.velocityDpPerSec, 185);
    });
  });
}
