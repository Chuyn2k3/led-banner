import 'package:flutter/material.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

@immutable
final class StudioThemeExtension extends ThemeExtension<StudioThemeExtension> {
  const StudioThemeExtension({
    required this.canvasPureBlack,
    required this.surfacePrimary,
    required this.surfaceElevated,
    required this.surfaceControl,
    required this.borderHairline,
    required this.borderActive,
    required this.textPrimary,
    required this.textSecondary,
    required this.actionPrimaryBg,
    required this.actionPrimaryFg,
    required this.accentSignal,
    required this.accentSurfaceTint,
    required this.accentPro,
    required this.accentProFg,
    required this.accentProTint,
    required this.shadowAmbient,
    required this.shadowAccentGlow,
    required this.shadowProGlow,
  });

  static const StudioThemeExtension dark = StudioThemeExtension(
    canvasPureBlack: StudioTokens.canvasPureBlack,
    surfacePrimary: StudioTokens.surfacePrimary,
    surfaceElevated: StudioTokens.surfaceElevated,
    surfaceControl: StudioTokens.surfaceControl,
    borderHairline: StudioTokens.borderHairline,
    borderActive: StudioTokens.borderActive,
    textPrimary: StudioTokens.textPrimary,
    textSecondary: StudioTokens.textSecondary,
    actionPrimaryBg: StudioTokens.actionPrimaryBg,
    actionPrimaryFg: StudioTokens.actionPrimaryFg,
    accentSignal: StudioTokens.accentSignal,
    accentSurfaceTint: StudioTokens.accentSurfaceTint,
    accentPro: StudioTokens.accentPro,
    accentProFg: StudioTokens.accentProFg,
    accentProTint: StudioTokens.accentProTint,
    shadowAmbient: StudioTokens.shadowAmbient,
    shadowAccentGlow: StudioTokens.shadowAccentGlow,
    shadowProGlow: StudioTokens.shadowProGlow,
  );

  final Color canvasPureBlack;
  final Color surfacePrimary;
  final Color surfaceElevated;
  final Color surfaceControl;
  final Color borderHairline;
  final Color borderActive;
  final Color textPrimary;
  final Color textSecondary;
  final Color actionPrimaryBg;
  final Color actionPrimaryFg;
  final Color accentSignal;
  final Color accentSurfaceTint;
  final Color accentPro;
  final Color accentProFg;
  final Color accentProTint;
  final Color shadowAmbient;
  final Color shadowAccentGlow;
  final Color shadowProGlow;

  static StudioThemeExtension of(BuildContext context) {
    final ext = Theme.of(context).extension<StudioThemeExtension>();
    assert(ext != null, 'StudioThemeExtension missing from ThemeData');
    return ext!;
  }

  Duration motionOf(BuildContext context, Duration normal) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
  }

  @override
  StudioThemeExtension copyWith({
    Color? canvasPureBlack,
    Color? surfacePrimary,
    Color? surfaceElevated,
    Color? surfaceControl,
    Color? borderHairline,
    Color? borderActive,
    Color? textPrimary,
    Color? textSecondary,
    Color? actionPrimaryBg,
    Color? actionPrimaryFg,
    Color? accentSignal,
    Color? accentSurfaceTint,
    Color? accentPro,
    Color? accentProFg,
    Color? accentProTint,
    Color? shadowAmbient,
    Color? shadowAccentGlow,
    Color? shadowProGlow,
  }) {
    return StudioThemeExtension(
      canvasPureBlack: canvasPureBlack ?? this.canvasPureBlack,
      surfacePrimary: surfacePrimary ?? this.surfacePrimary,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceControl: surfaceControl ?? this.surfaceControl,
      borderHairline: borderHairline ?? this.borderHairline,
      borderActive: borderActive ?? this.borderActive,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      actionPrimaryBg: actionPrimaryBg ?? this.actionPrimaryBg,
      actionPrimaryFg: actionPrimaryFg ?? this.actionPrimaryFg,
      accentSignal: accentSignal ?? this.accentSignal,
      accentSurfaceTint: accentSurfaceTint ?? this.accentSurfaceTint,
      accentPro: accentPro ?? this.accentPro,
      accentProFg: accentProFg ?? this.accentProFg,
      accentProTint: accentProTint ?? this.accentProTint,
      shadowAmbient: shadowAmbient ?? this.shadowAmbient,
      shadowAccentGlow: shadowAccentGlow ?? this.shadowAccentGlow,
      shadowProGlow: shadowProGlow ?? this.shadowProGlow,
    );
  }

  @override
  StudioThemeExtension lerp(
    covariant ThemeExtension<StudioThemeExtension>? other,
    double t,
  ) {
    if (other is! StudioThemeExtension) return this;
    return StudioThemeExtension(
      canvasPureBlack: Color.lerp(canvasPureBlack, other.canvasPureBlack, t) ??
          canvasPureBlack,
      surfacePrimary:
          Color.lerp(surfacePrimary, other.surfacePrimary, t) ?? surfacePrimary,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t) ??
          surfaceElevated,
      surfaceControl:
          Color.lerp(surfaceControl, other.surfaceControl, t) ?? surfaceControl,
      borderHairline:
          Color.lerp(borderHairline, other.borderHairline, t) ?? borderHairline,
      borderActive:
          Color.lerp(borderActive, other.borderActive, t) ?? borderActive,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      actionPrimaryBg: Color.lerp(actionPrimaryBg, other.actionPrimaryBg, t) ??
          actionPrimaryBg,
      actionPrimaryFg: Color.lerp(actionPrimaryFg, other.actionPrimaryFg, t) ??
          actionPrimaryFg,
      accentSignal:
          Color.lerp(accentSignal, other.accentSignal, t) ?? accentSignal,
      accentSurfaceTint:
          Color.lerp(accentSurfaceTint, other.accentSurfaceTint, t) ??
              accentSurfaceTint,
      accentPro: Color.lerp(accentPro, other.accentPro, t) ?? accentPro,
      accentProFg: Color.lerp(accentProFg, other.accentProFg, t) ?? accentProFg,
      accentProTint:
          Color.lerp(accentProTint, other.accentProTint, t) ?? accentProTint,
      shadowAmbient:
          Color.lerp(shadowAmbient, other.shadowAmbient, t) ?? shadowAmbient,
      shadowAccentGlow:
          Color.lerp(shadowAccentGlow, other.shadowAccentGlow, t) ??
              shadowAccentGlow,
      shadowProGlow:
          Color.lerp(shadowProGlow, other.shadowProGlow, t) ?? shadowProGlow,
    );
  }
}

ThemeData buildStudioDarkTheme() {
  const colorScheme = ColorScheme.dark(
    surface: StudioTokens.surfacePrimary,
    primary: StudioTokens.actionPrimaryBg,
    // ignore: avoid_redundant_argument_values, keeps semantic token bound if value changes
    onPrimary: StudioTokens.actionPrimaryFg,
    secondary: StudioTokens.accentSignal,
    onSecondary: StudioTokens.actionPrimaryFg,
    onSurface: StudioTokens.textPrimary,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: StudioTokens.surfacePrimary,
    colorScheme: colorScheme,
    extensions: const [StudioThemeExtension.dark],
  );
}
