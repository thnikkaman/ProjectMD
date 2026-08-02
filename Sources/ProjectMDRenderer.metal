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

struct MilkdropFrameUniforms {
    float4 timeAudio;
    float4 motion;
    float4 center;
    float4 color;
    float4 wave;
    float4 stages;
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

// First explicit MilkDrop subset: per-frame audio/time variables, zoom/rot/
// decay/warp, center/translation, and wave color. This is deliberately a
// small translated stage; it is not the upstream projectM C++ engine.
fragment float4 projectmd_milkdrop_subset_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = clamp(uniforms.timeAudio.y, 0.0, 1.0);
    float mid = clamp(uniforms.timeAudio.z, 0.0, 1.0);
    float treble = clamp(uniforms.timeAudio.w, 0.0, 1.0);
    float zoom = uniforms.motion.x;
    float rotation = uniforms.motion.y;
    float decay = clamp(uniforms.motion.z, 0.0, 1.0);
    float warp = uniforms.motion.w;

    float2 centered = in.uv - uniforms.center.xy;
    centered *= zoom;
    float angle = rotation * time;
    float2 rotated = float2(
        centered.x * cos(angle) - centered.y * sin(angle),
        centered.x * sin(angle) + centered.y * cos(angle));
    float radius = length(rotated);
    float2 warped = rotated + float2(
        sin(rotated.y * 18.0 + time * 1.4),
        cos(rotated.x * 16.0 - time * 1.1)) * warp * (0.5 + bass);
    float echoZoom = clamp(uniforms.wave.w, 0.5, 2.0);
    float2 sampleUV = (warped * echoZoom) + 0.5 + uniforms.center.zw;
    float3 feedback = previousFrame.sample(frameSampler, sampleUV).rgb * decay;

    float ring = 0.5 + 0.5 * sin(radius * 32.0 - time * (2.0 + mid * 3.0));
    float glow = smoothstep(0.72, 0.0, radius) * (0.35 + treble * 0.65);
    float3 generated = uniforms.color.rgb * (0.65 + ring * 0.45)
        + float3(bass * 0.18, mid * 0.22, treble * 0.30) + glow;
    float blend = clamp((uniforms.color.a + bass * 0.16 + uniforms.wave.z * 0.12) * uniforms.stages.x, 0.0, 1.0);
    return float4(mix(feedback, generated, blend), 1.0);
}

fragment float4 projectmd_waveform_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> renderedFrame [[texture(0)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float2 centered = in.uv * 2.0 - 1.0;
    float radius = length(centered);
    float angle = atan2(centered.y, centered.x);
    float bass = clamp(uniforms.timeAudio.y, 0.0, 1.0);
    float treble = clamp(uniforms.timeAudio.w, 0.0, 1.0);
    float waveform = abs(sin(angle * 72.0 + uniforms.timeAudio.x * 4.0
        + sin(angle * 9.0) * bass * 3.0)) * uniforms.wave.y;
    float line = smoothstep(0.11 + bass * 0.04, 0.0,
        abs(radius - (0.50 + waveform * (0.08 + treble * 0.10))));
    float3 accent = uniforms.color.rgb + float3(0.12, 0.20, 0.30) * (0.5 + treble);
    float alpha = line * (uniforms.wave.x + bass * 0.32) * uniforms.stages.y;
    float3 base = renderedFrame.sample(frameSampler, in.uv).rgb;
    return float4(mix(base, base + accent, clamp(alpha, 0.0, 1.0)), 1.0);
}
