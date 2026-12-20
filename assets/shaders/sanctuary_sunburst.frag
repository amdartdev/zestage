#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    float aspect = uResolution.x / max(uResolution.y, 1.0);

    // Sunburst origin above the frame with slow breathing rotation.
    vec2 origin = vec2(0.5, 0.42);
    vec2 p = vec2((uv.x - origin.x) * aspect, uv.y - origin.y);
    float r = length(p);
    float angle = atan(p.y, p.x);

    float rays = 0.5 + 0.5 * sin(angle * 18.0 + uTime * 0.16 + sin(r * 7.0 - uTime * 0.24));
    float rayStrength = pow(rays, 3.0);

    vec3 base = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, smoothstep(0.0, 0.95, r * 1.15));
    float halo = smoothstep(0.72, 0.0, r);
    float pulse = 0.82 + 0.18 * sin(uTime * 0.55);

    vec3 color = base;
    color += uAccentColor.rgb * rayStrength * halo * 0.75 * pulse;
    color += uAccentColor.rgb * pow(halo, 2.0) * 0.35 * pulse;

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
