#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    float t = uTime * 0.26;

    // Layered silk folds drifting sideways.
    float fold1 = sin(uv.x * 5.2 + t + sin(uv.y * 3.1 - t * 0.7) * 1.35) * 0.5 + 0.5;
    float fold2 = sin(uv.x * 3.0 - t * 0.75 + uv.y * 4.4 + t * 0.45) * 0.5 + 0.5;
    float fold3 = sin(uv.y * 2.4 + uv.x * 1.7 - t * 0.35) * 0.5 + 0.5;

    float band1 = smoothstep(0.18, 0.95, fold1);
    float band2 = smoothstep(0.24, 0.92, fold2);

    vec3 base = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, uv.y * 0.75 + fold3 * 0.25);
    vec3 highlight = mix(uSecondaryColor.rgb, uAccentColor.rgb, 0.45);

    vec3 color = base;
    color = mix(color, highlight, band1 * 0.34);
    color += uAccentColor.rgb * band1 * band2 * 0.38;

    // Soft sheen sweeping across the fabric.
    float sheen = smoothstep(0.75, 0.0, abs(uv.x - (0.15 + 0.7 * fract(uTime * 0.035))));
    color += uAccentColor.rgb * sheen * 0.08;

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
