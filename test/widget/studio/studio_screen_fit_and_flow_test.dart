import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/app.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/data/database/app_database.dart';
import 'package:led_banner_studio/data/repositories/entitlement_repository.dart';
import 'package:led_banner_studio/data/repositories/preset_repository.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/beat_reactive_notifier.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/widgets/beat_fallback_bar.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/crowd_sync_panel.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/qr_matrix_painter.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/features/studio/presentation/studio_screen.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/services/monetization/ad_gateway.dart';
import 'package:led_banner_studio/services/monetization/iap_gateway.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';
import 'package:led_banner_studio/services/sync/qr_scanner_gateway.dart';

typedef _StudioTestEnv = ({
  ProviderContainer container,
  FakeDisplayHardwareGateway display,
  FakeHardwareInputGateway input,
  FakeAudioBeatGateway audio,
  FakeP2pSyncGateway p2p,
});

Future<_StudioTestEnv> _createStudioTestEnv(
  WidgetTester tester, {
  FakeAudioBeatGateway? audio,
  FakeP2pSyncGateway? p2p,
  bool grantPro = false,
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  final clock = Clock.fixed(DateTime.utc(2026, 12, 17));
  final presetRepo = PresetRepository(db, clock);
  final entitlementRepo = EntitlementRepository(db, clock);
  if (grantPro) {
    await entitlementRepo.setLifetimePro(true);
  }

  final fakeDisplay = FakeDisplayHardwareGateway();
  final fakeInput = FakeHardwareInputGateway();
  final fakeAudio = audio ?? FakeAudioBeatGateway();
  final fakeP2p = p2p ?? FakeP2pSyncGateway();
  final fakeQrScanner = FakeQrScannerGateway();
  final fakeIap = FakeIapGateway();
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
    ],
  );
  addTearDown(container.dispose);

  await container
      .read(entitlementProvider.notifier)
      .initializeAndRestore(preloadAd: false);

  return (
    container: container,
    display: fakeDisplay,
    input: fakeInput,
    audio: fakeAudio,
    p2p: fakeP2p,
  );
}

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

  final env = await _createStudioTestEnv(tester);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: env.container,
      child: MediaQuery(
        data: MediaQueryData.fromView(tester.view).copyWith(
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
      testWidgets('renders with zero overflow at $size scale ${scale}x',
          (tester) async {
        await _pumpStudioAtSize(tester, logicalSize: size, textScale: scale);
        expect(find.text('Display'), findsOneWidget);
        expect(find.text('PRO'), findsWidgets);
        final previewAspect = tester.widget<AspectRatio>(
          find.byType(AspectRatio),
        );
        expect(previewAspect.aspectRatio, closeTo(16 / 9, 0.0001));
      });
    }

    testWidgets(
      '2-second launch-to-display flow updates live config and opens StagePlayerScreen',
      (tester) async {
        final env = await _createStudioTestEnv(tester);
        final container = env.container;
        final fakeDisplay = env.display;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'AIRPORT GATE B4');
        await tester.pump();
        expect(
          container.read(bannerSessionProvider).activeText,
          'AIRPORT GATE B4',
        );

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

        // Unmount cleanly so StagePlayerScreen cancels auto-lock timer
        await tester.pumpWidget(const SizedBox.shrink());
        expect(fakeDisplay.restoreCallCount, greaterThanOrEqualTo(1));
      },
    );

    testWidgets(
      'cue advanced on locked StagePlayerScreen syncs back to StudioScreen TextField on exit',
      (tester) async {
        final env = await _createStudioTestEnv(tester);
        final container = env.container;
        final fakeInput = env.input;

        container.read(bannerSessionProvider.notifier)
          ..updateActiveCueText('CUE ONE')
          ..addCue('CUE TWO')
          ..selectCue(0);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'CUE ONE',
        );

        // Open StagePlayerScreen
        await tester.tap(find.text('Display'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(StagePlayerScreen), findsOneWidget);

        // Wait 2100ms for Touch-Lock
        await tester.pump(const Duration(milliseconds: 2100));
        expect(find.text('Done'), findsNothing);

        // Advance cue via VolumeNextCue while locked
        fakeInput.emit(const VolumeNextCue());
        await tester.pump();
        expect(container.read(bannerSessionProvider).activeText, 'CUE TWO');

        // Hold 1550ms to unlock
        final center = tester.getCenter(find.byType(StagePlayerScreen));
        final gesture = await tester.startGesture(center);
        await tester.pump(const Duration(milliseconds: 1550));
        await gesture.up();
        await tester.pump();
        expect(find.text('Done'), findsOneWidget);

        // Tap Done -> returns to StudioScreen with TextField synced to CUE TWO
        await tester.tap(find.text('Done'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(StudioScreen), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller?.text,
          'CUE TWO',
        );

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'toggling Beat on denied mic shows BeatFallbackBar and records tap tempo',
      (tester) async {
        final env = await _createStudioTestEnv(
          tester,
          audio: FakeAudioBeatGateway(
            startOutcome: const Err(MicPermissionDenied()),
          ),
          grantPro: true,
        );
        final container = env.container;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        expect(find.byType(BeatFallbackBar), findsNothing);

        await tester.tap(find.text('Beat'));
        await tester.pump();

        expect(find.byType(BeatFallbackBar), findsOneWidget);
        expect(find.text('120 BPM'), findsOneWidget);
        expect(
          container.read(beatReactiveProvider).mode,
          BeatMode.tapTempoFallback,
        );

        await tester.ensureVisible(find.text('Tap'));
        await tester.tap(find.text('Tap'));
        await tester.pump();
        expect(container.read(beatReactiveProvider).beatLevel, 1.0);

        await tester.ensureVisible(find.text('Beat'));
        await tester.tap(find.text('Beat'));
        await tester.pump();
        expect(find.byType(BeatFallbackBar), findsNothing);
        expect(
          container.read(beatReactiveProvider).mode,
          BeatMode.inactive,
        );

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Sync tab hosts CrowdSyncPanel and opens StagePlayerScreen on Start Synced Display',
      (tester) async {
        final env = await _createStudioTestEnv(tester, grantPro: true);
        final container = env.container;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text('Sync'));
        await tester.tap(find.text('Sync'));
        await tester.pump();
        expect(find.byType(CrowdSyncPanel), findsOneWidget);

        await tester.ensureVisible(find.text('Start Sync'));
        await tester.tap(find.text('Start Sync'));
        await tester.pump();

        expect(
          container.read(crowdSyncProvider).role,
          CrowdSyncRole.host,
        );
        expect(find.byType(DynamicQrCard), findsOneWidget);
        expect(find.text('BLE Ready'), findsOneWidget);

        await tester.ensureVisible(find.text('Start Synced Display'));
        await tester.tap(find.text('Start Synced Display'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(StagePlayerScreen), findsOneWidget);
        expect(find.text('Slot 1/3'), findsOneWidget);

        await container.read(crowdSyncProvider.notifier).stopSession();
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'BeatFallbackBar and CrowdSyncPanel Join view fit at 320x568 without overflow',
      (tester) async {
        tester.view.devicePixelRatio = 2.0;
        tester.view.physicalSize = const Size(320, 568) * 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final env = await _createStudioTestEnv(
          tester,
          audio: FakeAudioBeatGateway(
            startOutcome: const Err(MicPermissionDenied()),
          ),
          grantPro: true,
        );
        final container = env.container;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text('Beat'));
        await tester.tap(find.text('Beat'));
        await tester.pump();
        expect(find.byType(BeatFallbackBar), findsOneWidget);

        await tester.ensureVisible(find.text('Sync'));
        await tester.tap(find.text('Sync'));
        await tester.pump();
        await tester.ensureVisible(find.text('Join'));
        await tester.tap(find.text('Join'));
        await tester.pump();

        expect(find.text('Join BLE'), findsOneWidget);
        expect(find.text('Scan Host QR'), findsOneWidget);

        await container.read(beatReactiveProvider.notifier).setEnabled(false);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'app lifecycle pause and resume while StagePlayerScreen is pushed forwards once without racing BLE advertising',
      (tester) async {
        final env = await _createStudioTestEnv(tester, grantPro: true);
        final container = env.container;
        final fakeDisplay = env.display;
        final fakeP2p = env.p2p;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text('Sync'));
        await tester.tap(find.text('Sync'));
        await tester.pump();

        await tester.ensureVisible(find.text('Start Sync'));
        await tester.tap(find.text('Start Sync'));
        await tester.pump();

        expect(fakeP2p.startAdvertisingCount, 1);
        expect(fakeP2p.isAdvertising, isTrue);
        expect(container.read(crowdSyncProvider).isAdvertising, isTrue);

        await tester.ensureVisible(find.text('Start Synced Display'));
        await tester.tap(find.text('Start Synced Display'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(StagePlayerScreen), findsOneWidget);
        expect(fakeDisplay.enterCallCount, 1);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();

        expect(fakeP2p.stopAdvertisingCount, 1);
        expect(fakeP2p.isAdvertising, isFalse);
        expect(container.read(crowdSyncProvider).isAdvertising, isFalse);
        expect(fakeDisplay.restoreCallCount, 1);

        tester.binding
            .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();

        expect(fakeP2p.startAdvertisingCount, 2);
        expect(fakeP2p.stopAdvertisingCount, 1);
        expect(fakeP2p.isAdvertising, isTrue);
        expect(container.read(crowdSyncProvider).isAdvertising, isTrue);
        expect(fakeDisplay.enterCallCount, 2);

        await container.read(crowdSyncProvider.notifier).stopSession();
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
