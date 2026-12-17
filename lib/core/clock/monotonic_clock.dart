import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';

/// Monotonic millisecond clock used for timing-sensitive features
/// (audio beat detection, tap tempo, Crowd-Sync playback and QR frames).
///
/// Values are only comparable within one running application process/device
/// when backed by a Stopwatch, or across devices when aligned to the native
/// OS boot clock (as done in `bootstrap`).
// ignore: one_member_abstracts
abstract interface class MonotonicClock {
  int nowMs();
}

/// Stopwatch-backed monotonic clock with an optional native-boot base offset.
final class StopwatchMonotonicClock implements MonotonicClock {
  StopwatchMonotonicClock({int baseOffsetMs = 0})
      : _baseOffsetMs = baseOffsetMs;

  final int _baseOffsetMs;
  final Stopwatch _stopwatch = Stopwatch()..start();

  @override
  int nowMs() => _baseOffsetMs + _stopwatch.elapsedMilliseconds;
}

/// Clock-backed fallback so unit tests overriding [clockProvider] keep
/// deterministic timing. Production bootstrap overrides [monotonicClockMsProvider]
/// with a monotonic implementation.
final class ClockBackedMonotonicClock implements MonotonicClock {
  const ClockBackedMonotonicClock(this._clock);

  final Clock _clock;

  @override
  int nowMs() => _clock.now().millisecondsSinceEpoch;
}

final monotonicClockProvider = Provider<MonotonicClock>((ref) {
  return ClockBackedMonotonicClock(ref.watch(clockProvider));
});

final monotonicClockMsProvider = Provider<int Function()>((ref) {
  final clock = ref.watch(monotonicClockProvider);
  return clock.nowMs;
});
