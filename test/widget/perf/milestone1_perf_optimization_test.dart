import 'dart:async';

import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/app.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/data/database/app_database.dart';
import 'package:led_banner_studio/data/models/saved_banner.dart';
import 'package:led_banner_studio/data/repositories/entitlement_repository.dart';
import 'package:led_banner_studio/data/repositories/preset_repository.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/beat_reactive_notifier.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/led_engine/rendering/glyph_matrix_rasterizer.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/features/studio/presentation/studio_screen.dart';
import 'package:led_banner_studio/features/studio/presentation/widgets/studio_control_card.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/services/monetization/ad_gateway.dart';
import 'package:led_banner_studio/services/monetization/iap_gateway.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';
import 'package:led_banner_studio/services/sync/qr_scanner_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';

final class _ObservableHardwareInputGateway implements HardwareInputGateway {
  _ObservableHardwareInputGateway() {
    _controller = StreamController<PhysicalCueEvent>.broadcast(
      onListen: () => activeListeners++,
      onCancel: () => activeListeners--,
    );
  }

  late final StreamController<PhysicalCueEvent> _controller;
  int activeListeners = 0;

  @override
  Stream<PhysicalCueEvent> get events => _controller.stream;

  @override
  void triggerHapticConfirm() {}

  @override
  void dispose() {
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }
}

ProviderContainer _createTestContainer(
  WidgetTester tester, {
  HardwareInputGateway? inputGateway,
  FakeAudioBeatGateway? audioGateway,
  FakeP2pSyncGateway? p2pGateway,
  int Function()? readMonoMs,
  bool grantPro = false,
}) {
  final db = AppDatabase(NativeDatabase.memory());
  final clock = Clock.fixed(DateTime.utc(2026, 12, 17));
  final presetRepo = PresetRepository(db, clock);
  final entitlementRepo = EntitlementRepository(db, clock);
  final fakeDisplay = FakeDisplayHardwareGateway();
  final ownedInput = inputGateway ?? FakeHardwareInputGateway();
  final ownedAudio = audioGateway ?? FakeAudioBeatGateway();
  final ownedP2p = p2pGateway ?? FakeP2pSyncGateway();
  final fakeQrScanner = FakeQrScannerGateway();
  final fakeIap = FakeIapGateway();
  final fakeAds = FakeAdGateway();
  final fakeExport = FakeVideoExportGateway();

  addTearDown(db.close);
  addTearDown(ownedInput.dispose);
  addTearDown(ownedAudio.dispose);
  addTearDown(ownedP2p.dispose);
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
      hardwareInputGatewayProvider.overrideWithValue(ownedInput),
      audioBeatGatewayProvider.overrideWithValue(ownedAudio),
      p2pSyncGatewayProvider.overrideWithValue(ownedP2p),
      qrScannerGatewayProvider.overrideWithValue(fakeQrScanner),
      iapGatewayProvider.overrideWithValue(fakeIap),
      adGatewayProvider.overrideWithValue(fakeAds),
      videoExportGatewayProvider.overrideWithValue(fakeExport),
      if (readMonoMs != null)
        monotonicClockMsProvider.overrideWithValue(readMonoMs),
    ],
  );
  addTearDown(container.dispose);

  if (grantPro) {
    unawaited(entitlementRepo.setLifetimePro(true));
  }
  return container;
}

void main() {
  group('Milestone 1 Performance & Resource Guards', () {
    testWidgets(
      'GlyphMatrixRasterizer clamps strip width to 4096 px while preserving matrixRows height',
      (tester) async {
        final veryLongText = 'M' * 400;
        final strip = await GlyphMatrixRasterizer.rasterize(
          text: veryLongText,
          matrixRows: 24,
          fontWeight: FontWeight.w800,
        );
        addTearDown(strip.dispose);

        expect(strip.widthCells, GlyphMatrixRasterizer.maxTextureWidthPx);
        expect(strip.image.width, GlyphMatrixRasterizer.maxTextureWidthPx);
        expect(strip.heightCells, 24);
        expect(strip.image.height, 24);
      },
    );

    test('BannerSessionNotifier clamps cue text to 256 characters', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(bannerSessionProvider.notifier)
        ..updateActiveCueText('A' * 300);

      expect(
        container.read(bannerSessionProvider).activeText.length,
        BannerSessionNotifier.maxCueTextLength,
      );

      notifier.addCue('B' * 280);
      expect(
        container.read(bannerSessionProvider).activeText.length,
        BannerSessionNotifier.maxCueTextLength,
      );
    });

    testWidgets(
      'OpticalLedView performs zero widget rebuilds across scroll VSync ticks and stops when isPaused is true',
      (tester) async {
        var paused = false;
        late StateSetter setHostState;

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
            home: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return Scaffold(
                  body: SizedBox(
                    width: 320,
                    height: 180,
                    child: OpticalLedView(
                      config: BannerConfig.initial().copyWith(
                        scrollDirection: ScrollDirection.left,
                      ),
                      isPaused: paused,
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pump();

        var opticalLedBuilds = 0;
        final previousHook = debugOnRebuildDirtyWidget;
        addTearDown(() => debugOnRebuildDirtyWidget = previousHook);
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          previousHook?.call(element, builtOnce);
          if (element.widget is OpticalLedView) {
            opticalLedBuilds++;
          }
        };

        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(opticalLedBuilds, 0);

        setHostState(() => paused = true);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'StudioScreen and StagePlayerScreen do not rebuild on 16ms beatLevel decay ticks',
      (tester) async {
        var now = DateTime.utc(2026, 12, 17, 12);
        final audio = FakeAudioBeatGateway(
          startOutcome: const Err(MicPermissionDenied()),
        );
        final container = _createTestContainer(
          tester,
          audioGateway: audio,
          grantPro: true,
        );
        await container
            .read(entitlementProvider.notifier)
            .initializeAndRestore(preloadAd: false);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        container.read(bannerSessionProvider.notifier)
          ..setScrollDirection(ScrollDirection.staticCenter)
          ..toggleBeatReactive();
        await container.read(beatReactiveProvider.notifier).setEnabled(true);
        await tester.pump();

        var studioBuilds = 0;
        var controlCardBuilds = 0;
        final previousHook = debugOnRebuildDirtyWidget;
        addTearDown(() => debugOnRebuildDirtyWidget = previousHook);
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          previousHook?.call(element, builtOnce);
          if (element.widget is StudioScreen) {
            studioBuilds++;
          } else if (element.widget is StudioControlCard) {
            controlCardBuilds++;
          }
        };

        for (var i = 0; i < 5; i++) {
          now = now.add(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(studioBuilds, 0);
        expect(controlCardBuilds, 0);

        // Open StagePlayerScreen and verify zero StagePlayerScreen rebuilds on decay.
        await tester.tap(find.text('Display'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(StagePlayerScreen), findsOneWidget);

        var stageBuilds = 0;
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          previousHook?.call(element, builtOnce);
          if (element.widget is StagePlayerScreen) {
            stageBuilds++;
          }
        };

        for (var i = 0; i < 5; i++) {
          now = now.add(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(stageBuilds, 0);

        await container.read(beatReactiveProvider.notifier).setEnabled(false);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'CrowdSyncNotifier.setQrDisplayPaused pauses 66ms QR ticks and resumes with fresh payload',
      (tester) async {
        var monoMs = 10000;
        final container = _createTestContainer(
          tester,
          p2pGateway: FakeP2pSyncGateway(
            hostResult: const Err(P2pBleUnavailable()),
          ),
          readMonoMs: () => monoMs,
        );

        final syncNotifier = container.read(crowdSyncProvider.notifier);
        await syncNotifier.startHosting(config: BannerConfig.initial());
        final initialPayload =
            container.read(crowdSyncProvider).currentQrPayload;

        syncNotifier.setQrDisplayPaused(true);
        monoMs += 500;
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          container.read(crowdSyncProvider).currentQrPayload,
          initialPayload,
        );

        monoMs += 100;
        syncNotifier.setQrDisplayPaused(false);
        final resumedPayload =
            container.read(crowdSyncProvider).currentQrPayload;
        expect(resumedPayload, isNot(equals(initialPayload)));

        monoMs += 66;
        await tester.pump(const Duration(milliseconds: 66));
        expect(
          container.read(crowdSyncProvider).currentQrPayload,
          isNot(equals(resumedPayload)),
        );

        await syncNotifier.stopSession();
      },
    );

    testWidgets(
      'StagePlayerScreen skips hardware input stream for single cue and detaches on lifecycle pause',
      (tester) async {
        final observableInput = _ObservableHardwareInputGateway();
        final container = _createTestContainer(
          tester,
          inputGateway: observableInput,
        );

        Widget buildStage() {
          return UncontrolledProviderScope(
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
          );
        }

        // Single cue -> 0 hardware input listeners attached.
        await tester.pumpWidget(buildStage());
        await tester.pump();
        expect(observableInput.activeListeners, 0);

        // Adding a second cue attaches hardware input listener.
        container.read(bannerSessionProvider.notifier).addCue('CUE TWO');
        await tester.pump();
        expect(observableInput.activeListeners, 1);

        // Lifecycle paused detaches listener; resumed re-attaches it.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(observableInput.activeListeners, 0);

        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(observableInput.activeListeners, 1);

        await tester.pumpWidget(const SizedBox.shrink());
        expect(observableInput.activeListeners, 0);
      },
    );

    test(
        'AppDatabase applies PRAGMA cache_size = -1000 and PresetRepository generates v4 UUIDs',
        () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final clock = Clock.fixed(DateTime.utc(2026, 12, 17));
      final repo = PresetRepository(db, clock);

      final cacheRow = await db.customSelect('PRAGMA cache_size').getSingle();
      expect(cacheRow.data['cache_size'], -1000);

      final saved = await repo.saveBanner(
        title: 'Test UUID',
        config: BannerConfig.initial(),
        isPro: true,
      );
      expect(saved, isA<Ok<SavedBanner, PersistFailure>>());
      final id = (saved as Ok<SavedBanner, PersistFailure>).value.id;
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(id),
        isTrue,
      );
    });
  });
}
