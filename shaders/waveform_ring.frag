#version 460 core
#include <flutter/runtime_effect.glsl>

uniform float u_time;
uniform vec2 u_resolution;
uniform float u_bass;
uniform float u_mids;
uniform float u_treble;
uniform float u_energy;

out vec4 fragColor;

// ── Helpers ─────────────────────────────────────────────

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

float glow(float d, float intensity, float falloff) {
    return intensity / (abs(d) + falloff);
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// ── Main ────────────────────────────────────────────────

void main() {
    vec2 uv = FlutterFragCoord().xy / u_resolution;
    vec2 center = uv - 0.5;
    center.x *= u_resolution.x / u_resolution.y;
    
    float dist = length(center);
    float angle = atan(center.y, center.x);
    
    // Colors
    vec3 cyanColor = vec3(0.0, 0.898, 1.0);
    vec3 magentaColor = vec3(1.0, 0.0, 0.431);
    vec3 purpleColor = vec3(0.482, 0.38, 1.0);
    vec3 greenColor = vec3(0.0, 1.0, 0.58);
    
    vec3 color = vec3(0.0);
    
    // ── Ring parameters ─────────────────────────────────
    float ringRadius = 0.18;
    float ringWidth = 0.006;
    
    // ── Waveform deformation ────────────────────────────
    // Create a waveform pattern around the ring
    float waveform = 0.0;
    
    // Bass wave (low frequency, large amplitude)
    waveform += sin(angle * 2.0 + u_time * 2.0) * 0.04 * u_bass;
    waveform += sin(angle * 3.0 - u_time * 1.5) * 0.025 * u_bass;
    
    // Mids wave (medium frequency)
    waveform += sin(angle * 6.0 + u_time * 3.0) * 0.02 * u_mids;
    waveform += sin(angle * 8.0 - u_time * 2.5) * 0.015 * u_mids;
    
    // Treble wave (high frequency, small amplitude)
    waveform += sin(angle * 16.0 + u_time * 5.0) * 0.01 * u_treble;
    waveform += sin(angle * 24.0 - u_time * 4.0) * 0.006 * u_treble;
    
    float deformedRadius = ringRadius + waveform;
    
    // ── Main ring ───────────────────────────────────────
    float ringDist = abs(dist - deformedRadius);
    float ring = smoothstep(ringWidth, 0.0, ringDist);
    
    // Ring color shifts around the circle
    float colorAngle = angle / TAU + 0.5; // 0..1
    vec3 ringColor;
    if (colorAngle < 0.33) {
        ringColor = mix(cyanColor, magentaColor, colorAngle / 0.33);
    } else if (colorAngle < 0.66) {
        ringColor = mix(magentaColor, purpleColor, (colorAngle - 0.33) / 0.33);
    } else {
        ringColor = mix(purpleColor, cyanColor, (colorAngle - 0.66) / 0.34);
    }
    
    color += ringColor * ring;
    
    // ── Ring glow ───────────────────────────────────────
    float ringGlow = glow(ringDist, 0.003 + u_energy * 0.005, 0.015);
    color += ringColor * ringGlow * 0.7;
    
    // ── Inner ring (smaller, subtler) ───────────────────
    float innerRadius = ringRadius * 0.6;
    float innerWave = sin(angle * 4.0 - u_time * 2.0) * 0.015 * u_mids;
    float innerDist = abs(dist - (innerRadius + innerWave));
    float innerRing = smoothstep(0.003, 0.0, innerDist);
    float innerGlow = glow(innerDist, 0.001, 0.01);
    color += purpleColor * (innerRing * 0.5 + innerGlow * 0.3);
    
    // ── Outer ring (larger, fainter) ────────────────────
    float outerRadius = ringRadius * 1.5 + u_bass * 0.03;
    float outerWave = sin(angle * 3.0 + u_time * 1.0) * 0.01 * u_bass;
    float outerDist = abs(dist - (outerRadius + outerWave));
    float outerGlow = glow(outerDist, 0.001 + u_bass * 0.002, 0.02);
    color += cyanColor * outerGlow * 0.4;
    
    // ── Center dot ──────────────────────────────────────
    float centerDot = glow(dist, 0.002 * u_energy, 0.02);
    color += vec3(1.0) * centerDot * 0.3;
    
    // ── Orbiting particles ──────────────────────────────
    for (int i = 0; i < 8; i++) {
        float fi = float(i);
        float pAngle = fi * TAU / 8.0 + u_time * (0.5 + fi * 0.08);
        float pRadius = deformedRadius + 0.02 + sin(u_time * 2.0 + fi * 1.5) * 0.015;
        vec2 pPos = vec2(cos(pAngle), sin(pAngle)) * pRadius;
        float pDist = length(center - pPos);
        float particle = glow(pDist, 0.0005 * u_energy, 0.004);
        color += ringColor * particle;
    }
    
    // Vignette
    float vignette = 1.0 - smoothstep(0.25, 0.65, dist);
    color *= 0.5 + vignette * 0.5;
    
    fragColor = vec4(color, 1.0);
}
