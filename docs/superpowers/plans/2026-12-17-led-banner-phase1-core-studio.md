# LED Banner Pro Studio (Phase 1: Core Optical Engine, Clean iOS Studio & Stage Player) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a working, shippable Phase 1 Flutter application for iOS and Android featuring the iOS Clean Dark Studio design system (zero UI emojis), a 120fps 2-Pass Impeller Fragment Shader LED engine (`RGB Matrix`, `Split-Flap`, `Neon Tube`, `Dot Mask`), `SmartDistanceCalculator` (`3m / 15m / 40m`), `Mirror HUD`, a 2-second-launch portrait `StudioScreen`, and a landscape fullscreen `StagePlayerScreen` with `Stage Touch-Lock` and physical `Cue-List` controls (Volume buttons and Wrist Shake).

**Architecture:** Single-package Feature-First Layered MVVM Flutter app using `flutter_riverpod` (`Notifier` over immutable state), `go_router`, `gen-l10n` (`app_en.arb` / `app_vi.arb`), and injected hardware gateways (`DisplayHardwareGateway`, `HardwareInputGateway`, `Clock`). Text/Unicode glyphs are rasterized only when content changes into a cached low-resolution `ui.Image` (`GlyphMatrixRasterizer`) and sampled every frame on the GPU via 4 unified-signature GLSL Fragment Shaders (with a deterministic Canvas fallback for headless widget tests).

**Tech Stack:** Flutter 3.24.4 / Dart 3.5.4, `flutter_riverpod: ^2.6.1`, `go_router: ^14.3.0`, `clock: ^1.1.1`, `flutter_localizations` + `intl`, Impeller GLSL Fragment Shaders (`#include <flutter/runtime_effect.glsl>`), `very_good_analysis: ^6.0.0`.

**Multi-Plan Roadmap (from Spec Section 7):**
- **Plan 1 (this file):** Core App, Clean iOS Dark Studio Theme, 2-Pass 120fps Optical Shaders, Smart Distance Auto-Tune, Mirror HUD, Portrait Studio & Landscape Stage Player (Touch-Lock + Physical Cue-List).
- **Plan 2 (next):** Audio Beat-Reactive RAM DSP (`Biquad` Low-Pass + Tap-Tempo fallback) & Offline Multi-Phone Crowd-Sync (BLE Time Ping-Pong + Optical Dynamic QR).
- **Plan 3 (final):** Drift SQLite Presets/Templates, Hardware `720p/1080p 60fps` MP4 Video Export & Freemium Pro Monetization (Lifetime IAP + Preloaded 24h Rewarded Ad).

---

## File Structure Map

- `pubspec.yaml` — Dependencies, SDK constraints (`^3.5.0`), `generate: true` for l10n, and 4 fragment shader declarations.
- `analysis_options.yaml` — `very_good_analysis` with `strict-casts` and `strict-raw-types`.
- `l10n.yaml`, `lib/l10n/app_en.arb`, `lib/l10n/app_vi.arb` — Non-nullable localized strings with zero emojis in UI chrome.
- `lib/core/result/result.dart` — `sealed class Result<T, F extends Failure>`, `Ok`, `Err`, and `Failure`.
- `lib/core/clock/clock_provider.dart` — Riverpod `Provider<Clock>` seam.
- `lib/theme/studio_tokens.dart` — Primitive & semantic colors, spacing, radii, and animation durations for iOS Clean Dark Studio.
- `lib/theme/studio_theme_extension.dart` — `StudioThemeExtension`, `buildStudioDarkTheme()`, and WCAG contrast helpers.
- `lib/features/led_engine/domain/banner_config.dart` — Immutable `BannerConfig`, `CueItem`, `LedSurfaceType`, `DotMaskShape`, `ScrollDirection`, `DistancePreset`.
- `lib/features/led_engine/domain/smart_distance_calculator.dart` — Pure calculator mapping `DistancePreset` + `BannerConfig` to `ResolvedMatrixMetrics`.
- `shaders/rgb_matrix.frag` — SMD diode grid + Gaussian sub-pixel optical bloom + dark grille.
- `shaders/split_flap.frag` — Mechanical airport split-flap board with hinge shadow and flap transition.
- `shaders/neon_tube.frag` — Dual-layer hot core + gas glow shader.
- `shaders/shaped_dot.frag` — 2D SDF diamond, 5-point star, and heart pixel masks.
- `lib/features/led_engine/rendering/shader_bundle.dart` — Loads and caches `ui.FragmentProgram` instances.
- `lib/features/led_engine/rendering/glyph_matrix_rasterizer.dart` — Caches low-resolution `ui.Image` of Unicode/Vietnamese text matching `matrixRows`.
- `lib/features/led_engine/presentation/optical_led_painter.dart` — Immutable `OpticalLedScene` and `OpticalLedPainter` driving unified shader uniforms + headless test fallback.
- `lib/features/led_engine/presentation/optical_led_view.dart` — `Ticker`-driven widget feeding scroll offset into `OpticalLedPainter` with `Semantics`.
- `lib/services/display/display_hardware_gateway.dart` — Interface + platform channel/system implementation + `FakeDisplayHardwareGateway` for orientation, brightness, and wakelock.
- `lib/services/input/hardware_input_gateway.dart` — Interface + `ShakeDetectorMath` (`14.0 m/s²`, `800ms` cooldown) + `FakeHardwareInputGateway` for volume buttons and wrist shake.
- `lib/features/stage_player/presentation/touch_lock_controller.dart` — Pure timer/progress state controller (`2000ms` idle auto-lock, `1500ms` continuous hold unlock).
- `lib/features/stage_player/presentation/stage_player_notifier.dart` — Manages active cue index, physical cue events, touch lock, and lifecycle hardware restoration.
- `lib/features/stage_player/presentation/stage_player_screen.dart` — Fullscreen OLED `#000000` landscape display with touch-lock shield and minimal monochrome HUD.
- `lib/features/led_engine/presentation/banner_session_notifier.dart` — `Notifier<BannerConfig>` owning live banner edits and cue list mutations shared downward to `studio` and `stage_player`.
- `lib/features/studio/presentation/widgets/studio_quick_strip.dart` — Clean iOS pills for `3m / 15m / 40m`, `Beat`, and `Mirror`.
- `lib/features/studio/presentation/widgets/studio_control_card.dart` — 3-segment iOS control card (`Surface`, `Cue List`, `Sync` placeholder hook for Phase 2).
- `lib/features/studio/presentation/studio_screen.dart` — 2-second launch-to-display portrait screen.
- `lib/routing/app_router.dart`, `lib/app.dart`, `lib/bootstrap.dart`, `lib/main.dart` — App routing, global error handlers, and composition root.

---

### Task 1: Scaffold Flutter Project, Localization & Strict Lint Floor

**Files:**
- Create: `pubspec.yaml`
- Create: `analysis_options.yaml`
- Create: `l10n.yaml`
- Create: `lib/l10n/app_en.arb`
- Create: `lib/l10n/app_vi.arb`
- Create: `shaders/rgb_matrix.frag` (stub compiled in Task 1, completed in Task 5)
- Create: `shaders/split_flap.frag` (stub compiled in Task 1, completed in Task 5)
- Create: `shaders/neon_tube.frag` (stub compiled in Task 1, completed in Task 5)
- Create: `shaders/shaped_dot.frag` (stub compiled in Task 1, completed in Task 5)

- [ ] **Step 1: Initialize platform folders without overwriting git files**

Run:
```bash
flutter create --project-name led_banner_studio --org com.ledstudio.app --platforms ios,android .
rm -f test/widget_test.dart
```
Expected: Platform directories `ios/` and `android/` created cleanly.

- [ ] **Step 2: Replace `pubspec.yaml`, `analysis_options.yaml`, `.gitignore`, and `l10n.yaml`**

Write `.gitignore`:
```gitignore
.DS_Store
.dart_tool/
.flutter-plugins
.flutter-plugins-dependencies
.packages
.pub-cache/
.pub/
build/
.superpowers/
ios/Pods/
ios/.symlinks/
android/.gradle/
android/local.properties
```

Write `pubspec.yaml`:
```yaml
name: led_banner_studio
description: Clean iOS Dark Studio LED Banner with 120fps Optical Shaders.
publish_to: "none"
version: 0.1.0+1

environment:
  sdk: ^3.5.0
  flutter: ">=3.24.0"

dependencies:
  clock: ^1.1.1
  cupertino_icons: ^1.0.8
  flutter:
    sdk: flutter
  flutter_localizations:
    sdk: flutter
  flutter_riverpod: ^2.6.1
  go_router: ^14.3.0
  intl: any

dev_dependencies:
  flutter_test:
    sdk: flutter
  very_good_analysis: ^6.0.0

flutter:
  generate: true
  uses-material-design: true
  shaders:
    - shaders/rgb_matrix.frag
    - shaders/split_flap.frag
    - shaders/neon_tube.frag
    - shaders/shaped_dot.frag
```

Write `analysis_options.yaml`:
```yaml
include: package:very_good_analysis/analysis_options.yaml

analyzer:
  language:
    strict-casts: true
    strict-raw-types: true
  exclude:
    - "**/*.g.dart"
    - "lib/l10n/generated/**"

linter:
  rules:
    public_member_api_docs: false
    lines_longer_than_80_chars: false
```

Write `l10n.yaml`:
```yaml
arb-dir: lib/l10n
template-arb-file: app_en.arb
output-localization-file: app_localizations.dart
output-dir: lib/l10n/generated
synthetic-package: false
nullable-getter: false
```

- [ ] **Step 3: Write minimal valid shader stubs and ARB localization files**

Write `shaders/rgb_matrix.frag`, `shaders/split_flap.frag`, `shaders/neon_tube.frag`, and `shaders/shaped_dot.frag` with this minimal valid Flutter runtime effect stub so `flutter pub get` succeeds immediately:
```glsl
#version 460 core
#include <flutter/runtime_effect.glsl>

out vec4 fragColor;

void main() {
  fragColor = vec4(0.0, 0.0, 0.0, 1.0);
}
```

Write `lib/l10n/app_en.arb`:
```json
{
  "@@locale": "en",
  "appTitle": "LED Studio",
  "presetsAction": "Presets",
  "proBadge": "PRO",
  "messagePlaceholder": "Enter banner message",
  "displayAction": "Display",
  "distanceNear": "3m",
  "distanceMedium": "15m",
  "distanceFar": "40m",
  "distanceCustom": "Custom",
  "beatToggle": "Beat",
  "mirrorToggle": "Mirror",
  "tabSurface": "Surface",
  "tabCueList": "Cue List",
  "tabSync": "Sync",
  "surfaceRgbMatrix": "RGB Matrix",
  "surfaceSplitFlap": "Split-Flap",
  "surfaceNeonTube": "Neon Tube",
  "surfaceDotMask": "Dot Mask",
  "shapeDiamond": "Diamond",
  "shapeStar": "Star",
  "shapeHeart": "Heart",
  "directionLeft": "Left",
  "directionRight": "Right",
  "directionUp": "Up",
  "directionDown": "Down",
  "directionStatic": "Static",
  "speedLabel": "Speed",
  "densityLabel": "Density",
  "colorLabel": "Color",
  "addCueAction": "Add Cue",
  "cueIndexBadge": "Cue {current} of {total}",
  "@cueIndexBadge": {
    "placeholders": {
      "current": { "type": "int" },
      "total": { "type": "int" }
    }
  },
  "holdToUnlockHint": "Hold 1.5s to unlock",
  "lockNowAction": "Lock",
  "exitStageAction": "Done",
  "nextCueAction": "Next",
  "prevCueAction": "Prev",
  "syncPhaseTwoNotice": "Multi-device offline Crowd-Sync activates in Phase 2.",
  "ledPreviewSemantics": "LED banner preview: {text}",
  "@ledPreviewSemantics": {
    "placeholders": {
      "text": { "type": "String" }
    }
  }
}
```

Write `lib/l10n/app_vi.arb`:
```json
{
  "@@locale": "vi",
  "appTitle": "LED Studio",
  "presetsAction": "Mẫu lưu",
  "proBadge": "PRO",
  "messagePlaceholder": "Nhập nội dung chữ LED",
  "displayAction": "Trình chiếu",
  "distanceNear": "3m",
  "distanceMedium": "15m",
  "distanceFar": "40m",
  "distanceCustom": "Tùy chỉnh",
  "beatToggle": "Nhịp nhạc",
  "mirrorToggle": "Lật gương",
  "tabSurface": "Bề mặt",
  "tabCueList": "Danh sách câu",
  "tabSync": "Ghép máy",
  "surfaceRgbMatrix": "RGB Matrix",
  "surfaceSplitFlap": "Bảng lật",
  "surfaceNeonTube": "Ống Neon",
  "surfaceDotMask": "Hạt hình học",
  "shapeDiamond": "Hình thoi",
  "shapeStar": "Ngôi sao",
  "shapeHeart": "Trái tim",
  "directionLeft": "Trái",
  "directionRight": "Phải",
  "directionUp": "Lên",
  "directionDown": "Xuống",
  "directionStatic": "Đứng yên",
  "speedLabel": "Tốc độ",
  "densityLabel": "Mật độ",
  "colorLabel": "Màu sắc",
  "addCueAction": "Thêm câu",
  "cueIndexBadge": "Câu {current}/{total}",
  "holdToUnlockHint": "Giữ 1.5s để mở khóa",
  "lockNowAction": "Khóa",
  "exitStageAction": "Xong",
  "nextCueAction": "Tiếp",
  "prevCueAction": "Lùi",
  "syncPhaseTwoNotice": "Đồng bộ nhiều máy không cần mạng sẽ mở ở Chặng 2.",
  "ledPreviewSemantics": "Khung xem trước bảng LED: {text}"
}
```

Write temporary clean `lib/main.dart` so analyzer runs cleanly:
```dart
import 'package:flutter/widgets.dart';

void main() {
  runApp(const SizedBox.shrink());
}
```

- [ ] **Step 4: Resolve dependencies, generate localizations, and verify analyzer**

Run:
```bash
flutter pub get
flutter gen-l10n
dart analyze --fatal-infos
```
Expected: `No issues found!`

- [ ] **Step 5: Commit scaffold**

```bash
git add .
git commit -m "chore: scaffold Flutter project with strict lints, l10n, and shader entries"
```

---

### Task 2: Typed `Result<T, F>` Spine & Injected `Clock`

**Files:**
- Create: `lib/core/result/result.dart`
- Create: `lib/core/clock/clock_provider.dart`
- Test: `test/unit/core/result_test.dart`

- [ ] **Step 1: Write failing unit test for `Result` and `clockProvider`**

Write `test/unit/core/result_test.dart`:
```dart
import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';

final class _SampleFailure extends Failure {
  const _SampleFailure() : super('sample_error');
}

void main() {
  group('Result', () {
    test('switches exhaustively over Ok and Err', () {
      const Result<int, _SampleFailure> ok = Ok(42);
      const Result<int, _SampleFailure> err = Err(_SampleFailure());

      final okLabel = switch (ok) {
        Ok(:final value) => 'val:$value',
        Err(:final failure) => failure.code,
      };
      final errLabel = switch (err) {
        Ok(:final value) => 'val:$value',
        Err(:final failure) => failure.code,
      };

      expect(okLabel, 'val:42');
      expect(errLabel, 'sample_error');
    });

    test('clockProvider uses injected fake clock when overridden', () {
      final fixed = Clock.fixed(DateTime.utc(2026, 12, 17, 10));
      final container = ProviderContainer(
        overrides: [clockProvider.overrideWithValue(fixed)],
      );
      addTearDown(container.dispose);

      expect(container.read(clockProvider).now(), DateTime.utc(2026, 12, 17, 10));
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/unit/core/result_test.dart`
Expected: FAIL with missing imports `clock_provider.dart` and `result.dart`.

- [ ] **Step 3: Implement `result.dart` and `clock_provider.dart`**

Write `lib/core/result/result.dart`:
```dart
import 'package:flutter/foundation.dart';

@immutable
abstract base class Failure {
  const Failure(this.code);

  final String code;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Failure && runtimeType == other.runtimeType && code == other.code;

  @override
  int get hashCode => Object.hash(runtimeType, code);
}

@immutable
sealed class Result<T, F extends Failure> {
  const Result();
}

final class Ok<T, F extends Failure> extends Result<T, F> {
  const Ok(this.value);

  final T value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Ok<T, F> && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

final class Err<T, F extends Failure> extends Result<T, F> {
  const Err(this.failure);

  final F failure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Err<T, F> && other.failure == failure;

  @override
  int get hashCode => failure.hashCode;
}
```

Write `lib/core/clock/clock_provider.dart`:
```dart
import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final clockProvider = Provider<Clock>((ref) => const Clock());
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/unit/core/result_test.dart`
Expected: PASS (`All tests passed!`).

- [ ] **Step 5: Commit**

```bash
git add lib/core/ test/unit/core/result_test.dart
git commit -m "feat: add typed Result/Failure spine and injected clock provider"
```

---

### Task 3: iOS Clean Dark Studio Design System & WCAG Contrast Verification

**Files:**
- Create: `lib/theme/studio_tokens.dart`
- Create: `lib/theme/studio_theme_extension.dart`
- Test: `test/unit/theme/studio_theme_contrast_test.dart`

- [ ] **Step 1: Write failing WCAG contrast & theme extension test**

Write `test/unit/theme/studio_theme_contrast_test.dart`:
```dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

double _channelLinear(int c) {
  final s = c / 255.0;
  return s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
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
    test('primary and secondary text meet WCAG AA (>= 4.5:1) on dark surfaces', () {
      expect(
        _contrastRatio(StudioTokens.textPrimary, StudioTokens.surfacePrimary),
        greaterThanOrEqualTo(12.0),
      );
      expect(
        _contrastRatio(StudioTokens.textPrimary, StudioTokens.surfaceElevated),
        greaterThanOrEqualTo(11.0),
      );
      expect(
        _contrastRatio(StudioTokens.textSecondary, StudioTokens.surfacePrimary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(StudioTokens.actionPrimaryFg, StudioTokens.actionPrimaryBg),
        greaterThanOrEqualTo(15.0),
      );
    });

    test('buildStudioDarkTheme registers StudioThemeExtension', () {
      final theme = buildStudioDarkTheme();
      final ext = theme.extension<StudioThemeExtension>();
      expect(ext, isNotNull);
      expect(ext!.canvasPureBlack, const Color(0xFF000000));
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/unit/theme/studio_theme_contrast_test.dart`
Expected: FAIL with missing `studio_tokens.dart` and `studio_theme_extension.dart`.

- [ ] **Step 3: Implement `studio_tokens.dart` and `studio_theme_extension.dart`**

Write `lib/theme/studio_tokens.dart`:
```dart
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
```

Write `lib/theme/studio_theme_extension.dart`:
```dart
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
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/unit/theme/studio_theme_contrast_test.dart`
Expected: PASS (`All tests passed!`).

- [ ] **Step 5: Commit**

```bash
git add lib/theme/ test/unit/theme/studio_theme_contrast_test.dart
git commit -m "feat: add iOS Clean Dark Studio design system tokens and contrast test"
```

---

### Task 4: LED Domain Models & `SmartDistanceCalculator`

**Files:**
- Create: `lib/features/led_engine/domain/banner_config.dart`
- Create: `lib/features/led_engine/domain/smart_distance_calculator.dart`
- Test: `test/unit/led_engine/smart_distance_calculator_test.dart`

- [ ] **Step 1: Write failing unit tests for `BannerConfig` and `SmartDistanceCalculator`**

Write `test/unit/led_engine/smart_distance_calculator_test.dart`:
```dart
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';

void main() {
  group('SmartDistanceCalculator', () {
    test('maps near3m, medium15m, and far40m to deterministic matrix rows and speeds', () {
      final base = BannerConfig.initial();

      final near = SmartDistanceCalculator.resolve(
        base.copyWith(distancePreset: DistancePreset.near3m),
      );
      expect(near.matrixRows, 32);
      expect(near.velocityDpPerSec, 140);
      expect(near.effectiveBackgroundColor, base.backgroundColor);

      final medium = SmartDistanceCalculator.resolve(
        base.copyWith(distancePreset: DistancePreset.medium15m),
      );
      expect(medium.matrixRows, 20);
      expect(medium.velocityDpPerSec, 220);

      final far = SmartDistanceCalculator.resolve(
        base.copyWith(
          distancePreset: DistancePreset.far40m,
          backgroundColor: const Color(0xFF1A1A24),
        ),
      );
      expect(far.matrixRows, 12);
      expect(far.velocityDpPerSec, 300);
      expect(far.effectiveBackgroundColor, const Color(0xFF000000));
    });

    test('forces pure black OLED background whenever isMirrored is true', () {
      final mirrored = BannerConfig.initial().copyWith(
        distancePreset: DistancePreset.near3m,
        backgroundColor: const Color(0xFF202030),
        isMirrored: true,
      );

      final metrics = SmartDistanceCalculator.resolve(mirrored);
      expect(metrics.effectiveBackgroundColor, const Color(0xFF000000));
    });

    test('uses customMatrixRows and customVelocityDpPerSec in custom preset', () {
      final custom = BannerConfig.initial().copyWith(
        distancePreset: DistancePreset.custom,
        customMatrixRows: 26,
        customVelocityDpPerSec: 185,
      );

      final metrics = SmartDistanceCalculator.resolve(custom);
      expect(metrics.matrixRows, 26);
      expect(metrics.velocityDpPerSec, 185);
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/unit/led_engine/smart_distance_calculator_test.dart`
Expected: FAIL with missing `banner_config.dart` and `smart_distance_calculator.dart`.

- [ ] **Step 3: Implement `banner_config.dart` and `smart_distance_calculator.dart`**

Write `lib/features/led_engine/domain/banner_config.dart`:
```dart
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

enum LedSurfaceType { rgbMatrix, splitFlap, neonTube, dotMask }

enum DotMaskShape { diamond, star, heart }

enum ScrollDirection { left, right, up, down, staticCenter }

enum DistancePreset { near3m, medium15m, far40m, custom }

@immutable
final class CueItem {
  const CueItem({
    required this.id,
    required this.text,
  });

  final String id;
  final String text;

  CueItem copyWith({String? id, String? text}) {
    return CueItem(
      id: id ?? this.id,
      text: text ?? this.text,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CueItem && other.id == id && other.text == text;

  @override
  int get hashCode => Object.hash(id, text);
}

@immutable
final class BannerConfig {
  const BannerConfig({
    required this.cues,
    required this.activeCueIndex,
    required this.surfaceType,
    required this.dotMaskShape,
    required this.scrollDirection,
    required this.distancePreset,
    required this.customMatrixRows,
    required this.customVelocityDpPerSec,
    required this.primaryColor,
    required this.secondaryColor,
    required this.backgroundColor,
    required this.isMirrored,
    required this.isBeatReactive,
    required this.isWristShakeEnabled,
  });

  factory BannerConfig.initial() {
    return const BannerConfig(
      cues: [CueItem(id: 'cue-1', text: 'WELCOME')],
      activeCueIndex: 0,
      surfaceType: LedSurfaceType.rgbMatrix,
      dotMaskShape: DotMaskShape.diamond,
      scrollDirection: ScrollDirection.left,
      distancePreset: DistancePreset.medium15m,
      customMatrixRows: 20,
      customVelocityDpPerSec: 220,
      primaryColor: Color(0xFFFFFFFF),
      secondaryColor: Color(0xFF00F0FF),
      backgroundColor: Color(0xFF000000),
      isMirrored: false,
      isBeatReactive: false,
      isWristShakeEnabled: true,
    );
  }

  final List<CueItem> cues;
  final int activeCueIndex;
  final LedSurfaceType surfaceType;
  final DotMaskShape dotMaskShape;
  final ScrollDirection scrollDirection;
  final DistancePreset distancePreset;
  final int customMatrixRows;
  final double customVelocityDpPerSec;
  final Color primaryColor;
  final Color secondaryColor;
  final Color backgroundColor;
  final bool isMirrored;
  final bool isBeatReactive;
  final bool isWristShakeEnabled;

  String get activeText {
    if (cues.isEmpty) return '';
    final clamped = activeCueIndex.clamp(0, cues.length - 1);
    return cues[clamped].text;
  }

  BannerConfig copyWith({
    List<CueItem>? cues,
    int? activeCueIndex,
    LedSurfaceType? surfaceType,
    DotMaskShape? dotMaskShape,
    ScrollDirection? scrollDirection,
    DistancePreset? distancePreset,
    int? customMatrixRows,
    double? customVelocityDpPerSec,
    Color? primaryColor,
    Color? secondaryColor,
    Color? backgroundColor,
    bool? isMirrored,
    bool? isBeatReactive,
    bool? isWristShakeEnabled,
  }) {
    return BannerConfig(
      cues: cues ?? this.cues,
      activeCueIndex: activeCueIndex ?? this.activeCueIndex,
      surfaceType: surfaceType ?? this.surfaceType,
      dotMaskShape: dotMaskShape ?? this.dotMaskShape,
      scrollDirection: scrollDirection ?? this.scrollDirection,
      distancePreset: distancePreset ?? this.distancePreset,
      customMatrixRows: customMatrixRows ?? this.customMatrixRows,
      customVelocityDpPerSec:
          customVelocityDpPerSec ?? this.customVelocityDpPerSec,
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      isMirrored: isMirrored ?? this.isMirrored,
      isBeatReactive: isBeatReactive ?? this.isBeatReactive,
      isWristShakeEnabled: isWristShakeEnabled ?? this.isWristShakeEnabled,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BannerConfig &&
          listEquals(other.cues, cues) &&
          other.activeCueIndex == activeCueIndex &&
          other.surfaceType == surfaceType &&
          other.dotMaskShape == dotMaskShape &&
          other.scrollDirection == scrollDirection &&
          other.distancePreset == distancePreset &&
          other.customMatrixRows == customMatrixRows &&
          other.customVelocityDpPerSec == customVelocityDpPerSec &&
          other.primaryColor == primaryColor &&
          other.secondaryColor == secondaryColor &&
          other.backgroundColor == backgroundColor &&
          other.isMirrored == isMirrored &&
          other.isBeatReactive == isBeatReactive &&
          other.isWristShakeEnabled == isWristShakeEnabled;

  @override
  int get hashCode => Object.hash(
        Object.hashAll(cues),
        activeCueIndex,
        surfaceType,
        dotMaskShape,
        scrollDirection,
        distancePreset,
        customMatrixRows,
        customVelocityDpPerSec,
        primaryColor,
        secondaryColor,
        backgroundColor,
        isMirrored,
        isBeatReactive,
        isWristShakeEnabled,
      );
}
```

Write `lib/features/led_engine/domain/smart_distance_calculator.dart`:
```dart
import 'package:flutter/painting.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';

final class ResolvedMatrixMetrics {
  const ResolvedMatrixMetrics({
    required this.matrixRows,
    required this.velocityDpPerSec,
    required this.effectiveBackgroundColor,
    required this.fontWeight,
  });

  final int matrixRows;
  final double velocityDpPerSec;
  final Color effectiveBackgroundColor;
  final FontWeight fontWeight;
}

abstract final class SmartDistanceCalculator {
  static const Color _pureBlack = Color(0xFF000000);

  static ResolvedMatrixMetrics resolve(BannerConfig config) {
    final (rows, speed, weight) = switch (config.distancePreset) {
      DistancePreset.near3m => (32, 140.0, FontWeight.w700),
      DistancePreset.medium15m => (20, 220.0, FontWeight.w800),
      DistancePreset.far40m => (12, 300.0, FontWeight.w900),
      DistancePreset.custom => (
          config.customMatrixRows.clamp(10, 48),
          config.customVelocityDpPerSec.clamp(40.0, 500.0),
          FontWeight.w800,
        ),
    };

    final forcePureBlack =
        config.isMirrored || config.distancePreset == DistancePreset.far40m;

    return ResolvedMatrixMetrics(
      matrixRows: rows,
      velocityDpPerSec: speed,
      effectiveBackgroundColor:
          forcePureBlack ? _pureBlack : config.backgroundColor,
      fontWeight: weight,
    );
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/unit/led_engine/smart_distance_calculator_test.dart`
Expected: PASS (`All tests passed!`).

- [ ] **Step 5: Commit**

```bash
git add lib/features/led_engine/domain/ test/unit/led_engine/smart_distance_calculator_test.dart
git commit -m "feat: add immutable BannerConfig and SmartDistanceCalculator"
```


---

### Task 5: 2-Pass Optical LED Engine (4 GLSL Shaders, `GlyphMatrixRasterizer`, `OpticalLedView`)

**Files:**
- Modify: `shaders/rgb_matrix.frag`
- Modify: `shaders/split_flap.frag`
- Modify: `shaders/neon_tube.frag`
- Modify: `shaders/shaped_dot.frag`
- Create: `lib/features/led_engine/rendering/shader_bundle.dart`
- Create: `lib/features/led_engine/rendering/glyph_matrix_rasterizer.dart`
- Create: `lib/features/led_engine/presentation/optical_led_painter.dart`
- Create: `lib/features/led_engine/presentation/optical_led_view.dart`
- Test: `test/widget/led_engine/optical_led_view_test.dart`

- [ ] **Step 1: Write failing widget & shader test for `OpticalLedView`**

Write `test/widget/led_engine/optical_led_view_test.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';

void main() {
  group('OpticalLedView', () {
    testWidgets('loads all 4 GLSL fragment shaders and renders with accessible semantics', (tester) async {
      final bundle = await ShaderBundle.load();
      final config = BannerConfig.initial().copyWith(
        cues: const [CueItem(id: '1', text: 'XIN CHÀO VIỆT NAM')],
        isMirrored: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildStudioDarkTheme(),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: 320,
              height: 180,
              child: OpticalLedView(
                config: config,
                shaderBundle: bundle,
                beatLevel: 0.4,
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 32));

      expect(find.byType(OpticalLedView), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('XIN CHÀO VIỆT NAM')),
        findsOneWidget,
      );
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/widget/led_engine/optical_led_view_test.dart`
Expected: FAIL with missing `optical_led_view.dart` and `shader_bundle.dart`.

- [ ] **Step 3: Implement the 4 unified-signature GLSL Fragment Shaders**

All 4 shaders share the exact same 22-float + 1-sampler uniform layout so `OpticalLedPainter` drives every surface cleanly without branching uniform indices:
- `0..1`: `vec2 uResolution`
- `2`: `float uMatrixRows`
- `3..4`: `vec2 uScrollOffset`
- `5`: `float uBeatLevel`
- `6`: `float uMirrorX`
- `7..10`: `vec4 uPrimaryColor`
- `11..14`: `vec4 uSecondaryColor`
- `15..18`: `vec4 uBgColor`
- `19`: `float uExtraParam`
- `20..21`: `vec2 uTexSize`
- Sampler `0`: `sampler2D uGlyphTex`

Write `shaders/rgb_matrix.frag`:
```glsl
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uMatrixRows;
uniform vec2 uScrollOffset;
uniform float uBeatLevel;
uniform float uMirrorX;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uBgColor;
uniform float uExtraParam;
uniform vec2 uTexSize;
uniform sampler2D uGlyphTex;

out vec4 fragColor;

void main() {
  vec2 pos = FlutterFragCoord().xy;
  if (uMirrorX > 0.5) {
    pos.x = uResolution.x - pos.x;
  }

  float cellSize = max(2.0, uResolution.y / max(8.0, uMatrixRows));
  vec2 gridIndex = floor(pos / cellSize);
  vec2 cellLocal = fract(pos / cellSize) - 0.5;

  vec2 sampleCell = gridIndex + uScrollOffset;
  vec2 texUv = vec2(
    fract(sampleCell.x / max(1.0, uTexSize.x)),
    clamp((sampleCell.y + 0.5) / max(1.0, uTexSize.y), 0.0, 1.0)
  );

  float mask = texture(uGlyphTex, texUv).a;
  float gradT = clamp(pos.x / max(1.0, uResolution.x), 0.0, 1.0);
  vec3 ledTint = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, gradT * 0.35);

  float dist = length(cellLocal);
  float diodeCore = smoothstep(0.42, 0.24, dist);
  float bloom = exp(-dist * dist * 7.5) * (0.45 + 0.55 * uBeatLevel);
  float unlit = smoothstep(0.40, 0.32, dist) * 0.035;

  vec3 litColor = ledTint * (diodeCore + bloom) * (1.0 + 0.35 * uBeatLevel);
  vec3 baseColor = uBgColor.rgb + vec3(unlit) + uExtraParam * 0.0;
  fragColor = vec4(mix(baseColor, litColor, mask), 1.0);
}
```

Write `shaders/split_flap.frag`:
```glsl
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uMatrixRows;
uniform vec2 uScrollOffset;
uniform float uBeatLevel;
uniform float uMirrorX;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uBgColor;
uniform float uExtraParam;
uniform vec2 uTexSize;
uniform sampler2D uGlyphTex;

out vec4 fragColor;

void main() {
  vec2 pos = FlutterFragCoord().xy;
  if (uMirrorX > 0.5) {
    pos.x = uResolution.x - pos.x;
  }

  float cellSize = max(2.0, uResolution.y / max(8.0, uMatrixRows));
  vec2 gridIndex = floor(pos / cellSize);
  vec2 cellUv = fract(pos / cellSize);

  vec2 sampleCell = gridIndex + uScrollOffset;
  vec2 texUv = vec2(
    fract(sampleCell.x / max(1.0, uTexSize.x)),
    clamp((sampleCell.y + 0.5) / max(1.0, uTexSize.y), 0.0, 1.0)
  );

  float mask = texture(uGlyphTex, texUv).a;
  float border = step(0.08, cellUv.x) * step(cellUv.x, 0.92) *
                 step(0.08, cellUv.y) * step(cellUv.y, 0.92);
  float splitGap = smoothstep(0.0, 0.05, abs(cellUv.y - 0.5));
  float flapShade = mix(0.86, 1.04, 1.0 - cellUv.y) * (1.0 - 0.25 * uExtraParam);

  vec3 cardDark = mix(uBgColor.rgb, vec3(0.11, 0.11, 0.13), 0.75) * flapShade;
  vec3 glyphBright = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, 0.15) *
                     flapShade * (1.0 + 0.2 * uBeatLevel);
  vec3 tile = mix(cardDark, glyphBright, mask) * border * splitGap;
  fragColor = vec4(tile, 1.0);
}
```

Write `shaders/neon_tube.frag`:
```glsl
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uMatrixRows;
uniform vec2 uScrollOffset;
uniform float uBeatLevel;
uniform float uMirrorX;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uBgColor;
uniform float uExtraParam;
uniform vec2 uTexSize;
uniform sampler2D uGlyphTex;

out vec4 fragColor;

void main() {
  vec2 pos = FlutterFragCoord().xy;
  if (uMirrorX > 0.5) {
    pos.x = uResolution.x - pos.x;
  }

  float cellSize = max(2.0, uResolution.y / max(8.0, uMatrixRows));
  vec2 continuousCell = (pos / cellSize) + uScrollOffset;
  vec2 texUv = vec2(
    fract(continuousCell.x / max(1.0, uTexSize.x)),
    clamp(continuousCell.y / max(1.0, uTexSize.y), 0.0, 1.0)
  );

  float center = texture(uGlyphTex, texUv).a;
  vec2 stepUv = vec2(1.0 / max(1.0, uTexSize.x), 1.0 / max(1.0, uTexSize.y));
  float halo = (
    texture(uGlyphTex, texUv + vec2(stepUv.x, 0.0)).a +
    texture(uGlyphTex, texUv - vec2(stepUv.x, 0.0)).a +
    texture(uGlyphTex, texUv + vec2(0.0, stepUv.y)).a +
    texture(uGlyphTex, texUv - vec2(0.0, stepUv.y)).a
  ) * 0.25;

  float t = clamp(pos.x / max(1.0, uResolution.x), 0.0, 1.0);
  vec3 gasColor = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, t * 0.5);
  vec3 hotCore = vec3(1.0) * smoothstep(0.45, 0.9, center);
  vec3 neon = gasColor * (center * 1.1 + halo * (0.75 + 0.65 * uBeatLevel)) + hotCore * 0.65;
  fragColor = vec4(uBgColor.rgb + neon + uExtraParam * 0.0, 1.0);
}
```

Write `shaders/shaped_dot.frag`:
```glsl
#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uMatrixRows;
uniform vec2 uScrollOffset;
uniform float uBeatLevel;
uniform float uMirrorX;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uBgColor;
uniform float uExtraParam;
uniform vec2 uTexSize;
uniform sampler2D uGlyphTex;

out vec4 fragColor;

float sdDiamond(vec2 p, float r) {
  return (abs(p.x) + abs(p.y)) - r;
}

float sdHeart(vec2 p) {
  p.y = -p.y + 0.12;
  p.x = abs(p.x);
  if (p.y + p.x > 0.35) {
    return length(p - vec2(0.18, 0.27)) - 0.19;
  }
  return length(p - 0.5 * max(p.x + p.y, 0.0)) * sign(p.x - p.y);
}

float sdStar(vec2 p, float r) {
  float angle = atan(p.y, p.x);
  float wave = 0.72 + 0.28 * cos(angle * 5.0);
  return length(p) - r * wave;
}

void main() {
  vec2 pos = FlutterFragCoord().xy;
  if (uMirrorX > 0.5) {
    pos.x = uResolution.x - pos.x;
  }

  float cellSize = max(2.0, uResolution.y / max(8.0, uMatrixRows));
  vec2 gridIndex = floor(pos / cellSize);
  vec2 p = fract(pos / cellSize) - 0.5;

  vec2 sampleCell = gridIndex + uScrollOffset;
  vec2 texUv = vec2(
    fract(sampleCell.x / max(1.0, uTexSize.x)),
    clamp((sampleCell.y + 0.5) / max(1.0, uTexSize.y), 0.0, 1.0)
  );

  float mask = texture(uGlyphTex, texUv).a;
  float d = sdDiamond(p, 0.42);
  if (uExtraParam > 1.5) {
    d = sdHeart(p);
  } else if (uExtraParam > 0.5) {
    d = sdStar(p, 0.42);
  }

  float shapeFill = smoothstep(0.04, -0.04, d);
  float glow = exp(-max(d, 0.0) * 8.0) * (0.25 + 0.45 * uBeatLevel);
  vec3 tint = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, 0.25);
  vec3 lit = tint * (shapeFill + glow) * (1.0 + 0.3 * uBeatLevel);
  fragColor = vec4(mix(uBgColor.rgb, lit, mask), 1.0);
}
```

- [ ] **Step 4: Implement `ShaderBundle`, `GlyphMatrixRasterizer`, `OpticalLedPainter`, and `OpticalLedView`**

Write `lib/features/led_engine/rendering/shader_bundle.dart`:
```dart
import 'dart:ui' as ui;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';

final class ShaderBundle {
  const ShaderBundle({
    required this.rgbMatrix,
    required this.splitFlap,
    required this.neonTube,
    required this.shapedDot,
  });

  final ui.FragmentProgram rgbMatrix;
  final ui.FragmentProgram splitFlap;
  final ui.FragmentProgram neonTube;
  final ui.FragmentProgram shapedDot;

  static Future<ShaderBundle> load() async {
    final results = await Future.wait([
      ui.FragmentProgram.fromAsset('shaders/rgb_matrix.frag'),
      ui.FragmentProgram.fromAsset('shaders/split_flap.frag'),
      ui.FragmentProgram.fromAsset('shaders/neon_tube.frag'),
      ui.FragmentProgram.fromAsset('shaders/shaped_dot.frag'),
    ]);
    return ShaderBundle(
      rgbMatrix: results[0],
      splitFlap: results[1],
      neonTube: results[2],
      shapedDot: results[3],
    );
  }

  ui.FragmentShader shaderFor(LedSurfaceType type) {
    return switch (type) {
      LedSurfaceType.rgbMatrix => rgbMatrix.fragmentShader(),
      LedSurfaceType.splitFlap => splitFlap.fragmentShader(),
      LedSurfaceType.neonTube => neonTube.fragmentShader(),
      LedSurfaceType.dotMask => shapedDot.fragmentShader(),
    };
  }
}

final shaderBundleProvider = Provider<ShaderBundle?>((ref) => null);
```

Write `lib/features/led_engine/rendering/glyph_matrix_rasterizer.dart`:
```dart
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';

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
          color: const Color(0xFFFFFFFF),
          fontSize: safeRows * 0.82,
          fontWeight: fontWeight,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final widthPx = math.max(safeRows * 2, painter.width.ceil());
    final heightPx = safeRows;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final yOffset = (heightPx - painter.height) / 2.0;
    painter.paint(canvas, Offset(0, yOffset));

    final picture = recorder.endRecording();
    final image = await picture.toImage(widthPx, heightPx);
    picture.dispose();

    return RasterizedGlyphStrip(
      image: image,
      widthCells: widthPx,
      heightCells: heightPx,
    );
  }
}
```

Write `lib/features/led_engine/presentation/optical_led_painter.dart`:
```dart
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';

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
    required this.shaderBundle,
  });

  final OpticalLedScene scene;
  final ui.Image? glyphImage;
  final ShaderBundle? shaderBundle;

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
    final bundle = shaderBundle;

    if (image == null || bundle == null) {
      _paintCanvasFallback(canvas, size, rect);
      return;
    }

    final shader = bundle.shaderFor(scene.surfaceType)
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, scene.matrixRows.toDouble())
      ..setFloat(3, scene.scrollCellX)
      ..setFloat(4, scene.scrollCellY)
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
      ..setFloat(19, _extraParam())
      ..setFloat(20, image.width.toDouble())
      ..setFloat(21, image.height.toDouble())
      ..setImageSampler(0, image);

    canvas.drawRect(rect, Paint()..shader = shader);
  }

  void _paintCanvasFallback(Canvas canvas, Size size, Rect rect) {
    canvas.drawRect(rect, Paint()..color = scene.backgroundColor);
    canvas.save();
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
    tp.paint(
      canvas,
      Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OpticalLedPainter oldDelegate) {
    return oldDelegate.scene != scene ||
        oldDelegate.glyphImage != glyphImage ||
        oldDelegate.shaderBundle != shaderBundle;
  }
}
```

Write `lib/features/led_engine/presentation/optical_led_view.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_painter.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';

class OpticalLedView extends StatefulWidget {
  const OpticalLedView({
    required this.config,
    this.shaderBundle,
    this.beatLevel = 0.0,
    super.key,
  });

  final BannerConfig config;
  final ShaderBundle? shaderBundle;
  final double beatLevel;

  @override
  State<OpticalLedView> createState() => _OpticalLedViewState();
}

class _OpticalLedViewState extends State<OpticalLedView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  RasterizedGlyphStrip? _glyphStrip;
  Duration _lastElapsed = Duration.zero;
  double _scrollDp = 0;
  int _rasterEpoch = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    _rerasterizeIfNeeded();
  }

  @override
  void didUpdateWidget(covariant OpticalLedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldMetrics = SmartDistanceCalculator.resolve(oldWidget.config);
    final newMetrics = SmartDistanceCalculator.resolve(widget.config);
    if (oldWidget.config.activeText != widget.config.activeText ||
        oldMetrics.matrixRows != newMetrics.matrixRows ||
        oldMetrics.fontWeight != newMetrics.fontWeight) {
      _rerasterizeIfNeeded();
    }
  }

  Future<void> _rerasterizeIfNeeded() async {
    final epoch = ++_rasterEpoch;
    final metrics = SmartDistanceCalculator.resolve(widget.config);
    final nextStrip = await GlyphMatrixRasterizer.rasterize(
      text: widget.config.activeText,
      matrixRows: metrics.matrixRows,
      fontWeight: metrics.fontWeight,
    );
    if (!mounted || epoch != _rasterEpoch) {
      nextStrip.dispose();
      return;
    }
    final previous = _glyphStrip;
    setState(() {
      _glyphStrip = nextStrip;
    });
    previous?.dispose();
  }

  void _onTick(Duration elapsed) {
    final dtSec = _lastElapsed == Duration.zero
        ? 0.0
        : (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    if (dtSec <= 0 ||
        widget.config.scrollDirection == ScrollDirection.staticCenter) {
      return;
    }
    final metrics = SmartDistanceCalculator.resolve(widget.config);
    setState(() {
      _scrollDp = (_scrollDp + metrics.velocityDpPerSec * dtSec) % 100000.0;
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _glyphStrip?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final metrics = SmartDistanceCalculator.resolve(widget.config);

    return Semantics(
      label: l10n.ledPreviewSemantics(widget.config.activeText),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cellDp = constraints.maxHeight > 0
                ? constraints.maxHeight / metrics.matrixRows
                : 8.0;
            final deltaCells = cellDp > 0 ? _scrollDp / cellDp : 0.0;
            final (cellX, cellY) = switch (widget.config.scrollDirection) {
              ScrollDirection.left => (deltaCells, 0.0),
              ScrollDirection.right => (-deltaCells, 0.0),
              ScrollDirection.up => (0.0, deltaCells),
              ScrollDirection.down => (0.0, -deltaCells),
              ScrollDirection.staticCenter => (0.0, 0.0),
            };

            final scene = OpticalLedScene(
              surfaceType: widget.config.surfaceType,
              dotMaskShape: widget.config.dotMaskShape,
              matrixRows: metrics.matrixRows,
              scrollCellX: cellX,
              scrollCellY: cellY,
              beatLevel: widget.beatLevel,
              isMirrored: widget.config.isMirrored,
              primaryColor: widget.config.primaryColor,
              secondaryColor: widget.config.secondaryColor,
              backgroundColor: metrics.effectiveBackgroundColor,
              flapProgress: 0,
              fallbackText: widget.config.activeText,
            );

            return RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: OpticalLedPainter(
                  scene: scene,
                  glyphImage: _glyphStrip?.image,
                  shaderBundle: widget.shaderBundle,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
```

- [ ] **Step 5: Run test to verify all 4 shaders compile and `OpticalLedView` passes**

Run: `flutter test test/widget/led_engine/optical_led_view_test.dart`
Expected: PASS (`All tests passed!`).

- [ ] **Step 6: Commit**

```bash
git add shaders/ lib/features/led_engine/ test/widget/led_engine/optical_led_view_test.dart
git commit -m "feat: implement 2-pass optical LED engine with 4 Impeller GLSL shaders"
```

---

### Task 6: Hardware Service Seams (`DisplayHardwareGateway` & `HardwareInputGateway`)

**Files:**
- Create: `lib/services/display/display_hardware_gateway.dart`
- Create: `lib/services/input/hardware_input_gateway.dart`
- Test: `test/unit/services/shake_detector_math_test.dart`

- [ ] **Step 1: Write failing unit test for `ShakeDetectorMath` threshold & cooldown**

Write `test/unit/services/shake_detector_math_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';

void main() {
  group('ShakeDetectorMath', () {
    test('triggers above 14.0 m/s^2 and debounces within 800ms window', () {
      final detector = ShakeDetectorMath();

      // Gentle motion below threshold -> false
      expect(
        detector.evaluateSample(ax: 3, ay: 4, az: 2, timestampMs: 1000),
        isFalse,
      );

      // Sharp wrist flick sqrt(10^2 + 11^2 + 2^2) = 15.0 -> true
      expect(
        detector.evaluateSample(ax: 10, ay: 11, az: 2, timestampMs: 1200),
        isTrue,
      );

      // Second spike 400ms later (inside 800ms cooldown) -> false
      expect(
        detector.evaluateSample(ax: 12, ay: 12, az: 3, timestampMs: 1600),
        isFalse,
      );

      // Spike after 800ms cooldown (1200 + 850 = 2050) -> true
      expect(
        detector.evaluateSample(ax: 12, ay: 12, az: 3, timestampMs: 2050),
        isTrue,
      );
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/unit/services/shake_detector_math_test.dart`
Expected: FAIL with missing `hardware_input_gateway.dart`.

- [ ] **Step 3: Implement `DisplayHardwareGateway` and `HardwareInputGateway`**

Write `lib/services/display/display_hardware_gateway.dart`:
```dart
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';

final class DisplayHardwareFailure extends Failure {
  const DisplayHardwareFailure(super.code);
}

abstract interface class DisplayHardwareGateway {
  Future<Result<void, DisplayHardwareFailure>> enterStageFullscreen();
  Future<Result<void, DisplayHardwareFailure>> restoreNormalDisplay();
}

final class SystemDisplayHardwareGateway implements DisplayHardwareGateway {
  static const MethodChannel _channel =
      MethodChannel('com.ledstudio.app/display_hardware');

  @override
  Future<Result<void, DisplayHardwareFailure>> enterStageFullscreen() async {
    try {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      try {
        await _channel.invokeMethod<void>('enterStageMaxBrightnessAndWakelock');
      } on MissingPluginException {
        // Safe graceful no-op when native channel is absent on desktop/simulator.
      }
      return const Ok(null);
    } on PlatformException {
      return const Err(DisplayHardwareFailure('stage_enter_failed'));
    }
  }

  @override
  Future<Result<void, DisplayHardwareFailure>> restoreNormalDisplay() async {
    try {
      try {
        await _channel.invokeMethod<void>('restoreBrightnessAndReleaseWakelock');
      } on MissingPluginException {
        // Safe graceful no-op when native channel is absent.
      }
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
      return const Ok(null);
    } on PlatformException {
      return const Err(DisplayHardwareFailure('stage_restore_failed'));
    }
  }
}

final class FakeDisplayHardwareGateway implements DisplayHardwareGateway {
  bool isStageFullscreenActive = false;
  int enterCallCount = 0;
  int restoreCallCount = 0;

  @override
  Future<Result<void, DisplayHardwareFailure>> enterStageFullscreen() async {
    enterCallCount++;
    isStageFullscreenActive = true;
    return const Ok(null);
  }

  @override
  Future<Result<void, DisplayHardwareFailure>> restoreNormalDisplay() async {
    restoreCallCount++;
    isStageFullscreenActive = false;
    return const Ok(null);
  }
}

final displayHardwareGatewayProvider = Provider<DisplayHardwareGateway>(
  (ref) => throw UnimplementedError('Override displayHardwareGatewayProvider in bootstrap'),
);
```

Write `lib/services/input/hardware_input_gateway.dart`:
```dart
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

sealed class PhysicalCueEvent {
  const PhysicalCueEvent();
}

final class VolumeNextCue extends PhysicalCueEvent {
  const VolumeNextCue();
}

final class VolumePreviousCue extends PhysicalCueEvent {
  const VolumePreviousCue();
}

final class WristShakeNextCue extends PhysicalCueEvent {
  const WristShakeNextCue();
}

final class ShakeDetectorMath {
  ShakeDetectorMath({
    this.thresholdMetersPerSecSq = 14.0,
    this.cooldownMs = 800,
  });

  final double thresholdMetersPerSecSq;
  final int cooldownMs;
  int? _lastTriggeredMs;

  bool evaluateSample({
    required double ax,
    required double ay,
    required double az,
    required int timestampMs,
  }) {
    final magnitude = math.sqrt(ax * ax + ay * ay + az * az);
    if (magnitude < thresholdMetersPerSecSq) return false;

    final last = _lastTriggeredMs;
    if (last != null && (timestampMs - last) < cooldownMs) {
      return false;
    }
    _lastTriggeredMs = timestampMs;
    return true;
  }
}

abstract interface class HardwareInputGateway {
  Stream<PhysicalCueEvent> get events;
  void triggerHapticConfirm();
  void dispose();
}

final class SystemHardwareInputGateway implements HardwareInputGateway {
  SystemHardwareInputGateway() {
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
  }

  final StreamController<PhysicalCueEvent> _controller =
      StreamController<PhysicalCueEvent>.broadcast();

  @override
  Stream<PhysicalCueEvent> get events => _controller.stream;

  bool _onKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey == LogicalKeyboardKey.audioVolumeDown) {
      _controller.add(const VolumeNextCue());
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.audioVolumeUp) {
      _controller.add(const VolumePreviousCue());
      return true;
    }
    return false;
  }

  @override
  void triggerHapticConfirm() {
    unawaited(HapticFeedback.mediumImpact());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    unawaited(_controller.close());
  }
}

final class FakeHardwareInputGateway implements HardwareInputGateway {
  final StreamController<PhysicalCueEvent> _controller =
      StreamController<PhysicalCueEvent>.broadcast();
  int hapticConfirmCount = 0;

  @override
  Stream<PhysicalCueEvent> get events => _controller.stream;

  void emit(PhysicalCueEvent event) {
    _controller.add(event);
  }

  @override
  void triggerHapticConfirm() {
    hapticConfirmCount++;
  }

  @override
  void dispose() {
    unawaited(_controller.close());
  }
}

final hardwareInputGatewayProvider = Provider<HardwareInputGateway>(
  (ref) => throw UnimplementedError('Override hardwareInputGatewayProvider in bootstrap'),
);
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/unit/services/shake_detector_math_test.dart`
Expected: PASS (`All tests passed!`).

- [ ] **Step 5: Commit**

```bash
git add lib/services/ test/unit/services/shake_detector_math_test.dart
git commit -m "feat: add DisplayHardwareGateway and HardwareInputGateway seams"
```


---

### Task 7: Shared `BannerSessionNotifier`, Stage Touch-Lock & `StagePlayerScreen`

**Files:**
- Create: `lib/features/led_engine/presentation/banner_session_notifier.dart`
- Create: `lib/features/stage_player/presentation/touch_lock_controller.dart`
- Create: `lib/features/stage_player/presentation/stage_player_notifier.dart`
- Create: `lib/features/stage_player/presentation/stage_player_screen.dart`
- Test: `test/unit/stage_player/touch_lock_controller_test.dart`
- Test: `test/widget/stage_player/stage_player_screen_test.dart`

- [ ] **Step 1: Write failing unit & widget tests for Touch-Lock, Volume/Shake cues, and Hardware Restore**

Write `test/unit/stage_player/touch_lock_controller_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/stage_player/presentation/touch_lock_controller.dart';

void main() {
  group('TouchLockStatelogic', () {
    test('locks after 2000ms idle, rejects <1500ms hold, unlocks at >=1500ms hold', () {
      var state = const TouchLockState.unlocked();

      // Auto-lock fires
      state = state.lock();
      expect(state.isLocked, isTrue);
      expect(state.showHint, isFalse);

      // Accidental tap while locked only reveals hint
      state = state.onAccidentalTap();
      expect(state.isLocked, isTrue);
      expect(state.showHint, isTrue);

      // Partial hold 900ms (0.6 progress) then release -> stays locked, resets progress
      state = state.updateHoldProgress(0.6);
      expect(state.holdProgress, 0.6);
      state = state.cancelHold();
      expect(state.isLocked, isTrue);
      expect(state.holdProgress, 0.0);

      // Full 1500ms hold (progress >= 1.0) -> unlocks cleanly
      state = state.completeUnlock();
      expect(state.isLocked, isFalse);
      expect(state.holdProgress, 0.0);
    });
  });
}
```

Write `test/widget/stage_player/stage_player_screen_test.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';

void main() {
  testWidgets(
    'StagePlayerScreen auto-locks after 2s, advances cue on VolumeDown while locked, and restores display on dispose',
    (tester) async {
      final fakeDisplay = FakeDisplayHardwareGateway();
      final fakeInput = FakeHardwareInputGateway();
      addTearDown(fakeInput.dispose);

      final container = ProviderContainer(
        overrides: [
          displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
          hardwareInputGatewayProvider.overrideWithValue(fakeInput),
        ],
      );
      addTearDown(container.dispose);

      container.read(bannerSessionProvider.notifier)
        ..updateActiveCueText('CUE ONE')
        ..addCue('CUE TWO');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildStudioDarkTheme(),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const StagePlayerScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(fakeDisplay.enterCallCount, 1);
      expect(find.text('Done'), findsOneWidget);

      // Advance past 2000ms idle auto-lock
      await tester.pump(const Duration(milliseconds: 2100));
      expect(find.text('Done'), findsNothing);

      // Physical VolumeDown advances cue even while touch-locked
      fakeInput.emit(const VolumeNextCue());
      await tester.pump();
      expect(container.read(bannerSessionProvider).activeText, 'CUE TWO');
      expect(fakeInput.hapticConfirmCount, 1);

      // Unmount screen -> restores hardware brightness & orientation
      await tester.pumpWidget(const SizedBox.shrink());
      expect(fakeDisplay.restoreCallCount, greaterThanOrEqualTo(1));
    },
  );
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run:
```bash
flutter test test/unit/stage_player/touch_lock_controller_test.dart test/widget/stage_player/stage_player_screen_test.dart
```
Expected: FAIL with missing `banner_session_notifier.dart`, `touch_lock_controller.dart`, and `stage_player_screen.dart`.

- [ ] **Step 3: Implement `BannerSessionNotifier`, `TouchLockState`, `StagePlayerNotifier`, and `StagePlayerScreen`**

Write `lib/features/led_engine/presentation/banner_session_notifier.dart`:
```dart
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';

class BannerSessionNotifier extends Notifier<BannerConfig> {
  int _nextIdCounter = 2;

  @override
  BannerConfig build() => BannerConfig.initial();

  void updateActiveCueText(String text) {
    final index = state.activeCueIndex.clamp(0, state.cues.length - 1);
    final updated = List<CueItem>.of(state.cues);
    updated[index] = updated[index].copyWith(text: text);
    state = state.copyWith(cues: List.unmodifiable(updated));
  }

  void addCue([String text = 'NEW CUE']) {
    if (state.cues.length >= 20) return;
    final id = 'cue-${_nextIdCounter++}';
    final updated = List<CueItem>.unmodifiable([
      ...state.cues,
      CueItem(id: id, text: text),
    ]);
    state = state.copyWith(
      cues: updated,
      activeCueIndex: updated.length - 1,
    );
  }

  void selectCue(int index) {
    if (index < 0 || index >= state.cues.length) return;
    state = state.copyWith(activeCueIndex: index);
  }

  void removeCueAt(int index) {
    if (state.cues.length <= 1 || index < 0 || index >= state.cues.length) {
      return;
    }
    final updated = List<CueItem>.of(state.cues)..removeAt(index);
    final nextActive = state.activeCueIndex.clamp(0, updated.length - 1);
    state = state.copyWith(
      cues: List.unmodifiable(updated),
      activeCueIndex: nextActive,
    );
  }

  void nextCue() {
    if (state.cues.length <= 1) return;
    final next = (state.activeCueIndex + 1) % state.cues.length;
    state = state.copyWith(activeCueIndex: next);
  }

  void previousCue() {
    if (state.cues.length <= 1) return;
    final prev =
        (state.activeCueIndex - 1 + state.cues.length) % state.cues.length;
    state = state.copyWith(activeCueIndex: prev);
  }

  void cycleDistancePreset() {
    final next = switch (state.distancePreset) {
      DistancePreset.near3m => DistancePreset.medium15m,
      DistancePreset.medium15m => DistancePreset.far40m,
      DistancePreset.far40m => DistancePreset.near3m,
      DistancePreset.custom => DistancePreset.medium15m,
    };
    state = state.copyWith(distancePreset: next);
  }

  void toggleMirror() {
    state = state.copyWith(isMirrored: !state.isMirrored);
  }

  void toggleBeatReactive() {
    state = state.copyWith(isBeatReactive: !state.isBeatReactive);
  }

  void setSurfaceType(LedSurfaceType type) {
    state = state.copyWith(surfaceType: type);
  }

  void setDotMaskShape(DotMaskShape shape) {
    state = state.copyWith(
      surfaceType: LedSurfaceType.dotMask,
      dotMaskShape: shape,
    );
  }

  void setScrollDirection(ScrollDirection direction) {
    state = state.copyWith(scrollDirection: direction);
  }

  void setPrimaryColor(Color color) {
    state = state.copyWith(primaryColor: color);
  }

  void setCustomVelocity(double velocityDpPerSec) {
    state = state.copyWith(
      distancePreset: DistancePreset.custom,
      customVelocityDpPerSec: velocityDpPerSec,
    );
  }

  void setCustomMatrixRows(int rows) {
    state = state.copyWith(
      distancePreset: DistancePreset.custom,
      customMatrixRows: rows,
    );
  }
}

final bannerSessionProvider =
    NotifierProvider<BannerSessionNotifier, BannerConfig>(
  BannerSessionNotifier.new,
);
```

Write `lib/features/stage_player/presentation/touch_lock_controller.dart`:
```dart
import 'package:flutter/foundation.dart';

@immutable
final class TouchLockState {
  const TouchLockState({
    required this.isLocked,
    required this.showHint,
    required this.holdProgress,
  });

  const TouchLockState.unlocked()
      : isLocked = false,
        showHint = false,
        holdProgress = 0.0;

  final bool isLocked;
  final bool showHint;
  final double holdProgress;

  TouchLockState lock() => const TouchLockState(
        isLocked: true,
        showHint: false,
        holdProgress: 0,
      );

  TouchLockState onAccidentalTap() => TouchLockState(
        isLocked: isLocked,
        showHint: true,
        holdProgress: holdProgress,
      );

  TouchLockState hideHint() => TouchLockState(
        isLocked: isLocked,
        showHint: false,
        holdProgress: holdProgress,
      );

  TouchLockState updateHoldProgress(double value) => TouchLockState(
        isLocked: isLocked,
        showHint: true,
        holdProgress: value.clamp(0.0, 1.0),
      );

  TouchLockState cancelHold() => TouchLockState(
        isLocked: isLocked,
        showHint: false,
        holdProgress: 0,
      );

  TouchLockState completeUnlock() => const TouchLockState.unlocked();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TouchLockState &&
          other.isLocked == isLocked &&
          other.showHint == showHint &&
          other.holdProgress == holdProgress;

  @override
  int get hashCode => Object.hash(isLocked, showHint, holdProgress);
}
```

Write `lib/features/stage_player/presentation/stage_player_notifier.dart`:
```dart
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/touch_lock_controller.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class StagePlayerNotifier extends AutoDisposeNotifier<TouchLockState> {
  Timer? _autoLockTimer;
  Timer? _hintHideTimer;
  Timer? _holdTickTimer;
  StreamSubscription<PhysicalCueEvent>? _inputSubscription;

  @override
  TouchLockState build() {
    final inputGateway = ref.watch(hardwareInputGatewayProvider);
    _inputSubscription = inputGateway.events.listen(_handlePhysicalEvent);
    _scheduleAutoLock();

    ref.onDispose(() {
      _autoLockTimer?.cancel();
      _hintHideTimer?.cancel();
      _holdTickTimer?.cancel();
      unawaited(_inputSubscription?.cancel());
    });

    return const TouchLockState.unlocked();
  }

  void _handlePhysicalEvent(PhysicalCueEvent event) {
    final session = ref.read(bannerSessionProvider.notifier);
    final config = ref.read(bannerSessionProvider);
    switch (event) {
      case VolumeNextCue():
        session.nextCue();
        ref.read(hardwareInputGatewayProvider).triggerHapticConfirm();
      case VolumePreviousCue():
        session.previousCue();
        ref.read(hardwareInputGatewayProvider).triggerHapticConfirm();
      case WristShakeNextCue():
        if (config.isWristShakeEnabled) {
          session.nextCue();
          ref.read(hardwareInputGatewayProvider).triggerHapticConfirm();
        }
    }
  }

  void _scheduleAutoLock() {
    _autoLockTimer?.cancel();
    _autoLockTimer = Timer(StudioTokens.autoLockDelay, lockNow);
  }

  void registerUnlockedInteraction() {
    if (!state.isLocked) {
      _scheduleAutoLock();
    }
  }

  void lockNow() {
    _autoLockTimer?.cancel();
    _holdTickTimer?.cancel();
    state = state.lock();
  }

  void onLockedSurfaceTap() {
    if (!state.isLocked) return;
    state = state.onAccidentalTap();
    _hintHideTimer?.cancel();
    _hintHideTimer = Timer(const Duration(milliseconds: 1500), () {
      if (state.isLocked && state.holdProgress == 0) {
        state = state.hideHint();
      }
    });
  }

  void beginUnlockHold() {
    if (!state.isLocked) return;
    _hintHideTimer?.cancel();
    _holdTickTimer?.cancel();
    const stepMs = 50;
    final totalMs = StudioTokens.holdToUnlockDuration.inMilliseconds;
    var elapsedMs = 0;

    state = state.updateHoldProgress(0.02);
    _holdTickTimer = Timer.periodic(const Duration(milliseconds: stepMs), (t) {
      elapsedMs += stepMs;
      if (elapsedMs >= totalMs) {
        t.cancel();
        state = state.completeUnlock();
        ref.read(hardwareInputGatewayProvider).triggerHapticConfirm();
        _scheduleAutoLock();
      } else {
        state = state.updateHoldProgress(elapsedMs / totalMs);
      }
    });
  }

  void cancelUnlockHold() {
    if (!state.isLocked) return;
    _holdTickTimer?.cancel();
    state = state.cancelHold();
  }
}

final stagePlayerProvider =
    AutoDisposeNotifierProvider<StagePlayerNotifier, TouchLockState>(
  StagePlayerNotifier.new,
);
```

Write `lib/features/stage_player/presentation/stage_player_screen.dart`:
```dart
import 'dart:async';
import 'dart:ui' show FontFeature;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_notifier.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class StagePlayerScreen extends ConsumerStatefulWidget {
  const StagePlayerScreen({super.key});

  @override
  ConsumerState<StagePlayerScreen> createState() => _StagePlayerScreenState();
}

class _StagePlayerScreenState extends ConsumerState<StagePlayerScreen>
    with WidgetsBindingObserver {
  late final DisplayHardwareGateway _displayGateway;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _displayGateway = ref.read(displayHardwareGatewayProvider);
    unawaited(_displayGateway.enterStageFullscreen());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_displayGateway.restoreNormalDisplay());
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_displayGateway.enterStageFullscreen());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_displayGateway.restoreNormalDisplay());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(bannerSessionProvider);
    final lockState = ref.watch(stagePlayerProvider);
    final shaders = ref.watch(shaderBundleProvider);

    return PopScope(
      canPop: !lockState.isLocked,
      child: Scaffold(
        backgroundColor: theme.canvasPureBlack,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (lockState.isLocked) {
              ref.read(stagePlayerProvider.notifier).onLockedSurfaceTap();
            } else {
              ref
                  .read(stagePlayerProvider.notifier)
                  .registerUnlockedInteraction();
            }
          },
          onTapDown: lockState.isLocked
              ? (_) => ref.read(stagePlayerProvider.notifier).beginUnlockHold()
              : null,
          onTapUp: lockState.isLocked
              ? (_) => ref.read(stagePlayerProvider.notifier).cancelUnlockHold()
              : null,
          onTapCancel: lockState.isLocked
              ? () => ref.read(stagePlayerProvider.notifier).cancelUnlockHold()
              : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              OpticalLedView(
                config: config,
                shaderBundle: shaders,
              ),
              if (!lockState.isLocked)
                _UnlockedStageHud(
                  currentCue: config.activeCueIndex + 1,
                  totalCues: config.cues.length,
                  onPrevious: () {
                    ref.read(bannerSessionProvider.notifier).previousCue();
                    ref
                        .read(stagePlayerProvider.notifier)
                        .registerUnlockedInteraction();
                  },
                  onNext: () {
                    ref.read(bannerSessionProvider.notifier).nextCue();
                    ref
                        .read(stagePlayerProvider.notifier)
                        .registerUnlockedInteraction();
                  },
                  onLockNow: () =>
                      ref.read(stagePlayerProvider.notifier).lockNow(),
                  onExit: () => Navigator.of(context).maybePop(),
                ),
              if (lockState.isLocked &&
                  (lockState.showHint || lockState.holdProgress > 0))
                Align(
                  alignment: AlignmentDirectional.bottomEnd,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(
                      StudioTokens.spaceLg,
                    ),
                    child: _HoldUnlockPill(
                      label: l10n.holdToUnlockHint,
                      progress: lockState.holdProgress,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnlockedStageHud extends StatelessWidget {
  const _UnlockedStageHud({
    required this.currentCue,
    required this.totalCues,
    required this.onPrevious,
    required this.onNext,
    required this.onLockNow,
    required this.onExit,
  });

  final int currentCue;
  final int totalCues;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onLockNow;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (totalCues > 1)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.surfaceElevated,
                      borderRadius: StudioTokens.radiusPill,
                      border: Border.all(color: theme.borderHairline),
                    ),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: StudioTokens.spaceMd,
                        vertical: StudioTokens.spaceXs,
                      ),
                      child: Text(
                        l10n.cueIndexBadge(currentCue, totalCues),
                        style: TextStyle(
                          color: theme.textPrimary,
                          fontSize: 13,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox.shrink(),
                Row(
                  children: [
                    _HudButton(
                      icon: CupertinoIcons.lock,
                      label: l10n.lockNowAction,
                      onPressed: onLockNow,
                    ),
                    const SizedBox(width: StudioTokens.spaceSm),
                    _HudButton(
                      icon: CupertinoIcons.xmark,
                      label: l10n.exitStageAction,
                      onPressed: onExit,
                    ),
                  ],
                ),
              ],
            ),
            if (totalCues > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _HudButton(
                    icon: CupertinoIcons.chevron_back,
                    label: l10n.prevCueAction,
                    onPressed: onPrevious,
                  ),
                  const SizedBox(width: StudioTokens.spaceMd),
                  _HudButton(
                    icon: CupertinoIcons.chevron_forward,
                    label: l10n.nextCueAction,
                    onPressed: onNext,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _HudButton extends StatelessWidget {
  const _HudButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: theme.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusPill,
          side: BorderSide(color: theme.borderHairline),
        ),
        child: InkWell(
          customBorder: const RoundedRectangleBorder(
            borderRadius: StudioTokens.radiusPill,
          ),
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: StudioTokens.minTapTarget,
              minWidth: StudioTokens.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: StudioTokens.spaceMd,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: theme.textPrimary),
                  const SizedBox(width: StudioTokens.spaceXs),
                  Text(
                    label,
                    style: TextStyle(
                      color: theme.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HoldUnlockPill extends StatelessWidget {
  const _HoldUnlockPill({
    required this.label,
    required this.progress,
  });

  final String label;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusPill,
        border: Border.all(color: theme.borderActive),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: StudioTokens.spaceMd,
          vertical: StudioTokens.spaceSm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                value: progress > 0 ? progress : null,
                strokeWidth: 2,
                color: theme.textPrimary,
              ),
            ),
            const SizedBox(width: StudioTokens.spaceSm),
            Text(
              label,
              style: TextStyle(
                color: theme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 4: Run tests to verify Touch-Lock & Stage Player pass**

Run:
```bash
flutter test test/unit/stage_player/touch_lock_controller_test.dart test/widget/stage_player/stage_player_screen_test.dart
```
Expected: PASS (`All tests passed!`).

- [ ] **Step 5: Commit**

```bash
git add lib/features/led_engine/presentation/banner_session_notifier.dart lib/features/stage_player/ test/unit/stage_player/ test/widget/stage_player/
git commit -m "feat: add StagePlayerScreen with 2s Touch-Lock, 1.5s hold unlock, and physical cue controls"
```

---

### Task 8: Clean iOS `StudioScreen`, `GoRouter`, `bootstrap()`, & Responsive Matrix Tests

**Files:**
- Create: `lib/features/studio/presentation/widgets/studio_quick_strip.dart`
- Create: `lib/features/studio/presentation/widgets/studio_control_card.dart`
- Create: `lib/features/studio/presentation/studio_screen.dart`
- Create: `lib/routing/app_router.dart`
- Create: `lib/app.dart`
- Create: `lib/bootstrap.dart`
- Modify: `lib/main.dart`
- Test: `test/widget/studio/studio_screen_fit_and_flow_test.dart`

- [ ] **Step 1: Write failing responsive fit & end-to-end launch-to-stage flow tests**

Write `test/widget/studio/studio_screen_fit_and_flow_test.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/app.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';

Future<void> _pumpStudioAtSize(
  WidgetTester tester, {
  required Size logicalSize,
  required double textScale,
}) async {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = logicalSize * 2.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final fakeDisplay = FakeDisplayHardwareGateway();
  final fakeInput = FakeHardwareInputGateway();
  addTearDown(fakeInput.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
        hardwareInputGatewayProvider.overrideWithValue(fakeInput),
      ],
      child: MediaQuery(
        data: MediaQueryData(
          size: logicalSize,
          textScaler: TextScaler.linear(textScale),
        ),
        child: const LedStudioApp(),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('StudioScreen Responsive Fit & Flow', () {
    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(390, 844), 1.0),
      (const Size(390, 844), 1.6),
      (const Size(430, 932), 1.8),
    ]) {
      testWidgets('renders with zero overflow at $size scale ${scale}x', (tester) async {
        await _pumpStudioAtSize(tester, logicalSize: size, textScale: scale);
        expect(tester.takeException(), isNull);
        expect(find.text('Display'), findsOneWidget);
      });
    }

    testWidgets('2-second launch-to-display flow updates live config and opens StagePlayerScreen', (tester) async {
      final fakeDisplay = FakeDisplayHardwareGateway();
      final fakeInput = FakeHardwareInputGateway();
      addTearDown(fakeInput.dispose);

      final container = ProviderContainer(
        overrides: [
          displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
          hardwareInputGatewayProvider.overrideWithValue(fakeInput),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const LedStudioApp(),
        ),
      );
      await tester.pump();

      await tester.enterText(find.byType(TextField), 'AIRPORT GATE B4');
      await tester.pump();
      expect(container.read(bannerSessionProvider).activeText, 'AIRPORT GATE B4');

      // Cycle distance 15m -> 40m
      await tester.tap(find.text('15m'));
      await tester.pump();
      expect(
        container.read(bannerSessionProvider).distancePreset,
        DistancePreset.far40m,
      );

      // Tap Display -> navigates to StagePlayerScreen
      await tester.tap(find.text('Display'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(StagePlayerScreen), findsOneWidget);
      expect(fakeDisplay.enterCallCount, 1);
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/widget/studio/studio_screen_fit_and_flow_test.dart`
Expected: FAIL with missing `app.dart`, `studio_screen.dart`, and widgets.

- [ ] **Step 3: Implement `StudioQuickStrip`, `StudioControlCard`, `StudioScreen`, `app_router.dart`, `app.dart`, `bootstrap.dart`, and `main.dart`**

Write `lib/features/studio/presentation/widgets/studio_quick_strip.dart`:
```dart
import 'dart:ui' show FontFeature;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class StudioQuickStrip extends StatelessWidget {
  const StudioQuickStrip({
    required this.distancePreset,
    required this.isBeatActive,
    required this.isMirrorActive,
    required this.onCycleDistance,
    required this.onToggleBeat,
    required this.onToggleMirror,
    super.key,
  });

  final DistancePreset distancePreset;
  final bool isBeatActive;
  final bool isMirrorActive;
  final VoidCallback onCycleDistance;
  final VoidCallback onToggleBeat;
  final VoidCallback onToggleMirror;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final distanceLabel = switch (distancePreset) {
      DistancePreset.near3m => l10n.distanceNear,
      DistancePreset.medium15m => l10n.distanceMedium,
      DistancePreset.far40m => l10n.distanceFar,
      DistancePreset.custom => l10n.distanceCustom,
    };

    return Wrap(
      spacing: StudioTokens.spaceSm,
      runSpacing: StudioTokens.spaceXs,
      children: [
        _QuickPill(
          icon: CupertinoIcons.viewfinder,
          label: distanceLabel,
          isSelected: true,
          onTap: onCycleDistance,
        ),
        _QuickPill(
          icon: CupertinoIcons.waveform,
          label: l10n.beatToggle,
          isSelected: isBeatActive,
          onTap: onToggleBeat,
        ),
        _QuickPill(
          icon: CupertinoIcons.arrow_left_right,
          label: l10n.mirrorToggle,
          isSelected: isMirrorActive,
          onTap: onToggleMirror,
        ),
      ],
    );
  }
}

class _QuickPill extends StatelessWidget {
  const _QuickPill({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: Material(
        color: isSelected ? theme.surfaceControl : theme.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: StudioTokens.radiusSm,
          side: BorderSide(
            color: isSelected ? theme.borderActive : theme.borderHairline,
          ),
        ),
        child: InkWell(
          borderRadius: StudioTokens.radiusSm,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: StudioTokens.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: StudioTokens.spaceMd,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 15,
                    color:
                        isSelected ? theme.textPrimary : theme.textSecondary,
                  ),
                  const SizedBox(width: StudioTokens.spaceXs),
                  Text(
                    label,
                    style: TextStyle(
                      color:
                          isSelected ? theme.textPrimary : theme.textSecondary,
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
```

Write `lib/features/studio/presentation/widgets/studio_control_card.dart`:
```dart
import 'dart:ui' show FontFeature;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

enum StudioDrawerTab { surface, cueList, sync }

class StudioControlCard extends ConsumerStatefulWidget {
  const StudioControlCard({
    required this.onCueSelected,
    super.key,
  });

  final ValueChanged<String> onCueSelected;

  @override
  ConsumerState<StudioControlCard> createState() => _StudioControlCardState();
}

class _StudioControlCardState extends ConsumerState<StudioControlCard> {
  StudioDrawerTab _activeTab = StudioDrawerTab.surface;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(bannerSessionProvider);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surfaceElevated,
        borderRadius: StudioTokens.radiusLg,
        border: Border.all(color: theme.borderHairline),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CupertinoSlidingSegmentedControl<StudioDrawerTab>(
              backgroundColor: theme.canvasPureBlack,
              thumbColor: theme.surfaceControl,
              groupValue: _activeTab,
              onValueChanged: (next) {
                if (next != null) setState(() => _activeTab = next);
              },
              children: {
                StudioDrawerTab.surface: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
                  child: Text(
                    l10n.tabSurface,
                    style: TextStyle(color: theme.textPrimary, fontSize: 13),
                  ),
                ),
                StudioDrawerTab.cueList: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
                  child: Text(
                    l10n.tabCueList,
                    style: TextStyle(color: theme.textPrimary, fontSize: 13),
                  ),
                ),
                StudioDrawerTab.sync: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
                  child: Text(
                    l10n.tabSync,
                    style: TextStyle(color: theme.textPrimary, fontSize: 13),
                  ),
                ),
              },
            ),
            const SizedBox(height: StudioTokens.spaceMd),
            switch (_activeTab) {
              StudioDrawerTab.surface => _SurfacePanel(config: config),
              StudioDrawerTab.cueList => _CueListPanel(
                  config: config,
                  onCueSelected: widget.onCueSelected,
                ),
              StudioDrawerTab.sync => Text(
                  l10n.syncPhaseTwoNotice,
                  style: TextStyle(color: theme.textSecondary, fontSize: 13),
                ),
            },
          ],
        ),
      ),
    );
  }
}

class _SurfacePanel extends ConsumerWidget {
  const _SurfacePanel({required this.config});

  final BannerConfig config;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(bannerSessionProvider.notifier);

    final surfaces = [
      (LedSurfaceType.rgbMatrix, l10n.surfaceRgbMatrix, false),
      (LedSurfaceType.splitFlap, l10n.surfaceSplitFlap, true),
      (LedSurfaceType.neonTube, l10n.surfaceNeonTube, true),
      (LedSurfaceType.dotMask, l10n.surfaceDotMask, true),
    ];

    final directions = [
      (ScrollDirection.left, l10n.directionLeft),
      (ScrollDirection.right, l10n.directionRight),
      (ScrollDirection.up, l10n.directionUp),
      (ScrollDirection.down, l10n.directionDown),
      (ScrollDirection.staticCenter, l10n.directionStatic),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: StudioTokens.spaceSm,
          runSpacing: StudioTokens.spaceSm,
          children: [
            for (final (type, title, isPro) in surfaces)
              _ChoiceTile(
                label: title,
                trailingBadge: isPro ? l10n.proBadge : null,
                isSelected: config.surfaceType == type,
                onTap: () => notifier.setSurfaceType(type),
              ),
          ],
        ),
        if (config.surfaceType == LedSurfaceType.dotMask) ...[
          const SizedBox(height: StudioTokens.spaceSm),
          Wrap(
            spacing: StudioTokens.spaceSm,
            runSpacing: StudioTokens.spaceXs,
            children: [
              _ChoiceTile(
                label: l10n.shapeDiamond,
                isSelected: config.dotMaskShape == DotMaskShape.diamond,
                onTap: () => notifier.setDotMaskShape(DotMaskShape.diamond),
              ),
              _ChoiceTile(
                label: l10n.shapeStar,
                isSelected: config.dotMaskShape == DotMaskShape.star,
                onTap: () => notifier.setDotMaskShape(DotMaskShape.star),
              ),
              _ChoiceTile(
                label: l10n.shapeHeart,
                isSelected: config.dotMaskShape == DotMaskShape.heart,
                onTap: () => notifier.setDotMaskShape(DotMaskShape.heart),
              ),
            ],
          ),
        ],
        const SizedBox(height: StudioTokens.spaceMd),
        Wrap(
          spacing: StudioTokens.spaceXs,
          runSpacing: StudioTokens.spaceXs,
          children: [
            for (final (dir, label) in directions)
              _ChoiceTile(
                label: label,
                isSelected: config.scrollDirection == dir,
                onTap: () => notifier.setScrollDirection(dir),
              ),
          ],
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        Wrap(
          spacing: StudioTokens.spaceSm,
          runSpacing: StudioTokens.spaceSm,
          children: [
            for (final swatch in StudioTokens.ledSwatches)
              _ColorSwatchButton(
                color: swatch,
                isSelected: config.primaryColor == swatch,
                onTap: () => notifier.setPrimaryColor(swatch),
              ),
          ],
        ),
        const SizedBox(height: StudioTokens.spaceMd),
        _MetricSliderRow(
          label: l10n.speedLabel,
          value: SmartDistanceCalculator.resolve(config).velocityDpPerSec,
          min: 60,
          max: 420,
          onChanged: notifier.setCustomVelocity,
        ),
        _MetricSliderRow(
          label: l10n.densityLabel,
          value: SmartDistanceCalculator.resolve(config).matrixRows.toDouble(),
          min: 10,
          max: 40,
          onChanged: (v) => notifier.setCustomMatrixRows(v.round()),
        ),
      ],
    );
  }
}

class _MetricSliderRow extends StatelessWidget {
  const _MetricSliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: TextStyle(color: theme.textSecondary, fontSize: 12),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            activeColor: theme.textPrimary,
            inactiveColor: theme.surfaceControl,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.trailingBadge,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final String? trailingBadge;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Material(
      color: theme.surfaceControl,
      shape: RoundedRectangleBorder(
        borderRadius: StudioTokens.radiusSm,
        side: BorderSide(
          color: isSelected ? theme.borderActive : theme.borderHairline,
        ),
      ),
      child: InkWell(
        borderRadius: StudioTokens.radiusSm,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: StudioTokens.minTapTarget,
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: StudioTokens.spaceMd,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: isSelected ? theme.textPrimary : theme.textSecondary,
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                if (trailingBadge != null) ...[
                  const SizedBox(width: StudioTokens.spaceXs),
                  Text(
                    trailingBadge!,
                    style: TextStyle(
                      color: theme.textSecondary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    return Semantics(
      button: true,
      selected: isSelected,
      label: 'LED color ${color.value.toRadixString(16)}',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: StudioTokens.minTapTarget,
          height: StudioTokens.minTapTarget,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? theme.textPrimary : theme.borderHairline,
                  width: isSelected ? 2.5 : 1,
                ),
              ),
              child: const SizedBox(width: 28, height: 28),
            ),
          ),
        ),
      ),
    );
  }
}

class _CueListPanel extends ConsumerWidget {
  const _CueListPanel({
    required this.config,
    required this.onCueSelected,
  });

  final BannerConfig config;
  final ValueChanged<String> onCueSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(bannerSessionProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < config.cues.length; i++)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              bottom: StudioTokens.spaceXs,
            ),
            child: Material(
              color: theme.surfaceControl,
              shape: RoundedRectangleBorder(
                borderRadius: StudioTokens.radiusSm,
                side: BorderSide(
                  color: i == config.activeCueIndex
                      ? theme.borderActive
                      : theme.borderHairline,
                ),
              ),
              child: InkWell(
                borderRadius: StudioTokens.radiusSm,
                onTap: () {
                  notifier.selectCue(i);
                  onCueSelected(config.cues[i].text);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: StudioTokens.minTapTarget,
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: StudioTokens.spaceMd,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${i + 1}. ${config.cues[i].text}',
                            style: TextStyle(
                              color: theme.textPrimary,
                              fontSize: 13,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        if (config.cues.length > 1)
                          IconButton(
                            icon: Icon(
                              CupertinoIcons.minus_circle,
                              size: 18,
                              color: theme.textSecondary,
                            ),
                            onPressed: () => notifier.removeCueAt(i),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: StudioTokens.spaceXs),
        OutlinedButton.icon(
          onPressed: () {
            notifier.addCue();
            final updated = ref.read(bannerSessionProvider);
            onCueSelected(updated.activeText);
          },
          icon: const Icon(CupertinoIcons.add, size: 16),
          label: Text(l10n.addCueAction),
        ),
      ],
    );
  }
}
```

Write `lib/features/studio/presentation/studio_screen.dart`:
```dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/features/studio/presentation/widgets/studio_control_card.dart';
import 'package:led_banner_studio/features/studio/presentation/widgets/studio_quick_strip.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class StudioScreen extends ConsumerStatefulWidget {
  const StudioScreen({super.key});

  @override
  ConsumerState<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends ConsumerState<StudioScreen> {
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    final initialText = ref.read(bannerSessionProvider).activeText;
    _textController = TextEditingController(text: initialText);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = StudioThemeExtension.of(context);
    final l10n = AppLocalizations.of(context);
    final config = ref.watch(bannerSessionProvider);
    final shaders = ref.watch(shaderBundleProvider);
    final notifier = ref.read(bannerSessionProvider.notifier);

    return Scaffold(
      backgroundColor: theme.surfacePrimary,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.all(StudioTokens.spaceMd),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.appTitle,
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: StudioTokens.radiusPill,
                    border: Border.all(color: theme.borderActive),
                  ),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: StudioTokens.spaceSm,
                      vertical: 4,
                    ),
                    child: Text(
                      l10n.proBadge,
                      style: TextStyle(
                        color: theme.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: StudioTokens.spaceMd),
            AspectRatio(
              aspectRatio: 16 / 9,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.canvasPureBlack,
                  borderRadius: StudioTokens.radiusLg,
                  border: Border.all(color: theme.borderHairline),
                ),
                child: ClipRRect(
                  borderRadius: StudioTokens.radiusLg,
                  child: OpticalLedView(
                    config: config,
                    shaderBundle: shaders,
                  ),
                ),
              ),
            ),
            const SizedBox(height: StudioTokens.spaceMd),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: _textController,
                    onChanged: notifier.updateActiveCueText,
                    style: TextStyle(color: theme.textPrimary, fontSize: 15),
                    decoration: InputDecoration(
                      hintText: l10n.messagePlaceholder,
                      hintStyle: TextStyle(color: theme.textSecondary),
                      filled: true,
                      fillColor: theme.surfaceElevated,
                      contentPadding: const EdgeInsetsDirectional.symmetric(
                        horizontal: StudioTokens.spaceMd,
                        vertical: 12,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: StudioTokens.radiusMd,
                        borderSide: BorderSide(color: theme.borderHairline),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: StudioTokens.radiusMd,
                        borderSide: BorderSide(color: theme.borderActive),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: StudioTokens.spaceSm),
                Semantics(
                  button: true,
                  label: l10n.displayAction,
                  child: Material(
                    color: theme.actionPrimaryBg,
                    borderRadius: StudioTokens.radiusMd,
                    child: InkWell(
                      borderRadius: StudioTokens.radiusMd,
                      onTap: () => context.push('/stage'),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: 48,
                          minWidth: 88,
                        ),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: StudioTokens.spaceMd,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                CupertinoIcons.play_fill,
                                size: 14,
                                color: theme.actionPrimaryFg,
                              ),
                              const SizedBox(width: StudioTokens.spaceXs),
                              Text(
                                l10n.displayAction,
                                style: TextStyle(
                                  color: theme.actionPrimaryFg,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: StudioTokens.spaceMd),
            StudioQuickStrip(
              distancePreset: config.distancePreset,
              isBeatActive: config.isBeatReactive,
              isMirrorActive: config.isMirrored,
              onCycleDistance: notifier.cycleDistancePreset,
              onToggleBeat: notifier.toggleBeatReactive,
              onToggleMirror: notifier.toggleMirror,
            ),
            const SizedBox(height: StudioTokens.spaceMd),
            StudioControlCard(
              onCueSelected: (text) => _textController.text = text,
            ),
          ],
        ),
      ),
    );
  }
}
```

Write `lib/routing/app_router.dart`:
```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/features/studio/presentation/studio_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const StudioScreen(),
      ),
      GoRoute(
        path: '/stage',
        builder: (context, state) => const StagePlayerScreen(),
      ),
    ],
  );
});
```

Write `lib/app.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/routing/app_router.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';

class LedStudioApp extends ConsumerWidget {
  const LedStudioApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: buildStudioDarkTheme(),
      routerConfig: router,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
```

Write `lib/bootstrap.dart`:
```dart
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/app.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught platform error: $error\n$stack');
    return true;
  };

  final shaders = await ShaderBundle.load();
  final displayGateway = SystemDisplayHardwareGateway();
  final inputGateway = SystemHardwareInputGateway();

  runApp(
    ProviderScope(
      overrides: [
        shaderBundleProvider.overrideWithValue(shaders),
        displayHardwareGatewayProvider.overrideWithValue(displayGateway),
        hardwareInputGatewayProvider.overrideWithValue(inputGateway),
      ],
      child: const LedStudioApp(),
    ),
  );
}
```

Update `lib/main.dart`:
```dart
import 'dart:async';
import 'package:led_banner_studio/bootstrap.dart';

void main() {
  unawaited(bootstrap());
}
```

- [ ] **Step 4: Run full format, analyzer, and complete test suite**

Run:
```bash
dart format --set-exit-if-changed lib test
dart analyze --fatal-infos
flutter test --test-randomize-ordering-seed random
```
Expected:
- `dart format`: 0 changed files
- `dart analyze --fatal-infos`: `No issues found!`
- `flutter test`: All unit and widget tests PASS!

- [ ] **Step 5: Commit Phase 1 complete studio & app wiring**

```bash
git add lib/ test/
git commit -m "feat: complete Phase 1 Clean iOS Studio, GoRouter, bootstrap, and responsive fit tests"
```
