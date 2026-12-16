#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

float circle(vec2 uv, vec2 center, float radius, float blur) {
    float d = length(uv - center);
    return smoothstep(radius, radius - blur, d);
}

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    vec3 col = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, uv.y);
    
    float t = uTime * 0.2;
    
    // Several floating bokeh orbs with varied phases and sizes
    vec2 pos1 = vec2(0.25 + sin(t * 0.7) * 0.1, 0.35 + cos(t * 0.5) * 0.12);
    vec2 pos2 = vec2(0.70 + cos(t * 0.6) * 0.12, 0.60 + sin(t * 0.8) * 0.15);
    vec2 pos3 = vec2(0.45 + sin(t * 0.9 + 1.5) * 0.15, 0.75 + cos(t * 0.4) * 0.1);
    vec2 pos4 = vec2(0.85 + cos(t * 0.5 + 2.0) * 0.08, 0.25 + sin(t * 0.6) * 0.1);
    vec2 pos5 = vec2(0.15 + sin(t * 0.4 + 3.0) * 0.08, 0.80 + cos(t * 0.7) * 0.1);

    float b1 = circle(uv, pos1, 0.18, 0.14) * 0.35;
    float b2 = circle(uv, pos2, 0.22, 0.16) * 0.40;
    float b3 = circle(uv, pos3, 0.15, 0.12) * 0.30;
    float b4 = circle(uv, pos4, 0.20, 0.15) * 0.32;
    float b5 = circle(uv, pos5, 0.14, 0.10) * 0.28;

    vec3 bokehGlow = uAccentColor.rgb * (b1 + b2 + b3 + b4 + b5);
    col += bokehGlow;

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
