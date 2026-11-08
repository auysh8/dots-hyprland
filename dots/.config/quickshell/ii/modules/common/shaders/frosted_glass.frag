// ===== frosted_glass.frag =====
// Advanced Liquid Glass GPU material featuring:
// 1. Organic subsurface fluid caustics (slow moving refractive light filaments)
// 2. Optical liquid meniscus (3D curved lens bevel with refractive valley)
// 3. Polarized chromatic edge dispersion (prismatic rainbow refraction)
// 4. Polished crystalline Fresnel specular catchlights
// 5. Tactile micro-surface acid-etched frosted silica grain
#version 450

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    float time;               // Animation time for fluid caustics
    float causticIntensity;   // Subsurface fluid caustic strength (0.0 to 0.3)
    float meniscusDepth;      // Optical liquid thickness in pixels (e.g. 4.0)
    vec4  baseColor;          // Base acrylic tint color
    vec4  borderColor;        // Edge border highlight tint
    vec2  size;               // Surface width, height in pixels
    float radius;             // Corner radius in pixels
    float borderWidth;        // Border width in pixels (e.g. 1.2)
    float chromaticSpread;    // Prismatic chromatic aberration intensity (e.g. 1.4)
    float noiseGrain;         // Micro-surface frosted noise intensity (e.g. 0.03)
    float specularStrength;   // Top Fresnel specular catchlight intensity (e.g. 0.35)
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

// Subsurface fluid caustic wave interference (molten glass / aquatic refractive ribbons)
float liquidCaustics(vec2 uv, float t) {
    vec2 p = uv * 5.0;
    float c1 = sin(p.x * 1.4 + t * 0.7 + sin(p.y * 1.1 + t * 0.4));
    float c2 = cos(p.y * 1.6 - t * 0.5 + cos(p.x * 1.3 - t * 0.6));
    float c3 = sin((p.x + p.y) * 1.1 + t * 0.8);
    float caustic = (c1 + c2 + c3) * 0.3333;
    // Sharpen into delicate liquid filaments
    return pow(max(0.0, caustic * 0.5 + 0.5), 3.2);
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

    // 1. Optical Meniscus (3D curved lens bevel with light absorption valley)
    float meniscusWidth = max(3.0, ubuf.meniscusDepth);
    float meniscusZone = smoothstep(-meniscusWidth, 0.0, dist);
    // Dark absorption trench just inside the bevel creating genuine physical glass thickness
    float absorptionTrench = smoothstep(-meniscusWidth, -ubuf.borderWidth * 1.6, dist)
                           * (1.0 - smoothstep(-ubuf.borderWidth * 1.6, 0.0, dist));

    // 2. Subsurface Liquid Caustics (gentle moving refractive light across interior)
    float causticWave = 0.0;
    if (ubuf.causticIntensity > 0.001) {
        causticWave = liquidCaustics(qt_TexCoord0, ubuf.time) * ubuf.causticIntensity * (1.0 - meniscusZone * 0.5);
    }

    // 3. Spectral Rainbow Chromatic Aberration (iridescent liquid crystal dispersion)
    float angle = dot(norm, vec2(0.7071, -0.7071)); // 45° ambient key light
    // Slow chromatic drift simulates dynamic light refraction through shifting viewing angles
    vec3 rainbow = 0.5 + 0.5 * cos(6.28318 * (angle * 0.55 + ubuf.time * 0.08 + vec3(0.0, 0.33, 0.67)));
    float prismFactor = meniscusZone * (1.0 - smoothstep(0.0, 1.2, abs(dist))) * ubuf.chromaticSpread;

    // 4. Top Fresnel Specular Catchlight (polished liquid rim reflection)
    float topRim = max(0.0, -norm.y * 0.85 - norm.x * 0.25);
    float bevelCatch = smoothstep(-ubuf.borderWidth * 1.8, -0.2, dist) * (1.0 - smoothstep(-0.2, 0.6, dist));
    float specular = topRim * bevelCatch * ubuf.specularStrength;

    // 5. Tactile Micro-Surface Silica Grain
    float grain = (hash(gl_FragCoord.xy) - 0.5) * ubuf.noiseGrain;

    // Compose Liquid Glass color
    vec3 col = ubuf.baseColor.rgb;
    // Add internal caustics & tactile grain
    col += vec3(causticWave);
    col += vec3(grain);

    // Apply 3D optical absorption trench
    col *= (1.0 - absorptionTrench * 0.16);

    // Apply chromatic dispersion along meniscus
    col += rainbow * (prismFactor * 0.35);

    // Apply bright specular catchlight
    col += vec3(specular);

    // 6. Crisp Outer Border Highlight
    float borderStroke = smoothstep(-ubuf.borderWidth, -ubuf.borderWidth + 0.8, dist);
    vec3 edgeCol = ubuf.borderColor.rgb + (rainbow * (prismFactor * 0.40)) + vec3(specular * 0.70);
    col = mix(col, edgeCol, borderStroke * clamp(ubuf.borderColor.a * 1.5, 0.0, 1.0));

    // Strict Qt Quick premultiplied alpha
    float baseA = (ubuf.baseColor.a > 0.0) ? ubuf.baseColor.a : 0.85;
    // Subtle transmission boost from internal caustics
    float alpha = baseA * ubuf.glassOpacity * coverage * ubuf.qt_Opacity;
    alpha = clamp(alpha + causticWave * 0.2, 0.0, 1.0);

    fragColor = vec4(col * alpha, alpha);
}
