import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/data/database/app_database.dart';
import 'package:led_banner_studio/data/repositories/entitlement_repository.dart';
import 'package:led_banner_studio/data/repositories/preset_repository.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/beat_reactive_notifier.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_codec.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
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

ProviderContainer _createStageContainer(
  WidgetTester tester, {
  required FakeDisplayHardwareGateway fakeDisplay,
  required FakeHardwareInputGateway fakeInput,
  required FakeAudioBeatGateway fakeAudio,
  required FakeP2pSyncGateway fakeP2p,
  int Function()? readMonoMs,
}) {
  final db = AppDatabase(NativeDatabase.memory());
  final clock = Clock.fixed(DateTime.utc(2026, 12, 17));
  final presetRepo = PresetRepository(db, clock);
  final entitlementRepo = EntitlementRepository(db, clock);
  final fakeIap = FakeIapGateway();
  final fakeQrScanner = FakeQrScannerGateway();
  final fakeAds = FakeAdGateway();
  final fakeExport = FakeVideoExportGateway();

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
      if (readMonoMs != null)
        monotonicClockMsProvider.overrideWithValue(readMonoMs),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  testWidgets(
    'StagePlayerScreen auto-locks after 2s, advances cue on VolumeDown and WristShake while locked, unlocks on 1.5s hold, and restores display on dispose',
    (tester) async {
      final fakeDisplay = FakeDisplayHardwareGateway();
      final fakeInput = FakeHardwareInputGateway();
      final fakeAudio = FakeAudioBeatGateway();
      final fakeP2p = FakeP2pSyncGateway();

      final container = _createStageContainer(
        tester,
        fakeDisplay: fakeDisplay,
        fakeInput: fakeInput,
        fakeAudio: fakeAudio,
        fakeP2p: fakeP2p,
      );

      container.read(bannerSessionProvider.notifier)
        ..updateActiveCueText('CUE ONE')
        ..addCue('CUE TWO')
        ..selectCue(0);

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
      expect(container.read(bannerSessionProvider).activeText, 'CUE ONE');

      // Advance past 2000ms idle auto-lock
      await tester.pump(const Duration(milliseconds: 2100));
      expect(find.text('Done'), findsNothing);

      // Accidental tap while locked reveals hint without unlocking
      await tester.tap(find.byType(StagePlayerScreen));
      await tester.pump();
      expect(find.text('Hold 1.5s to unlock'), findsOneWidget);
      expect(find.text('Done'), findsNothing);

      // Physical VolumeDown advances cue even while touch-locked
      fakeInput.emit(const VolumeNextCue());
      await tester.pump();
      expect(container.read(bannerSessionProvider).activeText, 'CUE TWO');
      expect(fakeInput.hapticConfirmCount, 1);

      // Physical VolumeUp goes back to previous cue
      fakeInput.emit(const VolumePreviousCue());
      await tester.pump();
      expect(container.read(bannerSessionProvider).activeText, 'CUE ONE');
      expect(fakeInput.hapticConfirmCount, 2);

      // Wrist shake advances cue
      fakeInput.emit(const WristShakeNextCue());
      await tester.pump();
      expect(container.read(bannerSessionProvider).activeText, 'CUE TWO');
      expect(fakeInput.hapticConfirmCount, 3);

      // Hold for 1500ms unlocks cleanly
      final center = tester.getCenter(find.byType(StagePlayerScreen));
      final gesture = await tester.startGesture(center);
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('Done'), findsNothing);
      await tester.pump(const Duration(milliseconds: 700));
      await gesture.up();
      await tester.pump();
      expect(find.text('Done'), findsOneWidget);
      expect(fakeInput.hapticConfirmCount, 4);

      // Unmount screen -> restores hardware brightness & orientation and cancels timers
      await tester.pumpWidget(const SizedBox.shrink());
      expect(fakeDisplay.restoreCallCount, greaterThanOrEqualTo(1));
    },
  );

  testWidgets(
    'StagePlayerScreen displays sync slot badge and wires beatLevel and syncTiming into OpticalLedView',
    (tester) async {
      final fakeDisplay = FakeDisplayHardwareGateway();
      final fakeInput = FakeHardwareInputGateway();
      final fakeAudio = FakeAudioBeatGateway();
      final fakeP2p = FakeP2pSyncGateway();

      var monoMs = 1000;
      final payload = CrowdSyncPayloadCodec.encode(
        const CrowdSyncQrFrame(
          protocolVersion: CrowdSyncQrFrame.currentVersion,
          roomCode: 'SYNC',
          text: 'CROWD TEST',
          totalSlots: 4,
          sessionStartHostMs: 2500,
          hostNowMs: 1200,
          velocityDpPerSec: 220,
          matrixRows: 20,
          primaryColorArgb: 0xFF00FF9D,
        ),
      );

      final container = _createStageContainer(
        tester,
        fakeDisplay: fakeDisplay,
        fakeInput: fakeInput,
        fakeAudio: fakeAudio,
        fakeP2p: fakeP2p,
        readMonoMs: () => monoMs,
      );

      final syncNotifier = container.read(crowdSyncProvider.notifier)
        ..setTotalSlots(4)
        ..setSlotIndex(1);
      for (var i = 0; i < 3; i++) {
        monoMs += 100;
        syncNotifier.ingestScannedQrPayload(
          CrowdSyncPayloadCodec.encode(
            CrowdSyncQrFrame(
              protocolVersion: CrowdSyncQrFrame.currentVersion,
              roomCode: 'SYNC',
              text: 'CROWD TEST',
              totalSlots: 4,
              sessionStartHostMs: 2500,
              hostNowMs: 1200 + (i * 100),
              velocityDpPerSec: 220,
              matrixRows: 20,
              primaryColorArgb: 0xFF00FF9D,
            ),
          ),
        );
      }
      expect(payload, isNotEmpty);

      container.read(bannerSessionProvider.notifier).toggleBeatReactive();
      container.read(beatReactiveProvider.notifier).recordTapTempo();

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

      expect(find.text('Slot 2/4'), findsOneWidget);
      final ledView = tester.widget<OpticalLedView>(
        find.byType(OpticalLedView),
      );
      expect(ledView.beatLevel, 1.0);
      expect(ledView.syncTiming, isNotNull);
      expect(ledView.syncTiming!.slotIndex, 1);
      expect(ledView.syncTiming!.totalSlots, 4);

      await container.read(beatReactiveProvider.notifier).setEnabled(false);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
