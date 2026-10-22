#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uPrimaryColor;
uniform vec4 uSecondaryColor;
uniform vec4 uAccentColor;

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution.xy;
    
    // Light rays originating from upper center
    vec2 lightSource = vec2(0.5, -0.2);
    vec2 delta = uv - lightSource;
    float angle = atan(delta.x, delta.y);
    float dist = length(delta);
    
    float t = uTime * 0.4;
    
    // Ray harmonics
    float ray1 = sin(angle * 12.0 + t) * 0.5 + 0.5;
    float ray2 = cos(angle * 20.0 - t * 0.7) * 0.5 + 0.5;
    float ray3 = sin(angle * 7.0 + t * 0.3) * 0.5 + 0.5;
    
    float rays = (ray1 * 0.5 + ray2 * 0.3 + ray3 * 0.2);
    rays = pow(rays, 2.5);
    
    // Distance attenuation
    float falloff = clamp(1.0 - dist * 0.75, 0.0, 1.0);
    
    vec3 base = mix(uPrimaryColor.rgb, uSecondaryColor.rgb, uv.y);
    vec3 light = uAccentColor.rgb * rays * falloff * 0.7;
    
    fragColor = vec4(clamp(base + light, 0.0, 1.0), 1.0);
}
