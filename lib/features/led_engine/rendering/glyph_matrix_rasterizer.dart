import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

final class RasterizedGlyphStrip {
  const RasterizedGlyphStrip({
    required this.image,
    required this.widthCells,
    required this.heightCells,
  });

  final ui.Image image;
  final int widthCells;
  final int heightCells;

  void dispose() {
    image.dispose();
  }
}

abstract final class GlyphMatrixRasterizer {
  static const int maxTextureWidthPx = 4096;

  static Future<RasterizedGlyphStrip> rasterize({
    required String text,
    required int matrixRows,
    required FontWeight fontWeight,
  }) async {
    final safeRows = matrixRows.clamp(8, 64);
    final displayText = text.trim().isEmpty ? ' ' : '  $text   ';

    final painter = TextPainter(
      text: TextSpan(
        text: displayText,
        style: TextStyle(
          color: StudioTokens.glyphMaskWhite,
          fontSize: safeRows * 0.82,
          fontWeight: fontWeight,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final unclampedWidthPx = math.max(safeRows * 2, painter.width.ceil());
    final widthPx = math.min(unclampedWidthPx, maxTextureWidthPx);
    final heightPx = safeRows;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (unclampedWidthPx > maxTextureWidthPx) {
      canvas.scale(maxTextureWidthPx / unclampedWidthPx, 1);
    }
    final yOffset = (heightPx - painter.height) / 2.0;
    painter
      ..paint(canvas, Offset(0, yOffset))
      ..dispose();

    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(widthPx, heightPx);
      return RasterizedGlyphStrip(
        image: image,
        widthCells: widthPx,
        heightCells: heightPx,
      );
    } finally {
      picture.dispose();
    }
  }
}
