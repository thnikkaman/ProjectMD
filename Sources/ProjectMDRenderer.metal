#include <metal_stdlib>
using namespace metal;

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

struct FrameUniforms {
    float4 timing;
    float4 motion;
    float4 pattern;
    float4 tint;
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
    float time = uniforms.timing.x;
    float pulse = clamp(uniforms.timing.y, 0.0, 1.0);
    float aspect = uniforms.timing.z;
    float zoom = uniforms.timing.w;
    float rotation = uniforms.motion.x;
    float decay = uniforms.motion.y;
    float warp = uniforms.motion.z;
    float ringFrequency = uniforms.motion.w;
    float ringSpeed = uniforms.pattern.x;
    float orbitFrequency = uniforms.pattern.y;
    float orbitSpeed = uniforms.pattern.z;

    centered.x *= aspect;
    centered *= zoom;
    float radius = length(centered);
    float angle = atan2(centered.y, centered.x);

    float swirl = sin(angle * 4.0 + time * rotation + radius * 12.0) * warp;
    float2 sampleUV = in.uv + float2(-centered.y, centered.x) * swirl;
    float3 feedback = previousFrame.sample(frameSampler, sampleUV).rgb * decay;

    float rings = 0.5 + 0.5 * sin(radius * ringFrequency - time * ringSpeed);
    float orbit = 0.5 + 0.5 * sin(angle * orbitFrequency - time * orbitSpeed);
    float3 generated = float3(
        uniforms.tint.x + rings * 0.20 + pulse * 0.12,
        uniforms.tint.y + orbit * 0.28 + pulse * 0.18,
        uniforms.tint.z + (1.0 - rings) * 0.55 + pulse * 0.25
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
