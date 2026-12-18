import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/app.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/data/database/app_database.dart';
import 'package:led_banner_studio/data/models/saved_banner.dart';
import 'package:led_banner_studio/data/repositories/entitlement_repository.dart';
import 'package:led_banner_studio/data/repositories/preset_repository.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/beat_reactive_notifier.dart';
import 'package:led_banner_studio/features/export/presentation/export_sheet.dart';
import 'package:led_banner_studio/features/export/presentation/video_export_notifier.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/pro_unlock_sheet.dart';
import 'package:led_banner_studio/features/presets/presentation/presets_sheet.dart';
import 'package:led_banner_studio/features/studio/presentation/studio_screen.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations_en.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations_vi.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/services/monetization/ad_gateway.dart';
import 'package:led_banner_studio/services/monetization/iap_gateway.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';
import 'package:led_banner_studio/services/sync/qr_scanner_gateway.dart';

final class _RecordedRenderFrame {
  const _RecordedRenderFrame({
    required this.resolution,
    required this.includeWatermark,
  });

  final VideoExportResolution resolution;
  final bool includeWatermark;
}

final class _FakeOffscreenFrameRenderer implements OffscreenFrameRenderer {
  final List<_RecordedRenderFrame> calls = <_RecordedRenderFrame>[];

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
    calls.add(
      _RecordedRenderFrame(
        resolution: resolution,
        includeWatermark: includeWatermark,
      ),
    );
    return Uint8List.fromList(const <int>[1, 2, 3, 4]);
  }
}

typedef _Phase3TestEnv = ({
  AppDatabase db,
  ProviderContainer container,
  FakeIapGateway iap,
  FakeAdGateway ads,
  FakeVideoExportGateway exportGateway,
  _FakeOffscreenFrameRenderer renderer,
});

Future<_Phase3TestEnv> _createPhase3Env(
  WidgetTester tester, {
  bool grantLifetimePro = false,
  bool preloadAd = false,
  bool adPreloadResult = true,
  RewardedAdOutcome adShowOutcome = const RewardedGranted(),
  FakeIapGateway? iap,
  FakeAdGateway? ads,
  FakeVideoExportGateway? exportGateway,
  List<Override> extraOverrides = const <Override>[],
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  final clock = Clock.fixed(DateTime.utc(2026, 12, 17));
  final presetRepo = PresetRepository(db, clock);
  final entitlementRepo = EntitlementRepository(db, clock);
  if (grantLifetimePro) {
    await entitlementRepo.setLifetimePro(true);
  }

  final fakeDisplay = FakeDisplayHardwareGateway();
  final fakeInput = FakeHardwareInputGateway();
  final fakeAudio = FakeAudioBeatGateway();
  final fakeP2p = FakeP2pSyncGateway();
  final fakeQrScanner = FakeQrScannerGateway();
  final fakeIap = iap ?? FakeIapGateway();
  final fakeAds = ads ??
      FakeAdGateway(
        preloadResult: adPreloadResult,
        showOutcome: adShowOutcome,
      );
  final fakeExport = exportGateway ?? FakeVideoExportGateway();
  final fakeRenderer = _FakeOffscreenFrameRenderer();

  addTearDown(db.close);
  addTearDown(fakeInput.dispose);
  addTearDown(fakeAudio.dispose);
  addTearDown(fakeP2p.dispose);
  addTearDown(fakeQrScanner.dispose);
  addTearDown(fakeIap.dispose);
  addTearDown(fakeAds.dispose);
  addTearDown(fakeExport.dispose);

  final container = ProviderContainer(
    overrides: [
      clockProvider.overrideWithValue(clock),
      presetRepositoryProvider.overrideWithValue(presetRepo),
      entitlementRepositoryProvider.overrideWithValue(entitlementRepo),
      displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
      hardwareInputGatewayProvider.overrideWithValue(fakeInput),
      audioBeatGatewayProvider.overrideWithValue(fakeAudio),
      p2pSyncGatewayProvider.overrideWithValue(fakeP2p),
      qrScannerGatewayProvider.overrideWithValue(fakeQrScanner),
      iapGatewayProvider.overrideWithValue(fakeIap),
      adGatewayProvider.overrideWithValue(fakeAds),
      videoExportGatewayProvider.overrideWithValue(fakeExport),
      offscreenFrameRendererProvider.overrideWithValue(fakeRenderer),
      ...extraOverrides,
    ],
  );
  addTearDown(container.dispose);

  await container
      .read(entitlementProvider.notifier)
      .initializeAndRestore(preloadAd: preloadAd);

  return (
    db: db,
    container: container,
    iap: fakeIap,
    ads: fakeAds,
    exportGateway: fakeExport,
    renderer: fakeRenderer,
  );
}

Future<void> _pumpApp(
  WidgetTester tester,
  ProviderContainer container, {
  Size? logicalSize,
}) async {
  if (logicalSize != null) {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = logicalSize * 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: logicalSize == null
          ? const LedStudioApp()
          : MediaQuery(
              data: MediaQueryData.fromView(tester.view).copyWith(
                size: logicalSize,
              ),
              child: const LedStudioApp(),
            ),
    ),
  );
  await tester.pump();
}

Future<void> _teardownWidgetTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

final RegExp _emojiPattern = RegExp(
  r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2300}-\u{23FF}\u{FE0E}-\u{FE0F}\u{200D}]',
  unicode: true,
);

void _assertNoOverflowAndNoEmojis(WidgetTester tester) {
  expect(tester.takeException(), isNull);

  for (final textWidget in tester.widgetList<Text>(find.byType(Text))) {
    final text = textWidget.data ?? textWidget.textSpan?.toPlainText() ?? '';
    expect(
      _emojiPattern.hasMatch(text),
      isFalse,
      reason: 'Unexpected decorative emoji in Text: "$text"',
    );
  }

  for (final richText in tester.widgetList<RichText>(find.byType(RichText))) {
    final plainText = richText.text.toPlainText();
    expect(
      _emojiPattern.hasMatch(plainText),
      isFalse,
      reason: 'Unexpected decorative emoji in RichText: "$plainText"',
    );
  }
}

void main() {
  final l10n = AppLocalizationsEn();

  group('PresetsSheet Templates & Saved flows', () {
    testWidgets(
      'opens from Studio, applies Airport Pickup, and clamps Concert Cheering for non-Pro',
      (tester) async {
        final env = await _createPhase3Env(tester);
        await _pumpApp(tester, env.container);

        // Open PresetsSheet via StudioScreen Presets button tooltip.
        await tester.tap(find.byTooltip(l10n.presetsAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(PresetsSheet), findsOneWidget);

        // Tap Airport Pickup -> updates active message and closes sheet.
        await tester.tap(find.text(l10n.templateAirportTitle));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(PresetsSheet), findsNothing);
        expect(
          env.container.read(bannerSessionProvider).activeText,
          'WELCOME DAVID',
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'WELCOME DAVID',
        );
        expect(
          env.container.read(bannerSessionProvider).surfaceType,
          LedSurfaceType.rgbMatrix,
        );

        // Re-open PresetsSheet and tap Concert Cheering as non-Pro.
        await tester.tap(find.byTooltip(l10n.presetsAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(PresetsSheet), findsOneWidget);

        await tester.tap(find.text(l10n.templateConcertTitle));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(PresetsSheet), findsNothing);
        final updated = env.container.read(bannerSessionProvider);
        expect(updated.activeText, 'ENCORE WE LOVE YOU');
        expect(updated.isBeatReactive, isFalse);
        expect(updated.surfaceType, LedSurfaceType.rgbMatrix);
        expect(
          env.container.read(beatReactiveProvider).mode,
          BeatMode.inactive,
        );

        await _teardownWidgetTree(tester);
      },
    );

    testWidgets(
      'Saved tab supports save, pin/unpin, load, delete, and 6th Free save triggers ProUnlockSheet',
      (tester) async {
        final env = await _createPhase3Env(tester);
        await _pumpApp(tester, env.container);

        await tester.enterText(find.byType(TextField), 'SAVED ALPHA');
        await tester.pump();

        // Open PresetsSheet and switch to Saved tab.
        await tester.tap(find.byTooltip(l10n.presetsAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.text(l10n.savedTab));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text(l10n.noSavedBannersYet), findsOneWidget);

        // Save current banner (#1).
        await tester.tap(find.text(l10n.saveCurrentAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          find.descendant(
            of: find.byType(PresetsSheet),
            matching: find.text('SAVED ALPHA'),
          ),
          findsOneWidget,
        );

        // Pin and unpin the saved banner.
        await tester.tap(find.byTooltip(l10n.pinAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byTooltip(l10n.unpinAction), findsOneWidget);

        await tester.tap(find.byTooltip(l10n.unpinAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byTooltip(l10n.pinAction), findsOneWidget);

        // Close sheet, edit Studio text, then load the saved banner.
        await tester.tap(find.byTooltip(l10n.closeAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.enterText(find.byType(TextField), 'TEMP DRAFT');
        await tester.pump();
        expect(
          env.container.read(bannerSessionProvider).activeText,
          'TEMP DRAFT',
        );

        await tester.tap(find.byTooltip(l10n.presetsAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.text(l10n.savedTab));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await tester.tap(
          find.descendant(
            of: find.byType(PresetsSheet),
            matching: find.text('SAVED ALPHA'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(PresetsSheet), findsNothing);
        expect(
          env.container.read(bannerSessionProvider).activeText,
          'SAVED ALPHA',
        );

        // Re-open Saved tab and delete the banner.
        await tester.tap(find.byTooltip(l10n.presetsAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.text(l10n.savedTab));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        await tester.tap(find.byTooltip(l10n.deleteAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.text(l10n.noSavedBannersYet), findsOneWidget);

        // Save 5 banners as Free user, then attempt 6th save.
        for (var i = 1; i <= PresetRepository.freeMaxSavedBanners; i++) {
          env.container
              .read(bannerSessionProvider.notifier)
              .updateActiveCueText('BANNER $i');
          await tester.pump();
          await tester.tap(find.text(l10n.saveCurrentAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
        }

        env.container
            .read(bannerSessionProvider.notifier)
            .updateActiveCueText('BANNER 6');
        await tester.pump();
        await tester.tap(find.text(l10n.saveCurrentAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(ProUnlockSheet), findsOneWidget);
        expect(find.text(l10n.proUnlockTitle), findsOneWidget);
        expect(find.text(l10n.freeLimitReached), findsOneWidget);

        await _teardownWidgetTree(tester);
      },
    );
  });

  group('ProUnlockSheet & Zero-Ad Pro Invariants', () {
    testWidgets(
      'hides rewarded-ad button when ad is not loaded (never dead-ends)',
      (tester) async {
        final env = await _createPhase3Env(
          tester,
          preloadAd: true,
          adPreloadResult: false,
        );
        await _pumpApp(tester, env.container);

        await tester.tap(find.text(l10n.proBadge).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(ProUnlockSheet), findsOneWidget);
        expect(find.text(l10n.proLifetimeAction), findsOneWidget);
        expect(find.text(l10n.restorePurchasesAction), findsOneWidget);
        expect(find.text(l10n.watchVideoFor24hAction), findsNothing);

        await _teardownWidgetTree(tester);
      },
    );

    testWidgets(
      'shows rewarded-ad CTA when preloaded and activates 24h Pro on tap',
      (tester) async {
        final env = await _createPhase3Env(tester);
        await env.container
            .read(entitlementProvider.notifier)
            .preloadRewardedAdIfEligible();
        await _pumpApp(tester, env.container);

        await tester.tap(find.text(l10n.proBadge).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text(l10n.watchVideoFor24hAction), findsOneWidget);

        await tester.tap(find.text(l10n.watchVideoFor24hAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(env.ads.showCallCount, 1);
        expect(env.container.read(isProEntitledProvider), isTrue);
        expect(env.container.read(entitlementProvider).isLifetimePro, isFalse);
        expect(find.text(l10n.pro24hActiveBadge), findsWidgets);

        await _teardownWidgetTree(tester);
      },
    );

    testWidgets(
      'unlocking Lifetime Pro shows proActiveBadge, hides rewarded CTA, and keeps zero ad SDK calls on subsequent init/preload',
      (tester) async {
        final env = await _createPhase3Env(
          tester,
          preloadAd: true,
        );
        await _pumpApp(tester, env.container);

        await tester.tap(find.text(l10n.proBadge).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text(l10n.watchVideoFor24hAction), findsOneWidget);

        await tester.tap(find.text(l10n.proLifetimeAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(env.iap.purchaseCallCount, 1);
        expect(env.container.read(entitlementProvider).isLifetimePro, isTrue);
        expect(env.container.read(isProEntitledProvider), isTrue);
        expect(find.text(l10n.proActiveBadge), findsWidgets);
        expect(find.text(l10n.watchVideoFor24hAction), findsNothing);
        expect(find.text(l10n.proLifetimeAction), findsNothing);

        // Verify zero-ad Pro invariant on a fresh session sharing the same DB.
        final freshAds = FakeAdGateway();
        final freshIap = FakeIapGateway();
        addTearDown(freshAds.dispose);
        addTearDown(freshIap.dispose);

        final relaunchedContainer = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(
              Clock.fixed(DateTime.utc(2026, 12, 17)),
            ),
            entitlementRepositoryProvider.overrideWithValue(
              EntitlementRepository(
                env.db,
                Clock.fixed(DateTime.utc(2026, 12, 17)),
              ),
            ),
            adGatewayProvider.overrideWithValue(freshAds),
            iapGatewayProvider.overrideWithValue(freshIap),
          ],
        );
        addTearDown(relaunchedContainer.dispose);

        final relaunchedNotifier =
            relaunchedContainer.read(entitlementProvider.notifier);
        await relaunchedNotifier.initializeAndRestore();
        await relaunchedNotifier.preloadRewardedAdIfEligible();

        expect(freshAds.initializeCallCount, 0);
        expect(freshAds.preloadCallCount, 0);
        expect(freshAds.isInitialized, isFalse);

        await _teardownWidgetTree(tester);
      },
    );
  });

  group('ExportSheet & Pro Gating', () {
    testWidgets(
      'non-Pro tapping 1080p opens ProUnlockSheet',
      (tester) async {
        final env = await _createPhase3Env(tester);
        await _pumpApp(tester, env.container);

        await tester.tap(find.byTooltip(l10n.exportAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(ExportSheet), findsOneWidget);

        await tester.tap(find.text(l10n.resolution1080pPro));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(ProUnlockSheet), findsOneWidget);
        expect(find.text(l10n.proUnlockTitle), findsOneWidget);

        await _teardownWidgetTree(tester);
      },
    );

    testWidgets(
      'non-Pro 720p export shows progress + Cancel and aborts via cancelSession',
      (tester) async {
        final frame1Started = Completer<void>();
        final frameGate = Completer<void>();
        final fakeExport = FakeVideoExportGateway(
          frameGate: frameGate,
          onAppendFrameStarted: (frameIndex) {
            if (frameIndex == 1 && !frame1Started.isCompleted) {
              frame1Started.complete();
            }
          },
        );
        final env = await _createPhase3Env(
          tester,
          exportGateway: fakeExport,
        );
        await _pumpApp(tester, env.container);

        await tester.tap(find.byTooltip(l10n.exportAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.tap(find.text(l10n.exportAction));
        await tester.pump();
        await tester.runAsync(() => frame1Started.future);
        await tester.pump();

        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.text(l10n.cancelAction), findsOneWidget);

        await tester.tap(find.text(l10n.cancelAction));
        await tester.pump();

        expect(fakeExport.cancelCount, 1);
        expect(fakeExport.lastCancelledSessionId, 'session-1');

        frameGate.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(
          env.container.read(videoExportProvider).phase,
          VideoExportPhase.cancelled,
        );
        expect(find.text(l10n.exportCancelledNotice), findsOneWidget);
        expect(fakeExport.finishCount, 0);

        await _teardownWidgetTree(tester);
      },
    );

    testWidgets(
      'completing 720p export shows exportCompleted and Share triggers shareVideoFile',
      (tester) async {
        final env = await _createPhase3Env(tester);
        await _pumpApp(tester, env.container);

        await tester.tap(find.byTooltip(l10n.exportAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.tap(find.text(l10n.exportAction));
        await tester.pump();
        await tester.runAsync(() async {
          while (env.container.read(videoExportProvider).phase ==
              VideoExportPhase.exporting) {
            await Future<void>.delayed(const Duration(milliseconds: 1));
          }
        });
        await tester.pump();

        expect(find.text(l10n.exportCompleted), findsOneWidget);
        expect(find.text(l10n.shareVideoAction), findsOneWidget);

        await tester.tap(find.text(l10n.shareVideoAction));
        await tester.pump();

        expect(env.exportGateway.shareCount, 1);
        expect(env.exportGateway.lastSharedPath, '/tmp/led_banner.mp4');

        await _teardownWidgetTree(tester);
      },
    );

    testWidgets(
      'Pro user selecting 1080p exports without watermark at 1920x1080',
      (tester) async {
        final env = await _createPhase3Env(tester, grantLifetimePro: true);
        await _pumpApp(tester, env.container);

        await tester.tap(find.byTooltip(l10n.exportAction));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.tap(find.text(l10n.resolution1080pPro));
        await tester.pump();
        expect(
          env.container.read(videoExportProvider).resolution,
          VideoExportResolution.fullHd1080p,
        );

        await tester.tap(find.text(l10n.exportAction));
        await tester.pump();
        await tester.runAsync(() async {
          while (env.container.read(videoExportProvider).phase ==
              VideoExportPhase.exporting) {
            await Future<void>.delayed(const Duration(milliseconds: 1));
          }
        });
        await tester.pump();

        expect(env.exportGateway.lastBeginArgs?['width'], 1920);
        expect(env.exportGateway.lastBeginArgs?['height'], 1080);
        expect(env.renderer.calls, isNotEmpty);
        for (final call in env.renderer.calls) {
          expect(call.resolution, VideoExportResolution.fullHd1080p);
          expect(call.includeWatermark, isFalse);
        }

        await _teardownWidgetTree(tester);
      },
    );
  });

  group('Responsive Fit & Zero-Emoji Overflow Gate', () {
    for (final logicalSize in const <Size>[
      Size(320, 568),
      Size(390, 844),
      Size(430, 932),
      Size(568, 320),
    ]) {
      testWidgets(
        'StudioScreen, PresetsSheet (Templates, Saved, Error), ExportSheet, and ProUnlockSheet fit with zero overflow and zero emojis at $logicalSize',
        (tester) async {
          final env = await _createPhase3Env(
            tester,
            preloadAd: true,
          );
          await _pumpApp(tester, env.container, logicalSize: logicalSize);

          // 1. StudioScreen
          expect(find.byType(StudioScreen), findsOneWidget);
          _assertNoOverflowAndNoEmojis(tester);

          // 2. PresetsSheet (Templates + Saved + Free limit error banner)
          await tester.ensureVisible(find.byTooltip(l10n.presetsAction));
          await tester.tap(find.byTooltip(l10n.presetsAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.byType(PresetsSheet), findsOneWidget);
          _assertNoOverflowAndNoEmojis(tester);

          await tester.tap(find.text(l10n.savedTab));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          _assertNoOverflowAndNoEmojis(tester);

          // Fill to limit and trigger FreeBannerLimitReached error banner.
          for (var i = 1; i <= PresetRepository.freeMaxSavedBanners; i++) {
            env.container
                .read(bannerSessionProvider.notifier)
                .updateActiveCueText('FIT $i');
            await tester.pump();
            await tester.tap(find.text(l10n.saveCurrentAction));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 50));
          }
          env.container
              .read(bannerSessionProvider.notifier)
              .updateActiveCueText('FIT 6');
          await tester.pump();
          await tester.tap(find.text(l10n.saveCurrentAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // ProUnlockSheet opened over PresetsSheet.
          expect(find.byType(ProUnlockSheet), findsOneWidget);
          _assertNoOverflowAndNoEmojis(tester);

          // Close ProUnlockSheet to inspect PresetsSheet with error banner.
          await tester.tap(
            find.descendant(
              of: find.byType(ProUnlockSheet),
              matching: find.byTooltip(l10n.closeAction),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.text(l10n.freeLimitReached), findsOneWidget);
          _assertNoOverflowAndNoEmojis(tester);

          // Close PresetsSheet.
          await tester.tap(
            find.descendant(
              of: find.byType(PresetsSheet),
              matching: find.byTooltip(l10n.closeAction),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // 3. ExportSheet
          await tester.ensureVisible(find.byTooltip(l10n.exportAction));
          await tester.tap(find.byTooltip(l10n.exportAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.byType(ExportSheet), findsOneWidget);
          _assertNoOverflowAndNoEmojis(tester);

          await tester.tap(
            find.descendant(
              of: find.byType(ExportSheet),
              matching: find.byTooltip(l10n.closeAction),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          // 4. ProUnlockSheet directly from header badge
          final proHeaderPill = find.text(l10n.proBadge).first;
          await tester.ensureVisible(proHeaderPill);
          await tester.tap(proHeaderPill);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.byType(ProUnlockSheet), findsOneWidget);
          _assertNoOverflowAndNoEmojis(tester);

          await _teardownWidgetTree(tester);
        },
      );

      testWidgets(
        'PresetsSheet AsyncError state fits with zero overflow and zero emojis at $logicalSize',
        (tester) async {
          final env = await _createPhase3Env(
            tester,
            extraOverrides: [
              savedBannersProvider.overrideWith(
                (ref) => Stream<List<SavedBanner>>.error(
                  const PersistDecodeFailed(),
                ),
              ),
            ],
          );
          await _pumpApp(tester, env.container, logicalSize: logicalSize);

          await tester.ensureVisible(find.byTooltip(l10n.presetsAction));
          await tester.tap(find.byTooltip(l10n.presetsAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          await tester.tap(find.text(l10n.savedTab));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          expect(find.text(l10n.persistActionFailed), findsOneWidget);
          _assertNoOverflowAndNoEmojis(tester);

          await _teardownWidgetTree(tester);
        },
      );
    }
  });

  group('Early Access Free Launch Mode', () {
    for (final (Locale locale, AppLocalizations localized) in <(
      Locale,
      AppLocalizations,
    )>[
      (const Locale('en'), AppLocalizationsEn()),
      (const Locale('vi'), AppLocalizationsVi()),
    ]) {
      testWidgets(
        'renders Early Access header pill, Pro Coming Soon sheet, and clean 1080p export at 320x568 for ${locale.languageCode}',
        (tester) async {
          tester.binding.platformDispatcher.localesTestValue = <Locale>[locale];
          addTearDown(
            tester.binding.platformDispatcher.clearLocalesTestValue,
          );

          final env = await _createPhase3Env(
            tester,
            preloadAd: true,
            extraOverrides: [
              isMonetizationEnabledProvider.overrideWithValue(false),
            ],
          );
          await _pumpApp(
            tester,
            env.container,
            logicalSize: const Size(320, 568),
          );

          expect(env.iap.restoreCallCount, 0);
          expect(env.ads.initializeCallCount, 0);
          expect(env.ads.preloadCallCount, 0);

          final earlyAccessPill = find.text(localized.earlyAccessBadge);
          expect(earlyAccessPill, findsOneWidget);
          _assertNoOverflowAndNoEmojis(tester);

          await tester.ensureVisible(earlyAccessPill);
          await tester.tap(earlyAccessPill);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(find.byType(ProUnlockSheet), findsOneWidget);
          expect(find.text(localized.proComingSoonTitle), findsOneWidget);
          expect(find.text(localized.proComingSoonBody), findsOneWidget);
          expect(find.text(localized.proLifetimeAction), findsNothing);
          expect(find.text(localized.restorePurchasesAction), findsNothing);
          expect(find.text(localized.watchVideoFor24hAction), findsNothing);
          _assertNoOverflowAndNoEmojis(tester);

          await tester.tap(find.text(localized.closeAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.byType(ProUnlockSheet), findsNothing);

          await tester.ensureVisible(find.byTooltip(localized.exportAction));
          await tester.tap(find.byTooltip(localized.exportAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(find.byType(ExportSheet), findsOneWidget);
          expect(find.text(localized.resolution720p), findsOneWidget);
          expect(find.text(localized.resolution1080p), findsOneWidget);
          expect(find.text(localized.resolution720pFree), findsNothing);
          expect(find.text(localized.resolution1080pPro), findsNothing);
          _assertNoOverflowAndNoEmojis(tester);

          await tester.tap(find.text(localized.resolution1080p));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(find.byType(ProUnlockSheet), findsNothing);
          expect(
            env.container.read(videoExportProvider).resolution,
            VideoExportResolution.fullHd1080p,
          );

          await _teardownWidgetTree(tester);
        },
      );
    }
  });

  group('iOS Free-Only Edition Mode', () {
    for (final (Locale locale, AppLocalizations localized) in <(
      Locale,
      AppLocalizations,
    )>[
      (const Locale('en'), AppLocalizationsEn()),
      (const Locale('vi'), AppLocalizationsVi()),
    ]) {
      testWidgets(
        'hides all Pro UI, caps cues/presets, exports 720p only, and fits 320x568 with zero overflow/emojis for ${locale.languageCode}',
        (tester) async {
          tester.binding.platformDispatcher.localesTestValue = <Locale>[locale];
          addTearDown(
            tester.binding.platformDispatcher.clearLocalesTestValue,
          );

          final env = await _createPhase3Env(
            tester,
            preloadAd: true,
            extraOverrides: [
              isFreeOnlyEditionProvider.overrideWithValue(true),
              isMonetizationEnabledProvider.overrideWithValue(false),
            ],
          );
          await _pumpApp(
            tester,
            env.container,
            logicalSize: const Size(320, 568),
          );

          expect(env.container.read(isProEntitledProvider), isFalse);
          expect(env.iap.restoreCallCount, 0);
          expect(env.ads.initializeCallCount, 0);
          expect(env.ads.preloadCallCount, 0);

          // Studio header & quick strip hide Pro / Early Access / Beat / Sync.
          expect(find.text(localized.proBadge), findsNothing);
          expect(find.text(localized.earlyAccessBadge), findsNothing);
          expect(find.text(localized.beatToggle), findsNothing);
          expect(find.text(localized.tabSync), findsNothing);
          expect(find.text(localized.tabSurface), findsOneWidget);
          expect(find.text(localized.tabCueList), findsOneWidget);

          // Surface selector only exposes RGB Matrix.
          expect(find.text(localized.surfaceRgbMatrix), findsOneWidget);
          expect(find.text(localized.surfaceSplitFlap), findsNothing);
          expect(find.text(localized.surfaceNeonTube), findsNothing);
          expect(find.text(localized.surfaceDotMask), findsNothing);
          _assertNoOverflowAndNoEmojis(tester);

          // Cue list caps cleanly at 3 cues and hides Add Cue without modal.
          await tester.ensureVisible(find.text(localized.tabCueList));
          await tester.tap(find.text(localized.tabCueList));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          await tester.ensureVisible(find.text(localized.addCueAction));
          await tester.tap(find.text(localized.addCueAction));
          await tester.pump();
          await tester.ensureVisible(find.text(localized.addCueAction));
          await tester.tap(find.text(localized.addCueAction));
          await tester.pump();

          expect(env.container.read(bannerSessionProvider).cues.length, 3);
          expect(find.text(localized.addCueAction), findsNothing);
          expect(find.byType(ProUnlockSheet), findsNothing);
          _assertNoOverflowAndNoEmojis(tester);

          // Presets sheet allows up to 5 saved banners; 6th shows inline limit
          // without opening ProUnlockSheet, and Pro templates sanitize to free.
          await tester.ensureVisible(find.byTooltip(localized.presetsAction));
          await tester.tap(find.byTooltip(localized.presetsAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          expect(find.byType(PresetsSheet), findsOneWidget);

          await tester.tap(find.text(localized.savedTab));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));

          for (var i = 1; i <= PresetRepository.freeMaxSavedBanners; i++) {
            env.container
                .read(bannerSessionProvider.notifier)
                .updateActiveCueText('FREE $i');
            await tester.pump();
            await tester.tap(find.text(localized.saveCurrentAction));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 50));
          }
          env.container
              .read(bannerSessionProvider.notifier)
              .updateActiveCueText('FREE 6');
          await tester.pump();
          await tester.tap(find.text(localized.saveCurrentAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.byType(ProUnlockSheet), findsNothing);
          expect(find.text(localized.freeLimitReached), findsOneWidget);
          _assertNoOverflowAndNoEmojis(tester);

          await tester.tap(find.text(localized.templatesTab));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          await tester.tap(find.text(localized.templateConcertTitle));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          final applied = env.container.read(bannerSessionProvider);
          expect(applied.surfaceType, LedSurfaceType.rgbMatrix);
          expect(applied.isBeatReactive, isFalse);

          // ExportSheet only exposes 720p and renders 1280x720 with watermark.
          await tester.ensureVisible(find.byTooltip(localized.exportAction));
          await tester.tap(find.byTooltip(localized.exportAction));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));

          expect(find.byType(ExportSheet), findsOneWidget);
          expect(find.text(localized.resolution720p), findsOneWidget);
          expect(find.text(localized.resolution1080p), findsNothing);
          expect(find.text(localized.resolution1080pPro), findsNothing);
          _assertNoOverflowAndNoEmojis(tester);

          await tester.tap(find.text(localized.exportAction));
          await tester.pump();
          await tester.runAsync(() async {
            while (env.container.read(videoExportProvider).phase ==
                VideoExportPhase.exporting) {
              await Future<void>.delayed(const Duration(milliseconds: 1));
            }
          });
          await tester.pump();

          expect(env.exportGateway.lastBeginArgs?['width'], 1280);
          expect(env.exportGateway.lastBeginArgs?['height'], 720);
          expect(env.renderer.calls, isNotEmpty);
          for (final call in env.renderer.calls) {
            expect(call.resolution, VideoExportResolution.hd720p);
            expect(call.includeWatermark, isTrue);
          }

          await _teardownWidgetTree(tester);
        },
      );
    }
  });
}
