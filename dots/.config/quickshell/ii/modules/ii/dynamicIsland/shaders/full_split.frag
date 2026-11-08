/* This Source Code Form is subject to the terms of the Mozilla Public
 * License, v. 2.0. If a copy of the MPL was not distributed with this
 * file, You can obtain one at http://mozilla.org/MPL/2.0/.
 *
 * Keystone Multi-Satellite Liquid Capillary Split Shader
 * Synthesizes fluid surface-tension droplet neck thinning, directional fusion
 * (zero backside swelling), and simultaneous dual-satellite detachment fields.
 */
#version 450

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 resolution;
    vec4 fillColor;

    // Main Center Pill
    vec2 mainCenter;
    vec2 mainSize;
    float mainRadius;

    // Right Satellite (+X)
    vec2 rightSatelliteCenter;
    vec2 rightSatelliteSize;
    float rightSatelliteRadius;
    float rightBlendRadius;

    // Left Satellite (-X)
    vec2 leftSatelliteCenter;
    vec2 leftSatelliteSize;
    float leftSatelliteRadius;
    float leftBlendRadius;

    float edgeSoftness;
} ubuf;

float roundedBoxDistance(vec2 point, vec2 halfSize, float radius)
{
    vec2 edgeDistance = abs(point) - halfSize + vec2(radius);
    return min(max(edgeDistance.x, edgeDistance.y), 0.0)
        + length(max(edgeDistance, vec2(0.0)))
        - radius;
}

float smoothMinimum(float first, float second, float radius)
{
    if (radius <= 0.001)
        return min(first, second);

    float influence = max(radius - abs(first - second), 0.0) / radius;
    return min(first, second) - influence * influence * radius * 0.25;
}

void main()
{
    vec2 pixel = qt_TexCoord0 * ubuf.resolution;

    float mainDistance = roundedBoxDistance(
        pixel - ubuf.mainCenter,
        ubuf.mainSize * 0.5,
        ubuf.mainRadius
    );

    float surfaceDistance = mainDistance;

    // 1. Right Satellite (+X Detachment)
    if (ubuf.rightBlendRadius > 0.001 && ubuf.rightSatelliteSize.x > 0.0) {
        float rightSatDist = roundedBoxDistance(
            pixel - ubuf.rightSatelliteCenter,
            ubuf.rightSatelliteSize * 0.5,
            ubuf.rightSatelliteRadius
        );

        // Right circular seed cap provides fluid surface tension
        vec2 rightSeedCenter = vec2(ubuf.mainCenter.x + ubuf.mainSize.x * 0.5 - ubuf.mainRadius, ubuf.mainCenter.y);
        float seedDistance = length(pixel - rightSeedCenter) - ubuf.mainRadius;

        float rightEdgeX = ubuf.mainCenter.x + ubuf.mainSize.x * 0.5;
        float gap = ubuf.rightSatelliteCenter.x - ubuf.rightSatelliteSize.x * 0.5 - rightEdgeX;
        float contact = 1.0 - clamp(gap / 16.0, 0.0, 1.0);
        float inward = pixel.x - rightSeedCenter.x;

        float lobeDistance = smoothMinimum(seedDistance, rightSatDist, ubuf.rightBlendRadius);
        // Confine fusion strictly to the detachment side (zero left-side swelling)
        lobeDistance = max(lobeDistance, -inward);

        float joinRadius = ubuf.rightBlendRadius * (0.35 + 0.65 * contact) * clamp(inward / max(0.001, ubuf.mainRadius), 0.0, 1.0);

        float combinedRight = smoothMinimum(mainDistance, lobeDistance, joinRadius);
        combinedRight = min(combinedRight, rightSatDist);
        surfaceDistance = min(surfaceDistance, combinedRight);
    }

    // 2. Left Satellite (-X Detachment)
    if (ubuf.leftBlendRadius > 0.001 && ubuf.leftSatelliteSize.x > 0.0) {
        float leftSatDist = roundedBoxDistance(
            pixel - ubuf.leftSatelliteCenter,
            ubuf.leftSatelliteSize * 0.5,
            ubuf.leftSatelliteRadius
        );

        // Left circular seed cap provides fluid surface tension
        vec2 leftSeedCenter = vec2(ubuf.mainCenter.x - ubuf.mainSize.x * 0.5 + ubuf.mainRadius, ubuf.mainCenter.y);
        float seedDistance = length(pixel - leftSeedCenter) - ubuf.mainRadius;

        float leftEdgeX = ubuf.mainCenter.x - ubuf.mainSize.x * 0.5;
        float gap = leftEdgeX - (ubuf.leftSatelliteCenter.x + ubuf.leftSatelliteSize.x * 0.5);
        float contact = 1.0 - clamp(gap / 16.0, 0.0, 1.0);
        float inward = -(pixel.x - leftSeedCenter.x);

        float lobeDistance = smoothMinimum(seedDistance, leftSatDist, ubuf.leftBlendRadius);
        // Confine fusion strictly to the left detachment side (zero right-side swelling)
        lobeDistance = max(lobeDistance, -inward);

        float joinRadius = ubuf.leftBlendRadius * (0.35 + 0.65 * contact) * clamp(inward / max(0.001, ubuf.mainRadius), 0.0, 1.0);

        float combinedLeft = smoothMinimum(mainDistance, lobeDistance, joinRadius);
        combinedLeft = min(combinedLeft, leftSatDist);
        surfaceDistance = min(surfaceDistance, combinedLeft);
    }

    float softness = max(0.5, ubuf.edgeSoftness);
    float alpha = 1.0 - smoothstep(
        -softness,
        softness,
        surfaceDistance
    );

    fragColor = ubuf.fillColor * alpha * ubuf.qt_Opacity;
}
