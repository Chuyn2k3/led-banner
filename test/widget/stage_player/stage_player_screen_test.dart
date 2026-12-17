import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/stage_player_screen.dart';
import 'package:led_banner_studio/l10n/generated/app_localizations.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/theme/studio_theme_extension.dart';

void main() {
  testWidgets(
    'StagePlayerScreen auto-locks after 2s, advances cue on VolumeDown and WristShake while locked, unlocks on 1.5s hold, and restores display on dispose',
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
}
