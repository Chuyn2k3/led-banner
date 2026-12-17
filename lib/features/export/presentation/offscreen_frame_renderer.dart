import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_painter.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

/// Renders single offscreen RGBA frames for MP4 video export.
// ignore: one_member_abstracts, typed DI seam for offscreen frame rendering
abstract interface class OffscreenFrameRenderer {
  /// Renders [config] at [resolution] and [elapsedSeconds] as `rawRgba` bytes.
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

/// Production [OffscreenFrameRenderer] backed by [OpticalLedPainter].
final class SystemOffscreenFrameRenderer implements OffscreenFrameRenderer {
  /// Creates a [SystemOffscreenFrameRenderer].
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
      final scene = _buildScene(
        config: config,
        metrics: metrics,
        height: resolution.height,
        elapsedSeconds: elapsedSeconds,
      );
      return await _paintAndCapture(
        scene: scene,
        strip: strip,
        shader: shader,
        width: resolution.width,
        height: resolution.height,
        includeWatermark: includeWatermark,
      );
    } finally {
      ownedShader?.dispose();
      ownedStrip?.dispose();
    }
  }

  OpticalLedScene _buildScene({
    required BannerConfig config,
    required ResolvedMatrixMetrics metrics,
    required int height,
    required double elapsedSeconds,
  }) {
    final cellDp = height / metrics.matrixRows;
    final deltaCells =
        cellDp > 0 ? (metrics.velocityDpPerSec * elapsedSeconds) / cellDp : 0.0;
    final (scrollCellX, scrollCellY) = switch (config.scrollDirection) {
      ScrollDirection.left => (deltaCells, 0.0),
      ScrollDirection.right => (-deltaCells, 0.0),
      ScrollDirection.up => (0.0, deltaCells),
      ScrollDirection.down => (0.0, -deltaCells),
      ScrollDirection.staticCenter => (0.0, 0.0),
    };

    return OpticalLedScene(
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
  }

  Future<Uint8List> _paintAndCapture({
    required OpticalLedScene scene,
    required RasterizedGlyphStrip strip,
    required ui.FragmentShader? shader,
    required int width,
    required int height,
    required bool includeWatermark,
  }) async {
    final size = Size(width.toDouble(), height.toDouble());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Offset.zero & size);
    ui.Picture? picture;
    try {
      OpticalLedPainter(
        scene: scene,
        glyphImage: strip.image,
        fragmentShader: shader,
      ).paint(canvas, size);

      if (includeWatermark) {
        _paintWatermark(canvas, size);
      }
      picture = recorder.endRecording();
      return await _rasterizePictureToRgba(picture, width, height);
    } finally {
      (picture ?? recorder.endRecording()).dispose();
    }
  }

  Future<Uint8List> _rasterizePictureToRgba(
    ui.Picture picture,
    int width,
    int height,
  ) async {
    final image = await picture.toImage(width, height);
    try {
      final byteData = await image.toByteData(
        // ignore: avoid_redundant_argument_values, explicit rawRgba format for encoder
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) {
        throw StateError('Failed to read rawRgba bytes from offscreen frame.');
      }
      return byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
    } finally {
      image.dispose();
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
