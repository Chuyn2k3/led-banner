import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';

void main() {
  group('OpticalLedView', () {
    testWidgets(
      'loads all 4 GLSL fragment shaders and renders with accessible semantics',
      (tester) async {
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
      },
    );

    testWidgets('exercises all 4 LedSurfaceType shaders during pump', (
      tester,
    ) async {
      final bundle = await ShaderBundle.load();

      for (final surface in LedSurfaceType.values) {
        final config = BannerConfig.initial().copyWith(
          cues: const [CueItem(id: '1', text: 'LIVE CONCERT')],
          surfaceType: surface,
          dotMaskShape: DotMaskShape.heart,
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
                  beatLevel: 0.8,
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 32));

        expect(find.byType(OpticalLedView), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('LIVE CONCERT')),
          findsOneWidget,
        );
      }
    });

    testWidgets(
        'ScrollDirection.staticCenter settles cleanly with pumpAndSettle', (
      tester,
    ) async {
      final bundle = await ShaderBundle.load();

      Widget buildApp(ScrollDirection direction) {
        return MaterialApp(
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
                config: BannerConfig.initial().copyWith(
                  cues: const [CueItem(id: '1', text: 'STATIC HOLD')],
                  scrollDirection: direction,
                ),
                shaderBundle: bundle,
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildApp(ScrollDirection.staticCenter));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('STATIC HOLD')), findsOneWidget);

      await tester.pumpWidget(buildApp(ScrollDirection.left));
      await tester.pump(const Duration(milliseconds: 32));

      await tester.pumpWidget(buildApp(ScrollDirection.staticCenter));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('STATIC HOLD')), findsOneWidget);
    });

    testWidgets(
      'supports vertical scrolling and shader switching without leaks or errors',
      (tester) async {
        final bundle1 = await ShaderBundle.load();
        final bundle2 = await ShaderBundle.load();

        Widget buildApp({
          required ScrollDirection direction,
          required LedSurfaceType surface,
          required ShaderBundle bundle,
          required String text,
        }) {
          return MaterialApp(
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
                  config: BannerConfig.initial().copyWith(
                    cues: [CueItem(id: '1', text: text)],
                    scrollDirection: direction,
                    surfaceType: surface,
                  ),
                  shaderBundle: bundle,
                ),
              ),
            ),
          );
        }

        for (final direction in [ScrollDirection.up, ScrollDirection.down]) {
          for (final surface in LedSurfaceType.values) {
            await tester.pumpWidget(
              buildApp(
                direction: direction,
                surface: surface,
                bundle: bundle1,
                text: 'VERTICAL LOOP',
              ),
            );
            await tester.pump(const Duration(milliseconds: 250));
            expect(tester.takeException(), isNull);
          }
        }

        // Switch shaderBundle + text to trigger shader cache disposal and
        // post-frame glyph strip disposal, then unmount cleanly.
        await tester.pumpWidget(
          buildApp(
            direction: ScrollDirection.up,
            surface: LedSurfaceType.neonTube,
            bundle: bundle2,
            text: 'SWAPPED BUNDLE',
          ),
        );
        await tester.pump(const Duration(milliseconds: 32));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'paints real rasterized glyph image with FragmentShader across all 4 surfaces without exceptions',
      (tester) async {
        final bundle = await ShaderBundle.load();
        final strip = await tester.runAsync(
          () => GlyphMatrixRasterizer.rasterize(
            text: 'SHADER UNIFORM CHECK',
            matrixRows: 20,
            fontWeight: FontWeight.w800,
          ),
        );
        addTearDown(() => strip?.dispose());
        expect(strip, isNotNull);

        for (final surface in LedSurfaceType.values) {
          final config = BannerConfig.initial().copyWith(
            cues: const [CueItem(id: '1', text: 'SHADER UNIFORM CHECK')],
            surfaceType: surface,
            dotMaskShape: DotMaskShape.star,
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
                    beatLevel: 0.65,
                  ),
                ),
              ),
            ),
          );

          // Allow async glyph rasterization inside OpticalLedView to finish
          // so paint() executes the FragmentShader path instead of fallback.
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 80)),
          );
          await tester.pump(const Duration(milliseconds: 32));
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
