#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

float hash(float n) {
    return fract(sin(n) * 43758.5453);
}

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    float aspect = uResolution.x / max(uResolution.y, 1.0);

    // Diamond-pane leaded glass lattice with slowly drifting light.
    vec2 p = vec2(uv.x * aspect, uv.y);
    vec2 q = vec2(p.x + p.y, p.x - p.y) * 4.2;
    vec2 cell = floor(q);
    vec2 f = fract(q);

    float n = hash(cell.x * 17.0 + cell.y * 31.0);
    vec3 pane = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, n);
    pane = mix(pane, uAccentColor.rgb, pow(n, 3.0) * 0.85);

    float shimmer = 0.72 + 0.28 * sin(uTime * 0.22 + n * 6.2831 + uv.x * 2.0);
    vec3 color = pane * shimmer;

    // Soft light shaft drifting across the glass.
    vec2 lightPos = vec2(0.28 + 0.12 * sin(uTime * 0.17), 0.32 + 0.08 * cos(uTime * 0.13));
    float shaft = smoothstep(0.42, 0.0, length((uv - lightPos) * vec2(1.0, 1.4)));
    color += uAccentColor.rgb * shaft * 0.28;

    // Lead came lines between panes.
    vec2 edge = min(f, 1.0 - f);
    float lead = 1.0 - smoothstep(0.018, 0.032, min(edge.x, edge.y));
    color = mix(color, uPrimaryColor.rgb * 0.35, lead * 0.78);

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
