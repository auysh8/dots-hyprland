/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/.
 *
 * Soft Dynamic Audio Graph & Volumetric Underglow Shader
 * Synthesizes soaring, velvety soft frequency graph hills using rich system shell colors,
 * true premultiplied alpha blending (zero white glare/blowout), and full-bleed bottom bezel anchoring.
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

// Smooth cubic interpolation across frequency bands
float sampleSpectrum(float x, float freqShift) {
    float pos = clamp(x * 15.0 + freqShift, 0.0, 15.0);
    int i0 = int(floor(pos));
    int i1 = min(i0 + 1, 15);
    float f = fract(pos);
    float fSmooth = f * f * (3.0 - 2.0 * f);
    return mix(getBand(i0), getBand(i1), fSmooth);
}

// Computes a soft, velvety volumetric hill rising from the bottom bezel
// Zero lines, zero wires - pure atmospheric gradient volume
float computeSoftHill(float y, float h) {
    float distFromBottom = clamp(1.0 - y, 0.0, 1.0);
    float u = distFromBottom / max(0.01, h);

    if (u <= 1.0) {
        // Inside the graph body: smooth gradient from bezel (1.0) up to crest (0.60)
        return 1.0 - u * 0.40;
    } else {
        // Above the crest: velvety exponential atmospheric fade (completely soft rolloff)
        float above = u - 1.0;
        float fade = clamp(1.0 - above / 0.40, 0.0, 1.0);
        return exp(-above / 0.16) * 0.60 * fade;
    }
}

// 24-bit PRNG noise to eliminate color banding in smooth dark gradients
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

    float amp = clamp(amplitude, 0.4, 3.5);

    // Multi-band frequency samples
    float specBass   = sampleSpectrum(x, 0.0);
    float specMid    = sampleSpectrum(x, 1.2);
    float specTreble = sampleSpectrum(x, -0.8);

    // 1. Soft Wave Hill 1: Rolling Bass Mountain Graph (Primary Shell Color)
    // Deep rolling harmonic wave that surges high on kicks & sub-bass
    float waveShape1 = sin(x * 3.4 - time * 1.1) * 0.50 + cos(x * 2.0 + time * 0.7) * 0.50;
    float bassEnergy = pow(specBass, 0.85) * 0.55 * amp;
    float h1 = clamp(0.10 + bassEnergy * (0.65 + 0.35 * waveShape1) + audioOverall * 0.08, 0.04, 0.82);
    float hill1 = computeSoftHill(y, h1);

    // 2. Soft Wave Hill 2: Mid-Range Melodic Graph (Secondary Shell Color)
    // Counter-flowing harmonic wave responding to vocals, guitars, synth leads
    float waveShape2 = sin(x * 6.2 + time * 1.5 + 1.2) * 0.55 + cos(x * 3.8 - time * 0.9) * 0.45;
    float midEnergy = pow(specMid, 0.85) * 0.48 * amp;
    float h2 = clamp(0.08 + midEnergy * (0.60 + 0.40 * waveShape2) + audioOverall * 0.06, 0.03, 0.75);
    float hill2 = computeSoftHill(y, h2);

    // 3. Soft Wave Hill 3: Treble / Shimmer Graph (Tertiary Shell Color)
    // Higher-frequency undulations dancing with percussion, hi-hats, reverb
    float waveShape3 = sin(x * 10.0 - time * 2.0 + 2.4) * 0.60 + cos(x * 13.5 + time * 2.3) * 0.40;
    float trebleEnergy = pow(specTreble, 0.82) * 0.42 * amp;
    float h3 = clamp(0.06 + trebleEnergy * (0.55 + 0.45 * waveShape3) + audioOverall * 0.05, 0.02, 0.68);
    float hill3 = computeSoftHill(y, h3);

    // Base bezel shelf: smooth ambient anchor across 100% of the screen width
    float bezelPool = pow(clamp(y, 0.0, 1.0), 3.5) * (0.20 + audioOverall * 0.25);

    // Material 3 dark-mode primary/secondary colors have high lightness (~82%) tuned for text on dark surfaces.
    // We calibrate their saturation to display rich, vibrant, deep shell colors instead of pale off-white:
    vec3 c1 = pow(color1.rgb, vec3(2.0));
    vec3 c2 = pow(color2.rgb, vec3(2.2));
    vec3 c3 = pow(color3.rgb, vec3(2.0));

    // Relative weights for color interpolation across the wave layers
    float w1 = hill1 * 0.45;
    float w2 = hill2 * 0.38;
    float w3 = hill3 * 0.32;
    float totalWeight = w1 + w2 + w3 + 0.001;

    // Harmonic convex blend across theme colors
    vec3 hillThemeColor = (c1 * w1 + c2 * w2 + c3 * w3) / totalWeight;

    // Smooth envelope intensity: highest at hill crests and bottom bezel
    float peakEnvelope = max(hill1, max(hill2, hill3));

    // Alpha channel: velvety, soft translucency
    float alpha = clamp(peakEnvelope * 0.42 + bezelPool * 0.30, 0.0, 0.48);

    // CRITICAL: Qt Quick ShaderEffect uses premultiplied alpha (GL_ONE, GL_ONE_MINUS_SRC_ALPHA).
    // Output RGB MUST be premultiplied by alpha so it performs true alpha blending over the wallpaper
    // and never adds photons or washes out to white!
    vec3 finalRgb = hillThemeColor * alpha;

    // 24-bit PRNG micro-grain to prevent 8-bit banding
    float noise = pixelGrain(uvec2(floor(uv * resolution)));
    finalRgb += (noise - 0.5) * 0.006 * alpha;

    fragColor = vec4(finalRgb, alpha) * qt_Opacity;
}
