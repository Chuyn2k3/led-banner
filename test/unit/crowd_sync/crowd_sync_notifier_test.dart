import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_codec.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/crowd_sync_notifier.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/smart_distance_calculator.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SystemP2pSyncGateway', () {
    const channel = MethodChannel('com.ledstudio.app/ble_sync');

    test(
      'startHostAdvertising maps MissingPluginException and PlatformException codes',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final gateway = SystemP2pSyncGateway();
        addTearDown(gateway.dispose);

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw MissingPluginException('missing'),
        );
        expect(
          await gateway.startHostAdvertising(
            roomCode: 'AB23',
            encodedPayload: '{}',
          ),
          const Err<void, P2pSyncFailure>(P2pBleUnavailable()),
        );

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'ble_unavailable'),
        );
        expect(
          await gateway.startHostAdvertising(
            roomCode: 'AB23',
            encodedPayload: '{}',
          ),
          const Err<void, P2pSyncFailure>(P2pBleUnavailable()),
        );

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'gatt_error'),
        );
        expect(
          await gateway.startHostAdvertising(
            roomCode: 'AB23',
            encodedPayload: '{}',
          ),
          const Err<void, P2pSyncFailure>(P2pConnectionFailed()),
        );

        messenger.setMockMethodCallHandler(channel, (call) async => null);
        expect(
          await gateway.startHostAdvertising(
            roomCode: 'AB23',
            encodedPayload: '{}',
          ),
          const Ok<void, P2pSyncFailure>(null),
        );
      },
    );

    test(
      'connectAndSampleBle parses valid payload and rejects malformed responses',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final gateway = SystemP2pSyncGateway();
        addTearDown(gateway.dispose);

        messenger.setMockMethodCallHandler(
          channel,
          (call) async => <String, Object?>{
            'payload': '{"v":1}',
            'samples': <Object?>[
              <String, Object?>{'t1': 100, 't2': 210, 't3': 210, 't4': 120},
              <String, Object?>{'t1': 200, 't2': 310, 't3': 310, 't4': 220},
            ],
          },
        );
        final okResult = await gateway.connectAndSampleBle(
          roomCode: 'AB23',
          readMonoMs: () => 100,
        );
        expect(
          okResult,
          isA<
              Ok<({String encodedPayload, List<BleRawPingSample> pingSamples}),
                  P2pSyncFailure>>(),
        );
        final okValue = (okResult as Ok<
                ({String encodedPayload, List<BleRawPingSample> pingSamples}),
                P2pSyncFailure>)
            .value;
        expect(okValue.encodedPayload, '{"v":1}');
        expect(okValue.pingSamples, const [
          (t1: 100, t2: 210, t3: 210, t4: 120),
          (t1: 200, t2: 310, t3: 310, t4: 220),
        ]);

        // Malformed responses
        final malformedPayloads = <Object?>[
          'not-a-map',
          <String, Object?>{'payload': 123, 'samples': <Object?>[]},
          <String, Object?>{'payload': '{}', 'samples': 'not-a-list'},
          <String, Object?>{
            'payload': '{}',
            'samples': <Object?>['bad-sample'],
          },
          <String, Object?>{
            'payload': '{}',
            'samples': <Object?>[
              <String, Object?>{'t1': '100', 't2': 2, 't3': 3, 't4': 4},
            ],
          },
        ];

        for (final malformed in malformedPayloads) {
          messenger.setMockMethodCallHandler(
            channel,
            (call) async => malformed,
          );
          expect(
            await gateway.connectAndSampleBle(
              roomCode: 'AB23',
              readMonoMs: () => 100,
            ),
            const Err<
                ({String encodedPayload, List<BleRawPingSample> pingSamples}),
                P2pSyncFailure>(P2pConnectionFailed()),
          );
        }

        // stopHostAdvertising handles channel exceptions safely
        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw MissingPluginException('missing'),
        );
        await gateway.stopHostAdvertising();

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'err'),
        );
        await gateway.stopHostAdvertising();
      },
    );

    test(
      'guards disposed state before and after awaits',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final completer = Completer<void>();
        final invoked = <String>[];

        messenger.setMockMethodCallHandler(channel, (call) async {
          invoked.add(call.method);
          if (call.method == 'startHostAdvertising') {
            await completer.future;
          }
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final gateway = SystemP2pSyncGateway();
        final pendingHost = gateway.startHostAdvertising(
          roomCode: 'AB23',
          encodedPayload: '{}',
        );
        await Future<void>.delayed(Duration.zero);

        gateway.dispose();
        completer.complete();

        expect(
          await pendingHost,
          const Err<void, P2pSyncFailure>(P2pBleUnavailable()),
        );
        expect(invoked, ['startHostAdvertising', 'stopHostAdvertising']);

        expect(
          await gateway.connectAndSampleBle(
            roomCode: 'AB23',
            readMonoMs: () => 0,
          ),
          const Err<
              ({String encodedPayload, List<BleRawPingSample> pingSamples}),
              P2pSyncFailure>(P2pBleUnavailable()),
        );
      },
    );
  });

  group('CrowdSyncState', () {
    test('supports copyWith clear flags and value equality', () {
      const a = CrowdSyncState.idle();
      const b = CrowdSyncState(
        role: CrowdSyncRole.idle,
        transport: CrowdSyncTransport.ble,
        roomCode: '',
        totalSlots: 3,
        slotIndex: 0,
        clockOffsetMs: 0,
        sessionStartHostMs: 0,
        calibratedQrFrames: 0,
        isCalibrated: false,
        currentQrPayload: null,
        failure: null,
        isAdvertising: false,
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));

      final modified = a.copyWith(
        role: CrowdSyncRole.host,
        currentQrPayload: '{"v":1}',
        failure: const BleUnavailable(),
      );
      expect(modified.currentQrPayload, '{"v":1}');
      expect(modified.failure, const BleUnavailable());
      expect(modified, isNot(equals(a)));

      final cleared = modified.copyWith(
        clearQrPayload: true,
        clearFailure: true,
      );
      expect(cleared.currentQrPayload, isNull);
      expect(cleared.failure, isNull);
    });
  });

  group('CrowdSyncNotifier', () {
    testWidgets(
      'startHosting with BLE available advertises, emits decodable QR payload, and refreshes hostNowMs every 66ms',
      (tester) async {
        var monoMs = 1000;
        final gateway = FakeP2pSyncGateway()
          ..hostResult = const Ok<void, P2pSyncFailure>(null);
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          final config = BannerConfig.initial().copyWith(
            cues: const [CueItem(id: 'c1', text: 'ENCORE!')],
            distancePreset: DistancePreset.far40m,
            primaryColor: StudioTokens.ledSwatches[2],
          );

          await notifier.startHosting(
            config: config,
            totalSlots: 4,
            customRoomCode: 'stge',
          );

          final state = container.read(crowdSyncProvider);
          expect(state.role, CrowdSyncRole.host);
          expect(state.transport, CrowdSyncTransport.ble);
          expect(state.isAdvertising, isTrue);
          expect(state.isCalibrated, isTrue);
          expect(state.roomCode, 'STGE');
          expect(state.totalSlots, 4);
          expect(state.slotIndex, 0);
          expect(state.failure, isNull);
          expect(state.currentQrPayload, isNotNull);
          expect(gateway.startAdvertisingCount, 1);
          expect(gateway.isAdvertising, isTrue);
          expect(gateway.lastRoomCode, 'STGE');

          final initialDecode =
              CrowdSyncPayloadCodec.decode(state.currentQrPayload!);
          expect(initialDecode, isA<Ok<CrowdSyncQrFrame, CrowdSyncFailure>>());
          final initialFrame =
              (initialDecode as Ok<CrowdSyncQrFrame, CrowdSyncFailure>).value;
          final metrics = SmartDistanceCalculator.resolve(config);
          expect(initialFrame.text, 'ENCORE!');
          expect(initialFrame.totalSlots, 4);
          expect(initialFrame.hostNowMs, 1000);
          expect(initialFrame.matrixRows, metrics.matrixRows);
          expect(initialFrame.velocityDpPerSec, metrics.velocityDpPerSec);
          expect(initialFrame.primaryColorArgb, config.primaryColor.value);

          // Advance monotonic clock and pump 66ms refresh timer
          monoMs = 1066;
          await tester.pump(const Duration(milliseconds: 66));

          final updatedPayload =
              container.read(crowdSyncProvider).currentQrPayload!;
          expect(updatedPayload, isNot(equals(state.currentQrPayload)));
          final updatedFrame = (CrowdSyncPayloadCodec.decode(updatedPayload)
                  as Ok<CrowdSyncQrFrame, CrowdSyncFailure>)
              .value;
          expect(updatedFrame.hostNowMs, 1066);

          // setTotalSlots clamps 2..8 and updates payload immediately
          notifier.setTotalSlots(12);
          expect(container.read(crowdSyncProvider).totalSlots, 8);
          final slotsUpdatedFrame = (CrowdSyncPayloadCodec.decode(
            container.read(crowdSyncProvider).currentQrPayload!,
          ) as Ok<CrowdSyncQrFrame, CrowdSyncFailure>)
              .value;
          expect(slotsUpdatedFrame.totalSlots, 8);

          // setSlotIndex clamps 0..totalSlots-1
          notifier.setSlotIndex(99);
          expect(container.read(crowdSyncProvider).slotIndex, 7);
          notifier.setTotalSlots(3);
          expect(container.read(crowdSyncProvider).totalSlots, 3);
          expect(container.read(crowdSyncProvider).slotIndex, 2);

          final timing = notifier.buildTimingForPlayback();
          expect(timing, isNotNull);
          expect(timing!.clockOffsetMs, 0);
          expect(timing.slotIndex, 2);
          expect(timing.totalSlots, 3);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'startHosting falls back to opticalQr on P2pBleUnavailable while keeping Host active and QR refreshing',
      (tester) async {
        var monoMs = 5000;
        final gateway = FakeP2pSyncGateway()
          ..hostResult = const Err<void, P2pSyncFailure>(P2pBleUnavailable());
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          await notifier.startHosting(config: BannerConfig.initial());

          final state = container.read(crowdSyncProvider);
          expect(state.role, CrowdSyncRole.host);
          expect(state.transport, CrowdSyncTransport.opticalQr);
          expect(state.isAdvertising, isFalse);
          expect(state.isCalibrated, isTrue);
          expect(state.failure, const BleUnavailable());
          expect(state.roomCode.length, 4);
          expect(state.currentQrPayload, isNotNull);

          monoMs = 5066;
          await tester.pump(const Duration(milliseconds: 66));

          final refreshedFrame = (CrowdSyncPayloadCodec.decode(
            container.read(crowdSyncProvider).currentQrPayload!,
          ) as Ok<CrowdSyncQrFrame, CrowdSyncFailure>)
              .value;
          expect(refreshedFrame.hostNowMs, 5066);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'joinViaBle calibrates clockOffsetMs from 5 BLE samples, updates bannerSessionProvider, and builds SyncScrollTiming',
      (tester) async {
        const monoMs = 3000;
        final hostFrame = CrowdSyncQrFrame(
          protocolVersion: CrowdSyncQrFrame.currentVersion,
          roomCode: 'LIVE',
          text: 'DROP IT',
          totalSlots: 5,
          sessionStartHostMs: 4200,
          hostNowMs: 3500,
          velocityDpPerSec: 300,
          matrixRows: 12,
          primaryColorArgb: StudioTokens.ledSwatches[4].value,
        );
        final gateway = FakeP2pSyncGateway()
          ..joinResult = Ok(
            (
              encodedPayload: CrowdSyncPayloadCodec.encode(hostFrame),
              pingSamples: const [
                (t1: 1000, t2: 1510, t3: 1510, t4: 1020), // rtt 20, offset +500
                (t1: 2000, t2: 2800, t3: 2800, t4: 2400), // rtt 400 outlier
                (t1: 3000, t2: 3512, t3: 3512, t4: 3024), // rtt 24, offset +500
                (t1: 4000, t2: 4100, t3: 4100, t4: 4550), // rtt 550 outlier
                (t1: 5000, t2: 5514, t3: 5514, t4: 5028), // rtt 28, offset +500
              ],
            ),
          );

        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          expect(notifier.buildTimingForPlayback(), isNull);

          // Empty room code rejected
          expect(
            await notifier.joinViaBle('   '),
            const Err<void, CrowdSyncFailure>(InvalidQrPayload()),
          );

          final joinResult = await notifier.joinViaBle(' live ');
          expect(joinResult, const Ok<void, CrowdSyncFailure>(null));
          expect(gateway.connectCount, 1);
          expect(gateway.lastRoomCode, 'LIVE');

          final state = container.read(crowdSyncProvider);
          expect(state.role, CrowdSyncRole.joiner);
          expect(state.transport, CrowdSyncTransport.ble);
          expect(state.roomCode, 'LIVE');
          expect(state.totalSlots, 5);
          expect(state.clockOffsetMs, 500);
          expect(state.sessionStartHostMs, 4200);
          expect(state.isCalibrated, isTrue);
          expect(state.failure, isNull);

          final banner = container.read(bannerSessionProvider);
          expect(banner.activeText, 'DROP IT');
          expect(banner.customMatrixRows, 12);
          expect(banner.customVelocityDpPerSec, 300.0);
          expect(banner.primaryColor, StudioTokens.ledSwatches[4]);

          final timing = notifier.buildTimingForPlayback();
          expect(timing, isNotNull);
          expect(timing!.clockOffsetMs, 500);
          expect(timing.sessionStartMonoMs, 4200);
          expect(timing.totalSlots, 5);
          expect(timing.readMonoMs(), 3000);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'ingestScannedQrPayload collects 3 frames, calibrates median offset with 45ms latency, updates banner, and resets on roomCode change',
      (tester) async {
        var monoMs = 1000;
        final gateway = FakeP2pSyncGateway();
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);

          expect(
            notifier.ingestScannedQrPayload('not-json'),
            const Err<void, CrowdSyncFailure>(InvalidQrPayload()),
          );

          String encodeAt(String room, int hostNowMs) {
            return CrowdSyncPayloadCodec.encode(
              CrowdSyncQrFrame(
                protocolVersion: CrowdSyncQrFrame.currentVersion,
                roomCode: room,
                text: 'STAGE LIGHTS',
                totalSlots: 3,
                sessionStartHostMs: 9000,
                hostNowMs: hostNowMs,
                velocityDpPerSec: 140,
                matrixRows: 32,
                primaryColorArgb: StudioTokens.ledSwatches[1].value,
              ),
            );
          }

          // Obs 1: 1500 - 1000 + 45 = 545
          expect(
            notifier.ingestScannedQrPayload(encodeAt('ROOM1', 1500)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(container.read(crowdSyncProvider).calibratedQrFrames, 1);
          expect(container.read(crowdSyncProvider).isCalibrated, isFalse);
          expect(notifier.buildTimingForPlayback(), isNull);

          // Obs 2: 2900 - 2000 + 45 = 945 (outlier)
          monoMs = 2000;
          expect(
            notifier.ingestScannedQrPayload(encodeAt('ROOM1', 2900)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(container.read(crowdSyncProvider).calibratedQrFrames, 2);
          expect(container.read(crowdSyncProvider).isCalibrated, isFalse);

          // Obs 3: 3502 - 3000 + 45 = 547 -> median = 547
          monoMs = 3000;
          expect(
            notifier.ingestScannedQrPayload(encodeAt('ROOM1', 3502)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          final calibrated = container.read(crowdSyncProvider);
          expect(calibrated.role, CrowdSyncRole.joiner);
          expect(calibrated.transport, CrowdSyncTransport.opticalQr);
          expect(calibrated.calibratedQrFrames, 3);
          expect(calibrated.isCalibrated, isTrue);
          expect(calibrated.clockOffsetMs, 547);

          final banner = container.read(bannerSessionProvider);
          expect(banner.activeText, 'STAGE LIGHTS');
          expect(banner.customMatrixRows, 32);
          expect(banner.customVelocityDpPerSec, 140.0);
          expect(banner.primaryColor, StudioTokens.ledSwatches[1]);

          final timing = notifier.buildTimingForPlayback();
          expect(timing, isNotNull);
          expect(timing!.clockOffsetMs, 547);

          // Scanning a different roomCode resets observations & calibration
          monoMs = 4000;
          expect(
            notifier.ingestScannedQrPayload(encodeAt('ROOM2', 4100)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          final resetState = container.read(crowdSyncProvider);
          expect(resetState.roomCode, 'ROOM2');
          expect(resetState.calibratedQrFrames, 1);
          expect(resetState.isCalibrated, isFalse);
          expect(notifier.buildTimingForPlayback(), isNull);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'stopSession, pauseForLifecycle, async race guard, and container disposal cancel timers and stop advertising',
      (tester) async {
        var monoMs = 1000;
        final gate = Completer<void>();
        final gateway = FakeP2pSyncGateway(gate: gate);
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);

          // Async race: stopSession while startHostAdvertising is awaiting
          final pendingHost = notifier.startHosting(
            config: BannerConfig.initial(),
            customRoomCode: 'RACE',
          );
          expect(
            container.read(crowdSyncProvider).role,
            CrowdSyncRole.host,
          );

          await notifier.stopSession();
          expect(
            container.read(crowdSyncProvider),
            const CrowdSyncState.idle(),
          );

          gate.complete();
          await pendingHost;

          expect(
            container.read(crowdSyncProvider),
            const CrowdSyncState.idle(),
          );
          expect(gateway.isAdvertising, isFalse);
          expect(gateway.stopAdvertisingCount, greaterThanOrEqualTo(1));

          // Start a fresh host session (no gate), then pauseForLifecycle & dispose
          gateway.gate = null;
          await notifier.startHosting(
            config: BannerConfig.initial(),
            customRoomCode: 'KEEP',
          );
          expect(container.read(crowdSyncProvider).isAdvertising, isTrue);

          final stopCountBeforePause = gateway.stopAdvertisingCount;
          await notifier.pauseForLifecycle();
          expect(
            container.read(crowdSyncProvider).isAdvertising,
            isFalse,
          );
          expect(
            gateway.stopAdvertisingCount,
            stopCountBeforePause + 1,
          );

          // Advancing timer after pause does not refresh payload
          final pausedPayload =
              container.read(crowdSyncProvider).currentQrPayload;
          monoMs = 2000;
          await tester.pump(const Duration(milliseconds: 132));
          expect(
            container.read(crowdSyncProvider).currentQrPayload,
            pausedPayload,
          );

          // Container disposal triggers stopHostAdvertising
          final stopCountBeforeDispose = gateway.stopAdvertisingCount;
          container.dispose();
          expect(
            gateway.stopAdvertisingCount,
            stopCountBeforeDispose + 1,
          );
        } finally {
          gateway.dispose();
        }
      },
    );
  });
}
