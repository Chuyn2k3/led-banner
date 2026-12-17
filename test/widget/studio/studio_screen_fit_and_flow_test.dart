import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/app.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/features/studio/presentation/studio_screen.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';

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
  addTearDown(fakeInput.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
        hardwareInputGatewayProvider.overrideWithValue(fakeInput),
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
        addTearDown(fakeInput.dispose);

        final container = ProviderContainer(
          overrides: [
            displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
            hardwareInputGatewayProvider.overrideWithValue(fakeInput),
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
        addTearDown(fakeInput.dispose);

        final container = ProviderContainer(
          overrides: [
            displayHardwareGatewayProvider.overrideWithValue(fakeDisplay),
            hardwareInputGatewayProvider.overrideWithValue(fakeInput),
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
  });
}
