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
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_codec.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/crowd_sync_panel.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/qr_matrix_painter.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/led_engine/presentation/optical_led_view.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/features/monetization/presentation/pro_unlock_sheet.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/features/studio/presentation/studio_screen.dart';
import 'package:led_banner_studio/features/studio/presentation/widgets/studio_control_card.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/services/monetization/ad_gateway.dart';
import 'package:led_banner_studio/services/monetization/iap_gateway.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';
import 'package:led_banner_studio/services/sync/qr_scanner_gateway.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

typedef _Phase2TestHarness = ({
  ProviderContainer container,
  FakeDisplayHardwareGateway display,
  FakeHardwareInputGateway input,
  FakeAudioBeatGateway audio,
  FakeP2pSyncGateway p2p,
  FakeQrScannerGateway qrScanner,
});

Future<_Phase2TestHarness> _createHarness(
  WidgetTester tester, {
  FakeAudioBeatGateway? audio,
  FakeP2pSyncGateway? p2p,
  FakeQrScannerGateway? qrScanner,
  Clock? clock,
  int Function()? readMonoMs,
  bool grantPro = true,
}) async {
  final db = AppDatabase(NativeDatabase.memory());
  final resolvedClock = clock ?? Clock.fixed(DateTime.utc(2026, 12, 17));
  final presetRepo = PresetRepository(db, resolvedClock);
  final entitlementRepo = EntitlementRepository(db, resolvedClock);
  if (grantPro) {
    await entitlementRepo.setLifetimePro(true);
  }

  final fakeDisplay = FakeDisplayHardwareGateway();
  final fakeInput = FakeHardwareInputGateway();
  final fakeAudio = audio ?? FakeAudioBeatGateway();
  final fakeP2p = p2p ?? FakeP2pSyncGateway();
  final fakeQrScanner = qrScanner ?? FakeQrScannerGateway();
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
      clockProvider.overrideWithValue(resolvedClock),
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

  await container
      .read(entitlementProvider.notifier)
      .initializeAndRestore(preloadAd: false);

  return (
    container: container,
    display: fakeDisplay,
    input: fakeInput,
    audio: fakeAudio,
    p2p: fakeP2p,
    qrScanner: fakeQrScanner,
  );
}

void main() {
  group('Phase 2 Beat-Reactive & Crowd-Sync E2E Flows', () {
    testWidgets(
      'Beat MicPermissionDenied shows BeatFallbackBar, updates BPM on 400ms tap-tempo, and drives OpticalLedView beatLevel > 0',
      (tester) async {
        var now = DateTime.utc(2026, 12, 17, 12);
        final harness = await _createHarness(
          tester,
          audio: FakeAudioBeatGateway(
            startOutcome: const Err(MicPermissionDenied()),
          ),
          clock: Clock(() => now),
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: harness.container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        expect(find.byType(BeatFallbackBar), findsNothing);
        expect(
          tester.widget<OpticalLedView>(find.byType(OpticalLedView)).beatLevel,
          0.0,
        );

        await tester.ensureVisible(find.text('Beat'));
        await tester.tap(find.text('Beat'));
        await tester.pump();

        expect(find.byType(BeatFallbackBar), findsOneWidget);
        expect(find.text('120 BPM'), findsOneWidget);
        expect(find.text('Tap'), findsOneWidget);
        expect(
          harness.container.read(beatReactiveProvider).mode,
          BeatMode.tapTempoFallback,
        );

        await tester.ensureVisible(find.text('Tap'));
        await tester.tap(find.text('Tap'));
        await tester.pump(const Duration(milliseconds: 64));

        now = now.add(const Duration(milliseconds: 400));
        await tester.tap(find.text('Tap'));
        await tester.pump();

        expect(find.text('150 BPM'), findsOneWidget);
        expect(
          harness.container.read(beatReactiveProvider).bpm,
          closeTo(150.0, 1e-6),
        );
        expect(
          tester.widget<OpticalLedView>(find.byType(OpticalLedView)).beatLevel,
          greaterThan(0.0),
        );

        await harness.container
            .read(beatReactiveProvider.notifier)
            .setEnabled(false);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Sync Host with P2pBleUnavailable falls back to Optical QR, updates slot count, and tears down cleanly',
      (tester) async {
        final harness = await _createHarness(
          tester,
          p2p: FakeP2pSyncGateway(
            hostResult: const Err(P2pBleUnavailable()),
          ),
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: harness.container,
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

        expect(find.text('Optical QR'), findsOneWidget);
        expect(find.byType(DynamicQrCard), findsOneWidget);

        final hostState = harness.container.read(crowdSyncProvider);
        expect(hostState.role, CrowdSyncRole.host);
        expect(hostState.transport, CrowdSyncTransport.opticalQr);
        expect(hostState.failure, const BleUnavailable());

        await tester.ensureVisible(find.text('4 phones'));
        await tester.tap(find.text('4 phones'));
        await tester.pump();

        final updatedState = harness.container.read(crowdSyncProvider);
        expect(updatedState.totalSlots, 4);
        expect(updatedState.currentQrPayload, isNotNull);

        final decoded =
            CrowdSyncPayloadCodec.decode(updatedState.currentQrPayload!);
        expect(decoded, isA<Ok<CrowdSyncQrFrame, CrowdSyncFailure>>());
        final frame = (decoded as Ok<CrowdSyncQrFrame, CrowdSyncFailure>).value;
        expect(frame.totalSlots, 4);

        final qrCard = tester.widget<DynamicQrCard>(find.byType(DynamicQrCard));
        expect(qrCard.data, updatedState.currentQrPayload);

        await tester.ensureVisible(find.text('Leave Sync'));
        await tester.tap(find.text('Leave Sync'));
        await tester.pump();

        expect(
          harness.container.read(crowdSyncProvider),
          const CrowdSyncState.idle(),
        );
        expect(find.byType(DynamicQrCard), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Sync Join falls back to _QrPasteDialog when camera is unavailable, validates inline, stays open across 3 frames, selects Slot 2/3, and opens StagePlayerScreen',
      (tester) async {
        var monoMs = 1000;
        final harness = await _createHarness(
          tester,
          qrScanner: FakeQrScannerGateway(
            startOutcome: const Err(QrCameraUnavailable()),
          ),
          readMonoMs: () => monoMs,
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: harness.container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text('Sync'));
        await tester.tap(find.text('Sync'));
        await tester.pump();

        await tester.ensureVisible(find.text('Join'));
        await tester.tap(find.text('Join'));
        await tester.pump();

        await tester.ensureVisible(find.text('Scan Host QR'));
        await tester.tap(find.text('Scan Host QR'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(harness.qrScanner.startCount, 1);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Calibrating QR 0/3'),
          ),
          findsOneWidget,
        );

        final dialogFieldFinder = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        final dialogSubmitFinder = find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.text('Scan Host QR'),
            )
            .last;

        // Invalid payload shows inline error inside dialog and keeps dialog open
        await tester.enterText(dialogFieldFinder, 'not-a-valid-qr');
        await tester.pump();
        await tester.tap(dialogSubmitFinder);
        await tester.pump();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(
              'Invalid QR code — scan a host QR from LED Studio',
            ),
          ),
          findsOneWidget,
        );

        for (var i = 0; i < 3; i++) {
          monoMs = 1000 + (i * 100);
          final payload = CrowdSyncPayloadCodec.encode(
            CrowdSyncQrFrame(
              protocolVersion: CrowdSyncQrFrame.currentVersion,
              roomCode: 'CRWD',
              text: 'CROWD SYNCED',
              totalSlots: 3,
              sessionStartHostMs: 5000,
              hostNowMs: 1500 + (i * 100),
              velocityDpPerSec: 220,
              matrixRows: 20,
              primaryColorArgb: StudioTokens.ledSwatches[1].value,
            ),
          );

          await tester.enterText(dialogFieldFinder, payload);
          await tester.pump();
          await tester.tap(dialogSubmitFinder);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          if (i < 2) {
            expect(find.byType(AlertDialog), findsOneWidget);
            expect(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.text('Calibrating QR ${i + 1}/3'),
              ),
              findsOneWidget,
            );
            expect(
              tester.widget<TextField>(dialogFieldFinder).controller?.text,
              isEmpty,
            );
          } else {
            expect(find.byType(AlertDialog), findsNothing);
          }
        }

        expect(find.text('Synced and ready'), findsOneWidget);
        expect(find.text('Slot 1/3'), findsOneWidget);
        expect(find.text('Slot 2/3'), findsOneWidget);
        expect(find.text('Slot 3/3'), findsOneWidget);
        expect(
          harness.container.read(bannerSessionProvider).activeText,
          'CROWD SYNCED',
        );
        expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller
              ?.text,
          'CROWD SYNCED',
        );

        await tester.ensureVisible(find.text('Slot 2/3'));
        await tester.tap(find.text('Slot 2/3'));
        await tester.pump();
        expect(harness.container.read(crowdSyncProvider).slotIndex, 1);

        await tester.ensureVisible(find.text('Start Synced Display'));
        await tester.tap(find.text('Start Synced Display'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(find.byType(StagePlayerScreen), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(StagePlayerScreen),
            matching: find.text('Slot 2/3'),
          ),
          findsOneWidget,
        );

        final ledView = tester.widget<OpticalLedView>(
          find.descendant(
            of: find.byType(StagePlayerScreen),
            matching: find.byType(OpticalLedView),
          ),
        );
        expect(ledView.config.activeText, 'CROWD SYNCED');
        expect(ledView.syncTiming, isNotNull);
        expect(ledView.syncTiming!.slotIndex, 1);
        expect(ledView.syncTiming!.totalSlots, 3);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    for (final (logicalSize, textScale) in const [
      (Size(320, 568), 1.0),
      (Size(390, 844), 1.0),
      (Size(390, 844), 1.6),
      (Size(430, 932), 1.8),
    ]) {
      testWidgets(
        'renders BeatFallbackBar and Sync Host DynamicQrCard with zero overflow at $logicalSize scale ${textScale}x',
        (tester) async {
          tester.view.devicePixelRatio = 2.0;
          tester.view.physicalSize = logicalSize * 2.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final harness = await _createHarness(
            tester,
            audio: FakeAudioBeatGateway(
              startOutcome: const Err(MicPermissionDenied()),
            ),
            p2p: FakeP2pSyncGateway(
              hostResult: const Err(P2pBleUnavailable()),
            ),
          );

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: harness.container,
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

          await tester.ensureVisible(find.text('Beat'));
          await tester.tap(find.text('Beat'));
          await tester.pump();

          expect(find.byType(BeatFallbackBar), findsOneWidget);
          expect(find.text('120 BPM'), findsOneWidget);

          await tester.ensureVisible(find.text('Sync'));
          await tester.tap(find.text('Sync'));
          await tester.pump();

          await tester.ensureVisible(find.text('Start Sync'));
          await tester.tap(find.text('Start Sync'));
          await tester.pump();

          expect(find.text('Optical QR'), findsOneWidget);
          expect(find.byType(DynamicQrCard), findsOneWidget);

          final beatBarRect = tester.getRect(find.byType(BeatFallbackBar));
          expect(beatBarRect.left, greaterThanOrEqualTo(-0.5));
          expect(
            beatBarRect.right,
            lessThanOrEqualTo(logicalSize.width + 0.5),
          );

          final qrCardRect = tester.getRect(find.byType(DynamicQrCard));
          expect(qrCardRect.left, greaterThanOrEqualTo(-0.5));
          expect(
            qrCardRect.right,
            lessThanOrEqualTo(logicalSize.width + 0.5),
          );

          await harness.container
              .read(beatReactiveProvider.notifier)
              .setEnabled(false);
          await harness.container
              .read(crowdSyncProvider.notifier)
              .stopSession();
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }

    testWidgets(
      'non-Pro user tapping Beat or Crowd-Sync actions opens ProUnlockSheet instead of activating',
      (tester) async {
        final harness = await _createHarness(tester, grantPro: false);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: harness.container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text('Beat'));
        await tester.tap(find.text('Beat'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(ProUnlockSheet), findsOneWidget);
        expect(
          harness.container.read(beatReactiveProvider).mode,
          BeatMode.inactive,
        );

        await tester.tap(find.byTooltip('Close'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.byType(ProUnlockSheet), findsNothing);

        await tester.ensureVisible(find.text('Sync'));
        await tester.tap(find.text('Sync'));
        await tester.pump();

        await tester.ensureVisible(find.text('Start Sync'));
        await tester.tap(find.text('Start Sync'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(ProUnlockSheet), findsOneWidget);
        expect(
          harness.container.read(crowdSyncProvider).role,
          CrowdSyncRole.idle,
        );

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Sync Join with camera permission denied shows Open Settings banner without opening paste dialog',
      (tester) async {
        final harness = await _createHarness(
          tester,
          qrScanner: FakeQrScannerGateway(
            startOutcome: const Err(QrCameraPermissionDenied()),
          ),
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: harness.container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text('Sync'));
        await tester.tap(find.text('Sync'));
        await tester.pump();

        await tester.ensureVisible(find.text('Join'));
        await tester.tap(find.text('Join'));
        await tester.pump();

        await tester.ensureVisible(find.text('Scan Host QR'));
        await tester.tap(find.text('Scan Host QR'));
        await tester.pump();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Open Settings'), findsOneWidget);
        expect(
          harness.container.read(crowdSyncProvider).failure,
          const CameraPermissionDenied(),
        );

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Sync Join with live camera scanner calibrates from 3 streamed frames and auto-stops camera',
      (tester) async {
        var monoMs = 1000;
        final harness = await _createHarness(
          tester,
          readMonoMs: () => monoMs,
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: harness.container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text('Sync'));
        await tester.tap(find.text('Sync'));
        await tester.pump();

        await tester.ensureVisible(find.text('Join'));
        await tester.tap(find.text('Join'));
        await tester.pump();

        await tester.ensureVisible(find.text('Scan Host QR'));
        await tester.tap(find.text('Scan Host QR'));
        await tester.pump();

        expect(find.byType(AlertDialog), findsNothing);
        expect(harness.qrScanner.startCount, 1);
        expect(harness.qrScanner.isScanning, isTrue);

        for (var i = 0; i < 3; i++) {
          monoMs = 1000 + (i * 100);
          harness.qrScanner.emitPayload(
            CrowdSyncPayloadCodec.encode(
              CrowdSyncQrFrame(
                protocolVersion: CrowdSyncQrFrame.currentVersion,
                roomCode: 'LIVE',
                text: 'CAM SYNC',
                totalSlots: 3,
                sessionStartHostMs: 5000,
                hostNowMs: 2000 + (i * 100),
                velocityDpPerSec: 220,
                matrixRows: 20,
                primaryColorArgb: StudioTokens.ledSwatches[0].value,
              ),
            ),
          );
          await tester.pump();
        }

        expect(find.text('Synced and ready'), findsOneWidget);
        expect(harness.qrScanner.isScanning, isFalse);
        expect(harness.qrScanner.stopCount, greaterThanOrEqualTo(1));

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'Host 66ms QR payload ticks rebuild DynamicQrCard without rebuilding StudioScreen, OpticalLedView, StudioControlCard, or CrowdSyncPanel',
      (tester) async {
        var monoMs = 10000;
        final harness = await _createHarness(
          tester,
          p2p: FakeP2pSyncGateway(
            hostResult: const Err(P2pBleUnavailable()),
          ),
          readMonoMs: () => monoMs,
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: harness.container,
            child: const LedStudioApp(),
          ),
        );
        await tester.pump();

        // Pause OpticalLedView's internal scroll ticker so any OpticalLedView
        // rebuild during the 66ms ticks would come solely from provider invalidation.
        harness.container
            .read(bannerSessionProvider.notifier)
            .setScrollDirection(ScrollDirection.staticCenter);
        await tester.pump();

        await tester.ensureVisible(find.text('Sync'));
        await tester.tap(find.text('Sync'));
        await tester.pump();

        await tester.ensureVisible(find.text('Start Sync'));
        await tester.tap(find.text('Start Sync'));
        await tester.pump();

        expect(find.byType(DynamicQrCard), findsOneWidget);
        final initialPayload =
            tester.widget<DynamicQrCard>(find.byType(DynamicQrCard)).data;
        expect(initialPayload, isNotEmpty);

        var studioScreenBuilds = 0;
        var opticalLedBuilds = 0;
        var studioControlCardBuilds = 0;
        var crowdSyncPanelBuilds = 0;
        var dynamicQrCardBuilds = 0;

        final previousHook = debugOnRebuildDirtyWidget;
        addTearDown(() => debugOnRebuildDirtyWidget = previousHook);
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          previousHook?.call(element, builtOnce);
          final widget = element.widget;
          if (widget is StudioScreen) {
            studioScreenBuilds++;
          } else if (widget is OpticalLedView) {
            opticalLedBuilds++;
          } else if (widget is StudioControlCard) {
            studioControlCardBuilds++;
          } else if (widget is CrowdSyncPanel) {
            crowdSyncPanelBuilds++;
          } else if (widget is DynamicQrCard) {
            dynamicQrCardBuilds++;
          }
        };

        final observedPayloads = <String>[initialPayload];
        for (var i = 0; i < 5; i++) {
          monoMs += 66;
          await tester.pump(const Duration(milliseconds: 66));

          final currentPayload =
              tester.widget<DynamicQrCard>(find.byType(DynamicQrCard)).data;
          expect(currentPayload, isNot(equals(observedPayloads.last)));
          final decoded = CrowdSyncPayloadCodec.decode(currentPayload);
          expect(decoded, isA<Ok<CrowdSyncQrFrame, CrowdSyncFailure>>());
          final frame =
              (decoded as Ok<CrowdSyncQrFrame, CrowdSyncFailure>).value;
          expect(frame.hostNowMs, monoMs);
          observedPayloads.add(currentPayload);
        }

        expect(observedPayloads.toSet(), hasLength(6));
        expect(dynamicQrCardBuilds, 5);
        expect(studioScreenBuilds, 0);
        expect(opticalLedBuilds, 0);
        expect(studioControlCardBuilds, 0);
        expect(crowdSyncPanelBuilds, 0);

        await harness.container.read(crowdSyncProvider.notifier).stopSession();
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });
}
