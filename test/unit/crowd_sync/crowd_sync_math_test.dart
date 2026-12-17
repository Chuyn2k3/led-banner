import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/core/result/result.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/clock_offset_estimator.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_codec.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/domain/synced_scroll_math.dart';

void main() {
  group('CrowdSyncPayloadCodec', () {
    test('round-trips a valid CrowdSyncQrFrame preserving all fields', () {
      const frame = CrowdSyncQrFrame(
        protocolVersion: CrowdSyncQrFrame.currentVersion,
        roomCode: 'STAG',
        text: 'ENCORE NOW!',
        totalSlots: 4,
        sessionStartHostMs: 1700000000123,
        hostNowMs: 1700000005456,
        velocityDpPerSec: 220.5,
        matrixRows: 20,
        primaryColorArgb: 0xFFFF2D55,
      );

      final encoded = CrowdSyncPayloadCodec.encode(frame);
      final decoded = CrowdSyncPayloadCodec.decode(encoded);

      expect(decoded, const Ok<CrowdSyncQrFrame, CrowdSyncFailure>(frame));
    });

    test('rejects malformed JSON with InvalidQrPayload', () {
      final result = CrowdSyncPayloadCodec.decode('{not-valid-json');

      expect(
        result,
        const Err<CrowdSyncQrFrame, CrowdSyncFailure>(InvalidQrPayload()),
      );
    });

    test('rejects non-map JSON with InvalidQrPayload', () {
      final result = CrowdSyncPayloadCodec.decode('[1, 2, 3]');

      expect(
        result,
        const Err<CrowdSyncQrFrame, CrowdSyncFailure>(InvalidQrPayload()),
      );
    });

    test('rejects unsupported protocol version with UnsupportedProtocolVersion',
        () {
      const raw =
          '{"v":2,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":220.0,"rows":20,"col":4294967295}';
      final result = CrowdSyncPayloadCodec.decode(raw);

      expect(
        result,
        const Err<CrowdSyncQrFrame, CrowdSyncFailure>(
          UnsupportedProtocolVersion(),
        ),
      );
    });

    test('rejects totalSlots out of 2..8 range with InvalidQrPayload', () {
      const lowSlots =
          '{"v":1,"r":"ABC1","txt":"HI","n":1,"t0":100,"now":200,"spd":220.0,"rows":20,"col":4294967295}';
      const highSlots =
          '{"v":1,"r":"ABC1","txt":"HI","n":9,"t0":100,"now":200,"spd":220.0,"rows":20,"col":4294967295}';

      expect(
        CrowdSyncPayloadCodec.decode(lowSlots),
        const Err<CrowdSyncQrFrame, CrowdSyncFailure>(InvalidQrPayload()),
      );
      expect(
        CrowdSyncPayloadCodec.decode(highSlots),
        const Err<CrowdSyncQrFrame, CrowdSyncFailure>(InvalidQrPayload()),
      );
    });

    test('rejects empty or whitespace roomCode with InvalidQrPayload', () {
      const emptyRoom =
          '{"v":1,"r":"   ","txt":"HI","n":2,"t0":100,"now":200,"spd":220.0,"rows":20,"col":4294967295}';

      expect(
        CrowdSyncPayloadCodec.decode(emptyRoom),
        const Err<CrowdSyncQrFrame, CrowdSyncFailure>(InvalidQrPayload()),
      );
    });

    test(
        'encode is total for non-finite or non-positive velocity and trims roomCode',
        () {
      const nanFrame = CrowdSyncQrFrame(
        protocolVersion: CrowdSyncQrFrame.currentVersion,
        roomCode: '  STGE  ',
        text: 'GO',
        totalSlots: 2,
        sessionStartHostMs: 100,
        hostNowMs: 200,
        velocityDpPerSec: double.nan,
        matrixRows: 20,
        primaryColorArgb: 0xFFFFFFFF,
      );
      const infFrame = CrowdSyncQrFrame(
        protocolVersion: CrowdSyncQrFrame.currentVersion,
        roomCode: 'STGE',
        text: 'GO',
        totalSlots: 2,
        sessionStartHostMs: 100,
        hostNowMs: 200,
        velocityDpPerSec: double.infinity,
        matrixRows: 20,
        primaryColorArgb: 0xFFFFFFFF,
      );

      final nanEncoded = CrowdSyncPayloadCodec.encode(nanFrame);
      final infEncoded = CrowdSyncPayloadCodec.encode(infFrame);

      final nanDecoded = CrowdSyncPayloadCodec.decode(nanEncoded);
      final infDecoded = CrowdSyncPayloadCodec.decode(infEncoded);

      expect(
        nanDecoded,
        Ok<CrowdSyncQrFrame, CrowdSyncFailure>(
          nanFrame.copyWith(roomCode: 'STGE', velocityDpPerSec: 220),
        ),
      );
      expect(
        infDecoded,
        Ok<CrowdSyncQrFrame, CrowdSyncFailure>(
          infFrame.copyWith(velocityDpPerSec: 220),
        ),
      );
    });

    test('rejects out-of-range spd, rows, col, roomCode, text, and timestamps',
        () {
      const zeroSpeed =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":0,"rows":20,"col":4294967295}';
      const negSpeed =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":-10.5,"rows":20,"col":4294967295}';
      const lowSpeed =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":39.9,"rows":20,"col":4294967295}';
      const highSpeed =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":500.1,"rows":20,"col":4294967295}';
      const stringSpeed =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":"NaN","rows":20,"col":4294967295}';
      const lowRows =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":220.0,"rows":9,"col":4294967295}';
      const highRows =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":220.0,"rows":49,"col":4294967295}';
      const longRoom =
          '{"v":1,"r":"ROOMCODE12345","txt":"HI","n":2,"t0":100,"now":200,"spd":220.0,"rows":20,"col":4294967295}';
      const shortRoom =
          '{"v":1,"r":"ABC","txt":"HI","n":2,"t0":100,"now":200,"spd":220.0,"rows":20,"col":4294967295}';
      const negativeColor =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":220.0,"rows":20,"col":-1}';
      const oversizeColor =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":200,"spd":220.0,"rows":20,"col":4294967296}';
      const negativeT0 =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":-1,"now":200,"spd":220.0,"rows":20,"col":4294967295}';
      const negativeNow =
          '{"v":1,"r":"ABC1","txt":"HI","n":2,"t0":100,"now":-1,"spd":220.0,"rows":20,"col":4294967295}';
      final longText =
          '{"v":1,"r":"ABC1","txt":"${'A' * 513}","n":2,"t0":100,"now":200,"spd":220.0,"rows":20,"col":4294967295}';

      for (final raw in [
        zeroSpeed,
        negSpeed,
        lowSpeed,
        highSpeed,
        stringSpeed,
        lowRows,
        highRows,
        longRoom,
        shortRoom,
        negativeColor,
        oversizeColor,
        negativeT0,
        negativeNow,
        longText,
      ]) {
        expect(
          CrowdSyncPayloadCodec.decode(raw),
          const Err<CrowdSyncQrFrame, CrowdSyncFailure>(InvalidQrPayload()),
        );
      }
    });

    test('encode clamps text, rows, color, and velocity into valid ranges', () {
      const hostile = CrowdSyncQrFrame(
        protocolVersion: CrowdSyncQrFrame.currentVersion,
        roomCode: ' ab12 ',
        text: 'X',
        totalSlots: 2,
        sessionStartHostMs: 100,
        hostNowMs: 200,
        velocityDpPerSec: 999,
        matrixRows: 99,
        primaryColorArgb: -5,
      );

      final encoded = CrowdSyncPayloadCodec.encode(hostile);
      final decoded = CrowdSyncPayloadCodec.decode(encoded);

      expect(
        decoded,
        Ok<CrowdSyncQrFrame, CrowdSyncFailure>(
          hostile.copyWith(
            roomCode: 'AB12',
            velocityDpPerSec: 500,
            matrixRows: 48,
            primaryColorArgb: 0,
          ),
        ),
      );
    });
  });

  group('ClockOffsetEstimator', () {
    test(
        'BLE 5-round ping-pong discards 2 highest-RTT outliers and averages offsetMs',
        () {
      // True clock offset (host - local) = +500ms.
      // Clean samples have low RTT (20ms, 24ms, 28ms) and exact offset 500ms.
      // Two outlier spikes have high RTT (400ms, 550ms) and skewed offsets.
      const samples = [
        BleTimePingSample(
          t1LocalSendMs: 1000,
          t2HostRecvMs: 1510,
          t3HostSendMs: 1510,
          t4LocalRecvMs: 1020,
        ), // rtt = 20, offset = 500.0
        BleTimePingSample(
          t1LocalSendMs: 2000,
          t2HostRecvMs: 2800,
          t3HostSendMs: 2800,
          t4LocalRecvMs: 2400,
        ), // rtt = 400 (outlier), offset = 600.0
        BleTimePingSample(
          t1LocalSendMs: 3000,
          t2HostRecvMs: 3512,
          t3HostSendMs: 3512,
          t4LocalRecvMs: 3024,
        ), // rtt = 24, offset = 500.0
        BleTimePingSample(
          t1LocalSendMs: 4000,
          t2HostRecvMs: 4100,
          t3HostSendMs: 4100,
          t4LocalRecvMs: 4550,
        ), // rtt = 550 (outlier), offset = -175.0
        BleTimePingSample(
          t1LocalSendMs: 5000,
          t2HostRecvMs: 5514,
          t3HostSendMs: 5514,
          t4LocalRecvMs: 5028,
        ), // rtt = 28, offset = 500.0
      ];

      final result = ClockOffsetEstimator.estimateFromBleSamples(samples);

      expect(result, const Ok<int, CrowdSyncFailure>(500));
    });

    test('BLE 5-sample estimator drops 2 highest RTT and averages 3', () {
      const samples = [
        BleTimePingSample(
          t1LocalSendMs: 1000,
          t2HostRecvMs: 1310,
          t3HostSendMs: 1310,
          t4LocalRecvMs: 1020,
        ), // rtt = 20, offset = 300.0
        BleTimePingSample(
          t1LocalSendMs: 2000,
          t2HostRecvMs: 2420,
          t3HostSendMs: 2420,
          t4LocalRecvMs: 2040,
        ), // rtt = 40, offset = 400.0
        BleTimePingSample(
          t1LocalSendMs: 3000,
          t2HostRecvMs: 3650,
          t3HostSendMs: 3650,
          t4LocalRecvMs: 3300,
        ), // rtt = 300, offset = 500.0
        BleTimePingSample(
          t1LocalSendMs: 4000,
          t2HostRecvMs: 4500,
          t3HostSendMs: 4500,
          t4LocalRecvMs: 4008,
        ), // rtt = 8, offset = 496.0
        BleTimePingSample(
          t1LocalSendMs: 5000,
          t2HostRecvMs: 5600,
          t3HostSendMs: 5600,
          t4LocalRecvMs: 5012,
        ), // rtt = 12, offset = 594.0
      ];

      final result = ClockOffsetEstimator.estimateFromBleSamples(samples);

      // Kept offsets: 496, 594, 300 -> average 463.33 -> 463.
      // Outliers dropped: 300ms and 500ms offsets (highest RTT).
      expect(result, const Ok<int, CrowdSyncFailure>(463));
    });

    test(
        'BLE estimator returns CalibrationTimeout with fewer than 5 valid samples',
        () {
      const samples = [
        BleTimePingSample(
          t1LocalSendMs: 1000,
          t2HostRecvMs: 1510,
          t3HostSendMs: 1510,
          t4LocalRecvMs: 1020,
        ),
        BleTimePingSample(
          t1LocalSendMs: 2000,
          t2HostRecvMs: 2510,
          t3HostSendMs: 2510,
          t4LocalRecvMs: 2020,
        ),
        // Invalid negative RTT sample should be filtered out.
        BleTimePingSample(
          t1LocalSendMs: 3050,
          t2HostRecvMs: 3510,
          t3HostSendMs: 3510,
          t4LocalRecvMs: 3000,
        ),
      ];

      final result = ClockOffsetEstimator.estimateFromBleSamples(samples);

      expect(
        result,
        const Err<int, CrowdSyncFailure>(CalibrationTimeout()),
      );
    });

    test(
        'optical QR 3-frame median offset applies 45ms camera latency and resists outlier',
        () {
      // Observations: hostNowMs - localMonoMs + 45
      // Obs 1: 1500 - 1000 + 45 = 545
      // Obs 2: 2900 - 2000 + 45 = 945 (outlier)
      // Obs 3: 3502 - 3000 + 45 = 547
      // Sorted: [545, 547, 945] -> median = 547
      const observations = [
        (hostNowMs: 1500, localMonoMs: 1000),
        (hostNowMs: 2900, localMonoMs: 2000),
        (hostNowMs: 3502, localMonoMs: 3000),
      ];

      final result = ClockOffsetEstimator.estimateFromQrFrames(observations);

      expect(result, const Ok<int, CrowdSyncFailure>(547));
    });

    test(
        'optical QR estimator returns CalibrationTimeout with fewer than 3 frames',
        () {
      const observations = [
        (hostNowMs: 1500, localMonoMs: 1000),
        (hostNowMs: 2500, localMonoMs: 2000),
      ];

      final result = ClockOffsetEstimator.estimateFromQrFrames(observations);

      expect(
        result,
        const Err<int, CrowdSyncFailure>(CalibrationTimeout()),
      );
    });
  });

  group('SyncedScrollMath', () {
    test(
        'adjacent phones with 537ms local clock skew produce seamless adjacent cell positions for left and right scroll',
        () {
      const matrixRows = 20;
      const slotAspectRatio = 16 / 9;
      const slotWidthCells = slotAspectRatio * matrixRows;
      const repeatWidthCells = 240.0;
      const repeatHeightCells = 20.0;
      const velocityCellsPerSec = 12.0;

      // Physical instant: host monotonic clock = 2500ms, session started at 1000ms.
      // Phone 0 has 0ms skew (local mono = 2500ms).
      // Phone 1 has -537ms local clock vs host (clockOffsetMs = 537, local mono = 1963ms).
      final phone0Timing = SyncScrollTiming(
        clockOffsetMs: 0,
        sessionStartMonoMs: 1000,
        slotIndex: 0,
        totalSlots: 2,
        readMonoMs: () => 2500,
      );
      final phone1Timing = SyncScrollTiming(
        clockOffsetMs: 537,
        sessionStartMonoMs: 1000,
        slotIndex: 1,
        totalSlots: 2,
        readMonoMs: () => 1963,
      );

      final left0 = SyncedScrollMath.computeLocalScrollOffset(
        timing: phone0Timing,
        direction: ScrollDirection.left,
        velocityCellsPerSec: velocityCellsPerSec,
        repeatWidthCells: repeatWidthCells,
        repeatHeightCells: repeatHeightCells,
        matrixRows: matrixRows,
      );
      final left1 = SyncedScrollMath.computeLocalScrollOffset(
        timing: phone1Timing,
        direction: ScrollDirection.left,
        velocityCellsPerSec: velocityCellsPerSec,
        repeatWidthCells: repeatWidthCells,
        repeatHeightCells: repeatHeightCells,
        matrixRows: matrixRows,
      );

      expect(
        left1.cellX,
        closeTo(
          SyncedScrollMath.positiveMod(
            left0.cellX + slotWidthCells,
            repeatWidthCells,
          ),
          0.001,
        ),
      );
      expect(left0.cellY, 0.0);
      expect(left1.cellY, 0.0);

      final right0 = SyncedScrollMath.computeLocalScrollOffset(
        timing: phone0Timing,
        direction: ScrollDirection.right,
        velocityCellsPerSec: velocityCellsPerSec,
        repeatWidthCells: repeatWidthCells,
        repeatHeightCells: repeatHeightCells,
        matrixRows: matrixRows,
      );
      final right1 = SyncedScrollMath.computeLocalScrollOffset(
        timing: phone1Timing,
        direction: ScrollDirection.right,
        velocityCellsPerSec: velocityCellsPerSec,
        repeatWidthCells: repeatWidthCells,
        repeatHeightCells: repeatHeightCells,
        matrixRows: matrixRows,
      );

      expect(
        right1.cellX,
        closeTo(
          SyncedScrollMath.positiveMod(
            right0.cellX + slotWidthCells,
            repeatWidthCells,
          ),
          0.001,
        ),
      );
      expect(right0.cellY, 0.0);
      expect(right1.cellY, 0.0);
    });

    test(
        'respects non-16:9 viewportAspectRatio (4/3 and 19.5/9) and keeps zero horizontal offset for up/down/staticCenter',
        () {
      const matrixRows = 20;
      const repeatWidthCells = 500.0;
      const repeatHeightCells = 20.0;
      final phone0 = SyncScrollTiming(
        clockOffsetMs: 0,
        sessionStartMonoMs: 0,
        slotIndex: 0,
        totalSlots: 2,
        readMonoMs: () => 1000,
      );
      final phone1 = SyncScrollTiming(
        clockOffsetMs: 0,
        sessionStartMonoMs: 0,
        slotIndex: 1,
        totalSlots: 2,
        readMonoMs: () => 1000,
      );

      for (final aspect in const [4 / 3, 19.5 / 9]) {
        final expectedSlotCells = aspect * matrixRows;
        final left0 = SyncedScrollMath.computeLocalScrollOffset(
          timing: phone0,
          direction: ScrollDirection.left,
          velocityCellsPerSec: 10,
          repeatWidthCells: repeatWidthCells,
          repeatHeightCells: repeatHeightCells,
          matrixRows: matrixRows,
          viewportAspectRatio: aspect,
        );
        final left1 = SyncedScrollMath.computeLocalScrollOffset(
          timing: phone1,
          direction: ScrollDirection.left,
          velocityCellsPerSec: 10,
          repeatWidthCells: repeatWidthCells,
          repeatHeightCells: repeatHeightCells,
          matrixRows: matrixRows,
          viewportAspectRatio: aspect,
        );
        expect(
          SyncedScrollMath.positiveMod(
            left1.cellX - left0.cellX,
            repeatWidthCells,
          ),
          closeTo(expectedSlotCells, 0.001),
        );

        final right0 = SyncedScrollMath.computeLocalScrollOffset(
          timing: phone0,
          direction: ScrollDirection.right,
          velocityCellsPerSec: 10,
          repeatWidthCells: repeatWidthCells,
          repeatHeightCells: repeatHeightCells,
          matrixRows: matrixRows,
          viewportAspectRatio: aspect,
        );
        final right1 = SyncedScrollMath.computeLocalScrollOffset(
          timing: phone1,
          direction: ScrollDirection.right,
          velocityCellsPerSec: 10,
          repeatWidthCells: repeatWidthCells,
          repeatHeightCells: repeatHeightCells,
          matrixRows: matrixRows,
          viewportAspectRatio: aspect,
        );
        expect(
          SyncedScrollMath.positiveMod(
            right1.cellX - right0.cellX,
            repeatWidthCells,
          ),
          closeTo(expectedSlotCells, 0.001),
        );

        for (final verticalDir in const [
          ScrollDirection.up,
          ScrollDirection.down,
          ScrollDirection.staticCenter,
        ]) {
          final offset = SyncedScrollMath.computeLocalScrollOffset(
            timing: phone1,
            direction: verticalDir,
            velocityCellsPerSec: 10,
            repeatWidthCells: repeatWidthCells,
            repeatHeightCells: repeatHeightCells,
            matrixRows: matrixRows,
            viewportAspectRatio: aspect,
          );
          expect(offset.cellX, 0.0);
        }
      }
    });

    test('wraps positively when elapsedSec is negative', () {
      final timing = SyncScrollTiming(
        clockOffsetMs: 0,
        sessionStartMonoMs: 2000,
        slotIndex: 0,
        totalSlots: 2,
        readMonoMs: () => 500, // elapsedSec = -1.5
      );

      final offset = SyncedScrollMath.computeLocalScrollOffset(
        timing: timing,
        direction: ScrollDirection.left,
        velocityCellsPerSec: 10,
        repeatWidthCells: 100,
        repeatHeightCells: 20,
        matrixRows: 20,
      );

      expect(offset.cellX, closeTo(85.0, 0.001));
      expect(offset.cellY, 0.0);
    });

    test('computes up, down, staticCenter, and positiveMod edge cases', () {
      expect(SyncedScrollMath.positiveMod(double.nan, 10), 0.0);
      expect(SyncedScrollMath.positiveMod(5, 0), 0.0);
      expect(SyncedScrollMath.positiveMod(5, -3), 0.0);
      expect(SyncedScrollMath.positiveMod(5, double.infinity), 0.0);

      final timing = SyncScrollTiming(
        clockOffsetMs: 0,
        sessionStartMonoMs: 0,
        slotIndex: 1,
        totalSlots: 2,
        slotAspectRatio: 2,
        readMonoMs: () => 1500,
      );

      final up = SyncedScrollMath.computeLocalScrollOffset(
        timing: timing,
        direction: ScrollDirection.up,
        velocityCellsPerSec: 4,
        repeatWidthCells: 100,
        repeatHeightCells: 10,
        matrixRows: 10,
      );
      expect(up.cellX, 0.0);
      expect(up.cellY, closeTo(6.0, 0.001));

      final down = SyncedScrollMath.computeLocalScrollOffset(
        timing: timing,
        direction: ScrollDirection.down,
        velocityCellsPerSec: 4,
        repeatWidthCells: 100,
        repeatHeightCells: 10,
        matrixRows: 10,
      );
      expect(down.cellX, 0.0);
      expect(down.cellY, closeTo(4.0, 0.001));

      final staticCenter = SyncedScrollMath.computeLocalScrollOffset(
        timing: timing,
        direction: ScrollDirection.staticCenter,
        velocityCellsPerSec: 4,
        repeatWidthCells: 100,
        repeatHeightCells: 10,
        matrixRows: 10,
      );
      expect(staticCenter.cellX, 0.0);
      expect(staticCenter.cellY, 0.0);
    });

    test(
        'guards negative slotIndex, non-positive/non-finite aspect, and rows < 1',
        () {
      final negSlotTiming = SyncScrollTiming(
        clockOffsetMs: 0,
        sessionStartMonoMs: 0,
        slotIndex: -2,
        totalSlots: 2,
        slotAspectRatio: double.nan,
        readMonoMs: () => 0,
      );
      final negSlotOffset = SyncedScrollMath.computeLocalScrollOffset(
        timing: negSlotTiming,
        direction: ScrollDirection.staticCenter,
        velocityCellsPerSec: 10,
        repeatWidthCells: 100,
        repeatHeightCells: 20,
        matrixRows: 0,
      );
      expect(negSlotOffset.cellX, 0.0);
      expect(negSlotOffset.cellY, 0.0);

      final invalidAspectAndRowsTiming = SyncScrollTiming(
        clockOffsetMs: 0,
        sessionStartMonoMs: 0,
        slotIndex: 1,
        totalSlots: 2,
        slotAspectRatio: -1,
        readMonoMs: () => 0,
      );
      final guardedOffset = SyncedScrollMath.computeLocalScrollOffset(
        timing: invalidAspectAndRowsTiming,
        direction: ScrollDirection.staticCenter,
        velocityCellsPerSec: 10,
        repeatWidthCells: 100,
        repeatHeightCells: 20,
        matrixRows: 0,
      );
      expect(guardedOffset.cellX, 0.0);
      expect(guardedOffset.cellY, 0.0);
    });
  });
}
