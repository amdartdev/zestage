#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    float t = uTime * 0.3;
    
    // Wave caustics simulation
    vec2 p = uv * 6.0;
    float c1 = sin(p.x + t + cos(p.y * 1.5 - t));
    float c2 = cos(p.y + t * 0.8 + sin(p.x * 1.3 + t * 0.5));
    float caustics = (c1 + c2) * 0.5;
    caustics = pow(clamp(caustics * 0.5 + 0.5, 0.0, 1.0), 3.0);
    
    vec3 base = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, uv.y);
    vec3 waveGlow = uAccentColor.rgb * caustics * 0.45;
    
    fragColor = vec4(clamp(base + waveGlow, 0.0, 1.0), 1.0);
}
