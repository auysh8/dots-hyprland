// ===== wp_stripes.frag =====
// Venetian blinds / alternating stripes transition with manga edge shadows and dynamic contrast.
#version 450

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(binding = 1) uniform sampler2D source1;  // Current wallpaper
layout(binding = 2) uniform sampler2D source2;  // Next wallpaper

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;      // Transition progress (0.0 to 1.0)
    float stripeCount;   // Number of stripes (e.g. 16.0)
    float angle;         // Angle of stripes in degrees (e.g. 35.0)
    float smoothness;    // Edge smoothness (0.0 to 1.0)
    vec2  aspectRatio;   // Screen aspect ratio

    float fillMode;      // 0=stretch, 1=fit, 2=crop, 3=tile, 4=tileV, 5=tileH, 6=pad
    float imageWidth1;
    float imageHeight1;
    float imageWidth2;
    float imageHeight2;
    float screenWidth;
    float screenHeight;
    vec4 fillColor;
} ubuf;

vec2 calculateUV(vec2 uv, float imgWidth, float imgHeight) {
    vec2 transformedUV = uv;

    if (ubuf.fillMode < 0.5) {
        transformedUV = uv;
    }
    else if (ubuf.fillMode < 1.5) {
        float scale = min(ubuf.screenWidth / imgWidth, ubuf.screenHeight / imgHeight);
        vec2 scaledImageSize = vec2(imgWidth, imgHeight) * scale;
        vec2 offset = (vec2(ubuf.screenWidth, ubuf.screenHeight) - scaledImageSize) * 0.5;
        vec2 screenPixel = uv * vec2(ubuf.screenWidth, ubuf.screenHeight);
        vec2 imagePixel = (screenPixel - offset) / scale;
        transformedUV = imagePixel / vec2(imgWidth, imgHeight);
    }
    else if (ubuf.fillMode < 2.5) {
        float scale = max(ubuf.screenWidth / imgWidth, ubuf.screenHeight / imgHeight);
        vec2 scaledImageSize = vec2(imgWidth, imgHeight) * scale;
        vec2 offset = (scaledImageSize - vec2(ubuf.screenWidth, ubuf.screenHeight)) / scaledImageSize;
        transformedUV = uv * (vec2(1.0) - offset) + offset * 0.5;
    }
    else if (ubuf.fillMode < 3.5) {
        transformedUV = fract(uv * vec2(ubuf.screenWidth, ubuf.screenHeight) / vec2(imgWidth, imgHeight));
    }
    else if (ubuf.fillMode < 4.5) {
        vec2 tileUV = uv * vec2(ubuf.screenWidth, ubuf.screenHeight) / vec2(imgWidth, imgHeight);
        transformedUV = vec2(uv.x, fract(tileUV.y));
    }
    else if (ubuf.fillMode < 5.5) {
        vec2 tileUV = uv * vec2(ubuf.screenWidth, ubuf.screenHeight) / vec2(imgWidth, imgHeight);
        transformedUV = vec2(fract(tileUV.x), uv.y);
    }
    else {
        vec2 screenPixel = uv * vec2(ubuf.screenWidth, ubuf.screenHeight);
        vec2 imageOffset = (vec2(ubuf.screenWidth, ubuf.screenHeight) - vec2(imgWidth, imgHeight)) * 0.5;
        vec2 imagePixel = screenPixel - imageOffset;
        transformedUV = imagePixel / vec2(imgWidth, imgHeight);
    }

    return transformedUV;
}

vec4 sampleWithFillMode(sampler2D tex, vec2 uv, float imgWidth, float imgHeight) {
    vec2 transformedUV = calculateUV(uv, imgWidth, imgHeight);

    if (ubuf.fillMode >= 2.5 && ubuf.fillMode <= 5.5) {
        return texture(tex, transformedUV);
    }

    if (transformedUV.x < 0.0 || transformedUV.x > 1.0 ||
        transformedUV.y < 0.0 || transformedUV.y > 1.0) {
        return ubuf.fillColor;
    }

    return texture(tex, transformedUV);
}

void main() {
    vec2 uv = qt_TexCoord0;

    vec4 color1 = sampleWithFillMode(source1, uv, ubuf.imageWidth1, ubuf.imageHeight1);
    vec4 color2 = sampleWithFillMode(source2, uv, ubuf.imageWidth2, ubuf.imageHeight2);

    float mappedSmoothness = mix(0.001, 0.25, ubuf.smoothness * ubuf.smoothness);
    float stripes = (ubuf.stripeCount > 0.0) ? ubuf.stripeCount : 16.0;
    float angleRad = radians((ubuf.angle != 0.0) ? ubuf.angle : 35.0);
    float edgeSmooth = mappedSmoothness;

    float cosA = cos(angleRad);
    float sinA = sin(angleRad);

    // Project UV onto stripe direction (aspect ratio aware)
    vec2 aspectUv = vec2(uv.x * ubuf.aspectRatio.x, uv.y);
    float stripeCoord = aspectUv.x * cosA + aspectUv.y * sinA;
    float perpCoord   = -aspectUv.x * sinA + aspectUv.y * cosA;

    // Range of perpendicular coordinate
    float minPerp = min(min(0.0 * -sinA + 0.0 * cosA, ubuf.aspectRatio.x * -sinA + 0.0 * cosA),
                        min(0.0 * -sinA + 1.0 * cosA, ubuf.aspectRatio.x * -sinA + 1.0 * cosA));
    float maxPerp = max(max(0.0 * -sinA + 0.0 * cosA, ubuf.aspectRatio.x * -sinA + 0.0 * cosA),
                        max(0.0 * -sinA + 1.0 * cosA, ubuf.aspectRatio.x * -sinA + 1.0 * cosA));

    // Determine current stripe index
    float stripePos = stripeCoord * (stripes / max(1.0, ubuf.aspectRatio.x));
    int stripeIndex = int(floor(stripePos));
    bool isOddStripe = mod(float(stripeIndex), 2.0) != 0.0;

    // Staggered propagation wave across the blinds
    float normalizedStripePos = clamp(fract(stripePos / stripes), 0.0, 1.0);
    float maxDelay = 0.12;
    float stripeDelay = normalizedStripePos * maxDelay;

    float stripeProgress;
    if (ubuf.progress <= stripeDelay) {
        stripeProgress = 0.0;
    } else if (ubuf.progress >= (stripeDelay + (1.0 - maxDelay))) {
        stripeProgress = 1.0;
    } else {
        float activeStart = stripeDelay;
        float activeEnd = stripeDelay + (1.0 - maxDelay);
        stripeProgress = (ubuf.progress - activeStart) / (activeEnd - activeStart);
    }
    stripeProgress = stripeProgress * stripeProgress * (3.0 - 2.0 * stripeProgress); // smootherstep

    float yPos = perpCoord;
    float perpRange = maxPerp - minPerp;
    float margin = edgeSmooth * 2.0;
    float edgePosition;
    if (isOddStripe) {
        edgePosition = maxPerp + margin - stripeProgress * (perpRange + margin * 2.0);
    } else {
        edgePosition = minPerp - margin + stripeProgress * (perpRange + margin * 2.0);
    }

    float mask;
    if (isOddStripe) {
        mask = smoothstep(edgePosition - edgeSmooth, edgePosition + edgeSmooth, yPos);
    } else {
        mask = 1.0 - smoothstep(edgePosition - edgeSmooth, edgePosition + edgeSmooth, yPos);
    }

    vec4 outColor = mix(color1, color2, mask);

    if (ubuf.progress <= 0.0) {
        outColor = color1;
    } else if (ubuf.progress >= 1.0) {
        outColor = color2;
    } else {
        // Dynamic edge shadow during transition
        float edgeDist = abs(yPos - edgePosition);
        float shadowStrength = 1.0 - smoothstep(0.0, edgeSmooth * 2.5, edgeDist);
        shadowStrength *= 0.22 * (1.0 - abs(stripeProgress - 0.5) * 2.0);
        outColor.rgb *= (1.0 - shadowStrength);

        // Subtle motion vignette
        float vignette = 1.0 - ubuf.progress * 0.08 * (1.0 - abs(stripeProgress - 0.5) * 2.0);
        outColor.rgb *= vignette;
    }

    fragColor = outColor * ubuf.qt_Opacity;
}
