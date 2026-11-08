/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/.
 *
 * Apple Intelligence / Siri 3D Luminous Fluid Ribbon Visualizer Shader
 * Generates volumetric glowing liquid ribbons with dynamic spectral flowing gradients,
 * Gaussian thickness cores, and authentic bezel under-glow.
 */
#version 450

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 resolution;
    float time;
    vec4 color1;
    vec4 color2;
    vec4 color3;
    vec4 audioBands0;
    vec4 audioBands1;
    vec4 audioBands2;
    vec4 audioBands3;
    float audioOverall;
    float amplitude;
    float glowSpread;
    float baseLineY;
};

// Index-based lookup into the 16 packed frequency bands
float getBand(int idx) {
    if (idx < 4) {
        if (idx == 0) return audioBands0.x;
        if (idx == 1) return audioBands0.y;
        if (idx == 2) return audioBands0.z;
        return audioBands0.w;
    } else if (idx < 8) {
        if (idx == 4) return audioBands1.x;
        if (idx == 5) return audioBands1.y;
        if (idx == 6) return audioBands1.z;
        return audioBands1.w;
    } else if (idx < 12) {
        if (idx == 8) return audioBands2.x;
        if (idx == 9) return audioBands2.y;
        if (idx == 10) return audioBands2.z;
        return audioBands2.w;
    } else {
        if (idx == 12) return audioBands3.x;
        if (idx == 13) return audioBands3.y;
        if (idx == 14) return audioBands3.z;
        return audioBands3.w;
    }
}

// Continuous smoothstep spectral envelope across the horizontal span
float sampleSpectrum(float x) {
    float pos = clamp(x * 15.0, 0.0, 15.0);
    int i = int(floor(pos));
    int nextI = min(i + 1, 15);
    float f = fract(pos);
    float t = smoothstep(0.0, 1.0, f);
    return mix(getBand(i), getBand(nextI), t);
}

// Iconic Apple Intelligence / Siri flowing multi-color spectrum
vec3 appleSpectral(float xCoord, float shift) {
    vec3 cCyan    = vec3(0.00, 0.92, 0.98); // Electric Cyan
    vec3 cMagenta = vec3(0.98, 0.16, 0.58); // Neon Magenta / Pink
    vec3 cViolet  = vec3(0.55, 0.18, 0.98); // Royal Violet
    vec3 cAmber   = vec3(1.00, 0.62, 0.15); // Sunset Amber

    float p = fract(xCoord * 0.85 + shift + time * 0.06);
    if (p < 0.25) {
        return mix(cCyan, cMagenta, smoothstep(0.0, 0.25, p));
    } else if (p < 0.50) {
        return mix(cMagenta, cViolet, smoothstep(0.25, 0.50, p));
    } else if (p < 0.75) {
        return mix(cViolet, cAmber, smoothstep(0.50, 0.75, p));
    } else {
        return mix(cAmber, cCyan, smoothstep(0.75, 1.00, p));
    }
}

// High-speed 24-bit PRNG noise to eliminate color banding in dark gradients
float pixelGrain(uvec2 pixel) {
    uint hash = (pixel.x * 0x9e3779b9u) ^ (pixel.y * 0x85ebca6bu);
    hash ^= hash >> 16u;
    hash *= 0x7feb352du;
    hash ^= hash >> 15u;
    hash *= 0x846ca68bu;
    hash ^= hash >> 16u;
    return float(hash >> 8u) * (1.0 / 16777216.0);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float x = uv.x;
    float y = uv.y;

    float spec = sampleSpectrum(x);
    float amp = max(0.2, amplitude);
    // Anchor directly to the bottom bezel: base = 1.0
    float base = 1.0;

    // Harmonic wave profiles (undulating fluid silk motion)
    // Wave 1: Bass & Sub-Bass rolling foundation
    float w1 = sin(x * 4.2 - time * 1.5) * 0.55 + cos(x * 2.5 + time * 0.9) * 0.45;
    float h1 = base - (0.045 + spec * 0.62 * amp) * max(0.12, 0.5 + 0.5 * w1);

    // Wave 2: Resonant Mid-Range melodic wave
    float w2 = sin(x * 7.8 + time * 1.9 + 1.4) * 0.6 + sin(x * 3.4 - time * 0.8) * 0.4;
    float h2 = base - (0.035 + spec * 0.50 * amp) * max(0.10, 0.5 + 0.5 * w2);

    // Wave 3: High-frequency shimmering ripple
    float w3 = sin(x * 13.5 - time * 2.6 + 2.8) * 0.65 + cos(x * 19.0 + time * 3.2) * 0.35;
    float h3 = base - (0.025 + spec * 0.38 * amp) * max(0.08, 0.5 + 0.5 * w3);

    float d1 = abs(y - h1);
    float d2 = abs(y - h2);
    float d3 = abs(y - h3);

    // Saturated Apple Intelligence color streams modulated with theme/album colors
    vec3 stream1 = mix(color1.rgb, appleSpectral(x, 0.00), 0.65);
    vec3 stream2 = mix(color2.rgb, appleSpectral(x, 0.33), 0.65);
    vec3 stream3 = mix(color3.rgb, appleSpectral(x, 0.66), 0.65);

    // 1. Thick, solid glowing ribbon cores (Gaussian bell thickness - NOT thin 1px wire!)
    float core1 = exp(-(d1 * d1) / 0.00028) * 1.25;
    float core2 = exp(-(d2 * d2) / 0.00024) * 1.15;
    float core3 = exp(-(d3 * d3) / 0.00018) * 1.05;

    // 2. Wide atmospheric neon bloom (Apple Glow)
    float bloom1 = exp(-d1 * 22.0) * 0.80;
    float bloom2 = exp(-d2 * 26.0) * 0.70;
    float bloom3 = exp(-d3 * 30.0) * 0.60;

    // 3. Volumetric liquid aurora falloff anchoring to the bottom edge
    float fill1 = (y > h1) ? exp(-(y - h1) * 7.0) * 0.45 : 0.0;
    float fill2 = (y > h2) ? exp(-(y - h2) * 9.0) * 0.38 : 0.0;
    float fill3 = (y > h3) ? exp(-(y - h3) * 11.0) * 0.30 : 0.0;

    // 4. Bezel ambient pool (subtle illumination directly along the bottom edge)
    float bottomPool = pow(clamp(y, 0.0, 1.0), 5.0) * (0.18 + audioOverall * 0.35);

    // Multi-layer rich color synthesis
    vec3 finalRgb = vec3(0.0);
    finalRgb += stream1 * (core1 * 0.85 + bloom1 + fill1);
    finalRgb += stream2 * (core2 * 0.85 + bloom2 + fill2);
    finalRgb += stream3 * (core3 * 0.85 + bloom3 + fill3);

    // Add glowing bottom bezel illumination
    finalRgb += mix(stream1, stream2, 0.5) * bottomPool;

    // Soft silk core highlight (subtle warm sheen without turning into harsh white wire)
    float silkCore = max(max(core1, core2), core3);
    finalRgb += vec3(0.95, 0.98, 1.0) * pow(clamp(silkCore * 0.5, 0.0, 1.0), 3.0) * 0.35;

    // Edge roll-off on screen borders (left and right)
    float edgeFade = smoothstep(0.0, 0.03, x) * smoothstep(1.0, 0.97, x);
    finalRgb *= edgeFade;

    // Fine film grain dither to prevent banding on dark OLEDs/LCDs
    float noise = pixelGrain(uvec2(floor(uv * resolution)));
    finalRgb += (noise - 0.5) * 0.015;

    float alpha = clamp(
        (core1 + core2 + core3) * 0.45 +
        (bloom1 + bloom2 + bloom3) * 0.55 +
        (fill1 + fill2 + fill3) * 0.75 +
        bottomPool * 0.60,
        0.0, 1.0
    ) * edgeFade;

    fragColor = vec4(finalRgb, alpha) * qt_Opacity;
}
