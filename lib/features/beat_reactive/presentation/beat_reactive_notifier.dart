import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/clock/monotonic_clock.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/services/audio/beat_detector_engine.dart';

enum BeatMode { inactive, microphoneLive, tapTempoFallback }

@immutable
final class BeatReactiveState {
  const BeatReactiveState({
    required this.mode,
    required this.beatLevel,
    required this.bpm,
    this.failure,
    this.isPaused = false,
  });

  const BeatReactiveState.inactive()
      : mode = BeatMode.inactive,
        beatLevel = 0.0,
        bpm = 120.0,
        failure = null,
        isPaused = false;

  final BeatMode mode;
  final double beatLevel;
  final double bpm;
  final AudioBeatFailure? failure;
  final bool isPaused;

  BeatReactiveState copyWith({
    BeatMode? mode,
    double? beatLevel,
    double? bpm,
    AudioBeatFailure? failure,
    bool clearFailure = false,
    bool? isPaused,
  }) {
    return BeatReactiveState(
      mode: mode ?? this.mode,
      beatLevel: beatLevel ?? this.beatLevel,
      bpm: bpm ?? this.bpm,
      failure: clearFailure ? null : (failure ?? this.failure),
      isPaused: isPaused ?? this.isPaused,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BeatReactiveState &&
          runtimeType == other.runtimeType &&
          mode == other.mode &&
          beatLevel == other.beatLevel &&
          bpm == other.bpm &&
          failure == other.failure &&
          isPaused == other.isPaused;

  @override
  int get hashCode =>
      Object.hash(runtimeType, mode, beatLevel, bpm, failure, isPaused);
}

class BeatReactiveNotifier extends Notifier<BeatReactiveState> {
  static const Duration _decayInterval = Duration(milliseconds: 16);
  static const double _minBpm = 40;
  static const double _maxBpm = 220;
  static const double _defaultBpm = 120;

  final BeatDetectorEngine _detector = BeatDetectorEngine();
  final TapTempoEstimator _tapTempo = TapTempoEstimator();

  StreamSubscription<List<double>>? _pcmSub;
  Timer? _decayTimer;
  Timer? _fallbackPulseTimer;
  Future<void>? _pendingStart;
  int _sessionEpoch = 0;
  bool _isDisposed = false;

  int _nowMs() => ref.read(monotonicClockProvider).nowMs();

  int? _lastDecayTickMs;
  bool _pausedDuringPendingStart = false;
  AudioBeatGateway get _gateway => ref.read(audioBeatGatewayProvider);

  @override
  BeatReactiveState build() {
    _isDisposed = false;
    final gateway = ref.read(audioBeatGatewayProvider);

    ref.onDispose(() {
      _isDisposed = true;
      _sessionEpoch++;
      _pendingStart = null;
      _pausedDuringPendingStart = false;
      _cancelTimersAndSub();
      unawaited(gateway.stopPcmStream());
    });

    return const BeatReactiveState.inactive();
  }

  // ignore: avoid_positional_boolean_parameters, matches specified public API signature
  Future<void> setEnabled(bool enabled) async {
    if (_isDisposed) return;

    if (!enabled) {
      _sessionEpoch++;
      _pendingStart = null;
      _pausedDuringPendingStart = false;
      _cancelTimersAndSub();
      _detector.reset();
      _tapTempo.reset();
      await _gateway.stopPcmStream();
      if (!_isDisposed) {
        state = const BeatReactiveState.inactive();
      }
      return;
    }

    if (state.mode != BeatMode.inactive && !state.isPaused) {
      return;
    }

    final inFlight = _pendingStart;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final startEpoch = ++_sessionEpoch;
    final startFuture = _startMicSession(startEpoch);
    _pendingStart = startFuture;
    try {
      await startFuture;
    } finally {
      if (identical(_pendingStart, startFuture)) {
        _pendingStart = null;
      }
    }
  }

  Future<void> _startMicSession(int startEpoch) async {
    final result = await _gateway.startPcmStream();

    if (_isDisposed || _sessionEpoch != startEpoch) {
      // Only clean up a stale successful start when no newer session or
      // pending start owns the microphone; otherwise we would kill the newer
      // session's capture stream.
      if (result is Ok<Stream<List<double>>, AudioBeatFailure> &&
          _pendingStart == null &&
          state.mode != BeatMode.microphoneLive) {
        await _gateway.stopPcmStream();
      }
      return;
    }

    switch (result) {
      case Ok(:final value):
        _cancelTimersAndSub();
        _detector.reset();
        state = state.copyWith(
          mode: BeatMode.microphoneLive,
          beatLevel: 0,
          clearFailure: true,
          isPaused: false,
        );
        _pcmSub = value.listen(
          (samples) {
            if (_isDisposed || _sessionEpoch != startEpoch) return;
            final nowMs = _nowMs();
            final nextLevel = _detector.processFrame(
              samples,
              timestampMs: nowMs,
            );
            if (nextLevel != state.beatLevel) {
              state = state.copyWith(beatLevel: nextLevel);
            }
            if (nextLevel > 0.0) {
              if (nextLevel >= 1.0) {
                _lastDecayTickMs = nowMs;
              }
              _ensureDecayTimerRunning();
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            _handleMicStreamEnded(startEpoch);
          },
          onDone: () {
            _handleMicStreamEnded(startEpoch);
          },
        );
      case Err(:final failure):
        _enterTapTempoFallback(failure);
    }
  }

  void _handleMicStreamEnded(int expectedEpoch) {
    if (_isDisposed ||
        _sessionEpoch != expectedEpoch ||
        state.mode != BeatMode.microphoneLive) {
      return;
    }
    _sessionEpoch++;
    _pendingStart = null;
    _cancelTimersAndSub();
    unawaited(_gateway.stopPcmStream());
    _enterTapTempoFallback(const AudioInputUnavailable());
  }

  void recordTapTempo() {
    if (_isDisposed) return;

    final wasMicLive = state.mode == BeatMode.microphoneLive;
    final hadPendingStart = _pendingStart != null;
    _pausedDuringPendingStart = false;
    _sessionEpoch++;
    _pendingStart = null;
    if (wasMicLive || hadPendingStart) {
      if (wasMicLive) {
        _cancelTimersAndSub();
        _detector.reset();
      }
      unawaited(_gateway.stopPcmStream());
    }

    final nowMs = _nowMs();
    final nextBpm = _tapTempo.recordTap(nowMs);
    _lastDecayTickMs = nowMs;
    state = state.copyWith(
      mode: BeatMode.tapTempoFallback,
      bpm: nextBpm,
      beatLevel: 1,
      isPaused: false,
    );
    _startDecayTimer();
    _startFallbackPulseTimer(nextBpm);
  }

  void setBpm(double bpm) {
    if (_isDisposed || !bpm.isFinite) return;

    final clamped = bpm.clamp(_minBpm, _maxBpm);
    state = state.copyWith(bpm: clamped);
    if (state.mode == BeatMode.tapTempoFallback && !state.isPaused) {
      _startFallbackPulseTimer(clamped);
    }
  }

  Future<void> pauseForLifecycle() async {
    if (_isDisposed) return;

    final hadPendingStart = _pendingStart != null;
    _sessionEpoch++;
    _pendingStart = null;
    if (hadPendingStart && state.mode == BeatMode.inactive) {
      // Preserve the user's intent to enable Beat so resume restarts the mic
      // session after the pending permission/start completes are cancelled.
      _pausedDuringPendingStart = true;
      await _gateway.stopPcmStream();
      return;
    }
    if (state.mode == BeatMode.inactive || state.isPaused) {
      return;
    }

    final wasMicLive = state.mode == BeatMode.microphoneLive;
    _cancelTimersAndSub();
    _detector.reset();
    state = state.copyWith(isPaused: true, beatLevel: 0);
    if (wasMicLive) {
      await _gateway.stopPcmStream();
    }
  }

  Future<void> resumeFromLifecycle() async {
    if (_isDisposed) {
      return;
    }
    if (_pausedDuringPendingStart) {
      _pausedDuringPendingStart = false;
      await setEnabled(true);
      return;
    }
    if (!state.isPaused) {
      return;
    }

    switch (state.mode) {
      case BeatMode.inactive:
        return;
      case BeatMode.microphoneLive:
        await setEnabled(true);
      case BeatMode.tapTempoFallback:
        state = state.copyWith(isPaused: false);
        if (state.beatLevel > 0.0) {
          _ensureDecayTimerRunning();
        }
        _startFallbackPulseTimer(state.bpm);
    }
  }

  void _enterTapTempoFallback(AudioBeatFailure failure) {
    _cancelTimersAndSub();
    _detector.reset();
    _tapTempo.reset();
    _lastDecayTickMs = _nowMs();
    state = BeatReactiveState(
      mode: BeatMode.tapTempoFallback,
      beatLevel: 1,
      bpm: _defaultBpm,
      failure: failure,
    );
    _startDecayTimer();
    _startFallbackPulseTimer(_defaultBpm);
  }

  void _ensureDecayTimerRunning() {
    if (_decayTimer != null) return;
    _startDecayTimer();
  }

  void _stopDecayTimer() {
    _decayTimer?.cancel();
    _decayTimer = null;
    _lastDecayTickMs = null;
  }

  void _startDecayTimer() {
    _decayTimer?.cancel();
    _lastDecayTickMs = _nowMs();
    _decayTimer = Timer.periodic(_decayInterval, (_) {
      if (_isDisposed || state.isPaused) return;

      final nowMs = _nowMs();
      final lastMs = _lastDecayTickMs;
      _lastDecayTickMs = nowMs;
      final elapsedMs = lastMs == null ? 16.0 : (nowMs - lastMs).toDouble();

      switch (state.mode) {
        case BeatMode.inactive:
          _stopDecayTimer();
          return;
        case BeatMode.microphoneLive:
          final nextLevel = _detector.stepDecayForElapsed(
            elapsedMs: elapsedMs,
          );
          if (nextLevel != state.beatLevel) {
            state = state.copyWith(beatLevel: nextLevel);
          }
          if (nextLevel <= 0.0) {
            _stopDecayTimer();
          }
        case BeatMode.tapTempoFallback:
          if (state.beatLevel == 0.0) {
            _stopDecayTimer();
            return;
          }
          if (!elapsedMs.isFinite || elapsedMs <= 0) return;
          final decayed = state.beatLevel *
              math.pow(
                _detector.decayFactor,
                elapsedMs / (1000.0 / 60.0),
              );
          final nextLevel = decayed < 0.01 ? 0.0 : decayed;
          if (nextLevel != state.beatLevel) {
            state = state.copyWith(beatLevel: nextLevel);
          }
          if (nextLevel <= 0.0) {
            _stopDecayTimer();
          }
      }
    });
  }

  void _startFallbackPulseTimer(double bpm) {
    _fallbackPulseTimer?.cancel();
    final intervalMs = (60000 / bpm).round();
    _fallbackPulseTimer = Timer.periodic(
      Duration(milliseconds: intervalMs),
      (_) {
        if (_isDisposed ||
            state.isPaused ||
            state.mode != BeatMode.tapTempoFallback) {
          return;
        }
        _lastDecayTickMs = _nowMs();
        state = state.copyWith(beatLevel: 1);
        _ensureDecayTimerRunning();
      },
    );
  }

  void _cancelTimersAndSub() {
    _decayTimer?.cancel();
    _decayTimer = null;
    _lastDecayTickMs = null;
    _fallbackPulseTimer?.cancel();
    _fallbackPulseTimer = null;
    unawaited(_pcmSub?.cancel());
    _pcmSub = null;
  }
}

final beatReactiveProvider =
    NotifierProvider<BeatReactiveNotifier, BeatReactiveState>(
  BeatReactiveNotifier.new,
);
