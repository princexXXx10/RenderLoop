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

float glow(float d, float intensity, float falloff) {
    return intensity / (abs(d) + falloff);
}

// ── Main ────────────────────────────────────────────────

void main() {
    vec2 uv = FlutterFragCoord().xy / u_resolution;
    
    // Colors
    vec3 cyanColor = vec3(0.0, 0.898, 1.0);
    vec3 magentaColor = vec3(1.0, 0.0, 0.431);
    vec3 purpleColor = vec3(0.482, 0.38, 1.0);
    vec3 greenColor = vec3(0.0, 1.0, 0.58);
    
    // Number of bars
    const int NUM_BARS = 32;
    float barWidth = 1.0 / float(NUM_BARS);
    
    vec3 color = vec3(0.0);
    
    for (int i = 0; i < NUM_BARS; i++) {
        float fi = float(i) / float(NUM_BARS);
        
        // Bar X position
        float barCenter = (float(i) + 0.5) * barWidth;
        float barDist = abs(uv.x - barCenter);
        
        // Determine which frequency band this bar belongs to
        float barHeight;
        vec3 barColor;
        
        if (fi < 0.25) {
            // Bass bars (left quarter)
            float t = fi / 0.25;
            barHeight = u_bass * (0.5 + sin(t * 3.14159 + u_time * 3.0) * 0.2);
            barColor = mix(magentaColor, cyanColor, t);
        } else if (fi < 0.65) {
            // Mid bars (middle)
            float t = (fi - 0.25) / 0.4;
            barHeight = u_mids * (0.4 + sin(t * 3.14159 * 2.0 + u_time * 2.0) * 0.15);
            barColor = mix(cyanColor, purpleColor, t);
        } else {
            // Treble bars (right quarter)
            float t = (fi - 0.65) / 0.35;
            barHeight = u_treble * (0.35 + sin(t * 3.14159 * 3.0 + u_time * 4.0) * 0.1);
            barColor = mix(purpleColor, greenColor, t);
        }
        
        // Add some individual bar variation
        barHeight *= 0.7 + 0.3 * sin(fi * 20.0 + u_time * 1.5);
        barHeight = clamp(barHeight, 0.02, 0.95);
        
        // Bar shape (from bottom)
        float inBar = step(barDist, barWidth * 0.35);
        float barY = step(1.0 - uv.y, barHeight);
        
        // Rounded top
        float topY = 1.0 - barHeight;
        float roundDist = length(vec2(barDist, uv.y - topY)) ;
        float roundTop = 1.0 - smoothstep(barWidth * 0.35 - 0.002, barWidth * 0.35, roundDist);
        
        float bar = max(inBar * barY, roundTop * barY);
        
        // Glow around bar
        float glowIntensity = glow(barDist, 0.0008 * u_energy, barWidth * 0.4);
        float glowY = smoothstep(1.0, topY - 0.05, uv.y);
        
        // Add to color
        color += barColor * bar * (0.6 + 0.4 * u_energy);
        color += barColor * glowIntensity * glowY * 0.6;
    }
    
    // Reflection at bottom
    float reflection = smoothstep(0.15, 0.0, uv.y) * 0.3;
    vec3 reflColor = color * reflection;
    
    // Scanline effect
    float scanline = 0.95 + 0.05 * sin(uv.y * u_resolution.y * 1.5);
    
    color = (color + reflColor) * scanline;
    
    // Subtle vignette
    float vignette = 1.0 - 0.3 * length(uv - 0.5);
    color *= vignette;
    
    fragColor = vec4(color, 1.0);
}
