#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec4 uRect;
uniform vec4 uRadii;
uniform vec4 uParams;
uniform float uPress;
uniform sampler2D uTexture;

out vec4 fragColor;

vec4 sampleAt(vec2 px) {
  vec2 uv = clamp(px / uSize, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uTexture, uv);
}

float roundedBox(vec2 p, vec2 halfSize, vec4 radii) {
  float r;
  if (p.x < 0.0) {
    r = p.y < 0.0 ? radii.x : radii.w;
  } else {
    r = p.y < 0.0 ? radii.y : radii.z;
  }
  vec2 q = abs(p) - halfSize + vec2(r);
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 px = FlutterFragCoord().xy;
  vec2 origin = uRect.xy;
  vec2 extent = max(uRect.zw, vec2(1.0));

  // Algunos pases entregan solo la zona recortada del cristal.
  if ((origin.x > 2.0 || origin.y > 2.0) &&
      ((abs(uSize.x - extent.x) < 3.0 && abs(uSize.y - extent.y) < 3.0) ||
       origin.x + extent.x > uSize.x + 3.0 || origin.y + extent.y > uSize.y + 3.0)) {
    if (uSize.x >= extent.x - 3.0 && uSize.y >= extent.y - 3.0 && uSize.x - extent.x < 64.0 && uSize.y - extent.y < 64.0) {
      origin = max((uSize - extent) * 0.5, vec2(0.0));
    }
  }

  vec2 halfSize = extent * 0.5;
  vec2 p = px - origin - halfSize;
  float d = roundedBox(p, halfSize, uRadii);
  vec4 original = sampleAt(px);
  float bezel = max(uParams.x, 1.0);
  float depth = clamp(-d / bezel, 0.0, 1.0);
  float edge = 1.0 - depth;
  float bend = edge * edge;

  vec2 grad = vec2(
    roundedBox(p + vec2(0.75, 0.0), halfSize, uRadii) - roundedBox(p - vec2(0.75, 0.0), halfSize, uRadii),
    roundedBox(p + vec2(0.0, 0.75), halfSize, uRadii) - roundedBox(p - vec2(0.0, 0.75), halfSize, uRadii)
  );
  vec2 n = grad / max(length(grad), 0.0001);

  // Lente suave en el centro y curvatura más fuerte hacia el borde.
  vec2 lens = -p * (0.03 + 0.06 * uPress);
  vec2 offset = lens - n * bend * uParams.y;
  vec2 at = px + offset;

  float b = uParams.z;
  vec4 c = sampleAt(at) * 0.28;
  c += sampleAt(at + vec2(b, 0.0)) * 0.12;
  c += sampleAt(at - vec2(b, 0.0)) * 0.12;
  c += sampleAt(at + vec2(0.0, b)) * 0.12;
  c += sampleAt(at - vec2(0.0, b)) * 0.12;
  c += sampleAt(at + vec2(b, b) * 0.7) * 0.06;
  c += sampleAt(at + vec2(-b, b) * 0.7) * 0.06;
  c += sampleAt(at + vec2(b, -b) * 0.7) * 0.06;
  c += sampleAt(at + vec2(-b, -b) * 0.7) * 0.06;

  vec3 color = c.rgb;
  float dispersion = bend * bend * 1.6 * uParams.w;
  color.r = mix(color.r, sampleAt(at - n * dispersion).r, 0.45 * bend);
  color.b = mix(color.b, sampleAt(at + n * dispersion).b, 0.45 * bend);

  float lum = dot(color, vec3(0.299, 0.587, 0.114));
  color = clamp(mix(vec3(lum), color, 1.18), 0.0, 1.0);

  float light = dot(n, normalize(vec2(-0.7, -0.7)));
  float specular = pow(max(light, 0.0), 3.0) + 0.65 * pow(max(-light, 0.0), 3.0);
  color += vec3(1.0) * specular * bend * bend * (0.14 + 0.12 * uPress);

  vec4 glass = vec4(clamp(color, 0.0, 1.0), max(c.a, original.a));
  fragColor = mix(glass, original, step(1.0001, d));
}
