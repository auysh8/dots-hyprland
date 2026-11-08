/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/.
 *
 * Adapted from Zen Browser, commit 412731f37e567223097101d9fae9f9d364708b6b.
 * Extended with continuous liquid swirl and Cava audio-reactive beat dynamics.
 */
#version 450
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 resolution;
    vec4 firstColor;
    vec4 secondColor;
    vec4 thirdColor;
    vec4 baseColor;
    float colorCount;
    float paletteOpacity;
    float grain;
    float time;
    float audioEnergy;
};

// CSS screen blend followed by source-over, in premultiplied form.
vec4 screenLayer(vec4 back, vec3 color, float alpha) {
    vec3 b = back.a > 0.0 ? back.rgb / back.a : vec3(0.0);
    vec3 blended = 1.0 - (1.0-b)*(1.0-color);
    vec3 c = (1.0-back.a)*color + back.a*blended;
    return vec4(alpha*c + (1.0-alpha)*back.rgb, alpha+(1.0-alpha)*back.a);
}

float linearPosition(vec2 uv, float degrees) {
    float angle = radians(degrees);
    vec2 direction = vec2(sin(angle), -cos(angle));
    float length = abs(resolution.x*direction.x)+abs(resolution.y*direction.y);
    return 0.5+dot((uv-0.5)*resolution,direction)/max(length,1.0);
}

float radialPosition(vec2 uv, vec2 center) {
    vec2 farthest = max(center,1.0-center)*resolution;
    return length((uv-center)*resolution)/max(length(farthest),1.0);
}

// Deterministic 24-bit PRNG monochrome film grain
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

    // Smooth fluid motion coordinates (slow Lissajous undulation)
    vec2 center0 = vec2(0.12 + 0.12 * sin(time * 0.25), 0.15 + 0.10 * cos(time * 0.20));
    vec2 center1 = vec2(0.88 - 0.14 * cos(time * 0.30), 0.25 + 0.12 * sin(time * 0.22));
    float linearAngle = -10.0 + sin(time * 0.15) * 20.0;

    // Music beat reactivity: responsive opacity surge and dynamic radial blooming
    float reactiveOpacity = clamp(paletteOpacity + audioEnergy * 0.18, 0.0, 1.0);
    float expand0 = 0.60 + audioEnergy * 0.40;
    float expand1 = 0.75 + audioEnergy * 0.35;

    vec3 c0 = floor(mix(baseColor.rgb, firstColor.rgb, reactiveOpacity)*255.0+0.5)/255.0;
    vec3 c1 = floor(mix(baseColor.rgb, secondColor.rgb, reactiveOpacity)*255.0+0.5)/255.0;
    vec3 c2 = floor(mix(baseColor.rgb, thirdColor.rgb, reactiveOpacity)*255.0+0.5)/255.0;

    vec4 result = vec4(c0, 1.0);
    if (colorCount > 1.5 && colorCount < 2.5) {
        float t = clamp(linearPosition(uv, -45.0 + sin(time * 0.2) * 15.0), 0.0, 1.0);
        result = screenLayer(vec4(0.0), c1, 1.0 - t);
        result = screenLayer(result, c0, t);
    } else if (colorCount > 2.5) {
        float r0 = clamp((radialPosition(uv, center0) - 0.1) / expand0, 0.0, 1.0);
        float r1 = clamp(radialPosition(uv, center1) / expand1, 0.0, 1.0);
        float l0 = clamp((linearPosition(uv, linearAngle) - 0.1) / 0.7, 0.0, 1.0);

        result = screenLayer(vec4(0.0), c0, 1.0 - r0);
        result = screenLayer(result, c1, 1.0 - r1);
        result = screenLayer(result, c2, 1.0 - l0);
    }

    vec3 color = result.rgb + baseColor.rgb * (1.0 - result.a);

    // Independent deterministic monochrome grain
    float noise = pixelGrain(uvec2(floor(uv * resolution)));
    color = mix(color, vec3(noise), grain * 0.16);
    fragColor = vec4(color, 1.0) * qt_Opacity;
}
