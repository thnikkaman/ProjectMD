#include <metal_stdlib>
using namespace metal;

struct ProjectMDShaderUniforms {
    float4 c0; float4 c1; float4 c2; float4 c3; float4 c4; float4 c5; float4 c6;
    float4 c7; float4 c8; float4 c9; float4 c10; float4 c11; float4 c12; float4 c13;
    float4 texture_size0; float4 texture_size1; float4 texture_size2; float4 texture_size3;
    float4 texture_size4; float4 texture_size5; float4 texture_size6; float4 texture_size7;
    float4 rand_frame; float4 rand_preset;
    float4 register0; float4 register1; float4 register2; float4 register3;
    float4 register4; float4 register5; float4 register6; float4 register7;
    // projectM's GLSL mat3x4 upload is represented in Metal as a
    // three-column/four-row matrix. The source header spells this
    // ABI as float4x3 because it originates in HLSL notation; using
    // the column-major Metal shape preserves the 48-byte upload and
    // the original [column].xyzw access contract.
    float3x4 rot_s1; float3x4 rot_s2; float3x4 rot_s3; float3x4 rot_s4;
    float3x4 rot_d1; float3x4 rot_d2; float3x4 rot_d3; float3x4 rot_d4;
    float3x4 rot_f1; float3x4 rot_f2; float3x4 rot_f3; float3x4 rot_f4;
    float3x4 rot_vf1; float3x4 rot_vf2; float3x4 rot_vf3; float3x4 rot_vf4;
    float3x4 rot_uf1; float3x4 rot_uf2; float3x4 rot_uf3; float3x4 rot_uf4;
    float3x4 rot_rand1; float3x4 rot_rand2; float3x4 rot_rand3; float3x4 rot_rand4;
    float4 warpContext;
    float4 warpFactors;
};
struct ProjectMDShaderStageIn {
    float4 position [[position]];
    float4 color;
    float2 uv;
    float2 uvOrig;
    float2 radAng;
};
struct ProjectMDShaderVertex {
    float2 position;
    float4 color;
    float2 textureUV;
    float2 radiusAngle;
};
struct ProjectMDShaderWarpVertex {
    float2 position;
    float2 radiusAngle;
    float4 transforms;
    float2 warpCenter;
    float2 warpDistance;
    float2 stretch;
};
struct ProjectMDShaderWarpOut {
    float4 color [[color(0)]];
    float2 motion [[color(1)]];
};

#define M_PI 3.14159265359
#define M_PI_2 6.28318530718
#define M_INV_PI_2 0.159154943091895
#define _c0 projectmd_uniforms.c0
#define _c1 projectmd_uniforms.c1
#define _c2 projectmd_uniforms.c2
#define _c3 projectmd_uniforms.c3
#define _c4 projectmd_uniforms.c4
#define _c5 projectmd_uniforms.c5
#define _c6 projectmd_uniforms.c6
#define _c7 projectmd_uniforms.c7
#define _c8 projectmd_uniforms.c8
#define _c9 projectmd_uniforms.c9
#define _c10 projectmd_uniforms.c10
#define _c11 projectmd_uniforms.c11
#define _c12 projectmd_uniforms.c12
#define _c13 projectmd_uniforms.c13
#define _qa projectmd_uniforms.register0
#define _qb projectmd_uniforms.register1
#define _qc projectmd_uniforms.register2
#define _qd projectmd_uniforms.register3
#define _qe projectmd_uniforms.register4
#define _qf projectmd_uniforms.register5
#define _qg projectmd_uniforms.register6
#define _qh projectmd_uniforms.register7
#define rot_s1 projectmd_uniforms.rot_s1
#define rot_s2 projectmd_uniforms.rot_s2
#define rot_s3 projectmd_uniforms.rot_s3
#define rot_s4 projectmd_uniforms.rot_s4
#define rot_d1 projectmd_uniforms.rot_d1
#define rot_d2 projectmd_uniforms.rot_d2
#define rot_d3 projectmd_uniforms.rot_d3
#define rot_d4 projectmd_uniforms.rot_d4
#define rot_f1 projectmd_uniforms.rot_f1
#define rot_f2 projectmd_uniforms.rot_f2
#define rot_f3 projectmd_uniforms.rot_f3
#define rot_f4 projectmd_uniforms.rot_f4
#define rot_vf1 projectmd_uniforms.rot_vf1
#define rot_vf2 projectmd_uniforms.rot_vf2
#define rot_vf3 projectmd_uniforms.rot_vf3
#define rot_vf4 projectmd_uniforms.rot_vf4
#define rot_uf1 projectmd_uniforms.rot_uf1
#define rot_uf2 projectmd_uniforms.rot_uf2
#define rot_uf3 projectmd_uniforms.rot_uf3
#define rot_uf4 projectmd_uniforms.rot_uf4
#define rot_rand1 projectmd_uniforms.rot_rand1
#define rot_rand2 projectmd_uniforms.rot_rand2
#define rot_rand3 projectmd_uniforms.rot_rand3
#define rot_rand4 projectmd_uniforms.rot_rand4
#define time projectmd_uniforms.c2.x
#define fps projectmd_uniforms.c2.y
#define frame projectmd_uniforms.c2.z
#define progress projectmd_uniforms.c2.w
#define bass projectmd_uniforms.c3.x
#define mid projectmd_uniforms.c3.y
#define treb projectmd_uniforms.c3.z
#define vol projectmd_uniforms.c3.w
#define bass_att projectmd_uniforms.c4.x
#define mid_att projectmd_uniforms.c4.y
#define treb_att projectmd_uniforms.c4.z
#define vol_att projectmd_uniforms.c4.w
#define texsize projectmd_uniforms.c7
#define aspect projectmd_uniforms.c0
#define rand_frame projectmd_uniforms.rand_frame
#define rand_preset projectmd_uniforms.rand_preset
#define roam_cos projectmd_uniforms.c8
#define roam_sin projectmd_uniforms.c9
#define slow_roam_cos projectmd_uniforms.c10
#define slow_roam_sin projectmd_uniforms.c11
#define mip_x projectmd_uniforms.c12.x
#define mip_y projectmd_uniforms.c12.y
#define mip_xy projectmd_uniforms.c12.xy
#define mip_avg projectmd_uniforms.c12.z
#define blur1_min projectmd_uniforms.c6.z
#define blur1_max projectmd_uniforms.c6.w
#define blur2_min projectmd_uniforms.c13.x
#define blur2_max projectmd_uniforms.c13.y
#define blur3_min projectmd_uniforms.c13.z
#define blur3_max projectmd_uniforms.c13.w
#define saturate(value) clamp((value), 0.0, 1.0)
inline float projectmd_lum(float3 value) {
    return dot(value, float3(0.32, 0.49, 0.29));
}
inline float projectmd_lum(float value) { return value; }
inline float projectmd_lum(float2 value) {
    return dot(float3(value, 0.0), float3(0.32, 0.49, 0.29));
}
inline float projectmd_lum(float4 value) {
    return dot(value.xyz, float3(0.32, 0.49, 0.29));
}
// projectM's HLSL parser lowers pow() to pow(abs(base), exponent)
// for cross-driver compatibility. Metal's native pow() leaves a
// negative base as NaN, which can poison a translated composite.
inline float projectmd_pow(float lhs, float rhs) { return pow(abs(lhs), rhs); }
inline float2 projectmd_pow(float2 lhs, float rhs) { return pow(abs(lhs), float2(rhs)); }
inline float3 projectmd_pow(float3 lhs, float rhs) { return pow(abs(lhs), float3(rhs)); }
inline float4 projectmd_pow(float4 lhs, float rhs) { return pow(abs(lhs), float4(rhs)); }
inline float2 projectmd_pow(float2 lhs, float2 rhs) { return pow(abs(lhs), rhs); }
inline float3 projectmd_pow(float3 lhs, float3 rhs) { return pow(abs(lhs), rhs); }
inline float4 projectmd_pow(float4 lhs, float4 rhs) { return pow(abs(lhs), rhs); }
inline float2 projectmd_mul(float2 lhs, float2x2 rhs) { return rhs * lhs; }
inline float3 projectmd_mul(float3 lhs, float3x3 rhs) { return rhs * lhs; }
inline float4 projectmd_mul(float4 lhs, float4x4 rhs) { return rhs * lhs; }
// The upstream rotation uniform is a GLSL mat3x4: three columns of
// four values. HLSL presets commonly pass float2/float3 values to
// `mul` and rely on the original front end's homogeneous padding and
// assignment truncation. Make that conversion explicit in MSL.
inline float2 projectmd_mul(float2 lhs, float3x4 rhs) {
    return (rhs * float3(lhs, 0.0)).xy;
}
inline float3 projectmd_mul(float3 lhs, float3x4 rhs) {
    return (rhs * lhs).xyz;
}
inline float3 projectmd_mul(float4 lhs, float3x4 rhs) {
    return lhs * rhs;
}
inline float2 projectmd_mul(float2x3 lhs, float3 rhs) {
    return float2(dot(lhs[0], rhs), dot(lhs[1], rhs));
}
inline float3 projectmd_mul(float3x2 lhs, float2 rhs) {
    return float3(dot(lhs[0], rhs), dot(lhs[1], rhs), dot(lhs[2], rhs));
}
inline float projectmd_mul(float2 lhs, float2 rhs) { return dot(lhs, rhs); }
inline float projectmd_mul(float3 lhs, float3 rhs) { return dot(lhs, rhs); }
inline float projectmd_mul(float4 lhs, float4 rhs) { return dot(lhs, rhs); }
inline float2 projectmd_mul(float2x2 lhs, float2 rhs) { return lhs * rhs; }
inline float3 projectmd_mul(float3x3 lhs, float3 rhs) { return lhs * rhs; }
inline float4 projectmd_mul(float4x4 lhs, float4 rhs) { return lhs * rhs; }
inline float projectmd_length(float value) { return abs(value); }
inline float projectmd_length(float2 value) { return length(value); }
inline float projectmd_length(float3 value) { return length(value); }
inline float projectmd_length(float4 value) { return length(value); }
#define lum(value) projectmd_lum(value)
#define GetMain(value) projectmd_get_pixel(value)

#define q1 projectmd_uniforms.register0.x
#define q2 projectmd_uniforms.register0.y
#define q3 projectmd_uniforms.register0.z
#define q4 projectmd_uniforms.register0.w
#define q5 projectmd_uniforms.register1.x
#define q6 projectmd_uniforms.register1.y
#define q7 projectmd_uniforms.register1.z
#define q8 projectmd_uniforms.register1.w
#define q9 projectmd_uniforms.register2.x
#define q10 projectmd_uniforms.register2.y
#define q11 projectmd_uniforms.register2.z
#define q12 projectmd_uniforms.register2.w
#define q13 projectmd_uniforms.register3.x
#define q14 projectmd_uniforms.register3.y
#define q15 projectmd_uniforms.register3.z
#define q16 projectmd_uniforms.register3.w
#define q17 projectmd_uniforms.register4.x
#define q18 projectmd_uniforms.register4.y
#define q19 projectmd_uniforms.register4.z
#define q20 projectmd_uniforms.register4.w
#define q21 projectmd_uniforms.register5.x
#define q22 projectmd_uniforms.register5.y
#define q23 projectmd_uniforms.register5.z
#define q24 projectmd_uniforms.register5.w
#define q25 projectmd_uniforms.register6.x
#define q26 projectmd_uniforms.register6.y
#define q27 projectmd_uniforms.register6.z
#define q28 projectmd_uniforms.register6.w
#define q29 projectmd_uniforms.register7.x
#define q30 projectmd_uniforms.register7.y
#define q31 projectmd_uniforms.register7.z
#define q32 projectmd_uniforms.register7.w
#define projectmd_sample_0(value) projectmd_texture_0.sample(projectmd_sampler_0, value)
#define projectmd_sample_1(value) projectmd_texture_1.sample(projectmd_sampler_1, value)
#define projectmd_sample_16(value) projectmd_texture_16.sample(projectmd_sampler_13, value)
#define projectmd_sample_17(value) projectmd_texture_17.sample(projectmd_sampler_14, value)
#define projectmd_sample_18(value) projectmd_texture_18.sample(projectmd_sampler_15, value)
#define projectmd_get_pixel(value) projectmd_sample_1(value).rgb
#define projectmd_get_blur1(value) (projectmd_sample_16(value).rgb * projectmd_uniforms.c5.x + projectmd_uniforms.c5.y)
#define projectmd_get_blur2(value) (projectmd_sample_17(value).rgb * projectmd_uniforms.c5.z + projectmd_uniforms.c5.w)
#define projectmd_get_blur3(value) (projectmd_sample_18(value).rgb * projectmd_uniforms.c6.x + projectmd_uniforms.c6.y)

// Generated from projectM shader version 3; runtime binding
// is intentionally separate from source translation.
#define texsize_cells projectmd_uniforms.texture_size0
#define texsize_main projectmd_uniforms.texture_size1

#define texsize_cells projectmd_uniforms.texture_size0
#define texsize_main projectmd_uniforms.texture_size1
vertex ProjectMDShaderStageIn projectmd_dynamic_vertex(
    const device ProjectMDShaderVertex *vertices [[buffer(0)]],
    uint vertexID [[vertex_id]]) {
    ProjectMDShaderVertex inputVertex = vertices[vertexID];
    ProjectMDShaderStageIn output;
    output.position = float4(inputVertex.position, 0.0, 1.0);
    output.color = inputVertex.color;
    output.uv = inputVertex.textureUV;
    output.uvOrig = inputVertex.textureUV;
    output.radAng = inputVertex.radiusAngle;
    return output;
}
fragment float4 projectmd_dynamic_composite(
    ProjectMDShaderStageIn in [[stage_in]],
    constant ProjectMDShaderUniforms &projectmd_uniforms [[buffer(0)]],
    sampler projectmd_sampler_0 [[sampler(0)]],
    sampler projectmd_sampler_1 [[sampler(1)]],
    sampler projectmd_sampler_13 [[sampler(13)]],
    sampler projectmd_sampler_14 [[sampler(14)]],
    sampler projectmd_sampler_15 [[sampler(15)]],
    texture2d<float> projectmd_texture_0 [[texture(0)]],
    texture2d<float> projectmd_texture_1 [[texture(1)]],
    texture2d<float> projectmd_texture_16 [[texture(16)]],
    texture2d<float> projectmd_texture_17 [[texture(17)]],
    texture2d<float> projectmd_texture_18 [[texture(18)]]) {
    float2 uv = in.uv;
    float2 uv_orig = in.uvOrig;
    float2 rad_ang = in.radAng;
    float rad = in.radAng.x;
    float ang = in.radAng.y;
    float3 hue_shader = in.color.rgb;
    float3 ret = float3(0.0);
    

    
    
    
    
    
    
    
const float4 samples[5] = {
    float4(0.0, 0.0, 0.0, 11.0/3.0),
    float4(0.0, 1.0, 0.0, -2.0/3.0),
    float4(0.0, -1.0, 0.0, -2.0/3.0),
    float4(-1.0, 0.0, 0.0, -2.0/3.0),
    float4(1.0, 0.0, 0.0, -2.0/3.0)
};







    float2 d = texsize.zw*8;
    float dx = ( projectmd_get_blur1(uv.yx+float2(1.0,0.0)*d.xy).y-projectmd_get_blur1(uv-float2(1.0,0.0)*d.xy).y );
    float dy = ( projectmd_get_blur1(uv.yx+float2(0.0,1.0)*d.xy).y-projectmd_get_blur1(uv-float2(0.0,1.0)*d.xy).y );
    float2 uv_y = uv+float2(dy,dx)*0.55;  
    float2 uv_y2 = (uv_y*1.25)-.125;  

  
    ret = mix(ret,1-ret,.7*projectmd_get_blur1(uv_y.xy)+.2*projectmd_get_pixel(uv.yx));
    ret = mix(ret, ret-.1*projectmd_get_blur3(uv_y.xy)+.1*projectmd_get_blur1(uv_y2.xy)+.42*projectmd_get_pixel(uv_y.xy), float3(.25));
    //ret *= .75;
    ret *= saturate(projectmd_length(ret-0.5)*5);
    //ret = ret.xy;
    ret = lum(ret);
    ret += 1.25;
    ret *= ret*.45;
    float3 mask = projectmd_get_blur3((uv).xy)-projectmd_get_blur1((uv).xy)-.25*projectmd_get_blur2(uv_y.xy);
    ret *= mix(ret,1.3*ret*mask,projectmd_pow(hue_shader.zxy,ret));
    ret *=1;

    
    float3 a_varaible = 0; 
    for(int i=0;i<5;i++)
      a_varaible += samples[i].w*projectmd_sample_0(ret.xy*0.1+
       float2(samples[i].x*(1/texsize.x),
              samples[i].y*(1/texsize.y))).xyz*0.2;

    ret = a_varaible;
    ret = (ret  - 4*(1 - ret)*ret + projectmd_get_blur3((uv).xy)*1);


    return float4(ret, 1.0);
}