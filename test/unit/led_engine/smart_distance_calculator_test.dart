import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';

void main() {
  group('SmartDistanceCalculator', () {
    test(
      'maps near3m, medium15m, and far40m to deterministic matrix rows, speeds, and font weights',
      () {
        final base = BannerConfig.initial();

        final near = SmartDistanceCalculator.resolve(
          base.copyWith(distancePreset: DistancePreset.near3m),
        );
        expect(near.matrixRows, 32);
        expect(near.velocityDpPerSec, 140);
        expect(near.effectiveBackgroundColor, base.backgroundColor);
        expect(near.fontWeight, FontWeight.w700);

        final medium = SmartDistanceCalculator.resolve(
          base.copyWith(distancePreset: DistancePreset.medium15m),
        );
        expect(medium.matrixRows, 20);
        expect(medium.velocityDpPerSec, 220);
        expect(medium.fontWeight, FontWeight.w800);

        final far = SmartDistanceCalculator.resolve(
          base.copyWith(
            distancePreset: DistancePreset.far40m,
            backgroundColor: const Color(0xFF1A1A24),
          ),
        );
        expect(far.matrixRows, 12);
        expect(far.velocityDpPerSec, 300);
        expect(far.effectiveBackgroundColor, const Color(0xFF000000));
        expect(far.fontWeight, FontWeight.w900);
      },
    );

    test('forces pure black OLED background whenever isMirrored is true', () {
      final mirrored = BannerConfig.initial().copyWith(
        distancePreset: DistancePreset.near3m,
        backgroundColor: const Color(0xFF202030),
        isMirrored: true,
      );

      final metrics = SmartDistanceCalculator.resolve(mirrored);
      expect(metrics.effectiveBackgroundColor, const Color(0xFF000000));
    });

    test(
      'uses customMatrixRows and customVelocityDpPerSec in custom preset',
      () {
        final custom = BannerConfig.initial().copyWith(
          distancePreset: DistancePreset.custom,
          customMatrixRows: 26,
          customVelocityDpPerSec: 185,
        );

        final metrics = SmartDistanceCalculator.resolve(custom);
        expect(metrics.matrixRows, 26);
        expect(metrics.velocityDpPerSec, 185);
        expect(metrics.fontWeight, FontWeight.w800);
      },
    );

    test('clamps customMatrixRows and customVelocityDpPerSec to valid ranges',
        () {
      final base = BannerConfig.initial().copyWith(
        distancePreset: DistancePreset.custom,
      );

      final belowMin = SmartDistanceCalculator.resolve(
        base.copyWith(
          customMatrixRows: 4,
          customVelocityDpPerSec: 10,
        ),
      );
      expect(belowMin.matrixRows, 10);
      expect(belowMin.velocityDpPerSec, 40.0);

      final aboveMax = SmartDistanceCalculator.resolve(
        base.copyWith(
          customMatrixRows: 80,
          customVelocityDpPerSec: 900,
        ),
      );
      expect(aboveMax.matrixRows, 48);
      expect(aboveMax.velocityDpPerSec, 500.0);
    });

    test(
        'falls back to 220.0 velocity when customVelocityDpPerSec is non-finite',
        () {
      final base = BannerConfig.initial().copyWith(
        distancePreset: DistancePreset.custom,
      );

      for (final badVelocity in const [
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        final metrics = SmartDistanceCalculator.resolve(
          base.copyWith(customVelocityDpPerSec: badVelocity),
        );
        expect(metrics.velocityDpPerSec, 220.0);
      }
    });
  });

  group('ResolvedMatrixMetrics', () {
    test('supports value equality and hashCode', () {
      final rows = int.parse('20');
      const a = ResolvedMatrixMetrics(
        matrixRows: 20,
        velocityDpPerSec: 220,
        effectiveBackgroundColor: Color(0xFF000000),
        fontWeight: FontWeight.w800,
      );
      final b = ResolvedMatrixMetrics(
        matrixRows: rows,
        velocityDpPerSec: 220,
        effectiveBackgroundColor: const Color(0xFF000000),
        fontWeight: FontWeight.w800,
      );
      const c = ResolvedMatrixMetrics(
        matrixRows: 32,
        velocityDpPerSec: 220,
        effectiveBackgroundColor: Color(0xFF000000),
        fontWeight: FontWeight.w800,
      );

      expect(identical(a, b), isFalse);
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });

  group('BannerConfig', () {
    test('activeText handles empty cues and clamps out-of-range activeCueIndex',
        () {
      final empty = BannerConfig.initial().copyWith(cues: const []);
      expect(empty.activeText, '');

      final multi = BannerConfig.initial().copyWith(
        cues: const [
          CueItem(id: '1', text: 'FIRST'),
          CueItem(id: '2', text: 'SECOND'),
        ],
      );
      expect(multi.copyWith(activeCueIndex: -3).activeText, 'FIRST');
      expect(multi.copyWith(activeCueIndex: 99).activeText, 'SECOND');
    });

    test(
        'copyWith stores an unmodifiable cues list isolated from caller mutations',
        () {
      final source = [
        const CueItem(id: '1', text: 'ALPHA'),
      ];
      final updated = BannerConfig.initial().copyWith(cues: source);

      source.add(const CueItem(id: '2', text: 'BETA'));
      expect(updated.cues, const [CueItem(id: '1', text: 'ALPHA')]);

      expect(
        () => updated.cues.add(const CueItem(id: '3', text: 'GAMMA')),
        throwsUnsupportedError,
      );
    });

    test('supports value equality and hashCode', () {
      final a = BannerConfig.initial();
      final b = BannerConfig.initial().copyWith();
      final c = BannerConfig.initial().copyWith(isMirrored: true);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });
  });
}
