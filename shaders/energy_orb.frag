#version 460 core
#include <flutter/runtime_effect.glsl>

// Uniforms passed from Dart
uniform float u_time;
uniform vec2 u_resolution;
uniform float u_bass;
uniform float u_mids;
uniform float u_treble;
uniform float u_energy;

out vec4 fragColor;

// ── Helpers ─────────────────────────────────────────────

float sdCircle(vec2 p, float r) {
    return length(p) - r;
}

// Smooth glow falloff
float glow(float d, float intensity, float falloff) {
    return intensity / (abs(d) + falloff);
}

// Hash for pseudo-random
float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Smooth noise
float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// ── Main ────────────────────────────────────────────────

void main() {
    vec2 uv = FlutterFragCoord().xy / u_resolution;
    vec2 center = uv - 0.5;
    
    // Aspect ratio correction
    center.x *= u_resolution.x / u_resolution.y;
    
    float dist = length(center);
    float angle = atan(center.y, center.x);
    
    // ── Core orb ────────────────────────────────────────
    // Radius pulses with bass
    float baseRadius = 0.12 + u_bass * 0.08;
    
    // Distort radius with noise for organic feel
    float noiseVal = noise(vec2(angle * 3.0, u_time * 1.5)) * 0.03 * u_energy;
    float orbRadius = baseRadius + noiseVal;
    
    float orbDist = sdCircle(center, orbRadius);
    
    // Core color: shifts from cyan to magenta based on treble
    vec3 cyanColor = vec3(0.0, 0.898, 1.0);    // #00E5FF
    vec3 magentaColor = vec3(1.0, 0.0, 0.431);  // #FF006E
    vec3 purpleColor = vec3(0.482, 0.38, 1.0);  // #7B61FF
    
    vec3 orbColor = mix(cyanColor, magentaColor, u_treble * 0.7 + sin(u_time * 0.5) * 0.15);
    
    // Solid core
    float core = smoothstep(0.005, -0.005, orbDist);
    
    // ── Inner glow ──────────────────────────────────────
    float innerGlow = glow(orbDist, 0.015 + u_bass * 0.02, 0.02);
    vec3 innerGlowColor = mix(orbColor, vec3(1.0), 0.3);
    
    // ── Outer glow rings ────────────────────────────────
    // Ring 1: bass-reactive
    float ring1Radius = orbRadius + 0.06 + u_bass * 0.04;
    float ring1Dist = abs(dist - ring1Radius);
    float ring1 = glow(ring1Dist, 0.003 + u_bass * 0.004, 0.008);
    
    // Ring 2: mids-reactive
    float ring2Radius = orbRadius + 0.12 + u_mids * 0.06;
    float ring2Dist = abs(dist - ring2Radius);
    float ring2 = glow(ring2Dist, 0.002 + u_mids * 0.003, 0.01);
    
    // ── Particle field ──────────────────────────────────
    float particles = 0.0;
    for (int i = 0; i < 6; i++) {
        float fi = float(i);
        float particleAngle = fi * 1.047 + u_time * (0.3 + fi * 0.1);
        float particleDist = orbRadius + 0.08 + fi * 0.03 + sin(u_time * 2.0 + fi) * 0.02 * u_energy;
        vec2 particlePos = vec2(cos(particleAngle), sin(particleAngle)) * particleDist;
        float d = length(center - particlePos);
        particles += glow(d, 0.001 * u_energy, 0.005);
    }
    
    // ── Background nebula ───────────────────────────────
    float nebula = noise(center * 4.0 + u_time * 0.2) * 0.08 * u_energy;
    vec3 nebulaColor = mix(purpleColor, cyanColor, noise(center * 2.0 - u_time * 0.1));
    
    // ── Compose ─────────────────────────────────────────
    vec3 color = vec3(0.0);
    
    // Background nebula
    color += nebulaColor * nebula;
    
    // Outer rings
    color += mix(cyanColor, purpleColor, 0.5) * ring2;
    color += orbColor * ring1;
    
    // Particles
    color += orbColor * particles;
    
    // Inner glow
    color += innerGlowColor * innerGlow;
    
    // Solid core with bright center
    vec3 coreColor = mix(orbColor, vec3(1.0), 0.5);
    color = mix(color, coreColor, core);
    
    // Vignette
    float vignette = 1.0 - smoothstep(0.3, 0.7, dist);
    color *= 0.6 + vignette * 0.4;
    
    fragColor = vec4(color, 1.0);
}
