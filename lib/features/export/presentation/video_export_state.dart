import 'package:flutter/foundation.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';

/// Lifecycle phase of an offscreen MP4 video export job.
enum VideoExportPhase {
  /// No export is currently running.
  idle,

  /// Frames are actively being rendered and encoded.
  exporting,

  /// Export completed and [VideoExportState.outputFilePath] is ready.
  completed,

  /// Export was cancelled before completion.
  cancelled,

  /// Export failed with [VideoExportState.failure].
  failed,
}

/// Immutable UI state for `VideoExportNotifier`.
@immutable
final class VideoExportState {
  /// Creates a [VideoExportState].
  const VideoExportState({
    required this.phase,
    required this.resolution,
    required this.progress,
    this.outputFilePath,
    this.failure,
  });

  /// Creates an idle [VideoExportState] with optional [resolution].
  const VideoExportState.idle({
    this.resolution = VideoExportResolution.hd720p,
  })  : phase = VideoExportPhase.idle,
        progress = 0.0,
        outputFilePath = null,
        failure = null;

  /// Current export phase.
  final VideoExportPhase phase;

  /// Selected or active export resolution.
  final VideoExportResolution resolution;

  /// Normalized progress in `[0.0, 1.0]`.
  final double progress;

  /// Final MP4 file path when [phase] is [VideoExportPhase.completed].
  final String? outputFilePath;

  /// Typed failure when [phase] is [VideoExportPhase.failed].
  final VideoExportFailure? failure;

  /// Returns a copy with updated fields or cleared [outputFilePath]/[failure].
  VideoExportState copyWith({
    VideoExportPhase? phase,
    VideoExportResolution? resolution,
    double? progress,
    String? outputFilePath,
    VideoExportFailure? failure,
    bool clearOutput = false,
    bool clearFailure = false,
  }) {
    return VideoExportState(
      phase: phase ?? this.phase,
      resolution: resolution ?? this.resolution,
      progress: progress ?? this.progress,
      outputFilePath:
          clearOutput ? null : (outputFilePath ?? this.outputFilePath),
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VideoExportState &&
          runtimeType == other.runtimeType &&
          phase == other.phase &&
          resolution == other.resolution &&
          progress == other.progress &&
          outputFilePath == other.outputFilePath &&
          failure == other.failure;

  @override
  int get hashCode => Object.hash(
        runtimeType,
        phase,
        resolution,
        progress,
        outputFilePath,
        failure,
      );
}
