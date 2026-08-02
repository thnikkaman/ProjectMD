#include <metal_stdlib>
using namespace metal;

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

struct FrameUniforms {
    float time;
    float pulse;
    float aspect;
    float unused;
};

vertex VertexOut projectmd_fullscreen_vertex(uint vertexID [[vertex_id]]) {
    constexpr float2 positions[4] = {
        float2(-1.0, -1.0), float2(1.0, -1.0),
        float2(-1.0, 1.0), float2(1.0, 1.0)
    };
    constexpr float2 uvs[4] = {
        float2(0.0, 1.0), float2(1.0, 1.0),
        float2(0.0, 0.0), float2(1.0, 0.0)
    };

    VertexOut output;
    output.position = float4(positions[vertexID], 0.0, 1.0);
    output.uv = uvs[vertexID];
    return output;
}

fragment float4 projectmd_feedback_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    sampler frameSampler [[sampler(0)]],
    constant FrameUniforms &uniforms [[buffer(0)]]) {
    float2 centered = in.uv * 2.0 - 1.0;
    centered.x *= uniforms.aspect;
    float radius = length(centered);
    float angle = atan2(centered.y, centered.x);

    float swirl = sin(angle * 4.0 + uniforms.time * 0.9 + radius * 12.0) * 0.004;
    float2 sampleUV = in.uv + float2(-centered.y, centered.x) * swirl;
    float3 feedback = previousFrame.sample(frameSampler, sampleUV).rgb * 0.985;

    float rings = 0.5 + 0.5 * sin(radius * 26.0 - uniforms.time * 2.2);
    float orbit = 0.5 + 0.5 * sin(angle * 3.0 - uniforms.time * 1.3);
    float pulse = clamp(uniforms.pulse, 0.0, 1.0);
    float3 generated = float3(
        0.03 + rings * 0.20 + pulse * 0.12,
        0.08 + orbit * 0.28 + pulse * 0.18,
        0.18 + (1.0 - rings) * 0.55 + pulse * 0.25
    );

    float blend = 0.18 + pulse * 0.12;
    return float4(mix(feedback, generated, blend), 1.0);
}

fragment float4 projectmd_present_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> renderedFrame [[texture(0)]],
    sampler frameSampler [[sampler(0)]]) {
    return renderedFrame.sample(frameSampler, in.uv);
}
