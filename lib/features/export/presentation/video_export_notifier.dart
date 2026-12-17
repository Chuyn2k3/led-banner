import 'dart:async';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/export/presentation/offscreen_frame_renderer.dart';
import 'package:led_banner_studio/features/export/presentation/video_export_state.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';
import 'package:meta/meta.dart';

export 'package:led_banner_studio/features/export/presentation/offscreen_frame_renderer.dart';
export 'package:led_banner_studio/features/export/presentation/video_export_state.dart';

/// ViewModel coordinating offscreen MP4 rendering and hardware video encoding.
class VideoExportNotifier extends Notifier<VideoExportState> {
  static const int _exportFps = 60;
  static const double _frameDeltaSeconds = 1.0 / _exportFps;
  static const double _frameLoopMaxProgress = 0.95;

  String? _activeSessionId;
  bool _cancelRequested = false;
  bool _isDisposed = false;

  VideoExportGateway get _gateway => ref.read(videoExportGatewayProvider);
  Clock get _clock => ref.read(clockProvider);
  OffscreenFrameRenderer get _renderer =>
      ref.read(offscreenFrameRendererProvider);

  @override
  VideoExportState build() {
    _isDisposed = false;
    _cancelRequested = false;
    _activeSessionId = null;
    final gateway = ref.read(videoExportGatewayProvider);

    ref.onDispose(() {
      _isDisposed = true;
      _cancelRequested = true;
      final activeId = _activeSessionId;
      _activeSessionId = null;
      if (activeId != null) {
        unawaited(gateway.cancelSession(sessionId: activeId));
      }
    });

    return const VideoExportState.idle();
  }

  /// Updates the desired export [resolution] when not actively exporting.
  void selectResolution(VideoExportResolution resolution) {
    if (_isDisposed || state.phase == VideoExportPhase.exporting) return;
    state = state.copyWith(resolution: resolution);
  }

  /// Renders [frameCount] frames at 60fps and encodes them into an MP4 file.
  @useResult
  Future<Result<String, VideoExportFailure>> exportBanner({
    required BannerConfig config,
    required VideoExportResolution resolution,
    required bool isPro,
    ShaderBundle? shaders,
    int frameCount = 240,
  }) async {
    if (_isDisposed || frameCount <= 0) {
      return const Err(ExportEncoderUnavailable());
    }
    if (state.phase == VideoExportPhase.exporting) {
      return const Err(ExportCancelled());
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

    final sessionResult = await _beginExportSession(effectiveResolution);
    final String sessionId;
    switch (sessionResult) {
      case Ok(:final value):
        sessionId = value;
      case Err(:final failure):
        return Err(failure);
    }

    return _runExportWithCleanup(
      sessionId: sessionId,
      config: config,
      resolution: effectiveResolution,
      includeWatermark: includeWatermark,
      shaders: shaders,
      frameCount: frameCount,
    );
  }

  /// Cancels any active export and deletes temporary `.mp4.part` files.
  Future<void> cancelExport() async {
    if (_isDisposed || state.phase != VideoExportPhase.exporting) return;
    _cancelRequested = true;
    await _cancelActiveSession();
  }

  /// Opens the platform share sheet for the most recently completed export.
  @useResult
  Future<Result<void, VideoExportFailure>> shareExportedVideo() async {
    if (_isDisposed) return const Err(ExportEncoderUnavailable());
    final path = state.outputFilePath;
    if (path == null || path.isEmpty) {
      return const Err(ExportEncoderUnavailable());
    }
    return _gateway.shareVideoFile(filePath: path);
  }

  /// Resets export state back to idle when not actively exporting.
  void reset() {
    if (_isDisposed || state.phase == VideoExportPhase.exporting) return;
    state = VideoExportState.idle(resolution: state.resolution);
  }

  Future<Result<String, VideoExportFailure>> _beginExportSession(
    VideoExportResolution resolution,
  ) async {
    final fileName =
        'led_banner_${_clock.now().toUtc().millisecondsSinceEpoch}.mp4';
    final beginResult = await _gateway.beginSession(
      width: resolution.width,
      height: resolution.height,
      fps: _exportFps,
      outputFileName: fileName,
    );
    switch (beginResult) {
      case Ok(:final value):
        if (_isDisposed || _cancelRequested) {
          await _gateway.cancelSession(sessionId: value);
          _markCancelledIfAlive();
          return const Err(ExportCancelled());
        }
        _activeSessionId = value;
        return Ok(value);
      case Err(:final failure):
        _markFailedIfAlive(failure);
        return Err(failure);
    }
  }

  Future<Result<String, VideoExportFailure>> _runExportWithCleanup({
    required String sessionId,
    required BannerConfig config,
    required VideoExportResolution resolution,
    required bool includeWatermark,
    required ShaderBundle? shaders,
    required int frameCount,
  }) async {
    try {
      return await _encodeAndFinalize(
        sessionId: sessionId,
        config: config,
        resolution: resolution,
        includeWatermark: includeWatermark,
        shaders: shaders,
        frameCount: frameCount,
      );
    } on Object catch (error, stackTrace) {
      debugPrint('[VideoExportNotifier] $error\n$stackTrace');
      return _failSession(const ExportEncoderUnavailable());
    } finally {
      if (_activeSessionId == sessionId) {
        await _cancelActiveSession();
      }
    }
  }

  Future<Result<String, VideoExportFailure>> _encodeAndFinalize({
    required String sessionId,
    required BannerConfig config,
    required VideoExportResolution resolution,
    required bool includeWatermark,
    required ShaderBundle? shaders,
    required int frameCount,
  }) async {
    final metrics = SmartDistanceCalculator.resolve(config);
    RasterizedGlyphStrip? cachedStrip;
    ui.FragmentShader? cachedShader;

    try {
      cachedStrip = await GlyphMatrixRasterizer.rasterize(
        text: config.activeText,
        matrixRows: metrics.matrixRows,
        fontWeight: metrics.fontWeight,
      );
      if (await _abortIfCancelled()) return const Err(ExportCancelled());

      cachedShader = shaders?.shaderFor(config.surfaceType);

      for (var i = 0; i < frameCount; i++) {
        final frameResult = await _exportFrame(
          sessionId: sessionId,
          frameIndex: i,
          frameCount: frameCount,
          config: config,
          resolution: resolution,
          includeWatermark: includeWatermark,
          shaders: shaders,
          cachedStrip: cachedStrip,
          cachedShader: cachedShader,
        );
        if (frameResult case Err(:final failure)) return Err(failure);
      }

      return await _finishExportSession(sessionId);
    } finally {
      cachedShader?.dispose();
      cachedStrip?.dispose();
    }
  }

  Future<Result<void, VideoExportFailure>> _exportFrame({
    required String sessionId,
    required int frameIndex,
    required int frameCount,
    required BannerConfig config,
    required VideoExportResolution resolution,
    required bool includeWatermark,
    required ShaderBundle? shaders,
    required RasterizedGlyphStrip cachedStrip,
    required ui.FragmentShader? cachedShader,
  }) async {
    if (await _abortIfCancelled()) return const Err(ExportCancelled());

    final rgbaBytes = await _renderer.renderFrame(
      config: config,
      shaders: shaders,
      resolution: resolution,
      elapsedSeconds: frameIndex * _frameDeltaSeconds,
      includeWatermark: includeWatermark,
      cachedStrip: cachedStrip,
      cachedShader: cachedShader,
    );
    if (await _abortIfCancelled()) return const Err(ExportCancelled());

    final appendResult = await _gateway.appendRgbaFrame(
      sessionId: sessionId,
      rgbaBytes: rgbaBytes,
    );
    if (await _abortIfCancelled()) return const Err(ExportCancelled());

    switch (appendResult) {
      case Ok():
        state = state.copyWith(
          progress: _frameLoopMaxProgress * (frameIndex + 1) / frameCount,
        );
        return const Ok(null);
      case Err(:final failure):
        return _failSession(failure);
    }
  }

  Future<Result<String, VideoExportFailure>> _finishExportSession(
    String sessionId,
  ) async {
    final finishResult = await _gateway.finishSession(sessionId: sessionId);
    if (await _abortIfCancelled()) return const Err(ExportCancelled());

    switch (finishResult) {
      case Ok(:final value):
        _activeSessionId = null;
        state = state.copyWith(
          phase: VideoExportPhase.completed,
          progress: 1,
          outputFilePath: value,
          clearFailure: true,
        );
        return Ok(value);
      case Err(:final failure):
        return _failSession(failure);
    }
  }

  Future<bool> _abortIfCancelled() async {
    if (!_isDisposed && !_cancelRequested) return false;
    await _cancelActiveSession();
    _markCancelledIfAlive();
    return true;
  }

  Future<Err<T, VideoExportFailure>> _failSession<T>(
    VideoExportFailure failure,
  ) async {
    await _cancelActiveSession();
    _markFailedIfAlive(failure);
    return Err<T, VideoExportFailure>(failure);
  }

  Future<void> _cancelActiveSession() async {
    final activeId = _activeSessionId;
    if (activeId == null) return;
    _activeSessionId = null;
    await _gateway.cancelSession(sessionId: activeId);
  }

  void _markCancelledIfAlive() {
    if (_isDisposed) return;
    state = state.copyWith(
      phase: VideoExportPhase.cancelled,
      progress: 0,
      clearFailure: true,
    );
  }

  void _markFailedIfAlive(VideoExportFailure failure) {
    if (_isDisposed) return;
    state = state.copyWith(
      phase: VideoExportPhase.failed,
      progress: 0,
      failure: failure,
    );
  }
}

/// DI provider for [OffscreenFrameRenderer].
final offscreenFrameRendererProvider = Provider<OffscreenFrameRenderer>(
  (ref) => const SystemOffscreenFrameRenderer(),
);

/// Riverpod [NotifierProvider] managing MP4 video export state.
final videoExportProvider =
    NotifierProvider<VideoExportNotifier, VideoExportState>(
  VideoExportNotifier.new,
);
