#include <metal_stdlib>
using namespace metal;

// This layout mirrors ProjectMDShapeGeometryVertex in ProjectMDApp.swift:
// SIMD2<Float> position, SIMD4<Float> color, SIMD2<Float> uv.
struct ProjectMDShapeVertex {
    float2 position;
    float4 color;
    float2 uv;
    float textureEnabled;
};

struct ProjectMDShapeVertexOut {
    float4 position [[position]];
    float pointSize [[point_size]];
    float4 color;
    float2 uv;
    float textureEnabled;
};

vertex ProjectMDShapeVertexOut projectmd_shape_vertex(
    const device ProjectMDShapeVertex *vertices [[buffer(0)]],
    uint vertexID [[vertex_id]],
    constant float4 &vertexOffset [[buffer(2)]]) {
    ProjectMDShapeVertexOut output;
    ProjectMDShapeVertex shapeVertex = vertices[vertexID];
    output.position = float4(shapeVertex.position + vertexOffset.xy, 0.0, 1.0);
    output.pointSize = max(vertexOffset.w, 1.0);
    output.color = shapeVertex.color;
    output.uv = shapeVertex.uv;
    output.textureEnabled = shapeVertex.textureEnabled;
    return output;
}

fragment float4 projectmd_shape_fragment(
    ProjectMDShapeVertexOut in [[stage_in]],
    texture2d<float> userTexture [[texture(0)]],
    sampler frameSampler [[sampler(0)]],
    constant float4 &uniforms [[buffer(1)]]) {
    float textureEnabled = step(0.5, uniforms.x) * step(0.5, in.textureEnabled);
    float textureWrap = step(0.5, uniforms.y);
    float textureIntensity = clamp(uniforms.z, 0.0, 1.0);
    float2 textureUV = textureWrap > 0.5
        ? fract(in.uv)
        : clamp(in.uv, 0.0, 1.0);
    // The renderer binds projectM's explicit flipped mainTexture copy. Shape
    // sampling therefore stays in the same UV space as the upstream shader.
    float textureMix = textureEnabled * textureIntensity;
    float3 color = in.color.rgb;
    if (textureMix > 0.0001) {
        float3 sampled = userTexture.sample(frameSampler, textureUV).rgb;
        // CustomShape's textured path multiplies the interpolated shape color
        // by mainTexture. Replacing the color with the texture (the old Metal
        // shortcut) turns broad authored shapes into a full-frame color wash
        // and loses the alpha/rim gradient that projectM uses to contain
        // them.
        color = mix(color, color * sampled, textureMix);
    }
    return float4(color, clamp(in.color.a, 0.0, 1.0));
}
