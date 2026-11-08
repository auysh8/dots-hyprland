/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/.
 *
 * GPU-Accelerated Audio-Reactive Fluid Sound Ribbon Shader
 * Renders multi-layer continuous harmonic sound ribbons with glowing laser crests,
 * volumetric aurora gradient fills, and 24-bit PRNG micro-grain dithering.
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
    float base = baseLineY > 0.0 ? baseLineY : 0.85;

    // Harmonic wave profiles (undulating fluid silk motion)
    // Wave 1: Bass & Sub-Bass rolling foundation
    float w1 = sin(x * 4.5 - time * 1.6) * 0.5 + cos(x * 2.8 + time * 1.1) * 0.5;
    float h1 = base - (0.035 + spec * 0.44 * amp) * max(0.08, 0.5 + 0.5 * w1);

    // Wave 2: Resonant Mid-Range melodic wave
    float w2 = sin(x * 8.2 + time * 2.1 + 1.2) * 0.6 + sin(x * 3.7 - time * 0.8) * 0.4;
    float h2 = base - (0.028 + spec * 0.38 * amp) * max(0.08, 0.5 + 0.5 * w2);

    // Wave 3: High-frequency shimmering ripple
    float w3 = sin(x * 14.5 - time * 2.9 + 2.5) * 0.7 + cos(x * 21.0 + time * 3.6) * 0.3;
    float h3 = base - (0.020 + spec * 0.30 * amp) * max(0.06, 0.5 + 0.5 * w3);

    float d1 = abs(y - h1);
    float d2 = abs(y - h2);
    float d3 = abs(y - h3);

    vec3 c1 = color1.rgb;
    vec3 c2 = color2.rgb;
    vec3 c3 = color3.rgb;

    // 1. Neon laser cores
    float crest1 = 0.0020 / (d1 + 0.0015);
    float crest2 = 0.0018 / (d2 + 0.0015);
    float crest3 = 0.0015 / (d3 + 0.0012);

    // 2. Atmospheric glow envelopes
    float glow1 = exp(-d1 * 40.0) * 0.65;
    float glow2 = exp(-d2 * 45.0) * 0.60;
    float glow3 = exp(-d3 * 55.0) * 0.55;

    // 3. Volumetric aurora falloff under wave crests
    float fill1 = (y > h1 && y < base + 0.06) ? exp(-(y - h1) * 9.0) * 0.28 : 0.0;
    float fill2 = (y > h2 && y < base + 0.06) ? exp(-(y - h2) * 11.0) * 0.24 : 0.0;
    float fill3 = (y > h3 && y < base + 0.06) ? exp(-(y - h3) * 14.0) * 0.20 : 0.0;

    // Multi-layer additive blend
    vec3 finalRgb = vec3(0.0);
    finalRgb += c1 * (glow1 + fill1) + mix(c1, vec3(1.0), 0.5) * crest1 * 0.35;
    finalRgb += c2 * (glow2 + fill2) + mix(c2, vec3(1.0), 0.5) * crest2 * 0.35;
    finalRgb += c3 * (glow3 + fill3) + mix(c3, vec3(1.0), 0.7) * crest3 * 0.40;

    // Edge roll-off on screen sides
    float edgeFade = smoothstep(0.0, 0.04, x) * smoothstep(1.0, 0.96, x);
    finalRgb *= edgeFade;

    // Fine film grain dither
    float noise = pixelGrain(uvec2(floor(uv * resolution)));
    finalRgb += (noise - 0.5) * 0.02;

    float alpha = clamp(max(max(crest1, crest2), crest3) * 0.5 + glow1 + glow2 + glow3 + fill1 + fill2 + fill3, 0.0, 1.0) * edgeFade;

    fragColor = vec4(finalRgb, alpha) * qt_Opacity;
}
