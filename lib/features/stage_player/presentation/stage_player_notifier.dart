import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/presentation/banner_session_notifier.dart';
import 'package:led_banner_studio/features/stage_player/presentation/touch_lock_controller.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/theme/studio_tokens.dart';

class StagePlayerNotifier extends AutoDisposeNotifier<TouchLockState> {
  Timer? _autoLockTimer;
  Timer? _hintHideTimer;
  Timer? _holdTickTimer;
  StreamSubscription<PhysicalCueEvent>? _inputSubscription;
  bool _isDisposed = false;

  @override
  TouchLockState build() {
    _isDisposed = false;
    ref.watch(hardwareInputGatewayProvider);
    _scheduleAutoLock();

    ref.onDispose(() {
      _isDisposed = true;
      cancelTimers();
      unawaited(_inputSubscription?.cancel());
      _inputSubscription = null;
    });

    return const TouchLockState.unlocked();
  }

  void attachHardwareInputs() {
    if (_isDisposed || _inputSubscription != null) return;
    final inputGateway = ref.read(hardwareInputGatewayProvider);
    // ignore: cancel_subscriptions, cancelled in detachHardwareInputs and onDispose
    _inputSubscription = inputGateway.events.listen(_handlePhysicalEvent);
  }

  void detachHardwareInputs() {
    final subscription = _inputSubscription;
    if (subscription == null) return;
    _inputSubscription = null;
    unawaited(subscription.cancel());
  }

  void cancelTimers() {
    _autoLockTimer?.cancel();
    _hintHideTimer?.cancel();
    _holdTickTimer?.cancel();
  }

  void _handlePhysicalEvent(PhysicalCueEvent event) {
    final session = ref.read(bannerSessionProvider.notifier);
    final config = ref.read(bannerSessionProvider);
    switch (event) {
      case VolumeNextCue():
        session.nextCue();
        ref.read(hardwareInputGatewayProvider).triggerHapticConfirm();
      case VolumePreviousCue():
        session.previousCue();
        ref.read(hardwareInputGatewayProvider).triggerHapticConfirm();
      case WristShakeNextCue():
        if (config.isWristShakeEnabled) {
          session.nextCue();
          ref.read(hardwareInputGatewayProvider).triggerHapticConfirm();
        }
    }
  }

  void _scheduleAutoLock() {
    _autoLockTimer?.cancel();
    _autoLockTimer = Timer(StudioTokens.autoLockDelay, lockNow);
  }

  void registerUnlockedInteraction() {
    if (!state.isLocked) {
      _scheduleAutoLock();
    }
  }

  void lockNow() {
    _autoLockTimer?.cancel();
    _holdTickTimer?.cancel();
    state = state.lock();
  }

  void onLockedSurfaceTap() {
    if (!state.isLocked) return;
    state = state.onAccidentalTap();
    _hintHideTimer?.cancel();
    _hintHideTimer = Timer(const Duration(milliseconds: 1500), () {
      if (state.isLocked && state.holdProgress == 0) {
        state = state.hideHint();
      }
    });
  }

  void beginUnlockHold() {
    if (!state.isLocked) return;
    _hintHideTimer?.cancel();
    _holdTickTimer?.cancel();
    const stepMs = 50;
    final totalMs = StudioTokens.holdToUnlockDuration.inMilliseconds;
    var elapsedMs = 0;

    state = state.updateHoldProgress(0.02);
    _holdTickTimer = Timer.periodic(const Duration(milliseconds: stepMs), (t) {
      elapsedMs += stepMs;
      if (elapsedMs >= totalMs) {
        t.cancel();
        state = state.completeUnlock();
        ref.read(hardwareInputGatewayProvider).triggerHapticConfirm();
        _scheduleAutoLock();
      } else {
        state = state.updateHoldProgress(elapsedMs / totalMs);
      }
    });
  }

  void cancelUnlockHold() {
    if (!state.isLocked) return;
    _holdTickTimer?.cancel();
    state = state.cancelHold();
  }
}

final stagePlayerProvider =
    AutoDisposeNotifierProvider<StagePlayerNotifier, TouchLockState>(
  StagePlayerNotifier.new,
);
