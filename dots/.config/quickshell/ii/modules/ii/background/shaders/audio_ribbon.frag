/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/.
 *
 * Pure Ambient Audio Underglow Shader
 * Full-bleed atmospheric light pool covering the entire bottom horizon from edge to edge
 * with balanced high-frequency response and system shell Material You colors.
 */
#version 450

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 resolution;
    float time;
    vec4 color1;       // Appearance.colors.colPrimary
    vec4 color2;       // Appearance.colors.colSecondary
    vec4 color3;       // Appearance.colors.colTertiary
    vec4 audioBands0;  // 16 Cava FFT frequency bands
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

// Broad, Gaussian-smoothed spectral envelope across horizontal coordinates (no sharp peaks)
float sampleSmoothSpectrum(float x) {
    float pos = clamp(x * 15.0, 0.0, 15.0);
    float val = 0.0;
    float totalWeight = 0.0;

    // 5-tap Gaussian kernel for ultra-wide, liquid-smooth hills
    for (int offset = -2; offset <= 2; offset++) {
        float samplePos = clamp(pos + float(offset), 0.0, 15.0);
        int i0 = int(floor(samplePos));
        int i1 = min(i0 + 1, 15);
        float f = fract(samplePos);
        float bandVal = mix(getBand(i0), getBand(i1), smoothstep(0.0, 1.0, f));

        float weight = exp(-float(offset * offset) / 1.8);
        val += bandVal * weight;
        totalWeight += weight;
    }
    return val / totalWeight;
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

    // Harmonious spectral envelope: mix local frequency with global music energy
    // so the right side (treble) is always actively illuminated and never dies out
    float localSpec = sampleSmoothSpectrum(x);
    float spec = mix(localSpec, audioOverall, 0.38);
    float amp = clamp(amplitude, 0.4, 2.5);

    // Subtle, organic fluid tides along the bottom horizon
    float drift1 = sin(x * 2.8 - time * 0.7) * 0.5 + 0.5;
    float drift2 = cos(x * 3.6 + time * 0.9) * 0.5 + 0.5;

    // Full-bleed vertical height reach of the underglow (from bottom y = 1.0 upward):
    // Resting baseline: ~0.09 height
    // Dynamic sound swell: reaches up to ~0.38 on heavy beats
    float heightReach = 0.08 + (spec * 0.30 * amp) + (drift1 * 0.025);
    heightReach = max(0.06, heightReach);

    // Distance from the bottom screen edge (0 at bottom, 1 at top)
    float distFromBottom = clamp(1.0 - y, 0.0, 1.0);

    // Pure diffuse exponential falloff (zero wire lines - pure soft light pool)
    float lightIntensity = exp(-distFromBottom / heightReach);

    // Deep ambient pool directly along the bottom bezel (solid across 100% of the screen width)
    float bezelPool = pow(clamp(y, 0.0, 1.0), 5.0) * (0.30 + audioOverall * 0.40);

    // Shell Color Horizon (System Material You Theme Palette)
    // Smooth horizontal gradient transitioning from Primary -> Secondary -> Tertiary
    vec3 c1 = color1.rgb;
    vec3 c2 = color2.rgb;
    vec3 c3 = color3.rgb;

    // Organic harmonic color flow across the entire horizontal span
    float colorT = clamp(x + sin(time * 0.25 + x * 1.8) * 0.10, 0.0, 1.0);
    vec3 ambientColor;
    if (colorT < 0.5) {
        ambientColor = mix(c1, c2, colorT * 2.0);
    } else {
        ambientColor = mix(c2, c3, (colorT - 0.5) * 2.0);
    }

    // Blend into final diffuse light
    vec3 finalRgb = ambientColor * (lightIntensity * 0.65 + bezelPool * 0.40);

    // 24-bit PRNG micro-grain to ensure silk-smooth gradient without banding
    float noise = pixelGrain(uvec2(floor(uv * resolution)));
    finalRgb += (noise - 0.5) * 0.012;

    // Alpha: full-bleed continuous coverage across 100% of the bottom edge (no edge fade cutoffs)
    float alpha = clamp(lightIntensity * 0.70 + bezelPool * 0.45, 0.0, 0.60);

    fragColor = vec4(finalRgb, alpha) * qt_Opacity;
}
