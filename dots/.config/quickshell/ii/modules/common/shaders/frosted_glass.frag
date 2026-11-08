// ===== frosted_glass.frag =====
// VisionOS / macOS Big Sur GPU acrylic frosted glass featuring subtle chromatic edge aberration,
// micro-surface acid-etched tactile grain, and top Fresnel specular catchlights.
#version 450

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    vec4  baseColor;          // Base acrylic tint color
    vec4  borderColor;        // Edge border highlight tint
    vec2  size;               // Surface width, height in pixels
    float radius;             // Corner radius in pixels
    float borderWidth;        // Border width in pixels (e.g. 1.2)
    float chromaticSpread;    // Prismatic chromatic aberration intensity (e.g. 1.8)
    float noiseGrain;         // Micro-surface frosted noise intensity (e.g. 0.035)
    float specularStrength;   // Top Fresnel specular catchlight intensity (e.g. 0.28)
    float glassOpacity;       // Surface opacity (0.0 to 1.0)
} ubuf;

// Inigo Quilez signed distance function for a 2D rounded rectangle
float sdRoundedBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Fast high-frequency spatial noise for tactile glass grain
float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

void main() {
    vec2 pixelCoord = qt_TexCoord0 * ubuf.size;
    vec2 halfSize = ubuf.size * 0.5;
    vec2 p = pixelCoord - halfSize;
    float r = min(ubuf.radius, min(halfSize.x, halfSize.y));

    // Compute signed distance
    float dist = sdRoundedBox(p, halfSize, r);

    // Sub-pixel anti-aliased edge coverage
    float coverage = 1.0 - smoothstep(-0.75, 0.75, dist);
    if (coverage <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    // Normal vector pointing outward to the perimeter
    vec2 q = abs(p) - (halfSize - vec2(r));
    vec2 norm = vec2(0.0);
    if (q.x > 0.0 && q.y > 0.0) {
        norm = normalize((p / abs(p)) * max(q, vec2(0.0001)));
    } else if (q.x > q.y) {
        norm = vec2(sign(p.x), 0.0);
    } else {
        norm = vec2(0.0, sign(p.y));
    }

    // Prismatic dispersion zone along the outer bevel
    float bevelWidth = max(2.5, ubuf.borderWidth * 2.8);
    float edgeZone = smoothstep(-bevelWidth, 0.0, dist);

    // Spectral rainbow chromatic aberration (simulating optical wavelength separation)
    float angle = dot(norm, vec2(0.7071, -0.7071)); // incident 45-degree ambient light
    vec3 rainbow = 0.5 + 0.5 * cos(6.28318 * (angle * 0.65 + vec3(0.0, 0.33, 0.67)));
    float prismFactor = edgeZone * (1.0 - smoothstep(0.0, 1.2, abs(dist))) * ubuf.chromaticSpread;

    // Top-edge Fresnel specular catchlight (polished crystalline glass bevel)
    float topRim = max(0.0, -norm.y);
    float bevelCatch = smoothstep(-ubuf.borderWidth * 1.8, -0.2, dist) * (1.0 - smoothstep(-0.2, 0.6, dist));
    float specular = topRim * bevelCatch * ubuf.specularStrength;

    // Subtle bottom contact shadow
    float bottomShadow = max(0.0, norm.y) * edgeZone * 0.12;

    // Tactile micro-surface grain (acid-etched frosted texture)
    float grain = (hash(gl_FragCoord.xy) - 0.5) * ubuf.noiseGrain;

    // Compose surface colors
    vec3 col = ubuf.baseColor.rgb;
    col += vec3(grain);
    col += rainbow * (prismFactor * 0.32);
    col += vec3(specular);
    col -= vec3(bottomShadow);

    // Apply crisp border stroke highlight
    float borderStroke = smoothstep(-ubuf.borderWidth, -ubuf.borderWidth + 0.8, dist);
    vec3 edgeCol = ubuf.borderColor.rgb + (rainbow * (prismFactor * 0.45)) + vec3(specular * 0.65);
    col = mix(col, edgeCol, borderStroke * clamp(ubuf.borderColor.a * 1.5, 0.0, 1.0));

    // Strict Qt Quick premultiplied alpha
    float baseA = (ubuf.baseColor.a > 0.0) ? ubuf.baseColor.a : 0.82;
    float alpha = baseA * ubuf.glassOpacity * coverage * ubuf.qt_Opacity;
    alpha = clamp(alpha, 0.0, 1.0);

    fragColor = vec4(col * alpha, alpha);
}
