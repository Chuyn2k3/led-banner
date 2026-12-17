import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:led_banner_studio/features/led_engine/domain/banner_config.dart';

final class ShaderBundle {
  const ShaderBundle({
    required this.rgbMatrix,
    required this.splitFlap,
    required this.neonTube,
    required this.shapedDot,
  });

  final ui.FragmentProgram rgbMatrix;
  final ui.FragmentProgram splitFlap;
  final ui.FragmentProgram neonTube;
  final ui.FragmentProgram shapedDot;

  static Future<ShaderBundle> load() async {
    final results = await Future.wait([
      ui.FragmentProgram.fromAsset('shaders/rgb_matrix.frag'),
      ui.FragmentProgram.fromAsset('shaders/split_flap.frag'),
      ui.FragmentProgram.fromAsset('shaders/neon_tube.frag'),
      ui.FragmentProgram.fromAsset('shaders/shaped_dot.frag'),
    ]);
    return ShaderBundle(
      rgbMatrix: results[0],
      splitFlap: results[1],
      neonTube: results[2],
      shapedDot: results[3],
    );
  }

  ui.FragmentShader shaderFor(LedSurfaceType type) {
    return switch (type) {
      LedSurfaceType.rgbMatrix => rgbMatrix.fragmentShader(),
      LedSurfaceType.splitFlap => splitFlap.fragmentShader(),
      LedSurfaceType.neonTube => neonTube.fragmentShader(),
      LedSurfaceType.dotMask => shapedDot.fragmentShader(),
    };
  }
}

final shaderBundleProvider = Provider<ShaderBundle?>((ref) => null);
