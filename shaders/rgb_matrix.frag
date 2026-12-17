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
    clamp((sampleCell.y + 0.5) / max(1.0, uTexSize.y), 0.0, 1.0)
  );

  float mask = texture(uGlyphTex, texUv).a;
  float gradT = clamp(pos.x / max(1.0, uResolution.x), 0.0, 1.0);
  vec3 ledTint = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, gradT * 0.35);

  float dist = length(cellLocal);
  float diodeCore = smoothstep(0.42, 0.24, dist);
  float bloom = exp(-dist * dist * 7.5) * (0.45 + 0.55 * uBeatLevel);
  float unlit = smoothstep(0.40, 0.32, dist) * 0.035;

  vec3 litColor = ledTint * (diodeCore + bloom) * (1.0 + 0.35 * uBeatLevel);
  vec3 baseColor = uBgColor.rgb + vec3(unlit) + uExtraParam * 0.0;
  fragColor = vec4(mix(baseColor, litColor, mask), 1.0);
}
