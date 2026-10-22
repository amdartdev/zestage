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

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    vec3 col = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, uv.y);
    
    float t = uTime * 0.15;
    
    // Grid-based floating starlight particles
    vec2 gridUv = uv * vec2(24.0, 14.0);
    gridUv.y -= t * 3.0; // gentle upward drift
    
    vec2 id = floor(gridUv);
    vec2 gv = fract(gridUv) - 0.5;
    
    float n = hash(id);
    if (n > 0.65) {
        float size = (n - 0.65) * 0.4;
        float twinkle = sin(uTime * 2.0 + n * 6.28) * 0.5 + 0.5;
        float d = length(gv);
        float p = smoothstep(size, 0.0, d) * twinkle;
        col += uAccentColor.rgb * p * 0.75;
    }
    
    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
