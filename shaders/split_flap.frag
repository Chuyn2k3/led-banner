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
  vec2 cellUv = fract(pos / cellSize);

  vec2 sampleCell = gridIndex + uScrollOffset;
  vec2 texUv = vec2(
    fract(sampleCell.x / max(1.0, uTexSize.x)),
    clamp((sampleCell.y + 0.5) / max(1.0, uTexSize.y), 0.0, 1.0)
  );

  float mask = texture(uGlyphTex, texUv).a;
  float border = step(0.08, cellUv.x) * step(cellUv.x, 0.92) *
                 step(0.08, cellUv.y) * step(cellUv.y, 0.92);
  float splitGap = smoothstep(0.0, 0.05, abs(cellUv.y - 0.5));
  float flapShade = mix(0.86, 1.04, 1.0 - cellUv.y) * (1.0 - 0.25 * uExtraParam);

  vec3 cardDark = mix(uBgColor.rgb, vec3(0.11, 0.11, 0.13), 0.75) * flapShade;
  vec3 glyphBright = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, 0.15) *
                     flapShade * (1.0 + 0.2 * uBeatLevel);
  vec3 tile = mix(cardDark, glyphBright, mask) * border * splitGap;
  fragColor = vec4(tile, 1.0);
}
