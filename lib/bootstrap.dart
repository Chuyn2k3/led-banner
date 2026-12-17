import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/app.dart';
import 'package:led_banner_studio/core/clock/clock_provider.dart';
import 'package:led_banner_studio/core/clock/monotonic_clock.dart';
import 'package:led_banner_studio/data/database/database_factory.dart';
import 'package:led_banner_studio/data/repositories/entitlement_repository.dart';
import 'package:led_banner_studio/data/repositories/preset_repository.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/features/monetization/presentation/entitlement_notifier.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/export/video_export_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/services/monetization/ad_gateway.dart';
import 'package:led_banner_studio/services/monetization/iap_gateway.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';
import 'package:led_banner_studio/services/sync/qr_scanner_gateway.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught platform error: $error\n$stack');
    return true;
  };

  final shaders = await ShaderBundle.load();
  const clock = Clock();
  final database = await () async {
    try {
      return await openAppDatabase();
    } on Object catch (error, stackTrace) {
      debugPrint(
        'Persistent DB open failed, using in-memory fallback: '
        '$error\n$stackTrace',
      );
      return openInMemoryFallbackDatabase();
    }
  }();
  final presetRepository = PresetRepository(database, clock);
  final entitlementRepository = EntitlementRepository(database, clock);
  final displayGateway = SystemDisplayHardwareGateway();
  final inputGateway = SystemHardwareInputGateway();
  final audioBeatGateway = SystemAudioBeatGateway();
  final p2pSyncGateway = SystemP2pSyncGateway();
  final qrScannerGateway = SystemQrScannerGateway();
  // Align Dart's monotonic clock domain with the native BLE handler's boot
  // clock so BLE ping-pong timestamps and QR/playback timestamps are directly
  // comparable. Falls back to a pure app-lifetime Stopwatch when unavailable.
  final clockProbe = Stopwatch()..start();
  final nativeMonoMs = await p2pSyncGateway.readNativeMonotonicClockMs();
  final halfRttMs = clockProbe.elapsedMilliseconds ~/ 2;
  final monotonicClock = StopwatchMonotonicClock(
    baseOffsetMs: nativeMonoMs != null ? nativeMonoMs + halfRttMs : 0,
  );
  final iapGateway = SystemIapGateway();
  final adGateway = SystemAdGateway();
  final videoExportGateway = SystemVideoExportGateway();

  const forceFreeGates = bool.fromEnvironment(
    'LED_STUDIO_FORCE_FREE_GATES',
  );
  const debugUnlockAllPro = kDebugMode && !forceFreeGates;
  const isMonetizationEnabled = bool.fromEnvironment(
    'LED_STUDIO_ENABLE_MONETIZATION',
  );

  final container = ProviderContainer(
    overrides: [
      isMonetizationEnabledProvider.overrideWithValue(isMonetizationEnabled),
      debugUnlockAllProProvider.overrideWithValue(debugUnlockAllPro),
      shaderBundleProvider.overrideWithValue(shaders),
      clockProvider.overrideWithValue(clock),
      monotonicClockProvider.overrideWithValue(monotonicClock),
      presetRepositoryProvider.overrideWithValue(presetRepository),
      entitlementRepositoryProvider.overrideWithValue(entitlementRepository),
      displayHardwareGatewayProvider.overrideWithValue(displayGateway),
      hardwareInputGatewayProvider.overrideWithValue(inputGateway),
      audioBeatGatewayProvider.overrideWithValue(audioBeatGateway),
      p2pSyncGatewayProvider.overrideWithValue(p2pSyncGateway),
      qrScannerGatewayProvider.overrideWithValue(qrScannerGateway),
      iapGatewayProvider.overrideWithValue(iapGateway),
      adGatewayProvider.overrideWithValue(adGateway),
      videoExportGatewayProvider.overrideWithValue(videoExportGateway),
    ],
  );

  try {
    await container
        .read(entitlementProvider.notifier)
        .initializeAndRestore(preloadAd: false);
  } on Object catch (error, stackTrace) {
    debugPrint(
      'Entitlement restore failed during bootstrap: $error\n$stackTrace',
    );
  }

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const LedStudioApp(),
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(
      container
          .read(entitlementProvider.notifier)
          .preloadRewardedAdIfEligible(),
    );
  });
}
