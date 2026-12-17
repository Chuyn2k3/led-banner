import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

sealed class PhysicalCueEvent {
  const PhysicalCueEvent();
}

final class VolumeNextCue extends PhysicalCueEvent {
  const VolumeNextCue();
}

final class VolumePreviousCue extends PhysicalCueEvent {
  const VolumePreviousCue();
}

final class WristShakeNextCue extends PhysicalCueEvent {
  const WristShakeNextCue();
}

final class ShakeDetectorMath {
  ShakeDetectorMath({
    this.thresholdMetersPerSecSq = 14.0,
    this.cooldownMs = 800,
  })  : assert(
          thresholdMetersPerSecSq.isFinite && thresholdMetersPerSecSq > 0,
          'thresholdMetersPerSecSq must be finite and > 0',
        ),
        assert(cooldownMs >= 0, 'cooldownMs must be >= 0');

  final double thresholdMetersPerSecSq;
  final int cooldownMs;
  int? _lastTriggeredMs;

  bool evaluateSample({
    required double ax,
    required double ay,
    required double az,
    required int timestampMs,
  }) {
    final magnitude = math.sqrt(ax * ax + ay * ay + az * az);
    if (!magnitude.isFinite || magnitude < thresholdMetersPerSecSq) {
      return false;
    }

    final last = _lastTriggeredMs;
    if (last != null && (timestampMs - last) < cooldownMs) {
      return false;
    }
    _lastTriggeredMs = timestampMs;
    return true;
  }
}

abstract interface class HardwareInputGateway {
  Stream<PhysicalCueEvent> get events;
  void triggerHapticConfirm();
  void dispose();
}

final class SystemHardwareInputGateway implements HardwareInputGateway {
  SystemHardwareInputGateway() {
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
  }

  final StreamController<PhysicalCueEvent> _controller =
      StreamController<PhysicalCueEvent>.broadcast();
  bool _isDisposed = false;

  @override
  Stream<PhysicalCueEvent> get events => _controller.stream;

  bool _onKeyEvent(KeyEvent event) {
    if (_isDisposed || event is! KeyDownEvent) return false;
    if (event.logicalKey == LogicalKeyboardKey.audioVolumeDown) {
      _controller.add(const VolumeNextCue());
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.audioVolumeUp) {
      _controller.add(const VolumePreviousCue());
      return true;
    }
    return false;
  }

  @override
  void triggerHapticConfirm() {
    unawaited(HapticFeedback.mediumImpact());
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    unawaited(_controller.close());
  }
}

final class FakeHardwareInputGateway implements HardwareInputGateway {
  final StreamController<PhysicalCueEvent> _controller =
      StreamController<PhysicalCueEvent>.broadcast();
  int hapticConfirmCount = 0;

  @override
  Stream<PhysicalCueEvent> get events => _controller.stream;

  void emit(PhysicalCueEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  @override
  void triggerHapticConfirm() {
    hapticConfirmCount++;
  }

  @override
  void dispose() {
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
  }
}

final hardwareInputGatewayProvider = Provider<HardwareInputGateway>(
  (ref) => throw UnimplementedError(
    'Override hardwareInputGatewayProvider in bootstrap',
  ),
);
