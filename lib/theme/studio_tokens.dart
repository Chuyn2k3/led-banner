import 'package:flutter/painting.dart';

abstract final class StudioTokens {
  // Semantic iOS Dark Studio Palette
  static const Color canvasPureBlack = Color(0xFF000000);
  static const Color surfacePrimary = Color(0xFF121214);
  static const Color surfaceElevated = Color(0xFF1C1C1E);
  static const Color surfaceControl = Color(0xFF2C2C2E);
  static const Color borderHairline = Color.fromRGBO(255, 255, 255, 0.09);
  static const Color borderActive = Color.fromRGBO(255, 255, 255, 0.34);
  static const Color textPrimary = Color(0xFFF5F5F7);
  static const Color textSecondary = Color(0xFF8E8E93);
  static const Color actionPrimaryBg = Color(0xFFF5F5F7);
  static const Color actionPrimaryFg = Color(0xFF000000);
  static const Color accentSignal = Color(0xFF0A84FF);
  static const Color glyphMaskWhite = Color(0xFFFFFFFF);

  // Curated High-Luminance LED Swatches
  static const List<Color> ledSwatches = [
    Color(0xFFFFFFFF),
    Color(0xFF00FF9D),
    Color(0xFF00F0FF),
    Color(0xFFFFCC00),
    Color(0xFFFF3B30),
    Color(0xFFFF2BD6),
  ];

  // Spacing & Geometry
  static const double spaceXs = 6;
  static const double spaceSm = 10;
  static const double spaceMd = 14;
  static const double spaceLg = 20;
  static const double minTapTarget = 44;

  static const BorderRadius radiusSm = BorderRadius.all(Radius.circular(8));
  static const BorderRadius radiusMd = BorderRadius.all(Radius.circular(12));
  static const BorderRadius radiusLg = BorderRadius.all(Radius.circular(16));
  static const BorderRadius radiusPill = BorderRadius.all(Radius.circular(999));

  // Motion
  static const Duration fastMotion = Duration(milliseconds: 160);
  static const Duration autoLockDelay = Duration(milliseconds: 2000);
  static const Duration holdToUnlockDuration = Duration(milliseconds: 1500);
}
