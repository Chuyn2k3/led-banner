import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/app.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/beat_reactive_notifier.dart';
import 'package:led_banner_studio/features/beat_reactive/presentation/widgets/beat_fallback_bar.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/crowd_sync_panel.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/qr_matrix_painter.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/features/studio/presentation/studio_screen.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';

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
  final fakeAudio = FakeAudioBeatGateway();
  final fakeP2p = FakeP2pSyncGateway();
  addTearDown(fakeInput.dispose);
  addTearDown(fakeAudio.dispose);
  addTearDown(fakeP2p.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
        hardwareInputGatewayProvider.overrideWithValue(fakeInput),
        audioBeatGatewayProvider.overrideWithValue(fakeAudio),
        p2pSyncGatewayProvider.overrideWithValue(fakeP2p),
      ],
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
        final fakeDisplay = FakeDisplayHardwareGateway();
        final fakeInput = FakeHardwareInputGateway();
        final fakeAudio = FakeAudioBeatGateway();
        final fakeP2p = FakeP2pSyncGateway();
        addTearDown(fakeInput.dispose);
        addTearDown(fakeAudio.dispose);
        addTearDown(fakeP2p.dispose);

        final container = ProviderContainer(
          overrides: [
            displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
            hardwareInputGatewayProvider.overrideWithValue(fakeInput),
            audioBeatGatewayProvider.overrideWithValue(fakeAudio),
            p2pSyncGatewayProvider.overrideWithValue(fakeP2p),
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
        final fakeDisplay = FakeDisplayHardwareGateway();
        final fakeInput = FakeHardwareInputGateway();
        final fakeAudio = FakeAudioBeatGateway();
        final fakeP2p = FakeP2pSyncGateway();
        addTearDown(fakeInput.dispose);
        addTearDown(fakeAudio.dispose);
        addTearDown(fakeP2p.dispose);

        final container = ProviderContainer(
          overrides: [
            displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
            hardwareInputGatewayProvider.overrideWithValue(fakeInput),
            audioBeatGatewayProvider.overrideWithValue(fakeAudio),
            p2pSyncGatewayProvider.overrideWithValue(fakeP2p),
          ],
        );
        addTearDown(container.dispose);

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
        final fakeDisplay = FakeDisplayHardwareGateway();
        final fakeInput = FakeHardwareInputGateway();
        final fakeAudio = FakeAudioBeatGateway(
          startOutcome: const Err(MicPermissionDenied()),
        );
        final fakeP2p = FakeP2pSyncGateway();
        addTearDown(fakeInput.dispose);
        addTearDown(fakeAudio.dispose);
        addTearDown(fakeP2p.dispose);

        final container = ProviderContainer(
          overrides: [
            displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
            hardwareInputGatewayProvider.overrideWithValue(fakeInput),
            audioBeatGatewayProvider.overrideWithValue(fakeAudio),
            p2pSyncGatewayProvider.overrideWithValue(fakeP2p),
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
        container.dispose();
      },
    );

    testWidgets(
      'Sync tab hosts CrowdSyncPanel and opens StagePlayerScreen on Start Synced Display',
      (tester) async {
        final fakeDisplay = FakeDisplayHardwareGateway();
        final fakeInput = FakeHardwareInputGateway();
        final fakeAudio = FakeAudioBeatGateway();
        final fakeP2p = FakeP2pSyncGateway();
        addTearDown(fakeInput.dispose);
        addTearDown(fakeAudio.dispose);
        addTearDown(fakeP2p.dispose);

        final container = ProviderContainer(
          overrides: [
            displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
            hardwareInputGatewayProvider.overrideWithValue(fakeInput),
            audioBeatGatewayProvider.overrideWithValue(fakeAudio),
            p2pSyncGatewayProvider.overrideWithValue(fakeP2p),
          ],
        );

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

        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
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

        final fakeDisplay = FakeDisplayHardwareGateway();
        final fakeInput = FakeHardwareInputGateway();
        final fakeAudio = FakeAudioBeatGateway(
          startOutcome: const Err(MicPermissionDenied()),
        );
        final fakeP2p = FakeP2pSyncGateway();
        addTearDown(fakeInput.dispose);
        addTearDown(fakeAudio.dispose);
        addTearDown(fakeP2p.dispose);

        final container = ProviderContainer(
          overrides: [
            displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
            hardwareInputGatewayProvider.overrideWithValue(fakeInput),
            audioBeatGatewayProvider.overrideWithValue(fakeAudio),
            p2pSyncGatewayProvider.overrideWithValue(fakeP2p),
          ],
        );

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

        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      },
    );

    testWidgets(
      'app lifecycle pause and resume while StagePlayerScreen is pushed forwards once without racing BLE advertising',
      (tester) async {
        final fakeDisplay = FakeDisplayHardwareGateway();
        final fakeInput = FakeHardwareInputGateway();
        final fakeAudio = FakeAudioBeatGateway();
        final fakeP2p = FakeP2pSyncGateway();
        addTearDown(fakeInput.dispose);
        addTearDown(fakeAudio.dispose);
        addTearDown(fakeP2p.dispose);

        final container = ProviderContainer(
          overrides: [
            displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
            hardwareInputGatewayProvider.overrideWithValue(fakeInput),
            audioBeatGatewayProvider.overrideWithValue(fakeAudio),
            p2pSyncGatewayProvider.overrideWithValue(fakeP2p),
          ],
        );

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

        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
      },
    );
  });
}
