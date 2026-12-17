import 'dart:collection';
import 'dart:math' as math;

/// Second-order Butterworth low-pass biquad filter for bass isolation.
final class BiquadLowPassFilter {
  /// Creates a low-pass biquad filter configured for [sampleRateHz],
  /// [cutoffHz], and quality factor [q].
  BiquadLowPassFilter({
    this.sampleRateHz = 16000,
    this.cutoffHz = 150.0,
    this.q = 0.707,
  })  : assert(sampleRateHz > 0, 'sampleRateHz must be > 0'),
        assert(
          cutoffHz.isFinite && cutoffHz > 0 && cutoffHz < sampleRateHz / 2,
          'cutoffHz must be finite and within (0, sampleRateHz / 2)',
        ),
        assert(q.isFinite && q > 0, 'q must be finite and > 0') {
    final omega = 2.0 * math.pi * cutoffHz / sampleRateHz;
    final cosOmega = math.cos(omega);
    final alpha = math.sin(omega) / (2.0 * q);
    final a0 = 1.0 + alpha;

    _b0 = ((1.0 - cosOmega) * 0.5) / a0;
    _b1 = (1.0 - cosOmega) / a0;
    _b2 = _b0;
    _a1 = (-2.0 * cosOmega) / a0;
    _a2 = (1.0 - alpha) / a0;
  }

  /// Input audio sample rate in Hz.
  final int sampleRateHz;

  /// Low-pass cutoff frequency in Hz.
  final double cutoffHz;

  /// Filter quality factor.
  final double q;

  late final double _b0;
  late final double _b1;
  late final double _b2;
  late final double _a1;
  late final double _a2;

  double _z1 = 0;
  double _z2 = 0;

  /// Filters a single normalized PCM [sample] in `[-1.0, 1.0]`.
  ///
  /// Non-finite samples are safely ignored without mutating filter state.
  double processSample(double sample) {
    if (!sample.isFinite) {
      return 0;
    }
    final output = _b0 * sample + _z1;
    _z1 = _b1 * sample - _a1 * output + _z2;
    _z2 = _b2 * sample - _a2 * output;
    return output;
  }

  /// Filters a full PCM [samples] frame and returns the filtered output.
  List<double> processFrame(List<double> samples) {
    final output = List<double>.filled(samples.length, 0);
    for (var i = 0; i < samples.length; i++) {
      output[i] = processSample(samples[i]);
    }
    return output;
  }

  /// Clears internal filter delay elements.
  void reset() {
    _z1 = 0.0;
    _z2 = 0.0;
  }
}

/// Real-time bass-flux beat detector with moving-average energy baseline,
/// refractory gating, and smooth display decay.
final class BeatDetectorEngine {
  /// Creates a [BeatDetectorEngine] with configurable DSP thresholds.
  BeatDetectorEngine({
    this.sampleRateHz = 16000,
    this.cutoffHz = 150.0,
    this.windowFrames = 40,
    this.energyRatioThreshold = 1.35,
    this.noiseFloor = 1e-5,
    this.refractoryMs = 180,
    this.decayFactor = 0.86,
  })  : assert(windowFrames > 0, 'windowFrames must be > 0'),
        assert(
          energyRatioThreshold.isFinite && energyRatioThreshold > 1.0,
          'energyRatioThreshold must be finite and > 1.0',
        ),
        assert(
          noiseFloor.isFinite && noiseFloor >= 0.0,
          'noiseFloor must be finite and >= 0.0',
        ),
        assert(refractoryMs >= 0, 'refractoryMs must be >= 0'),
        assert(
          decayFactor.isFinite && decayFactor > 0.0 && decayFactor < 1.0,
          'decayFactor must be finite and within (0.0, 1.0)',
        ),
        _lowPass = BiquadLowPassFilter(
          sampleRateHz: sampleRateHz,
          cutoffHz: cutoffHz,
        );

  /// Input audio sample rate in Hz.
  final int sampleRateHz;

  /// Bass low-pass cutoff frequency in Hz.
  final double cutoffHz;

  /// Rolling history length in frames for baseline energy estimation.
  final int windowFrames;

  /// Multiplicative threshold above baseline energy required for a beat.
  final double energyRatioThreshold;

  /// Minimum reference energy floor preventing silence triggers.
  final double noiseFloor;

  /// Minimum refractory interval in milliseconds between detected beats.
  final int refractoryMs;

  /// Per-step multiplicative envelope decay factor.
  final double decayFactor;

  final BiquadLowPassFilter _lowPass;
  final Queue<double> _energyWindow = Queue<double>();

  int? _lastBeatMs;
  double _beatLevel = 0;

  /// Current normalized beat envelope level in `[0.0, 1.0]`.
  double get beatLevel => _beatLevel;

  /// Evaluates a PCM [samples] frame captured at [timestampMs] and returns
  /// the updated normalized beat level in `[0.0, 1.0]`.
  double processFrame(
    List<double> samples, {
    required int timestampMs,
  }) {
    if (samples.isEmpty) {
      return _beatLevel;
    }

    var energySum = 0.0;
    var validCount = 0;

    for (final sample in samples) {
      if (!sample.isFinite) {
        continue;
      }
      final filtered = _lowPass.processSample(sample);
      energySum += filtered * filtered;
      validCount++;
    }

    if (validCount == 0) {
      return _beatLevel;
    }

    final energy = energySum / validCount;

    if (_energyWindow.isEmpty) {
      _pushEnergy(energy);
      return _beatLevel;
    }

    var baselineSum = 0.0;
    for (final entry in _energyWindow) {
      baselineSum += entry;
    }
    final baseline = baselineSum / _energyWindow.length;
    final referenceEnergy = math.max(baseline, noiseFloor);
    final isBeat = energy > referenceEnergy * energyRatioThreshold;

    _pushEnergy(energy);

    final lastBeat = _lastBeatMs;
    final outsideRefractory =
        lastBeat == null || (timestampMs - lastBeat) >= refractoryMs;

    if (isBeat && outsideRefractory) {
      _lastBeatMs = timestampMs;
      _beatLevel = 1.0;
    }

    return _beatLevel;
  }

  /// Advances the beat envelope decay by one 60 fps reference frame step
  /// (`16.667ms`) and returns the updated level, snapping to `0.0` below
  /// `0.01`.
  double stepDecay() {
    final decayed = _beatLevel * decayFactor;
    return _beatLevel = decayed < 0.01 ? 0.0 : decayed;
  }

  /// Advances the beat envelope decay by [elapsedMs] of wall/monotonic time,
  /// normalizing [decayFactor] to a 60 fps reference so 120 Hz and 60 Hz
  /// renderers decay at the same physical rate.
  double stepDecayForElapsed({required double elapsedMs}) {
    if (!elapsedMs.isFinite || elapsedMs <= 0) {
      return _beatLevel;
    }
    final referenceSteps = elapsedMs / (1000.0 / 60.0);
    final decayed = _beatLevel * math.pow(decayFactor, referenceSteps);
    return _beatLevel = decayed < 0.01 ? 0.0 : decayed;
  }

  /// Resets filter state, energy window, refractory anchor, and beat level.
  void reset() {
    _lowPass.reset();
    _energyWindow.clear();
    _lastBeatMs = null;
    _beatLevel = 0.0;
  }

  void _pushEnergy(double energy) {
    _energyWindow.addLast(energy);
    while (_energyWindow.length > windowFrames) {
      _energyWindow.removeFirst();
    }
  }
}

/// Rolling-interval manual Tap-Tempo BPM estimator used when microphone audio
/// is unavailable or disabled.
final class TapTempoEstimator {
  /// Creates a [TapTempoEstimator] clamped to `[minBpm, maxBpm]`.
  TapTempoEstimator({
    this.minBpm = 40.0,
    this.maxBpm = 220.0,
    this.maxGapMs = 2500,
    this.maxIntervals = 5,
    this.defaultBpm = 120.0,
  })  : assert(minBpm.isFinite && minBpm > 0, 'minBpm must be > 0'),
        assert(
          maxBpm.isFinite && maxBpm >= minBpm,
          'maxBpm must be >= minBpm',
        ),
        assert(maxGapMs > 0, 'maxGapMs must be > 0'),
        assert(maxIntervals > 0, 'maxIntervals must be > 0'),
        assert(
          defaultBpm >= minBpm && defaultBpm <= maxBpm,
          'defaultBpm must be within [minBpm, maxBpm]',
        ),
        _currentBpm = defaultBpm;

  /// Minimum allowed BPM output.
  final double minBpm;

  /// Maximum allowed BPM output.
  final double maxBpm;

  /// Maximum elapsed gap in milliseconds before interval history resets.
  final int maxGapMs;

  /// Maximum number of recent intervals used for median BPM estimation.
  final int maxIntervals;

  /// Initial fallback BPM before two taps are recorded.
  final double defaultBpm;

  final Queue<int> _intervals = Queue<int>();
  int? _lastTapMs;
  double _currentBpm;

  /// Current estimated tempo in beats per minute.
  double get currentBpm => _currentBpm;

  /// Records a manual tap at [timestampMs] and returns the updated BPM.
  double recordTap(int timestampMs) {
    final lastTap = _lastTapMs;
    if (lastTap == null) {
      _lastTapMs = timestampMs;
      return _currentBpm;
    }

    final deltaMs = timestampMs - lastTap;
    if (deltaMs <= 0) {
      return _currentBpm;
    }

    if (deltaMs > maxGapMs) {
      _intervals.clear();
      _lastTapMs = timestampMs;
      return _currentBpm;
    }

    _lastTapMs = timestampMs;
    _intervals.addLast(deltaMs);
    while (_intervals.length > maxIntervals) {
      _intervals.removeFirst();
    }

    final sorted = _intervals.toList()..sort();
    final mid = sorted.length ~/ 2;
    final medianIntervalMs = sorted.length.isOdd
        ? sorted[mid].toDouble()
        : (sorted[mid - 1] + sorted[mid]) / 2;
    final rawBpm = 60000.0 / medianIntervalMs;
    return _currentBpm = rawBpm.clamp(minBpm, maxBpm);
  }

  /// Clears tap history and restores [defaultBpm].
  void reset() {
    _lastTapMs = null;
    _intervals.clear();
    _currentBpm = defaultBpm;
  }
}
