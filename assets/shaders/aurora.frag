#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    
    // Wave coordinates
    float t = uTime * 0.35;
    float wave1 = sin(uv.x * 3.5 + t + sin(uv.y * 2.0 + t * 0.7)) * 0.5 + 0.5;
    float wave2 = cos(uv.x * 5.0 - t * 0.8 + uv.y * 3.0) * 0.5 + 0.5;
    float ribbon = smoothstep(0.1, 0.9, sin((uv.y + wave1 * 0.25 - 0.4) * 3.14159));
    
    // Mix gradient and wave ribbons
    vec3 base = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, uv.y + wave2 * 0.15);
    vec3 glow = uAccentColor.rgb * ribbon * 0.65;
    
    vec3 color = base + glow;
    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
