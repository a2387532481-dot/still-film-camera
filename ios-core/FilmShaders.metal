#include <metal_stdlib>
using namespace metal;

struct VertexOut {
    float4 position [[position]];
    float2 texCoord;
    float2 frameCoord; // Uncropped output UVs keep edge effects anchored to the selected frame.
};

// Must match Swift FilmParams: eight floats + two float2 + zoomScale + padding, size/stride 56, alignment 8.
struct FilmParams {
    float lutIntensity;        // offset 0: LUT 强度 (0.0 ~ 1.0)
    float grainIntensity;      // offset 4: 胶片颗粒强度 (0.0 ~ 0.15)
    float halationIntensity;   // offset 8: Warm highlight glow (0.0 ~ 1.0)
    float lightLeakIntensity;  // offset 12: Procedural edge exposure (0.0 ~ 1.0)
    float chromaticAberration; // offset 16: Normalized radial channel separation (0.0 ~ 1.0)
    float vignetteStrength;    // offset 20: 暗角强度 (0.0 ~ 1.0)
    float exposureOffset;      // offset 24: 曝光微调 (-1.0 ~ 1.0)
    float timeSeed;            // offset 28: 随帧变化的时间戳，让颗粒具有动态呼吸感
    float2 aspectScale;        // offset 32: 用于 Aspect-Fill 裁剪取景框比例
    float2 panOffset;          // offset 40: source UV window translation
    float zoomScale;           // offset 48: 1.0 ~ 5.0
    float temperature;         // offset 52: cool -1.0 ... warm +1.0
};

static_assert(sizeof(FilmParams) == 56, "FilmParams size must match Swift.");
static_assert(alignof(FilmParams) == 8, "FilmParams alignment must match Swift.");

// 无需顶点缓冲区，直接用 vertex_id 生成全屏三角形/四边形
vertex VertexOut filmVertexShader(uint vertexID [[vertex_id]],
                                  constant FilmParams &params [[buffer(0)]]) {
    // 2 个三角形组成的全屏矩形 (Triangle Strip)
    constexpr float2 positions[4] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        float2( 1.0,  1.0)
    };
    constexpr float2 texCoords[4] = {
        float2(0.0, 1.0),
        float2(1.0, 1.0),
        float2(0.0, 0.0),
        float2(1.0, 0.0)
    };

    VertexOut out;
    out.position = float4(positions[vertexID], 0.0, 1.0);
    // 以中心 (0.5, 0.5) 为锚点进行 Aspect-Fill UV 缩放，避免取景器拉伸变形
    float2 centeredUV = texCoords[vertexID] - 0.5;
    float2 effectiveScale = params.aspectScale / max(params.zoomScale, 1.0);
    out.texCoord = centeredUV * effectiveScale + 0.5 + params.panOffset;
    out.frameCoord = texCoords[vertexID];
    return out;
}

// 轻量级伪随机哈希，用于生成胶片颗粒
static float hash12(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static float highlightMask(float3 color, float exposure) {
    float luma = dot(clamp(color * exposure, 0.0, 1.0), float3(0.2126, 0.7152, 0.0722));
    return smoothstep(0.65, 0.98, luma);
}

fragment float4 filmFragmentShader(VertexOut in [[stage_in]],
                                   texture2d<float> cameraTexture [[texture(0)]],
                                   texture3d<float> lutTexture [[texture(1)]],
                                   constant FilmParams &params [[buffer(0)]]) {
    constexpr sampler texSampler(mag_filter::linear,
                                 min_filter::linear,
                                 address::clamp_to_edge);

    float2 uv = in.texCoord;
    // 超出归一化范围时返回纯黑（适配固定画幅裁剪）
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
        return float4(0.0, 0.0, 0.0, 1.0);
    }

    float4 src = cameraTexture.sample(texSampler, uv);
    float3 color = src.rgb;
    float2 effectiveScale = params.aspectScale / max(params.zoomScale, 1.0);

    // Radial red/blue displacement grows gently toward the frame edges and vanishes at the center.
    if (params.chromaticAberration > 0.001) {
        float2 radial = in.frameCoord - 0.5;
        float edgeWeight = smoothstep(0.12, 0.65, length(radial));
        float2 offset = radial * edgeWeight * params.chromaticAberration * 0.006 * effectiveScale;
        color.r = cameraTexture.sample(texSampler, uv + offset).r;
        color.b = cameraTexture.sample(texSampler, uv - offset).b;
    }

    // 1. 曝光微调
    float exposure = exp2(params.exposureOffset);
    color *= exposure;
    color = clamp(color, 0.0, 1.0);

    // Subtle white-balance shift, applied before the creative LUT.
    float temp = clamp(params.temperature, -1.0, 1.0);
    color.r *= 1.0 + temp * 0.14;
    color.b *= 1.0 - temp * 0.14;
    color = clamp(color, 0.0, 1.0);

    // 2. 3D LUT 调色（硬件三线性插值）
    // 重要：当 cameraTexture 与 lutTexture 均使用 .bgra8Unorm/.rgba8Unorm 时，
    // 两者同处于 sRGB 非线性编码空间，查表颜色最准确。
    if (params.lutIntensity > 0.001) {
        // Map endpoints to texel centers for correct LUT interpolation.
        float3 lutSize = float3(lutTexture.get_width(), lutTexture.get_height(), lutTexture.get_depth());
        float3 lutUV = (color * (lutSize - 1.0) + 0.5) / lutSize;
        float3 lutColor = lutTexture.sample(texSampler, lutUV).rgb;
        color = mix(color, lutColor, params.lutIntensity);
    }

    // Two rings gather only bright neighbors: warm red-orange halation without lifting all shadows.
    if (params.halationIntensity > 0.001) {
        constexpr float2 directions[8] = {
            float2(1.0, 0.0), float2(-1.0, 0.0),
            float2(0.0, 1.0), float2(0.0, -1.0),
            float2(0.7071, 0.7071), float2(-0.7071, 0.7071),
            float2(0.7071, -0.7071), float2(-0.7071, -0.7071)
        };
        float2 sourceSize = float2(cameraTexture.get_width(), cameraTexture.get_height());
        float shortEdge = min(sourceSize.x * effectiveScale.x, sourceSize.y * effectiveScale.y);
        float2 radiusUV = (shortEdge * 0.008) / sourceSize;
        float glow = 0.0;
        for (uint i = 0; i < 8; ++i) {
            float2 offset = directions[i] * radiusUV;
            glow += highlightMask(cameraTexture.sample(texSampler, uv + offset).rgb, exposure) * 0.75;
            glow += highlightMask(cameraTexture.sample(texSampler, uv + offset * 2.4).rgb, exposure) * 0.25;
        }
        glow = max(glow / 8.0 - highlightMask(src.rgb, exposure) * 0.6, 0.0);
        color += (1.0 - color) * float3(1.0, 0.25, 0.035) * glow * params.halationIntensity * 0.8;
    }

    // 3. 胶片颗粒（中间调权重最高，纯黑与纯白区域减弱）
    if (params.grainIntensity > 0.001) {
        float luma = dot(color, float3(0.2126, 0.7152, 0.0722));
        float midtoneWeight = 1.0 - abs(luma * 2.0 - 1.0); // 中间调为 1.0，两端趋近 0
        float noise = hash12(uv * 1024.0 + params.timeSeed) - 0.5;
        color += noise * params.grainIntensity * (0.35 + 0.65 * midtoneWeight);
    }

    // 4. 光学暗角 (Vignette)
    if (params.vignetteStrength > 0.001) {
        float2 dist = in.frameCoord - 0.5;
        float radiusSq = dot(dist, dist);
        float vignette = 1.0 - smoothstep(0.12, 0.55, radiusSq * (0.8 + params.vignetteStrength));
        color *= mix(1.0, vignette, params.vignetteStrength);
    }

    // Film-door leak: a curved edge band plus a broad amber flare, stable throughout the preview.
    if (params.lightLeakIntensity > 0.001) {
        float2 frameUV = in.frameCoord;
        float edgeDistance = (frameUV.x + 0.04 + 0.09 * sin(frameUV.y * 5.0)) / 0.20;
        float edge = exp(-edgeDistance * edgeDistance);
        float2 flareDistance = (frameUV - float2(0.08, 0.72)) * float2(3.0, 2.0);
        float flare = exp(-dot(flareDistance, flareDistance) * 2.0);
        float textureVariation = 0.94 + 0.06 * hash12(floor(frameUV * 96.0));
        float mask = saturate(edge * 0.75 + flare * 0.4) * textureVariation;
        float3 leak = float3(1.0, 0.20 + frameUV.y * 0.30, 0.04) * mask * params.lightLeakIntensity;
        color = 1.0 - (1.0 - color) * (1.0 - saturate(leak));
    }

    return float4(clamp(color, 0.0, 1.0), 1.0);
}
