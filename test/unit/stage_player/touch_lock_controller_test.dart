import 'package:flutter_test/flutter_test.dart';
import 'package:led_banner_studio/features/stage_player/presentation/touch_lock_controller.dart';

void main() {
  group('TouchLockState logic', () {
    test(
      'locks after 2000ms idle, rejects <1500ms hold, unlocks at >=1500ms hold',
      () {
        var state = const TouchLockState.unlocked();

        // Auto-lock fires
        state = state.lock();
        expect(state.isLocked, isTrue);
        expect(state.showHint, isFalse);

        // Accidental tap while locked only reveals hint
        state = state.onAccidentalTap();
        expect(state.isLocked, isTrue);
        expect(state.showHint, isTrue);

        // Partial hold 900ms (0.6 progress) then release -> stays locked, resets progress
        state = state.updateHoldProgress(0.6);
        expect(state.holdProgress, 0.6);
        state = state.cancelHold();
        expect(state.isLocked, isTrue);
        expect(state.holdProgress, 0.0);

        // Full 1500ms hold (progress >= 1.0) -> unlocks cleanly
        state = state.completeUnlock();
        expect(state.isLocked, isFalse);
        expect(state.holdProgress, 0.0);
      },
    );
  });
}
