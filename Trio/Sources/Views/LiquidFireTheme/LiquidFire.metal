#include <metal_stdlib>
using namespace metal;

float lavaHash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float lavaNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);

    return mix(
        mix(lavaHash(i),
            lavaHash(i + float2(1, 0)), u.x),
        mix(lavaHash(i + float2(0, 1)),
            lavaHash(i + float2(1, 1)), u.x),
        u.y
    );
}

float lavaFBM(float2 p) {
    float value = 0.0;
    float amplitude = 0.5;

    float2x2 rotation = float2x2(
        float2(0.8, 0.6),
        float2(-0.6, 0.8)
    );

    for (int i = 0; i < 5; i++) {
        value += amplitude * lavaNoise(p);
        p = rotation * p * 2.03 + 17.1;
        amplitude *= 0.5;
    }

    return value;
}

[[ stitchable ]]
half4 moltenLava(
    float2 position,
    half4 color,
    float2 size,
    float time,
    float intensity,
    float reflections,
    float2 origin,
    float edgeHeat
) {
    float2 uv = (position + origin) / 850.0;

    float2 p = uv * 4.4;
    float t = time * 0.24;

    float2 q = float2(
        lavaFBM(p + float2(t, 0.0)),
        lavaFBM(p + float2(5.2, 1.3 - t))
    );

    float2 r = float2(
        lavaFBM(p + 4.2 * q + float2(1.7, 9.2 + t)),
        lavaFBM(p + 4.2 * q + float2(8.3 - t, 2.8))
    );

    float2 flow = p + 4.6 * r;

    float field = lavaFBM(flow);
    float detail = lavaFBM(flow * 2.2);
    float grain = lavaNoise(flow * 22.0);

    float cracks = abs(field - 0.48);

    float molten = 1.0 - smoothstep(
        0.018, 0.092, cracks
    );

    float core = 1.0 - smoothstep(
        0.004, 0.028, cracks
    );

    float heat = clamp(
        molten * (0.52 + detail * 0.48)
        + core * 0.18, 0.0, 1.0
    );

    float3 rock = float3(0.012, 0.009, 0.008);
    rock += grain * float3(0.025, 0.018, 0.014);
    rock += detail * float3(0.045, 0.021, 0.012);

    float3 cooling = float3(0.32, 0.008, 0.0);
    float3 redLava = float3(0.88, 0.035, 0.0);
    float3 orangeLava = float3(1.0, 0.32, 0.005);
    float3 goldLava = float3(1.0, 0.62, 0.08);

    float3 lava = mix(
        cooling, redLava,
        smoothstep(0.0, 0.35, heat)
    );

    lava = mix(
        lava, orangeLava,
        smoothstep(0.35, 0.72, heat)
    );

    lava = mix(
        lava, goldLava,
        smoothstep(0.72, 1.0, heat)
    );

    float depth = smoothstep(0.20, 0.78, detail);
    rock *= 0.55 + depth * 0.65;
    lava *= 0.72 + depth * 0.28;
    float highlight = pow(core, 3.0) * depth;
    lava += float3(0.14, 0.065, 0.008) * highlight * reflections;
    float3 result = mix(rock, lava, molten);
    float3 hotEdge = mix(float3(0.38, 0.012, 0.0), float3(1.0, 0.25, 0.008), detail);
    result = mix(result, max(result, hotEdge), clamp(edgeHeat * (0.45 + detail * 0.55), 0.0, 1.0));

    float halo = exp(-cracks * 32.0);
    result += float3(0.22, 0.035, 0.0)
        * halo * reflections;

    result *= 0.85 + grain * 0.15;
    result *= clamp(intensity, 0.0, 1.0) * (1.0 + edgeHeat * 0.20);

    return half4(
        half3(clamp(result, 0.0, 1.0)) * color.a,
        color.a
    );
}


// Obsidian Nova: controlled ribbons in a dark stone field. The global V15
// noise helpers are reused; the colorEffect respects the source alpha.
[[ stitchable ]]
half4 obsidianNovaAmbient(
    float2 position, half4 color, float2 size, float time,
    float intensity, float reflections
) {
    float2 uv = position / max(size, float2(1.0));
    float t = time * 0.065;
    float2 stoneUV = float2(uv.x * 7.0, uv.y * 19.0);
    float grain = lavaNoise(stoneUV * 24.0);
    float stone = lavaFBM(stoneUV + float2(uv.y * 2.8, uv.x * 1.4));
    float folded = lavaNoise(stoneUV * float2(2.7, 0.48) + stone * 4.0);
    float3 rock = float3(0.007, 0.008, 0.009)
        + float3(0.032, 0.030, 0.028) * pow(stone, 1.8)
        + float3(0.018, 0.015, 0.012) * folded * grain;

    float flow = lavaFBM(float2(uv.x * 5.0, uv.y * 8.0) + float2(t, 0.0));
    float topRibbon = 0.035 + 0.24 * uv.x
        + 0.031 * sin(uv.x * 10.0 + 0.6)
        + 0.021 * (flow - 0.5);
    float bottomRibbon = 1.032 - 0.21 * uv.x
        + 0.017 * sin(uv.x * 10.0 - 0.5)
        + 0.015 * (flow - 0.5);
    float topGate = 1.0 - smoothstep(0.62, 1.05, uv.x);
    float bottomGate = smoothstep(0.40, 0.88, uv.x);
    float dTop = abs(uv.y - topRibbon);
    float dBottom = abs(uv.y - bottomRibbon);
    float nearRibbon = max(exp(-dTop * 85.0) * topGate,
                           exp(-dBottom * 105.0) * bottomGate);
    float molten = max(exp(-dTop * 230.0) * topGate,
                       exp(-dBottom * 245.0) * bottomGate);
    float fiber = 0.52 + 0.48 * lavaNoise(float2(uv.x * 39.0 - t, uv.y * 170.0 + flow * 9.0));
    float hotCore = pow(molten, 2.4) * fiber;
    float3 lava = float3(0.65, 0.048, 0.003) * nearRibbon
        + float3(1.0, 0.26, 0.004) * molten
        + float3(1.0, 0.75, 0.20) * hotCore;
    float3 glow = float3(0.20, 0.035, 0.003) * nearRibbon * reflections;
    float3 result = rock + (lava + glow) * clamp(intensity, 0.0, 1.0);
    return half4(half3(clamp(result, 0.0, 1.0)) * color.a, color.a);
}

// Emissive glints are intentionally localized along a cooler metallic rim.
[[ stitchable ]]
half4 obsidianNovaRim(
    float2 position, half4 color, float2 size, float time,
    float intensity, float reflections, float heatScale
) {
    float2 uv = clamp(position / max(size, float2(1.0)), 0.0, 1.0);
    float t = time * 0.12;
    float top = 1.0 - smoothstep(0.22, 0.65, uv.y);
    float bottom = smoothstep(0.38, 0.92, uv.y);
    float glintTop = exp(-pow((uv.x - 0.62 - 0.035 * sin(t)) * 5.8, 2.0)) * top;
    float glintBottom = exp(-pow((uv.x - 0.12 - 0.035 * cos(t)) * 7.1, 2.0)) * bottom;
    float glintRight = exp(-pow((uv.x - 0.89) * 7.0, 2.0)) * smoothstep(0.58, 0.96, uv.y);
    float heat = clamp(max(glintTop, max(glintBottom, glintRight)), 0.0, 1.0);
    float filament = 0.74 + 0.26 * lavaNoise(float2(uv.x * 35.0 - t, uv.y * 17.0));
    heat *= filament * clamp(intensity, 0.0, 1.0) * heatScale;
    float specular = (0.18 + 0.46 * top * (1.0 - uv.x) + 0.23 * bottom * uv.x) * reflections;
    float3 cold = float3(0.15, 0.11, 0.10) + float3(0.72, 0.78, 0.84) * specular;
    float3 hot = float3(0.83, 0.075, 0.005) * heat * 1.5
        + float3(1.0, 0.53, 0.055) * pow(heat, 1.8) * 1.7
        + float3(0.95, 0.80, 0.50) * pow(heat, 3.2);
    return half4(half3(clamp(cold + hot, 0.0, 1.0)) * color.a, color.a);
}
