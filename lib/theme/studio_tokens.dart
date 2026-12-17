import 'package:flutter/painting.dart';

abstract final class StudioTokens {
  // Locket Elevated Dark Studio Palette + Electric Cyan & Gold Pro
  static const Color canvasPureBlack = Color(0xFF000000);
  static const Color surfacePrimary = Color(0xFF0A0B0F);
  static const Color surfaceElevated = Color(0xFF161820);
  static const Color surfaceControl = Color(0xFF222531);
  static const Color borderHairline = Color.fromRGBO(255, 255, 255, 0.11);
  static const Color borderActive = Color(0xFF00E5FF);
  static const Color textPrimary = Color(0xFFF5F5F7);
  static const Color textSecondary = Color(0xFF9498A6);
  static const Color actionPrimaryBg = Color(0xFF00E5FF);
  static const Color actionPrimaryFg = Color(0xFF04070B);
  static const Color accentSignal = Color(0xFF00E5FF);
  static const Color accentSurfaceTint = Color.fromRGBO(0, 229, 255, 0.14);
  static const Color accentPro = Color(0xFFFFB800);
  static const Color accentProFg = Color(0xFF0A0800);
  static const Color accentProTint = Color.fromRGBO(255, 184, 0, 0.16);
  static const Color shadowAmbient = Color.fromRGBO(0, 0, 0, 0.55);
  static const Color shadowAccentGlow = Color.fromRGBO(0, 229, 255, 0.28);
  static const Color shadowProGlow = Color.fromRGBO(255, 184, 0, 0.26);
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

  static const BorderRadius radiusSm = BorderRadius.all(Radius.circular(14));
  static const BorderRadius radiusMd = BorderRadius.all(Radius.circular(20));
  static const BorderRadius radiusLg = BorderRadius.all(Radius.circular(26));
  static const BorderRadius radiusXl = BorderRadius.all(Radius.circular(30));
  static const BorderRadius radiusPill = BorderRadius.all(Radius.circular(999));

  // Reusable Elevation Shadows
  static const List<BoxShadow> cardElevationShadows = [
    BoxShadow(color: shadowAmbient, blurRadius: 18, offset: Offset(0, 8)),
  ];
  static const List<BoxShadow> primaryGlowShadows = [
    BoxShadow(color: shadowAccentGlow, blurRadius: 16, offset: Offset(0, 6)),
    BoxShadow(color: shadowAmbient, blurRadius: 10, offset: Offset(0, 4)),
  ];
  static const List<BoxShadow> proGlowShadows = [
    BoxShadow(color: shadowProGlow, blurRadius: 16, offset: Offset(0, 6)),
    BoxShadow(color: shadowAmbient, blurRadius: 10, offset: Offset(0, 4)),
  ];

  // Motion
  static const Duration fastMotion = Duration(milliseconds: 160);
  static const Duration autoLockDelay = Duration(milliseconds: 2000);
  static const Duration holdToUnlockDuration = Duration(milliseconds: 1500);
}
