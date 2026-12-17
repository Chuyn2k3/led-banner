import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';

abstract final class ClockOffsetEstimator {
  static Result<int, CrowdSyncFailure> estimateFromBleSamples(
    List<BleTimePingSample> samples,
  ) {
    final valid = samples.where((sample) => sample.rttMs >= 0).toList();
    if (valid.length < 5) {
      return const Err(CalibrationTimeout());
    }

    valid.sort((a, b) => a.rttMs.compareTo(b.rttMs));
    // Protocol requires exactly 5 valid ping rounds: drop the 2 worst RTT
    // outliers and average the remaining 3 samples.
    final kept = valid.take(3);

    var sum = 0.0;
    var count = 0;
    for (final sample in kept) {
      sum += sample.offsetMs;
      count++;
    }

    return Ok((sum / count).round());
  }

  static Result<int, CrowdSyncFailure> estimateFromQrFrames(
    List<({int hostNowMs, int localMonoMs})> observations, {
    int cameraLatencyMs = 45,
  }) {
    if (observations.length < 3) {
      return const Err(CalibrationTimeout());
    }

    final offsets = observations
        .map((obs) => obs.hostNowMs - obs.localMonoMs + cameraLatencyMs)
        .toList()
      ..sort();

    final mid = offsets.length ~/ 2;
    final median = offsets.length.isOdd
        ? offsets[mid]
        : ((offsets[mid - 1] + offsets[mid]) / 2.0).round();

    return Ok(median);
  }
}
