#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uMatrixRows;
uniform vec2 uScrollOffset;
uniform float uBeatLevel;
uniform float uMirrorX;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uBgColor;
uniform float uExtraParam;
uniform vec2 uTexSize;
uniform sampler2D uGlyphTex;

out vec4 fragColor;

void main() {
  vec2 pos = FlutterFragCoord().xy;
  if (uMirrorX > 0.5) {
    pos.x = uResolution.x - pos.x;
  }

  float cellSize = max(2.0, uResolution.y / max(8.0, uMatrixRows));
  vec2 continuousCell = (pos / cellSize) + uScrollOffset;
  vec2 texUv = vec2(
    fract(continuousCell.x / max(1.0, uTexSize.x)),
    fract(continuousCell.y / max(1.0, uTexSize.y))
  );

  float center = texture(uGlyphTex, texUv).a;
  vec2 stepUv = vec2(1.0 / max(1.0, uTexSize.x), 1.0 / max(1.0, uTexSize.y));
  float halo = (
    texture(uGlyphTex, fract(texUv + vec2(stepUv.x, 0.0))).a +
    texture(uGlyphTex, fract(texUv - vec2(stepUv.x, 0.0))).a +
    texture(uGlyphTex, fract(texUv + vec2(0.0, stepUv.y))).a +
    texture(uGlyphTex, fract(texUv - vec2(0.0, stepUv.y))).a
  ) * 0.25;

  if (center < 0.004 && halo < 0.004) {
    fragColor = vec4(uBgColor.rgb, 1.0);
    return;
  }

  float t = clamp(pos.x / max(1.0, uResolution.x), 0.0, 1.0);
  vec3 gasColor = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, t * 0.5);
  vec3 hotCore = vec3(1.0) * smoothstep(0.45, 0.9, center);
  vec3 neon = gasColor * (center * 1.1 + halo * (0.75 + 0.65 * uBeatLevel)) + hotCore * 0.65;
  fragColor = vec4(uBgColor.rgb + neon + uExtraParam * 0.0, 1.0);
}
