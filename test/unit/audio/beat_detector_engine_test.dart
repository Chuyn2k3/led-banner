import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/services/audio/beat_detector_engine.dart';

List<double> _generateSineWave({
  required double frequencyHz,
  required int sampleRateHz,
  required int sampleCount,
  double amplitude = 0.5,
}) {
  return List<double>.generate(
    sampleCount,
    (index) =>
        amplitude *
        math.sin(2.0 * math.pi * frequencyHz * index / sampleRateHz),
  );
}

double _rms(List<double> samples) {
  if (samples.isEmpty) return 0;
  var sumSquares = 0.0;
  for (final sample in samples) {
    sumSquares += sample * sample;
  }
  return math.sqrt(sumSquares / samples.length);
}

void main() {
  group('BiquadLowPassFilter', () {
    test(
      'passes 80 Hz sine wave with minimal attenuation and strongly attenuates 1000 Hz sine wave',
      () {
        const sampleRateHz = 16000;
        const sampleCount = 2048;
        final lowPass = BiquadLowPassFilter();

        final lowFreqInput = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: sampleRateHz,
          sampleCount: sampleCount,
        );
        final lowFreqOutput = lowPass.processFrame(lowFreqInput);

        // Measure steady-state RMS from second half of buffer.
        final lowInputRms = _rms(lowFreqInput.sublist(sampleCount ~/ 2));
        final lowOutputRms = _rms(lowFreqOutput.sublist(sampleCount ~/ 2));
        expect(lowOutputRms / lowInputRms, greaterThan(0.90));

        lowPass.reset();

        final highFreqInput = _generateSineWave(
          frequencyHz: 1000,
          sampleRateHz: sampleRateHz,
          sampleCount: sampleCount,
        );
        final highFreqOutput = lowPass.processFrame(highFreqInput);

        final highInputRms = _rms(highFreqInput.sublist(sampleCount ~/ 2));
        final highOutputRms = _rms(highFreqOutput.sublist(sampleCount ~/ 2));
        expect(highOutputRms / highInputRms, lessThan(0.05));
      },
    );
  });

  group('BeatDetectorEngine', () {
    test(
      'establishes baseline from quiet frames then triggers 1.0 on 80 Hz bass impulse',
      () {
        final engine = BeatDetectorEngine();
        final quietFrame = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: 16000,
          sampleCount: 512,
          amplitude: 0.02,
        );

        for (var i = 0; i < 10; i++) {
          final level = engine.processFrame(
            quietFrame,
            timestampMs: i * 32,
          );
          expect(level, equals(0.0));
        }

        final bassImpulse = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: 16000,
          sampleCount: 512,
        );
        final beatLevel = engine.processFrame(bassImpulse, timestampMs: 320);
        expect(beatLevel, equals(1.0));
        expect(engine.beatLevel, equals(1.0));
      },
    );

    test(
      'does not trigger on equal-amplitude 1000 Hz vocal tone frame',
      () {
        final engine = BeatDetectorEngine();
        final quietFrame = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: 16000,
          sampleCount: 512,
          amplitude: 0.02,
        );

        for (var i = 0; i < 10; i++) {
          engine.processFrame(quietFrame, timestampMs: i * 32);
        }

        final vocalFrame = _generateSineWave(
          frequencyHz: 1000,
          sampleRateHz: 16000,
          sampleCount: 512,
        );
        final beatLevel = engine.processFrame(vocalFrame, timestampMs: 320);
        expect(beatLevel, equals(0.0));
      },
    );

    test(
      'rejects second impulse within 180ms refractory window and accepts at >= 180ms',
      () {
        final engine = BeatDetectorEngine();
        final quietFrame = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: 16000,
          sampleCount: 512,
          amplitude: 0.02,
        );
        for (var i = 0; i < 10; i++) {
          engine.processFrame(quietFrame, timestampMs: i * 32);
        }

        final bassImpulse = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: 16000,
          sampleCount: 512,
        );

        // First beat at 1000ms -> triggers 1.0.
        expect(
          engine.processFrame(bassImpulse, timestampMs: 1000),
          equals(1.0),
        );

        // Decay once so we can verify a rejected impulse does not re-trigger to 1.0.
        final decayed = engine.stepDecay();
        expect(decayed, closeTo(0.86, 1e-6));

        // 179ms later -> inside 180ms refractory window -> rejected.
        expect(
          engine.processFrame(bassImpulse, timestampMs: 1179),
          closeTo(0.86, 1e-6),
        );

        // 180ms after first beat -> accepted -> triggers 1.0.
        expect(
          engine.processFrame(bassImpulse, timestampMs: 1180),
          equals(1.0),
        );
      },
    );

    test(
      'stepDecay multiplies beatLevel by 0.86 per step and snaps to 0.0 below 0.01',
      () {
        final engine = BeatDetectorEngine();
        final quietFrame = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: 16000,
          sampleCount: 512,
          amplitude: 0.02,
        );
        for (var i = 0; i < 5; i++) {
          engine.processFrame(quietFrame, timestampMs: i * 32);
        }

        final bassImpulse = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: 16000,
          sampleCount: 512,
        );
        expect(
          engine.processFrame(bassImpulse, timestampMs: 500),
          equals(1.0),
        );

        final firstDecay = engine.stepDecay();
        expect(firstDecay, closeTo(0.86, 1e-6));

        final secondDecay = engine.stepDecay();
        expect(secondDecay, closeTo(0.86 * 0.86, 1e-6));

        var current = secondDecay;
        for (var step = 2; step < 35; step++) {
          current = engine.stepDecay();
          if (current == 0.0) {
            break;
          }
          expect(current, greaterThanOrEqualTo(0.01));
        }

        expect(current, equals(0.0));
        expect(engine.beatLevel, equals(0.0));
      },
    );

    test(
      'ignores empty or non-finite PCM samples safely without corrupting filter state',
      () {
        final engine = BeatDetectorEngine();
        final quietFrame = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: 16000,
          sampleCount: 512,
          amplitude: 0.02,
        );
        for (var i = 0; i < 5; i++) {
          engine.processFrame(quietFrame, timestampMs: i * 32);
        }

        // Empty frame is safely ignored.
        expect(
          engine.processFrame(const <double>[], timestampMs: 200),
          equals(0.0),
        );

        // Frame with NaN / Infinity does not corrupt filter state or return NaN.
        final nonFiniteFrame = <double>[
          double.nan,
          double.infinity,
          double.negativeInfinity,
          double.nan,
        ];
        final afterNonFinite = engine.processFrame(
          nonFiniteFrame,
          timestampMs: 232,
        );
        expect(afterNonFinite.isFinite, isTrue);
        expect(afterNonFinite, equals(0.0));

        // Subsequent valid 80 Hz bass impulse still triggers cleanly.
        final bassImpulse = _generateSineWave(
          frequencyHz: 80,
          sampleRateHz: 16000,
          sampleCount: 512,
        );
        final beatLevel = engine.processFrame(bassImpulse, timestampMs: 300);
        expect(beatLevel, equals(1.0));
      },
    );
  });

  group('TapTempoEstimator', () {
    test('defaults to 120.0 BPM before 2 taps', () {
      final estimator = TapTempoEstimator();
      expect(estimator.currentBpm, equals(120.0));
      expect(estimator.recordTap(1000), equals(120.0));
    });

    test(
        'calculates 120.0 BPM for 500ms intervals and 150.0 BPM for 400ms intervals',
        () {
      final estimator = TapTempoEstimator();
      expect(estimator.recordTap(1000), equals(120.0));
      expect(estimator.recordTap(1500), closeTo(120.0, 1e-6));
      expect(estimator.recordTap(2000), closeTo(120.0, 1e-6));

      estimator.reset();
      expect(estimator.recordTap(1000), equals(120.0));
      expect(estimator.recordTap(1400), closeTo(150.0, 1e-6));
      expect(estimator.recordTap(1800), closeTo(150.0, 1e-6));
    });

    test('resets interval history when gap exceeds 2500ms', () {
      final estimator = TapTempoEstimator()..recordTap(1000);
      expect(estimator.recordTap(1400), closeTo(150.0, 1e-6));

      // Gap of 2600ms (> 2500ms) resets history.
      estimator.recordTap(4000);
      // Next tap 500ms later should yield 120.0 BPM without prior 400ms intervals.
      expect(estimator.recordTap(4500), closeTo(120.0, 1e-6));
    });

    test('clamps BPM to [40.0, 220.0]', () {
      final estimator = TapTempoEstimator()
        // 100ms interval -> raw 600 BPM -> clamped to 220.0.
        ..recordTap(1000);
      expect(estimator.recordTap(1100), equals(220.0));

      estimator
        ..reset()
        // 2000ms interval -> raw 30 BPM -> clamped to 40.0.
        ..recordTap(1000);
      expect(estimator.recordTap(3000), equals(40.0));
    });

    test('uses median interval to reject outliers and handle even counts', () {
      final estimator = TapTempoEstimator()
        ..recordTap(1000)
        ..recordTap(1500) // 500ms
        ..recordTap(2000); // 500ms
      // Add an 800ms outlier -> sorted [500, 500, 800] -> median 500ms = 120.0 BPM.
      expect(estimator.recordTap(2800), closeTo(120.0, 1e-6));

      // Even-length median: [400, 500] -> (400 + 500) / 2 = 450ms -> 60000 / 450 BPM.
      estimator
        ..reset()
        ..recordTap(1000)
        ..recordTap(1500); // 500ms
      expect(estimator.recordTap(1900), closeTo(60000.0 / 450.0, 1e-6));
    });

    test('evicts oldest intervals beyond the 5-interval rolling cap', () {
      final estimator = TapTempoEstimator()
        ..recordTap(0)
        ..recordTap(600)
        ..recordTap(1200)
        ..recordTap(1800)
        ..recordTap(2400)
        ..recordTap(3000) // 5 x 600ms intervals
        ..recordTap(3400) // 400ms (evicts 1st 600ms -> [600,600,600,600,400])
        ..recordTap(3800); // 400ms (evicts 2nd 600ms -> [600,600,600,400,400])
      expect(estimator.currentBpm, closeTo(100.0, 1e-6));

      // 3rd 400ms evicts 3rd 600ms -> [600, 600, 400, 400, 400] -> median 400ms = 150.0 BPM.
      expect(estimator.recordTap(4200), closeTo(150.0, 1e-6));
    });
  });
}
