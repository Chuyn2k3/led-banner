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
    _controller = StreamController<PhysicalCueEvent>.broadcast(
      onListen: _startNativeStream,
      onCancel: _stopNativeStream,
    );
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
  }

  static const EventChannel _inputChannel = EventChannel(
    'com.ledstudio.app/hardware_input_stream',
  );

  late final StreamController<PhysicalCueEvent> _controller;
  StreamSubscription<Object?>? _nativeSub;
  bool _isDisposed = false;

  @override
  Stream<PhysicalCueEvent> get events => _controller.stream;

  void _startNativeStream() {
    if (_isDisposed) return;
    unawaited(_nativeSub?.cancel());
    _nativeSub = _inputChannel.receiveBroadcastStream().listen(
      (Object? event) {
        if (_isDisposed || _controller.isClosed) return;
        switch (event) {
          case 'volume_down':
            _controller.add(const VolumeNextCue());
          case 'volume_up':
            _controller.add(const VolumePreviousCue());
          case 'wrist_shake':
            _controller.add(const WristShakeNextCue());
        }
      },
      onError: (Object error) {
        if (error is MissingPluginException || error is PlatformException) {
          return;
        }
      },
    );
  }

  void _stopNativeStream() {
    unawaited(_nativeSub?.cancel());
    _nativeSub = null;
  }

  bool _onKeyEvent(KeyEvent event) {
    if (_isDisposed || _controller.isClosed || event is! KeyDownEvent) {
      return false;
    }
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
    _stopNativeStream();
    if (!_controller.isClosed) {
      unawaited(_controller.close());
    }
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
