import 'package:flutter/foundation.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';

@immutable
final class SyncScrollTiming {
  const SyncScrollTiming({
    required this.clockOffsetMs,
    required this.sessionStartMonoMs,
    required this.slotIndex,
    required this.totalSlots,
    required this.readMonoMs,
    this.slotAspectRatio = 16 / 9,
  });

  final int clockOffsetMs;
  final int sessionStartMonoMs;
  final int slotIndex;
  final int totalSlots;
  final double slotAspectRatio;
  final int Function() readMonoMs;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncScrollTiming &&
          other.clockOffsetMs == clockOffsetMs &&
          other.sessionStartMonoMs == sessionStartMonoMs &&
          other.slotIndex == slotIndex &&
          other.totalSlots == totalSlots &&
          other.slotAspectRatio == slotAspectRatio &&
          other.readMonoMs == readMonoMs;

  @override
  int get hashCode => Object.hash(
        clockOffsetMs,
        sessionStartMonoMs,
        slotIndex,
        totalSlots,
        slotAspectRatio,
        readMonoMs,
      );
}

abstract final class SyncedScrollMath {
  static double positiveMod(double value, double modulus) {
    if (!value.isFinite || !modulus.isFinite || modulus <= 0) {
      return 0;
    }
    return ((value % modulus) + modulus) % modulus;
  }

  static ({double cellX, double cellY}) computeLocalScrollOffset({
    required SyncScrollTiming timing,
    required ScrollDirection direction,
    required double velocityCellsPerSec,
    required double repeatWidthCells,
    required double repeatHeightCells,
    required int matrixRows,
    double? viewportAspectRatio,
  }) {
    final rawElapsedSec = (timing.readMonoMs() +
            timing.clockOffsetMs -
            timing.sessionStartMonoMs) /
        1000.0;
    final elapsedSec = rawElapsedSec.isFinite ? rawElapsedSec : 0.0;
    final safeVelocity =
        velocityCellsPerSec.isFinite ? velocityCellsPerSec : 0.0;
    final motionCells = safeVelocity * elapsedSec;
    final safeSlot = timing.slotIndex < 0 ? 0 : timing.slotIndex;
    final effectiveAspect = (viewportAspectRatio != null &&
            viewportAspectRatio.isFinite &&
            viewportAspectRatio > 0)
        ? viewportAspectRatio
        : timing.slotAspectRatio;
    final safeAspect = effectiveAspect.isFinite && effectiveAspect > 0
        ? effectiveAspect
        : (16 / 9);
    final safeRows = matrixRows < 1 ? 1 : matrixRows;
    // A_slot = W_k / H_k for one phone screen, expressed in LED cells: the
    // viewport is `matrixRows` cells tall, so its horizontal span is
    // `safeAspect * matrixRows` cells.
    final slotWidthCells = safeSlot * safeAspect * safeRows;

    return switch (direction) {
      // Shaders sample `sampleCell = gridIndex + uScrollOffset`, so adjacent
      // right-hand phones advance positively by `+ slotWidthCells`.
      ScrollDirection.left => (
          cellX: positiveMod(motionCells + slotWidthCells, repeatWidthCells),
          cellY: 0.0,
        ),
      ScrollDirection.right => (
          cellX: positiveMod(-motionCells + slotWidthCells, repeatWidthCells),
          cellY: 0.0,
        ),
      ScrollDirection.up => (
          cellX: 0.0,
          cellY: positiveMod(motionCells, repeatHeightCells),
        ),
      ScrollDirection.down => (
          cellX: 0.0,
          cellY: positiveMod(-motionCells, repeatHeightCells),
        ),
      ScrollDirection.staticCenter => (cellX: 0.0, cellY: 0.0),
    };
  }
}
