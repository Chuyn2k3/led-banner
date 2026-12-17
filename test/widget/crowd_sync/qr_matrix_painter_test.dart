import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_codec.dart';
import 'package:led_banner_studio/features/crowd_sync/domain/crowd_sync_models.dart';
import 'package:led_banner_studio/features/crowd_sync/presentation/widgets/qr_matrix_painter.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

void main() {
  group('DynamicQrCard', () {
    testWidgets(
      'renders real CrowdSyncQrFrame payload with Semantics and RepaintBoundary',
      (tester) async {
        final payload = CrowdSyncPayloadCodec.encode(
          const CrowdSyncQrFrame(
            protocolVersion: CrowdSyncQrFrame.currentVersion,
            roomCode: 'STG1',
            text: 'HELLO CROWD',
            totalSlots: 3,
            sessionStartHostMs: 2200,
            hostNowMs: 1000,
            velocityDpPerSec: 220,
            matrixRows: 20,
            primaryColorArgb: 0xFF00FF9D,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              backgroundColor: StudioTokens.canvasPureBlack,
              body: Center(
                child: DynamicQrCard(
                  data: payload,
                  semanticLabel: 'Crowd sync QR code',
                ),
              ),
            ),
          ),
        );

        expect(find.byType(DynamicQrCard), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(DynamicQrCard),
            matching: find.byType(RepaintBoundary),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(DynamicQrCard),
            matching: find.byType(CustomPaint),
          ),
          findsOneWidget,
        );

        final semanticsNode = tester.getSemantics(find.byType(DynamicQrCard));
        expect(semanticsNode.label, 'Crowd sync QR code');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shouldRepaint returns true when data changes and false when identical',
      (tester) async {
        final payloadA = CrowdSyncPayloadCodec.encode(
          const CrowdSyncQrFrame(
            protocolVersion: CrowdSyncQrFrame.currentVersion,
            roomCode: 'STG1',
            text: 'FRAME A',
            totalSlots: 3,
            sessionStartHostMs: 2200,
            hostNowMs: 1000,
            velocityDpPerSec: 220,
            matrixRows: 20,
            primaryColorArgb: 0xFFFFFFFF,
          ),
        );
        final payloadB = CrowdSyncPayloadCodec.encode(
          const CrowdSyncQrFrame(
            protocolVersion: CrowdSyncQrFrame.currentVersion,
            roomCode: 'STG1',
            text: 'FRAME A',
            totalSlots: 3,
            sessionStartHostMs: 2200,
            hostNowMs: 1066,
            velocityDpPerSec: 220,
            matrixRows: 20,
            primaryColorArgb: 0xFFFFFFFF,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DynamicQrCard(data: payloadA, size: 200),
            ),
          ),
        );
        final painterA1 = tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(DynamicQrCard),
                matching: find.byType(CustomPaint),
              ),
            )
            .painter!;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DynamicQrCard(data: payloadA, size: 200),
            ),
          ),
        );
        final painterA2 = tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(DynamicQrCard),
                matching: find.byType(CustomPaint),
              ),
            )
            .painter!;

        expect(painterA2.shouldRepaint(painterA1), isFalse);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DynamicQrCard(data: payloadB, size: 200),
            ),
          ),
        );
        final painterB = tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(DynamicQrCard),
                matching: find.byType(CustomPaint),
              ),
            )
            .painter!;

        expect(painterB.shouldRepaint(painterA2), isTrue);
      },
    );

    testWidgets(
      'handles empty, oversized (>3000 bytes), and non-finite size payloads gracefully without throwing',
      (tester) async {
        // Empty payload renders placeholder without throwing
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DynamicQrCard(
                data: '   ',
                size: double.nan,
                semanticLabel: 'Empty QR placeholder',
              ),
            ),
          ),
        );
        expect(find.byType(DynamicQrCard), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(DynamicQrCard),
            matching: find.byType(DecoratedBox),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(DynamicQrCard),
            matching: find.byIcon(CupertinoIcons.qrcode),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSemantics(find.byType(DynamicQrCard)).label,
          'Empty QR placeholder',
        );

        // Oversized (>3000 bytes) payload catches InputTooLongException and renders placeholder
        final oversized = 'X' * 3500;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DynamicQrCard(
                data: oversized,
                semanticLabel: 'Oversized QR placeholder',
              ),
            ),
          ),
        );
        expect(find.byType(DynamicQrCard), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(DynamicQrCard),
            matching: find.byType(DecoratedBox),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(DynamicQrCard),
            matching: find.byIcon(CupertinoIcons.qrcode),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSemantics(find.byType(DynamicQrCard)).label,
          'Oversized QR placeholder',
        );
      },
    );
  });
}
