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
  vec2 gridIndex = floor(pos / cellSize);
  vec2 cellLocal = fract(pos / cellSize) - 0.5;

  vec2 sampleCell = gridIndex + uScrollOffset;
  vec2 texUv = vec2(
    fract(sampleCell.x / max(1.0, uTexSize.x)),
    fract((sampleCell.y + 0.5) / max(1.0, uTexSize.y))
  );

  float mask = texture(uGlyphTex, texUv).a;
  if (mask < 0.004) {
    fragColor = vec4(uBgColor.rgb, 1.0);
    return;
  }

  float gradT = clamp(pos.x / max(1.0, uResolution.x), 0.0, 1.0);
  vec3 ledTint = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, gradT * 0.35);

  float distSq = dot(cellLocal, cellLocal);
  float dist = sqrt(distSq);
  float diodeCore = smoothstep(0.42, 0.24, dist);
  float g = max(0.0, 1.0 - distSq * 4.0);
  float bloom = g * g * g * (0.45 + 0.55 * uBeatLevel);

  vec3 litColor = ledTint * (diodeCore + bloom) * (1.0 + 0.35 * uBeatLevel);
  vec3 baseColor = uBgColor.rgb + uExtraParam * 0.0;
  fragColor = vec4(mix(baseColor, litColor, mask), 1.0);
}
