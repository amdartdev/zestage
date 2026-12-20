#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float glowBlob(vec2 uv, vec2 center, float radius) {
    vec2 d = uv - center;
    return exp(-dot(d, d) / max(radius * radius, 0.0001));
}

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    float t = uTime * 0.18;

    // Warm drifting haze layers.
    vec2 c1 = vec2(0.30 + 0.10 * sin(t * 1.1), 0.58 + 0.08 * cos(t * 0.9));
    vec2 c2 = vec2(0.72 + 0.08 * cos(t * 0.8), 0.44 + 0.10 * sin(t * 1.2));
    vec2 c3 = vec2(0.50 + 0.14 * sin(t * 0.6 + 2.1), 0.72 + 0.06 * cos(t * 1.4));

    float flicker = 0.82 + 0.18 * sin(t * 5.0 + uv.x * 3.5);
    float h1 = glowBlob(uv, c1, 0.30);
    float h2 = glowBlob(uv, c2, 0.24);
    float h3 = glowBlob(uv, c3, 0.34);

    vec3 base = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, uv.y * 0.8 + 0.1 * sin(uv.x * 3.0 + t));
    vec3 color = base;
    color += uSecondaryColor.rgb * h1 * 0.25;
    color += uAccentColor.rgb * h2 * 0.22 * flicker;
    color += uAccentColor.rgb * h3 * 0.16 * flicker;

    // Gentle rising embers.
    vec2 grid = uv * vec2(18.0, 10.0);
    grid.y -= uTime * 0.38;
    vec2 id = floor(grid);
    vec2 gv = fract(grid) - 0.5;
    float n = hash(id);
    float ember = step(0.84, n) * smoothstep(0.16, 0.0, length(gv));
    ember *= 0.55 + 0.45 * (0.5 + 0.5 * sin(uTime * 2.2 + n * 24.0));
    color += uAccentColor.rgb * ember * 0.8;

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
