import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

@immutable
final class ResolvedMatrixMetrics {
  const ResolvedMatrixMetrics({
    required this.matrixRows,
    required this.velocityDpPerSec,
    required this.effectiveBackgroundColor,
    required this.fontWeight,
  });

  final int matrixRows;
  final double velocityDpPerSec;
  final Color effectiveBackgroundColor;
  final FontWeight fontWeight;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ResolvedMatrixMetrics &&
          other.matrixRows == matrixRows &&
          other.velocityDpPerSec == velocityDpPerSec &&
          other.effectiveBackgroundColor == effectiveBackgroundColor &&
          other.fontWeight == fontWeight;

  @override
  int get hashCode => Object.hash(
        matrixRows,
        velocityDpPerSec,
        effectiveBackgroundColor,
        fontWeight,
      );
}

abstract final class SmartDistanceCalculator {
  static ResolvedMatrixMetrics resolve(BannerConfig config) {
    final (rows, speed, weight) = switch (config.distancePreset) {
      DistancePreset.near3m => (32, 140.0, FontWeight.w700),
      DistancePreset.medium15m => (20, 220.0, FontWeight.w800),
      DistancePreset.far40m => (12, 300.0, FontWeight.w900),
      DistancePreset.custom => (
          config.customMatrixRows.clamp(10, 48),
          config.customVelocityDpPerSec.isFinite
              ? config.customVelocityDpPerSec.clamp(40.0, 500.0)
              : 220.0,
          FontWeight.w800,
        ),
    };

    final forcePureBlack =
        config.isMirrored || config.distancePreset == DistancePreset.far40m;

    return ResolvedMatrixMetrics(
      matrixRows: rows,
      velocityDpPerSec: speed,
      effectiveBackgroundColor: forcePureBlack
          ? StudioTokens.canvasPureBlack
          : config.backgroundColor,
      fontWeight: weight,
    );
  }
}
