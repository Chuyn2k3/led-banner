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
    );
  }

  @override
  StudioThemeExtension lerp(
    covariant ThemeExtension<StudioThemeExtension>? other,
    double t,
  ) {
    if (other is! StudioThemeExtension) return this;
    return StudioThemeExtension(
      canvasPureBlack: Color.lerp(canvasPureBlack, other.canvasPureBlack, t)!,
      surfacePrimary: Color.lerp(surfacePrimary, other.surfacePrimary, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceControl: Color.lerp(surfaceControl, other.surfaceControl, t)!,
      borderHairline: Color.lerp(borderHairline, other.borderHairline, t)!,
      borderActive: Color.lerp(borderActive, other.borderActive, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      actionPrimaryBg: Color.lerp(actionPrimaryBg, other.actionPrimaryBg, t)!,
      actionPrimaryFg: Color.lerp(actionPrimaryFg, other.actionPrimaryFg, t)!,
      accentSignal: Color.lerp(accentSignal, other.accentSignal, t)!,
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
    onSecondary: StudioTokens.textPrimary,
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
