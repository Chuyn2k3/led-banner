import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/app.dart';
import 'package:led_banner_studio/features/led_engine/rendering/shader_bundle.dart';
import 'package:led_banner_studio/services/audio/audio_beat_gateway.dart';
import 'package:led_banner_studio/services/display/display_hardware_gateway.dart';
import 'package:led_banner_studio/services/input/hardware_input_gateway.dart';
import 'package:led_banner_studio/services/sync/p2p_sync_gateway.dart';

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
  final displayGateway = SystemDisplayHardwareGateway();
  final inputGateway = SystemHardwareInputGateway();
  final audioBeatGateway = SystemAudioBeatGateway();
  final p2pSyncGateway = SystemP2pSyncGateway();

  runApp(
    ProviderScope(
      overrides: [
        shaderBundleProvider.overrideWithValue(shaders),
        displayHardwareGatewayProvider.overrideWithValue(displayGateway),
        hardwareInputGatewayProvider.overrideWithValue(inputGateway),
        audioBeatGatewayProvider.overrideWithValue(audioBeatGateway),
        p2pSyncGatewayProvider.overrideWithValue(p2pSyncGateway),
      ],
      child: const LedStudioApp(),
    ),
  );
}
