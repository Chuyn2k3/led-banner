import 'package:flutter/foundation.dart';

@immutable
final class TouchLockState {
  const TouchLockState({
    required this.isLocked,
    required this.showHint,
    required this.holdProgress,
  });

  const TouchLockState.unlocked()
      : isLocked = false,
        showHint = false,
        holdProgress = 0.0;

  final bool isLocked;
  final bool showHint;
  final double holdProgress;

  TouchLockState lock() => const TouchLockState(
        isLocked: true,
        showHint: false,
        holdProgress: 0,
      );

  TouchLockState onAccidentalTap() => TouchLockState(
        isLocked: isLocked,
        showHint: true,
        holdProgress: holdProgress,
      );

  TouchLockState hideHint() => TouchLockState(
        isLocked: isLocked,
        showHint: false,
        holdProgress: holdProgress,
      );

  TouchLockState updateHoldProgress(double value) => TouchLockState(
        isLocked: isLocked,
        showHint: true,
        holdProgress: value.clamp(0.0, 1.0),
      );

  TouchLockState cancelHold() => TouchLockState(
        isLocked: isLocked,
        showHint: false,
        holdProgress: 0,
      );

  TouchLockState completeUnlock() => const TouchLockState.unlocked();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TouchLockState &&
          other.isLocked == isLocked &&
          other.showHint == showHint &&
          other.holdProgress == holdProgress;

  @override
  int get hashCode => Object.hash(isLocked, showHint, holdProgress);
}
