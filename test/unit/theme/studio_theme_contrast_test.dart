import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

double _channelLinear(int c) {
  final s = c / 255.0;
  return s <= 0.03928
      ? s / 12.92
      : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
}

double _relativeLuminance(Color color) {
  return 0.2126 * _channelLinear(color.red) +
      0.7152 * _channelLinear(color.green) +
      0.0722 * _channelLinear(color.blue);
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final bright = math.max(l1, l2);
  final dark = math.min(l1, l2);
  return (bright + 0.05) / (dark + 0.05);
}

void main() {
  group('iOS Clean Dark Studio Tokens', () {
    test(
      'primary and secondary text meet WCAG AA (>= 4.5:1) on dark surfaces',
      () {
        expect(
          _contrastRatio(
            StudioTokens.textPrimary,
            StudioTokens.surfacePrimary,
          ),
          greaterThanOrEqualTo(12.0),
        );
        expect(
          _contrastRatio(
            StudioTokens.textPrimary,
            StudioTokens.surfaceElevated,
          ),
          greaterThanOrEqualTo(11.0),
        );
        expect(
          _contrastRatio(
            StudioTokens.textSecondary,
            StudioTokens.surfacePrimary,
          ),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(
            StudioTokens.actionPrimaryFg,
            StudioTokens.actionPrimaryBg,
          ),
          greaterThanOrEqualTo(12.0),
        );
        expect(
          _contrastRatio(
            StudioTokens.accentProFg,
            StudioTokens.accentPro,
          ),
          greaterThanOrEqualTo(10.0),
        );
      },
    );

    test('buildStudioDarkTheme registers StudioThemeExtension', () {
      final theme = buildStudioDarkTheme();
      final ext = theme.extension<StudioThemeExtension>();
      expect(ext, isNotNull);
      expect(ext!.canvasPureBlack, const Color(0xFF000000));
      expect(ext.accentSignal, StudioTokens.accentSignal);
      expect(ext.accentPro, StudioTokens.accentPro);
    });
  });
}
