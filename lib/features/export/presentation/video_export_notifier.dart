import 'dart:async';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_painter.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

enum VideoExportPhase { idle, exporting, completed, cancelled, failed }

@immutable
final class VideoExportState {
  const VideoExportState({
    required this.phase,
    required this.resolution,
    required this.progress,
    this.outputFilePath,
    this.failure,
  });

  const VideoExportState.idle({
    this.resolution = VideoExportResolution.hd720p,
  })  : phase = VideoExportPhase.idle,
        progress = 0.0,
        outputFilePath = null,
        failure = null;

  final VideoExportPhase phase;
  final VideoExportResolution resolution;
  final double progress;
  final String? outputFilePath;
  final VideoExportFailure? failure;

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

// ignore: one_member_abstracts, typed DI seam for offscreen frame rendering
abstract interface class OffscreenFrameRenderer {
  Future<Uint8List> renderFrame({
    required BannerConfig config,
    required ShaderBundle? shaders,
    required VideoExportResolution resolution,
    required double elapsedSeconds,
    required bool includeWatermark,
    RasterizedGlyphStrip? cachedStrip,
    ui.FragmentShader? cachedShader,
  });
}

final class SystemOffscreenFrameRenderer implements OffscreenFrameRenderer {
  const SystemOffscreenFrameRenderer();

  @override
  Future<Uint8List> renderFrame({
    required BannerConfig config,
    required ShaderBundle? shaders,
    required VideoExportResolution resolution,
    required double elapsedSeconds,
    required bool includeWatermark,
    RasterizedGlyphStrip? cachedStrip,
    ui.FragmentShader? cachedShader,
  }) async {
    final width = resolution.width;
    final height = resolution.height;
    final metrics = SmartDistanceCalculator.resolve(config);

    RasterizedGlyphStrip? ownedStrip;
    ui.FragmentShader? ownedShader;
    try {
      final strip = cachedStrip ??
          (ownedStrip = await GlyphMatrixRasterizer.rasterize(
            text: config.activeText,
            matrixRows: metrics.matrixRows,
            fontWeight: metrics.fontWeight,
          ));
      final shader = cachedShader ??
          (ownedShader = shaders?.shaderFor(config.surfaceType));

      final size = Size(width.toDouble(), height.toDouble());
      final cellDp = height / metrics.matrixRows;
      final deltaCells = cellDp > 0
          ? (metrics.velocityDpPerSec * elapsedSeconds) / cellDp
          : 0.0;
      final (scrollCellX, scrollCellY) = switch (config.scrollDirection) {
        ScrollDirection.left => (deltaCells, 0.0),
        ScrollDirection.right => (-deltaCells, 0.0),
        ScrollDirection.up => (0.0, deltaCells),
        ScrollDirection.down => (0.0, -deltaCells),
        ScrollDirection.staticCenter => (0.0, 0.0),
      };

      final scene = OpticalLedScene(
        surfaceType: config.surfaceType,
        dotMaskShape: config.dotMaskShape,
        matrixRows: metrics.matrixRows,
        scrollCellX: scrollCellX,
        scrollCellY: scrollCellY,
        beatLevel: 0,
        isMirrored: config.isMirrored,
        primaryColor: config.primaryColor,
        secondaryColor: config.secondaryColor,
        backgroundColor: metrics.effectiveBackgroundColor,
        flapProgress: 0,
        fallbackText: config.activeText,
      );

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Offset.zero & size);
      OpticalLedPainter(
        scene: scene,
        glyphImage: strip.image,
        fragmentShader: shader,
      ).paint(canvas, size);

      if (includeWatermark) {
        _paintWatermark(canvas, size);
      }

      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(width, height);
        try {
          final byteData = await image.toByteData(
            // ignore: avoid_redundant_argument_values, explicit rawRgba format for encoder
            format: ui.ImageByteFormat.rawRgba,
          );
          if (byteData == null) {
            throw StateError(
              'Failed to read rawRgba bytes from offscreen frame.',
            );
          }
          return byteData.buffer.asUint8List(
            byteData.offsetInBytes,
            byteData.lengthInBytes,
          );
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } finally {
      ownedShader?.dispose();
      ownedStrip?.dispose();
    }
  }

  void _paintWatermark(Canvas canvas, Size size) {
    final fontSize = (size.height * 0.028).clamp(14.0, 32.0);
    final painter = TextPainter(
      text: TextSpan(
        text: 'LED Studio',
        style: TextStyle(
          color: StudioTokens.textPrimary.withOpacity(0.4),
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    );
    try {
      painter.layout();
      final offset = Offset(
        size.width - painter.width - StudioTokens.spaceLg,
        size.height - painter.height - StudioTokens.spaceLg,
      );
      painter.paint(canvas, offset);
    } finally {
      painter.dispose();
    }
  }
}

class VideoExportNotifier extends Notifier<VideoExportState> {
  static const int _exportFps = 60;
  static const double _frameDeltaSeconds = 1.0 / _exportFps;

  late VideoExportGateway _gateway;
  late Clock _clock;
  late OffscreenFrameRenderer _renderer;

  String? _activeSessionId;
  bool _cancelRequested = false;
  bool _isDisposed = false;

  @override
  VideoExportState build() {
    _isDisposed = false;
    _cancelRequested = false;
    _activeSessionId = null;
    _gateway = ref.read(videoExportGatewayProvider);
    _clock = ref.read(clockProvider);
    _renderer = ref.read(offscreenFrameRendererProvider);

    ref.onDispose(() {
      _isDisposed = true;
      _cancelRequested = true;
      final activeId = _activeSessionId;
      _activeSessionId = null;
      if (activeId != null) {
        unawaited(_gateway.cancelSession(sessionId: activeId));
      }
    });

    return const VideoExportState.idle();
  }

  void selectResolution(VideoExportResolution resolution) {
    if (_isDisposed || state.phase == VideoExportPhase.exporting) {
      return;
    }
    state = state.copyWith(resolution: resolution);
  }

  Future<Result<String, VideoExportFailure>> exportBanner({
    required BannerConfig config,
    required VideoExportResolution resolution,
    required bool isPro,
    ShaderBundle? shaders,
    int frameCount = 240,
  }) async {
    if (_isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    if (state.phase == VideoExportPhase.exporting) {
      return const Err(ExportCancelled());
    }
    if (frameCount <= 0) {
      return const Err(ExportEncoderUnavailable());
    }

    final effectiveResolution =
        (resolution == VideoExportResolution.fullHd1080p && !isPro)
            ? VideoExportResolution.hd720p
            : resolution;
    final includeWatermark =
        effectiveResolution == VideoExportResolution.hd720p && !isPro;

    _cancelRequested = false;
    state = state.copyWith(
      phase: VideoExportPhase.exporting,
      resolution: effectiveResolution,
      progress: 0,
      clearOutput: true,
      clearFailure: true,
    );

    final fileName =
        'led_banner_${_clock.now().toUtc().millisecondsSinceEpoch}.mp4';
    final beginResult = await _gateway.beginSession(
      width: effectiveResolution.width,
      height: effectiveResolution.height,
      fps: _exportFps,
      outputFileName: fileName,
    );

    final String sessionId;
    switch (beginResult) {
      case Ok(:final value):
        sessionId = value;
      case Err(:final failure):
        if (!_isDisposed) {
          state = state.copyWith(
            phase: VideoExportPhase.failed,
            progress: 0,
            failure: failure,
          );
        }
        return Err(failure);
    }

    if (_isDisposed || _cancelRequested) {
      await _gateway.cancelSession(sessionId: sessionId);
      if (!_isDisposed) {
        state = state.copyWith(
          phase: VideoExportPhase.cancelled,
          progress: 0,
          clearFailure: true,
        );
      }
      return const Err(ExportCancelled());
    }

    _activeSessionId = sessionId;
    final metrics = SmartDistanceCalculator.resolve(config);
    RasterizedGlyphStrip? cachedStrip;
    ui.FragmentShader? cachedShader;
    var sessionClosed = false;

    try {
      cachedStrip = await GlyphMatrixRasterizer.rasterize(
        text: config.activeText,
        matrixRows: metrics.matrixRows,
        fontWeight: metrics.fontWeight,
      );
      cachedShader = shaders?.shaderFor(config.surfaceType);

      for (var i = 0; i < frameCount; i++) {
        if (_isDisposed || _cancelRequested) {
          sessionClosed = true;
          await _cancelActiveSessionIfNeeded(sessionId);
          _markCancelledIfAlive();
          return const Err(ExportCancelled());
        }

        final rgbaBytes = await _renderer.renderFrame(
          config: config,
          shaders: shaders,
          resolution: effectiveResolution,
          elapsedSeconds: i * _frameDeltaSeconds,
          includeWatermark: includeWatermark,
          cachedStrip: cachedStrip,
          cachedShader: cachedShader,
        );

        if (_isDisposed || _cancelRequested) {
          sessionClosed = true;
          await _cancelActiveSessionIfNeeded(sessionId);
          _markCancelledIfAlive();
          return const Err(ExportCancelled());
        }

        final appendResult = await _gateway.appendRgbaFrame(
          sessionId: sessionId,
          rgbaBytes: rgbaBytes,
        );

        if (_isDisposed || _cancelRequested) {
          sessionClosed = true;
          await _cancelActiveSessionIfNeeded(sessionId);
          _markCancelledIfAlive();
          return const Err(ExportCancelled());
        }

        if (appendResult case Err(:final failure)) {
          sessionClosed = true;
          await _cancelActiveSessionIfNeeded(sessionId);
          _markFailedIfAlive(failure);
          return Err(failure);
        }

        state = state.copyWith(progress: (i + 1) / frameCount);
      }

      final finishResult = await _gateway.finishSession(sessionId: sessionId);
      if (_isDisposed || _cancelRequested) {
        sessionClosed = true;
        await _cancelActiveSessionIfNeeded(sessionId);
        _markCancelledIfAlive();
        return const Err(ExportCancelled());
      }

      switch (finishResult) {
        case Ok(:final value):
          sessionClosed = true;
          _activeSessionId = null;
          state = state.copyWith(
            phase: VideoExportPhase.completed,
            progress: 1,
            outputFilePath: value,
            clearFailure: true,
          );
          return Ok(value);
        case Err(:final failure):
          sessionClosed = true;
          await _cancelActiveSessionIfNeeded(sessionId);
          _markFailedIfAlive(failure);
          return Err(failure);
      }
    } finally {
      cachedShader?.dispose();
      cachedStrip?.dispose();
      if (!sessionClosed) {
        await _cancelActiveSessionIfNeeded(sessionId);
      }
    }
  }

  Future<void> cancelExport() async {
    if (_isDisposed || state.phase != VideoExportPhase.exporting) {
      return;
    }
    _cancelRequested = true;
    final activeId = _activeSessionId;
    if (activeId != null) {
      _activeSessionId = null;
      await _gateway.cancelSession(sessionId: activeId);
    }
  }

  Future<Result<void, VideoExportFailure>> shareExportedVideo() async {
    if (_isDisposed) {
      return const Err(ExportEncoderUnavailable());
    }
    final path = state.outputFilePath;
    if (path == null || path.isEmpty) {
      return const Err(ExportEncoderUnavailable());
    }
    return _gateway.shareVideoFile(filePath: path);
  }

  void reset() {
    if (_isDisposed || state.phase == VideoExportPhase.exporting) {
      return;
    }
    state = VideoExportState.idle(resolution: state.resolution);
  }

  Future<void> _cancelActiveSessionIfNeeded(String sessionId) async {
    if (_activeSessionId == sessionId) {
      _activeSessionId = null;
      await _gateway.cancelSession(sessionId: sessionId);
    }
  }

  void _markCancelledIfAlive() {
    if (!_isDisposed) {
      state = state.copyWith(
        phase: VideoExportPhase.cancelled,
        progress: 0,
        clearFailure: true,
      );
    }
  }

  void _markFailedIfAlive(VideoExportFailure failure) {
    if (!_isDisposed) {
      state = state.copyWith(
        phase: VideoExportPhase.failed,
        progress: 0,
        failure: failure,
      );
    }
  }
}

final offscreenFrameRendererProvider = Provider<OffscreenFrameRenderer>(
  (ref) => const SystemOffscreenFrameRenderer(),
);

final videoExportProvider =
    NotifierProvider<VideoExportNotifier, VideoExportState>(
  VideoExportNotifier.new,
);
