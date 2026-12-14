#version 460 core

// The microphone page's orb: a ball of sky with clouds drifting through it,
// and around it a glow that rises and flickers with the voice.
// lib/new_ui/sound/voice_orb.dart drives it: how fast the clouds go, how
// thick they are, how coloured the sky is and how far the glow reaches all
// follow what the phone hears.

precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 uCenter;  // the orb's centre, in the painted rectangle
uniform float uRadius;
uniform float uTime;   // how far the clouds have drifted
uniform float uVoice;  // 0 silent .. 1 loud
uniform float uLive;   // 0 grey and asleep .. 1 in colour
uniform float uAsleep; // a grey orb goes this far toward white (-) or black (+)
uniform float uAura;   // how far the glow reaches, 0 .. 1
uniform vec4 uTop;
uniform vec4 uMid;
uniform vec4 uDeep;
uniform vec4 uSwirl;
uniform vec4 uCloud;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
    mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
    u.y);
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  mat2 turn = mat2(1.6, 1.2, -1.2, 1.6);
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p = turn * p;
    a *= 0.5;
  }
  return v;
}

// Outside the ball: a glow, uneven round the rim, its bumps wandering.
vec4 aura(vec2 p, float r, float t) {
  if (uAura <= 0.0) return vec4(0.0);
  vec2 dir = p / max(r, 1e-4);
  float n1 = noise(dir * 1.7 + vec2(t * 0.35, -t * 0.28));
  float n2 = noise(dir * 2.9 - vec2(t * 0.5, t * 0.21) + 7.0);
  float d = max(r - 1.0, 0.0);
  float near = exp(-d / (uAura * (0.06 + 0.30 * n1) + 1e-3) * 2.2);
  float far = 0.4 * exp(-d / (uAura * (0.22 + 0.30 * n2) + 1e-3) * 3.0);
  float a = clamp((0.7 * near + far) * min(1.0, 0.35 + uAura), 0.0, 1.0);
  a *= uLive;
  vec3 col = mix(uMid.rgb, uSwirl.rgb, n2 * 0.8);
  return vec4(col * a, a);
}

vec3 sky(vec2 p, float r, float t) {
  // Wrapped round a ball: what is near the rim is seen edge-on.
  float z = sqrt(max(0.0, 1.0 - r * r));
  vec2 q = p / (0.5 + 0.5 * z);

  // Light at the top, deep below, a darker current wandering through the
  // bottom half.
  vec3 col = mix(uTop.rgb, uMid.rgb, smoothstep(-1.0, 0.15, p.y));
  col = mix(col, uDeep.rgb, smoothstep(0.05, 1.0, p.y));
  vec2 current = vec2(0.45 * sin(t * 0.21), 0.55 + 0.2 * cos(t * 0.17));
  col = mix(col, uSwirl.rgb, 0.55 * smoothstep(0.95, 0.0, length(q - current)));

  // Clouds: noise folded into itself, so they curl as they drift.
  vec2 st = q * 1.35 + vec2(t * 0.11, 0.0);
  vec2 warp = vec2(
    fbm(st + vec2(0.0, t * 0.07)),
    fbm(st + vec2(5.2, 1.3) - vec2(t * 0.05, 0.0)));
  float c = fbm(st + 1.9 * warp + vec2(t * 0.04, -t * 0.03));
  float thick = smoothstep(0.36 - 0.10 * uVoice, 0.76, c);
  col = mix(col, uCloud.rgb, thick * (0.78 + 0.18 * uVoice));

  // Lit from the top left, a little.
  col += 0.08 * smoothstep(0.75, 0.0, length(p - vec2(-0.38, -0.5)));
  col = mix(col, col * 0.86, smoothstep(0.55, 1.0, r) * 0.5);

  float grey = dot(col, vec3(0.299, 0.587, 0.114));
  vec3 asleep = mix(vec3(grey), vec3(uAsleep < 0.0 ? 1.0 : 0.0), abs(uAsleep));
  return mix(asleep, col, uLive);
}

void main() {
  vec2 p = (FlutterFragCoord().xy - uCenter) / uRadius;
  float r = length(p);
  float t = uTime;
  vec4 outside = r > 0.98 ? aura(p, r, t) : vec4(0.0);
  float alpha = 1.0 - smoothstep(1.0 - 1.5 / uRadius, 1.0, r);
  if (alpha <= 0.0) {
    fragColor = outside;
    return;
  }
  fragColor = vec4(sky(p, r, t) * alpha, alpha) + outside * (1.0 - alpha);
}
