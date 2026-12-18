import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';

@immutable
final class OpticalLedScene {
  const OpticalLedScene({
    required this.surfaceType,
    required this.dotMaskShape,
    required this.matrixRows,
    required this.scrollCellX,
    required this.scrollCellY,
    required this.beatLevel,
    required this.isMirrored,
    required this.primaryColor,
    required this.secondaryColor,
    required this.backgroundColor,
    required this.flapProgress,
    required this.fallbackText,
  });

  final LedSurfaceType surfaceType;
  final DotMaskShape dotMaskShape;
  final int matrixRows;
  final double scrollCellX;
  final double scrollCellY;
  final double beatLevel;
  final bool isMirrored;
  final Color primaryColor;
  final Color secondaryColor;
  final Color backgroundColor;
  final double flapProgress;
  final String fallbackText;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpticalLedScene &&
          other.surfaceType == surfaceType &&
          other.dotMaskShape == dotMaskShape &&
          other.matrixRows == matrixRows &&
          other.scrollCellX == scrollCellX &&
          other.scrollCellY == scrollCellY &&
          other.beatLevel == beatLevel &&
          other.isMirrored == isMirrored &&
          other.primaryColor == primaryColor &&
          other.secondaryColor == secondaryColor &&
          other.backgroundColor == backgroundColor &&
          other.flapProgress == flapProgress &&
          other.fallbackText == fallbackText;

  @override
  int get hashCode => Object.hash(
        surfaceType,
        dotMaskShape,
        matrixRows,
        scrollCellX,
        scrollCellY,
        beatLevel,
        isMirrored,
        primaryColor,
        secondaryColor,
        backgroundColor,
        flapProgress,
        fallbackText,
      );
}

final class OpticalLedPainter extends CustomPainter {
  OpticalLedPainter({
    required this.scene,
    required this.glyphImage,
    required this.fragmentShader,
    super.repaint,
    this.resolveScrollCells,
  });

  final OpticalLedScene scene;
  final ui.Image? glyphImage;
  final ui.FragmentShader? fragmentShader;
  final ({double cellX, double cellY}) Function(Size size)? resolveScrollCells;

  final Paint _shaderPaint = Paint();
  final Paint _fallbackBgPaint = Paint();

  double _extraParam() {
    if (scene.surfaceType == LedSurfaceType.splitFlap) {
      return scene.flapProgress;
    }
    if (scene.surfaceType == LedSurfaceType.dotMask) {
      return switch (scene.dotMaskShape) {
        DotMaskShape.diamond => 0.0,
        DotMaskShape.star => 1.0,
        DotMaskShape.heart => 2.0,
      };
    }
    return 0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final image = glyphImage;
    final shader = fragmentShader;

    if (image == null || shader == null) {
      _paintCanvasFallback(canvas, size, rect);
      return;
    }

    final dynamicScroll = resolveScrollCells?.call(size);
    final scrollCellX = dynamicScroll?.cellX ?? scene.scrollCellX;
    final scrollCellY = dynamicScroll?.cellY ?? scene.scrollCellY;

    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, scene.matrixRows.toDouble())
      ..setFloat(3, scrollCellX)
      ..setFloat(4, scrollCellY)
      ..setFloat(5, scene.beatLevel.clamp(0.0, 1.0))
      ..setFloat(6, scene.isMirrored ? 1.0 : 0.0)
      ..setFloat(7, scene.primaryColor.red / 255.0)
      ..setFloat(8, scene.primaryColor.green / 255.0)
      ..setFloat(9, scene.primaryColor.blue / 255.0)
      ..setFloat(10, scene.primaryColor.alpha / 255.0)
      ..setFloat(11, scene.secondaryColor.red / 255.0)
      ..setFloat(12, scene.secondaryColor.green / 255.0)
      ..setFloat(13, scene.secondaryColor.blue / 255.0)
      ..setFloat(14, scene.secondaryColor.alpha / 255.0)
      ..setFloat(15, scene.backgroundColor.red / 255.0)
      ..setFloat(16, scene.backgroundColor.green / 255.0)
      ..setFloat(17, scene.backgroundColor.blue / 255.0)
      ..setFloat(18, scene.backgroundColor.alpha / 255.0)
      ..setFloat(19, image.width.toDouble())
      ..setFloat(20, image.height.toDouble())
      ..setImageSampler(0, image);

    if (scene.surfaceType == LedSurfaceType.splitFlap ||
        scene.surfaceType == LedSurfaceType.dotMask) {
      shader.setFloat(21, _extraParam());
    }

    _shaderPaint.shader = shader;
    canvas.drawRect(rect, _shaderPaint);
  }

  void _paintCanvasFallback(Canvas canvas, Size size, Rect rect) {
    _fallbackBgPaint.color = scene.backgroundColor;
    canvas
      ..drawRect(rect, _fallbackBgPaint)
      ..save();
    if (scene.isMirrored) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final tp = TextPainter(
      text: TextSpan(
        text: scene.fallbackText,
        style: TextStyle(
          color: scene.primaryColor,
          fontSize: size.height * 0.55,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final offset = Offset(
      (size.width - tp.width) / 2,
      (size.height - tp.height) / 2,
    );
    tp
      ..paint(canvas, offset)
      ..dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OpticalLedPainter oldDelegate) {
    return oldDelegate.scene != scene ||
        oldDelegate.glyphImage != glyphImage ||
        oldDelegate.fragmentShader != fragmentShader ||
        oldDelegate.resolveScrollCells != resolveScrollCells;
  }
}
