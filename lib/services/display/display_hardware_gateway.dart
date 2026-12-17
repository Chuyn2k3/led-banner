import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/core/result/result.dart';

final class DisplayHardwareFailure extends Failure {
  const DisplayHardwareFailure(super.code);
}

abstract interface class DisplayHardwareGateway {
  Future<Result<void, DisplayHardwareFailure>> enterStageFullscreen();
  Future<Result<void, DisplayHardwareFailure>> restoreNormalDisplay();
}

final class SystemDisplayHardwareGateway implements DisplayHardwareGateway {
  static const MethodChannel _channel =
      MethodChannel('com.ledstudio.app/display_hardware');

  @override
  Future<Result<void, DisplayHardwareFailure>> enterStageFullscreen() async {
    try {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      try {
        await _channel.invokeMethod<void>('enterStageMaxBrightnessAndWakelock');
      } on MissingPluginException {
        // Safe graceful no-op when native channel is absent on desktop/simulator.
      }
      return const Ok(null);
    } on PlatformException {
      try {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
        ]);
      } on PlatformException {
        // Best-effort rollback only; surface the original enter failure.
      }
      return const Err(DisplayHardwareFailure('stage_enter_failed'));
    }
  }

  @override
  Future<Result<void, DisplayHardwareFailure>> restoreNormalDisplay() async {
    try {
      try {
        await _channel
            .invokeMethod<void>('restoreBrightnessAndReleaseWakelock');
      } on MissingPluginException {
        // Safe graceful no-op when native channel is absent.
      }
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
      return const Ok(null);
    } on PlatformException {
      return const Err(DisplayHardwareFailure('stage_restore_failed'));
    }
  }
}

final class FakeDisplayHardwareGateway implements DisplayHardwareGateway {
  bool isStageFullscreenActive = false;
  int enterCallCount = 0;
  int restoreCallCount = 0;

  @override
  Future<Result<void, DisplayHardwareFailure>> enterStageFullscreen() async {
    enterCallCount++;
    isStageFullscreenActive = true;
    return const Ok(null);
  }

  @override
  Future<Result<void, DisplayHardwareFailure>> restoreNormalDisplay() async {
    restoreCallCount++;
    isStageFullscreenActive = false;
    return const Ok(null);
  }
}

final displayHardwareGatewayProvider = Provider<DisplayHardwareGateway>(
  (ref) => throw UnimplementedError(
    'Override displayHardwareGatewayProvider in bootstrap',
  ),
);
