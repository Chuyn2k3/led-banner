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
uniform vec2 uTexSize;
uniform float uExtraParam;
uniform sampler2D uGlyphTex;

out vec4 fragColor;

float sdDiamond(vec2 p, float r) {
  return (abs(p.x) + abs(p.y)) - r;
}

float sdHeart(vec2 p) {
  p.y = -p.y + 0.12;
  p.x = abs(p.x);
  if (p.y + p.x > 0.35) {
    return length(p - vec2(0.18, 0.27)) - 0.19;
  }
  return length(p - 0.5 * max(p.x + p.y, 0.0)) * sign(p.x - p.y);
}

float sdStar(vec2 p, float r) {
  float angle = atan(p.y, p.x);
  float wave = 0.72 + 0.28 * cos(angle * 5.0);
  return length(p) - r * wave;
}

void main() {
  vec2 pos = FlutterFragCoord().xy;
  if (uMirrorX > 0.5) {
    pos.x = uResolution.x - pos.x;
  }

  float cellSize = max(2.0, uResolution.y / max(8.0, uMatrixRows));
  vec2 gridIndex = floor(pos / cellSize);
  vec2 p = fract(pos / cellSize) - 0.5;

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

  float d = sdDiamond(p, 0.42);
  if (uExtraParam > 1.5) {
    d = sdHeart(p);
  } else if (uExtraParam > 0.5) {
    d = sdStar(p, 0.42);
  }

  float shapeFill = smoothstep(0.04, -0.04, d);
  float g = max(0.0, 1.0 - max(d, 0.0) * 3.5);
  float glow = g * g * (0.25 + 0.45 * uBeatLevel);
  vec3 tint = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, 0.25);
  vec3 lit = tint * (shapeFill + glow) * (1.0 + 0.3 * uBeatLevel);
  fragColor = vec4(mix(uBgColor.rgb, lit, mask), 1.0);
}
