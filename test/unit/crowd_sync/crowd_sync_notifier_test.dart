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
import 'package:led_banner_studio/features/led_engine/domain/synced_scroll_math.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';
import 'package:led_banner_studio/services/sync/qr_scanner_gateway.dart';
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

    test(
      'stopHostAdvertising preempts stalled startHostAdvertising without queue deadlock and updateHostPayload handles channel errors',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final startCompleter = Completer<void>();
        final invoked = <String>[];

        messenger.setMockMethodCallHandler(channel, (call) async {
          invoked.add(call.method);
          if (call.method == 'startHostAdvertising') {
            await startCompleter.future;
          }
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final gateway = SystemP2pSyncGateway();
        addTearDown(gateway.dispose);

        final pendingStart = gateway.startHostAdvertising(
          roomCode: 'AB23',
          encodedPayload: '{}',
        );
        await Future<void>.delayed(Duration.zero);

        // Must complete immediately without waiting for stalled startHostAdvertising
        await gateway.stopHostAdvertising();
        expect(invoked, ['startHostAdvertising', 'stopHostAdvertising']);

        startCompleter.complete();
        expect(
          await pendingStart,
          const Err<void, P2pSyncFailure>(P2pBleUnavailable()),
        );

        await gateway.updateHostPayload(encodedPayload: '{"v":1}');
        expect(invoked.last, 'updateHostPayload');

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw MissingPluginException('missing'),
        );
        await gateway.updateHostPayload(encodedPayload: '{"v":1}');

        messenger.setMockMethodCallHandler(
          channel,
          (call) => throw PlatformException(code: 'err'),
        );
        await gateway.updateHostPayload(encodedPayload: '{"v":1}');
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
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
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
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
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
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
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
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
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
            notifier.ingestScannedQrPayload(encodeAt('RM01', 1500)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(container.read(crowdSyncProvider).calibratedQrFrames, 1);
          expect(container.read(crowdSyncProvider).isCalibrated, isFalse);
          expect(notifier.buildTimingForPlayback(), isNull);

          // Obs 2: 2900 - 2000 + 45 = 945 (outlier)
          monoMs = 2000;
          expect(
            notifier.ingestScannedQrPayload(encodeAt('RM01', 2900)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(container.read(crowdSyncProvider).calibratedQrFrames, 2);
          expect(container.read(crowdSyncProvider).isCalibrated, isFalse);

          // Obs 3: 3502 - 3000 + 45 = 547 -> median = 547
          monoMs = 3000;
          expect(
            notifier.ingestScannedQrPayload(encodeAt('RM01', 3502)),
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
            notifier.ingestScannedQrPayload(encodeAt('RM02', 4100)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          final resetState = container.read(crowdSyncProvider);
          expect(resetState.roomCode, 'RM02');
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
      'ingestScannedQrPayload ignores duplicate/out-of-order frames and resets on sessionStartHostMs change',
      (tester) async {
        var monoMs = 1000;
        final gateway = FakeP2pSyncGateway();
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);

          String encodeAt(String room, int t0, int hostNowMs) {
            return CrowdSyncPayloadCodec.encode(
              CrowdSyncQrFrame(
                protocolVersion: CrowdSyncQrFrame.currentVersion,
                roomCode: room,
                text: 'STRICT',
                totalSlots: 2,
                sessionStartHostMs: t0,
                hostNowMs: hostNowMs,
                velocityDpPerSec: 220,
                matrixRows: 20,
                primaryColorArgb: 0xFFFFFFFF,
              ),
            );
          }

          expect(
            notifier.ingestScannedQrPayload(encodeAt('SS01', 9000, 1500)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(container.read(crowdSyncProvider).calibratedQrFrames, 1);

          // Duplicate and out-of-order host timestamps are ignored.
          expect(
            notifier.ingestScannedQrPayload(encodeAt('SS01', 9000, 1500)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(
            notifier.ingestScannedQrPayload(encodeAt('SS01', 9000, 1400)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(container.read(crowdSyncProvider).calibratedQrFrames, 1);
          expect(container.read(crowdSyncProvider).isCalibrated, isFalse);

          monoMs = 2000;
          expect(
            notifier.ingestScannedQrPayload(encodeAt('SS01', 9000, 1600)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(container.read(crowdSyncProvider).calibratedQrFrames, 2);

          monoMs = 3000;
          expect(
            notifier.ingestScannedQrPayload(encodeAt('SS01', 9000, 1700)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(container.read(crowdSyncProvider).isCalibrated, isTrue);

          // New session with the same room code resets observations.
          monoMs = 4000;
          expect(
            notifier.ingestScannedQrPayload(encodeAt('SS01', 9999, 1800)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          final reset = container.read(crowdSyncProvider);
          expect(reset.isCalibrated, isFalse);
          expect(reset.calibratedQrFrames, 1);
          expect(reset.sessionStartHostMs, 9999);
          expect(notifier.buildTimingForPlayback(), isNull);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'joinViaBle rejects room codes that are not 4 alphanumeric characters',
      (tester) async {
        final gateway = FakeP2pSyncGateway();
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          expect(
            await notifier.joinViaBle('ROOM1'),
            const Err<void, CrowdSyncFailure>(InvalidQrPayload()),
          );
          expect(
            container.read(crowdSyncProvider).failure,
            const InvalidQrPayload(),
          );
          expect(
            await notifier.joinViaBle('AB'),
            const Err<void, CrowdSyncFailure>(InvalidQrPayload()),
          );
          expect(
            container.read(crowdSyncProvider).failure,
            const InvalidQrPayload(),
          );
          expect(
            await notifier.joinViaBle('AB-1'),
            const Err<void, CrowdSyncFailure>(InvalidQrPayload()),
          );
          expect(
            container.read(crowdSyncProvider).failure,
            const InvalidQrPayload(),
          );
          expect(gateway.connectCount, 0);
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
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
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

    testWidgets(
      'resumeFromLifecycle restarts host QR refresh timer and BLE advertising, and falls back to opticalQr if BLE is unavailable',
      (tester) async {
        var monoMs = 1000;
        final gateway = FakeP2pSyncGateway()
          ..hostResult = const Ok<void, P2pSyncFailure>(null);
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          await notifier.startHosting(
            config: BannerConfig.initial(),
            customRoomCode: 'LIFE',
          );
          expect(container.read(crowdSyncProvider).isAdvertising, isTrue);
          expect(gateway.startAdvertisingCount, 1);

          await notifier.pauseForLifecycle();
          expect(container.read(crowdSyncProvider).isAdvertising, isFalse);

          // Resume with BLE available
          monoMs = 2000;
          await notifier.resumeFromLifecycle();
          final resumed = container.read(crowdSyncProvider);
          expect(resumed.role, CrowdSyncRole.host);
          expect(resumed.transport, CrowdSyncTransport.ble);
          expect(resumed.isAdvertising, isTrue);
          expect(gateway.startAdvertisingCount, 2);

          final resumedFrame = (CrowdSyncPayloadCodec.decode(
            resumed.currentQrPayload!,
          ) as Ok<CrowdSyncQrFrame, CrowdSyncFailure>)
              .value;
          expect(resumedFrame.hostNowMs, 2000);

          // Timer refreshes QR payload again after 66ms
          monoMs = 2066;
          await tester.pump(const Duration(milliseconds: 66));
          final tickedFrame = (CrowdSyncPayloadCodec.decode(
            container.read(crowdSyncProvider).currentQrPayload!,
          ) as Ok<CrowdSyncQrFrame, CrowdSyncFailure>)
              .value;
          expect(tickedFrame.hostNowMs, 2066);

          // Pause then resume when BLE becomes unavailable -> falls back to opticalQr while keeping host active
          await notifier.pauseForLifecycle();
          gateway.hostResult =
              const Err<void, P2pSyncFailure>(P2pBleUnavailable());
          monoMs = 3000;
          await notifier.resumeFromLifecycle();

          final fallbackState = container.read(crowdSyncProvider);
          expect(fallbackState.role, CrowdSyncRole.host);
          expect(fallbackState.transport, CrowdSyncTransport.opticalQr);
          expect(fallbackState.isAdvertising, isFalse);
          expect(fallbackState.failure, const BleUnavailable());
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'setTotalSlots while hosting over BLE updates gateway.lastEncodedPayload with new totalSlots',
      (tester) async {
        const monoMs = 1000;
        final gateway = FakeP2pSyncGateway()
          ..hostResult = const Ok<void, P2pSyncFailure>(null);
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          await notifier.startHosting(
            config: BannerConfig.initial(),
            totalSlots: 3,
            customRoomCode: 'SLOT',
          );
          expect(gateway.startAdvertisingCount, 1);

          notifier.setTotalSlots(6);
          await tester.pump();

          expect(gateway.startAdvertisingCount, 2);
          expect(gateway.lastEncodedPayload, isNotNull);
          final advertisedFrame = (CrowdSyncPayloadCodec.decode(
            gateway.lastEncodedPayload!,
          ) as Ok<CrowdSyncQrFrame, CrowdSyncFailure>)
              .value;
          expect(advertisedFrame.totalSlots, 6);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'stopSession and pauseForLifecycle do not clobber a concurrent startHosting when stopHostAdvertising awaits',
      (tester) async {
        final stopGate = Completer<void>();
        final gateway = _DelayedStopP2pGateway(stopGate: stopGate);
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => 1000),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          await notifier.startHosting(
            config: BannerConfig.initial(),
            customRoomCode: 'ONE1',
          );

          // Start stopSession(), which awaits stopHostAdvertising()
          final pendingStop = notifier.stopSession();
          // Concurrently start a brand-new host session
          final pendingRestart = notifier.startHosting(
            config: BannerConfig.initial(),
            customRoomCode: 'TWO2',
          );

          stopGate.complete();
          await Future.wait([pendingStop, pendingRestart]);

          final afterStopRace = container.read(crowdSyncProvider);
          expect(afterStopRace.role, CrowdSyncRole.host);
          expect(afterStopRace.roomCode, 'TWO2');
          expect(afterStopRace.isAdvertising, isTrue);

          // Now test pauseForLifecycle() racing against startHosting()
          final pauseStopGate = Completer<void>();
          gateway.stopGate = pauseStopGate;

          final pendingPause = notifier.pauseForLifecycle();
          final pendingResumeHost = notifier.startHosting(
            config: BannerConfig.initial(),
            customRoomCode: 'THRE',
          );

          pauseStopGate.complete();
          await Future.wait([pendingPause, pendingResumeHost]);

          final afterPauseRace = container.read(crowdSyncProvider);
          expect(afterPauseRace.role, CrowdSyncRole.host);
          expect(afterPauseRace.roomCode, 'THRE');
          expect(afterPauseRace.isAdvertising, isTrue);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'joinViaBle failure from Host clears stale host role and currentQrPayload',
      (tester) async {
        final gateway = FakeP2pSyncGateway()
          ..hostResult = const Ok<void, P2pSyncFailure>(null)
          ..joinResult = const Err<BleConnectResult, P2pSyncFailure>(
            P2pConnectionFailed(),
          );
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => 1000),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          await notifier.startHosting(
            config: BannerConfig.initial(),
            totalSlots: 4,
            customRoomCode: 'HOST',
          );
          expect(container.read(crowdSyncProvider).role, CrowdSyncRole.host);
          expect(
            container.read(crowdSyncProvider).currentQrPayload,
            isNotNull,
          );

          final joinResult = await notifier.joinViaBle('JOIN');
          expect(
            joinResult,
            const Err<void, CrowdSyncFailure>(CalibrationTimeout()),
          );

          final state = container.read(crowdSyncProvider);
          expect(state.role, CrowdSyncRole.idle);
          expect(state.currentQrPayload, isNull);
          expect(state.isAdvertising, isFalse);
          expect(state.isCalibrated, isFalse);
          expect(state.failure, const CalibrationTimeout());
          expect(state.totalSlots, 4);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'ingestScannedQrPayload bounds rolling observations and skips redundant banner writes when unchanged',
      (tester) async {
        var monoMs = 1000;
        final gateway = FakeP2pSyncGateway();
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          var bannerUpdates = 0;
          container.listen(bannerSessionProvider, (_, __) {
            bannerUpdates++;
          });

          String encodeAt(int hostNowMs, {String text = 'SAME'}) {
            return CrowdSyncPayloadCodec.encode(
              CrowdSyncQrFrame(
                protocolVersion: CrowdSyncQrFrame.currentVersion,
                roomCode: 'CAP1',
                text: text,
                totalSlots: 3,
                sessionStartHostMs: 9000,
                hostNowMs: hostNowMs,
                velocityDpPerSec: 220,
                matrixRows: 20,
                primaryColorArgb: StudioTokens.ledSwatches[0].value,
              ),
            );
          }

          for (var i = 0; i < 15; i++) {
            monoMs = 1000 + (i * 66);
            expect(
              notifier.ingestScannedQrPayload(encodeAt(monoMs + 500)),
              const Ok<void, CrowdSyncFailure>(null),
            );
          }

          final updatesAfterSameText = bannerUpdates;
          expect(updatesAfterSameText, greaterThan(0));

          // Next frame with identical banner properties should NOT write to bannerSessionProvider again
          monoMs += 66;
          expect(
            notifier.ingestScannedQrPayload(encodeAt(monoMs + 500)),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(bannerUpdates, updatesAfterSameText);

          // Changing text DOES update bannerSessionProvider
          monoMs += 66;
          expect(
            notifier.ingestScannedQrPayload(
              encodeAt(monoMs + 500, text: 'CHANGED'),
            ),
            const Ok<void, CrowdSyncFailure>(null),
          );
          expect(bannerUpdates, greaterThan(updatesAfterSameText));
          expect(container.read(bannerSessionProvider).activeText, 'CHANGED');
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'pauseForLifecycle cancels in-flight joinViaBle from idle and clears isConnecting',
      (tester) async {
        final gate = Completer<void>();
        final gateway = FakeP2pSyncGateway(
          gate: gate,
          joinResult: const Err(P2pConnectionFailed()),
        );
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => 1000),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          final pendingJoin = notifier.joinViaBle('JOIN');
          await tester.pump();

          expect(container.read(crowdSyncProvider).role, CrowdSyncRole.idle);
          expect(container.read(crowdSyncProvider).isConnecting, isTrue);

          final cancelCountBeforePause = gateway.cancelJoinCount;
          await notifier.pauseForLifecycle();
          expect(gateway.cancelJoinCount, cancelCountBeforePause + 1);
          expect(container.read(crowdSyncProvider).isConnecting, isFalse);

          gate.complete();
          expect(
            await pendingJoin,
            const Err<void, CrowdSyncFailure>(CalibrationTimeout()),
          );
          expect(container.read(crowdSyncProvider).isConnecting, isFalse);
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'live bannerSessionProvider synced-field edit calls updateHostPayload without restarting advertising, while isMirrored edit is ignored',
      (tester) async {
        var monoMs = 1000;
        final gateway = FakeP2pSyncGateway()
          ..hostResult = const Ok<void, P2pSyncFailure>(null);
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(gateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final syncNotifier = container.read(crowdSyncProvider.notifier);
          final bannerNotifier = container.read(bannerSessionProvider.notifier);

          await syncNotifier.startHosting(
            config: container.read(bannerSessionProvider),
            customRoomCode: 'LIVE',
          );
          expect(gateway.startAdvertisingCount, 1);
          expect(gateway.updatePayloadCount, 0);

          // Non-synced field edit (isMirrored) must not trigger updateHostPayload
          bannerNotifier.toggleMirror();
          await tester.pump();
          expect(gateway.updatePayloadCount, 0);
          expect(gateway.startAdvertisingCount, 1);

          // Synced field edit updates payload in place without restarting advertising
          monoMs = 1200;
          bannerNotifier.updateActiveCueText('GO TEAM');
          await tester.pump();

          expect(gateway.startAdvertisingCount, 1);
          expect(gateway.updatePayloadCount, 1);
          expect(gateway.lastEncodedPayload, isNotNull);
          final decoded = (CrowdSyncPayloadCodec.decode(
            gateway.lastEncodedPayload!,
          ) as Ok<CrowdSyncQrFrame, CrowdSyncFailure>)
              .value;
          expect(decoded.text, 'GO TEAM');
        } finally {
          container.dispose();
          gateway.dispose();
        }
      },
    );

    testWidgets(
      'startCameraQrScan maps permission denied, unavailable fallback, and 3-frame calibration auto-stop',
      (tester) async {
        var monoMs = 1000;
        final p2p = FakeP2pSyncGateway();
        final qrScanner = FakeQrScannerGateway(
          startOutcome: const Err(QrCameraPermissionDenied()),
        );
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(p2p),
            qrScannerGatewayProvider.overrideWithValue(qrScanner),
            monotonicClockMsProvider.overrideWithValue(() => monoMs),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);

          // Permission denied sets CameraPermissionDenied failure
          expect(
            await notifier.startCameraQrScan(),
            const Err<bool, CrowdSyncFailure>(CameraPermissionDenied()),
          );
          expect(
            container.read(crowdSyncProvider).failure,
            const CameraPermissionDenied(),
          );

          // Camera unavailable clears failure and returns Ok(false) without flashing banner
          qrScanner.startOutcome = const Err(QrCameraUnavailable());
          expect(
            await notifier.startCameraQrScan(),
            const Ok<bool, CrowdSyncFailure>(false),
          );
          expect(container.read(crowdSyncProvider).failure, isNull);

          // Camera available streams 3 frames, calibrates, and auto-stops scanner
          qrScanner.startOutcome = null;
          expect(
            await notifier.startCameraQrScan(),
            const Ok<bool, CrowdSyncFailure>(true),
          );
          expect(qrScanner.isScanning, isTrue);

          for (var i = 0; i < 3; i++) {
            monoMs = 1000 + (i * 100);
            qrScanner.emitPayload(
              CrowdSyncPayloadCodec.encode(
                CrowdSyncQrFrame(
                  protocolVersion: CrowdSyncQrFrame.currentVersion,
                  roomCode: 'CAM1',
                  text: 'LIVE CAM',
                  totalSlots: 3,
                  sessionStartHostMs: 5000,
                  hostNowMs: 1500 + (i * 100),
                  velocityDpPerSec: 220,
                  matrixRows: 20,
                  primaryColorArgb: StudioTokens.ledSwatches[0].value,
                ),
              ),
            );
            await tester.pump();
          }

          final calibrated = container.read(crowdSyncProvider);
          expect(calibrated.role, CrowdSyncRole.joiner);
          expect(calibrated.transport, CrowdSyncTransport.opticalQr);
          expect(calibrated.isCalibrated, isTrue);
          expect(calibrated.calibratedQrFrames, 3);
          expect(qrScanner.isScanning, isFalse);
          expect(qrScanner.stopCount, greaterThanOrEqualTo(1));
        } finally {
          container.dispose();
          qrScanner.dispose();
          p2p.dispose();
        }
      },
    );

    testWidgets(
      'pauseForLifecycle stops active camera QR scan',
      (tester) async {
        final p2p = FakeP2pSyncGateway();
        final qrScanner = FakeQrScannerGateway();
        final container = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(p2p),
            qrScannerGatewayProvider.overrideWithValue(qrScanner),
            monotonicClockMsProvider.overrideWithValue(() => 1000),
          ],
        );

        try {
          final notifier = container.read(crowdSyncProvider.notifier);
          expect(
            await notifier.startCameraQrScan(),
            const Ok<bool, CrowdSyncFailure>(true),
          );
          expect(qrScanner.isScanning, isTrue);

          final stopBeforePause = qrScanner.stopCount;
          await notifier.pauseForLifecycle();
          expect(qrScanner.isScanning, isFalse);
          expect(qrScanner.stopCount, stopBeforePause + 1);
        } finally {
          container.dispose();
          qrScanner.dispose();
          p2p.dispose();
        }
      },
    );

    testWidgets(
      'cross-device BLE clock alignment aligns Host (24h uptime) and Guest (1h uptime) scroll offsets within epsilon',
      (tester) async {
        const hostBootBaseMs = 86400000;
        const guestBootBaseMs = 3600000;
        var hostMonoMs = hostBootBaseMs;
        var guestMonoMs = guestBootBaseMs;

        final hostGateway = FakeP2pSyncGateway()
          ..hostResult = const Ok<void, P2pSyncFailure>(null);
        final hostContainer = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(hostGateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => hostMonoMs),
          ],
        );

        final guestGateway = FakeP2pSyncGateway();
        final guestContainer = ProviderContainer(
          overrides: [
            p2pSyncGatewayProvider.overrideWithValue(guestGateway),
            qrScannerGatewayProvider.overrideWithValue(FakeQrScannerGateway()),
            monotonicClockMsProvider.overrideWithValue(() => guestMonoMs),
          ],
        );

        try {
          final hostNotifier = hostContainer.read(crowdSyncProvider.notifier);
          final config = BannerConfig.initial().copyWith(
            cues: const [CueItem(id: 'c1', text: 'CLOCK DOMAIN')],
          );

          await hostNotifier.startHosting(
            config: config,
            totalSlots: 4,
            customRoomCode: 'SYNC',
          );

          final hostState = hostContainer.read(crowdSyncProvider);
          expect(hostState.sessionStartHostMs, hostBootBaseMs + 1200);
          final payload = hostState.currentQrPayload!;

          final pingSamples = List.generate(5, (i) {
            final t1 = guestBootBaseMs + (i * 50);
            final t4 = t1 + 10;
            final t2 = t1 + (hostBootBaseMs - guestBootBaseMs) + 4;
            final t3 = t2 + 1;
            return (t1: t1, t2: t2, t3: t3, t4: t4);
          });
          guestGateway.joinResult = Ok(
            (
              encodedPayload: payload,
              pingSamples: pingSamples,
            ),
          );

          final guestNotifier = guestContainer.read(crowdSyncProvider.notifier);
          expect(
            await guestNotifier.joinViaBle('SYNC'),
            const Ok<void, CrowdSyncFailure>(null),
          );

          final guestState = guestContainer.read(crowdSyncProvider);
          expect(guestState.isCalibrated, isTrue);
          expect(
            guestState.clockOffsetMs,
            hostBootBaseMs - guestBootBaseMs,
          );
          expect(guestState.sessionStartHostMs, hostState.sessionStartHostMs);

          hostMonoMs += 2500;
          guestMonoMs += 2500;

          final hostTiming = hostNotifier.buildTimingForPlayback();
          final guestTiming = guestNotifier.buildTimingForPlayback();
          expect(hostTiming, isNotNull);
          expect(guestTiming, isNotNull);
          expect(hostTiming!.slotIndex, 0);
          expect(guestTiming!.slotIndex, 0);

          final hostOffset = SyncedScrollMath.computeLocalScrollOffset(
            timing: hostTiming,
            direction: ScrollDirection.left,
            velocityCellsPerSec: 12,
            repeatWidthCells: 120,
            repeatHeightCells: 20,
            matrixRows: 20,
          );
          final guestOffset = SyncedScrollMath.computeLocalScrollOffset(
            timing: guestTiming,
            direction: ScrollDirection.left,
            velocityCellsPerSec: 12,
            repeatWidthCells: 120,
            repeatHeightCells: 20,
            matrixRows: 20,
          );

          expect(hostOffset.cellX, greaterThan(0.0));
          expect(guestOffset.cellX, closeTo(hostOffset.cellX, 1e-6));
          expect(guestOffset.cellY, closeTo(hostOffset.cellY, 1e-6));
        } finally {
          hostContainer.dispose();
          guestContainer.dispose();
          hostGateway.dispose();
          guestGateway.dispose();
        }
      },
    );
  });
}

final class _DelayedStopP2pGateway implements P2pSyncGateway {
  _DelayedStopP2pGateway({this.stopGate});

  Completer<void>? stopGate;
  bool isAdvertising = false;

  @override
  Future<Result<void, P2pSyncFailure>> startHostAdvertising({
    required String roomCode,
    required String encodedPayload,
  }) async {
    isAdvertising = true;
    return const Ok(null);
  }

  @override
  Future<void> updateHostPayload({required String encodedPayload}) async {}

  @override
  Future<void> stopHostAdvertising() async {
    final gate = stopGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    isAdvertising = false;
  }

  @override
  Future<Result<BleConnectResult, P2pSyncFailure>> connectAndSampleBle({
    required String roomCode,
    required int Function() readMonoMs,
  }) async {
    return const Err(P2pBleUnavailable());
  }

  @override
  Future<void> cancelJoin() async {}

  @override
  Future<int?> readNativeMonotonicClockMs() async => null;

  @override
  void dispose() {
    isAdvertising = false;
  }
}
