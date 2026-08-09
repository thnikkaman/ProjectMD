#include <metal_stdlib>
using namespace metal;

struct ProjectMDMetalFrameUniforms {
    float time;
    float audioLevel;
    float drawableWidth;
    float drawableHeight;
};

struct ProjectMDMetalVertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex ProjectMDMetalVertexOut projectmd_metal_vertex(uint vertexID [[vertex_id]]) {
    constexpr float2 positions[4] = {
        float2(-1.0, -1.0), float2(1.0, -1.0),
        float2(-1.0, 1.0), float2(1.0, 1.0)
    };

    ProjectMDMetalVertexOut output;
    output.position = float4(positions[vertexID], 0.0, 1.0);
    output.uv = positions[vertexID] * 0.5 + 0.5;
    return output;
}

fragment float4 projectmd_metal_fragment(
    ProjectMDMetalVertexOut input [[stage_in]],
    constant ProjectMDMetalFrameUniforms &uniforms [[buffer(0)]]) {
    float2 centered = input.uv * 2.0 - 1.0;
    float radius = length(centered);
    float pulse = 0.5 + 0.5 * sin(uniforms.time * 2.0 + radius * 14.0);
    float glow = smoothstep(0.9, 0.1, radius) * (0.15 + uniforms.audioLevel * 0.35);
    float3 color = float3(0.03, 0.12, 0.22) + float3(0.05, 0.35, 0.65) * (pulse * glow);
    return float4(color, 1.0);
}
