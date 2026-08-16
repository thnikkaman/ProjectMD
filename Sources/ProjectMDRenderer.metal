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
    float4 family;
};

struct MilkdropFrameUniforms {
    float4 timeAudio;
    float4 attenuatedAudio;
    float4 motion;
    float4 center;
    float4 color;
    float4 wave;
    float4 stages;
    float4 pattern;
    float4 options;
    float4 innerShape;
    float4 innerShapeColor;
    float4 outerShape;
    float4 outerShapeColor;
    float4 shapeCode;
    float4 shapeCodeColor;
    float4 shapeCodeBorder;
    float4 shapeCode1;
    float4 shapeCode1Color;
    float4 shapeCode1Border;
    float4 shapeInstances;
    float4 specials;
    float4 effects;
    float4 effects2;
    float4 modulation;
    float4 waveRanges;
    float4 geometry;
    float4 wavecode;
    float4 wavecode1;
    float4 wavecode2;
    float4 wavecodeColor;
    float4 wavecodePosition;
    float4 wavecodeSeparation;
    float4 advanced;
    float4 style;
    float4 family;
    float4 registers0;
    float4 registers1;
    float4 registers2;
    float4 registers3;
    float4 registers4;
    float4 registers5;
    float4 registers6;
    float4 registers7;
    float4 textureInput;
    float4 frameExtras;
    float4 motionVectors;
    float4 motionVectorColor;
    float4 blur1;
    float4 blur2;
    float4 blur3;
    float4 renderContext;
    float builtInWaveformGeometry;
    float warpAnimSpeed;
};

// projectM's analyzer values are relative loudness ratios.  Values above
// one are expected during transients and must remain visible to the Metal
// visualizers instead of being flattened into the same saturated value.
inline float projectmd_audio_band(float value) {
    return clamp(value, 0.0, 8.0);
}

// MilkDrop deliberately permits negative zoom and stretch values. They are
// valid reflections in per-pixel equations, not invalid values to normalize
// away. Protect only exact-zero divides while preserving the authored sign.
inline float projectmd_signed_epsilon(float value) {
    if (abs(value) >= 0.0001) {
        return value;
    }
    return value < 0.0 ? -0.0001 : 0.0001;
}

// VideoEcho and its gamma redraw loop use fixed-function additive blending.
// Reproduce the actual redraw count, including the legacy integer boundary,
// instead of replacing it with one nonlinear exposure multiply.
inline float projectmd_legacy_gamma_gain(float gamma, bool videoEcho) {
    // The first fixed-function redraw overwrites the destination. Its
    // contribution is not added on top of a pre-existing gain; initialize
    // the algebra at zero so gamma=2.7 produces 1+1+0.7=2.7, exactly like
    // VideoEcho::DrawGammaAdjustment in projectM.
    float gain = 0.0;
    if (videoEcho) {
        int redrawCount = int(max(gamma - 0.0001, 0.0));
        for (int redraw = 0; redraw < 8; ++redraw) {
            if (redraw >= redrawCount) { break; }
            float redrawGamma = redraw == redrawCount - 1
                ? gamma - float(redrawCount) : 1.0;
            gain += redrawGamma;
        }
    } else {
        int redrawCount = int(max(gamma - 0.0001, 0.0)) + 1;
        float firstGain = 0.0;
        for (int redraw = 0; redraw < 9; ++redraw) {
            if (redraw >= redrawCount) { break; }
            float redrawGamma = redraw == redrawCount - 1
                ? gamma - float(redraw) : 1.0;
            firstGain += redrawGamma;
        }
        gain = firstGain;
    }
    return max(gain, 0.0);
}

inline float3 projectmd_apply_effects(
    float3 color,
    constant MilkdropFrameUniforms &uniforms) {
    float3 processed = clamp(color, 0.0, 1.0);
    // Filters.cpp draws a white fullscreen primitive with fixed-function
    // blend factors.  Keep the exact source-order algebra here instead of
    // treating the four flags as independent nonlinear color mixes:
    // brighten -> darken -> solarize -> invert.
    if (uniforms.effects.w > 0.5) {
        processed = 1.0 - (1.0 - processed) * (1.0 - processed);
    }
    if (uniforms.effects2.x > 0.5) {
        processed *= processed;
    }
    if (uniforms.effects.y > 0.5) {
        processed = clamp(2.0 * processed * (1.0 - processed), 0.0, 1.0);
    }
    if (uniforms.effects.x > 0.5) {
        processed = 1.0 - processed;
    }
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float gamma = clamp(uniforms.geometry.w, 0.5, 2.5);
    float shaderMode = clamp(uniforms.advanced.w, 0.0, 2.0) * advancedFeatures;
    if (shaderMode > 0.0) {
        // Imported comp_1 blocks often reference external sampler assets that
        // are not distributed with the preset. Preserve their shader-like
        // motion with a deterministic procedural fallback until a texture
        // asset is explicitly available.
        float shaderPhase = uniforms.timeAudio.x * (1.2 + shaderMode * 0.35)
            + dot(processed, float3(7.1, 11.3, 17.9));
        float shaderSignal = 0.5 + 0.5 * sin(shaderPhase * 6.2831853);
        float3 shaderColor = float3(shaderSignal,
            0.5 + 0.5 * sin(shaderPhase + 2.1),
            0.5 + 0.5 * sin(shaderPhase + 4.2));
        float shaderAmount = shaderMode > 1.5 ? 0.22 : 0.14;
        processed = mix(processed, processed * (0.72 + shaderSignal * 0.42)
            + shaderColor * 0.08, shaderAmount);
    }
    processed = pow(max(processed, 0.0001), float3(1.0 / gamma));
    return clamp(processed, 0.0, 1.0);
}

// A distinct procedural family: a folded complex-plane bloom rather than the
// ring/feedback field used by the base MilkDrop subset. The iteration count,
// lobe rotation, and color temperature respond independently to the three
// analyzer bands so this is visibly different even without an imported texture.
fragment float4 projectmd_fractal_bloom_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float2 p = (in.uv - uniforms.center.xy) * 2.2;
    p.x *= 1.0;
    float radius = length(p);
    float angle = atan2(p.y, p.x) + time * 0.16 + bass * 0.45;
    float petals = max(3.0, uniforms.pattern.y + mid * 7.0);
    float folded = abs(fract(angle / (6.2831853 / petals) + 0.5) - 0.5);
    angle = folded * (6.2831853 / petals);
    p = float2(cos(angle), sin(angle)) * radius;
    float2 z = p;
    float2 c = float2(-0.72 + sin(time * 0.21) * 0.08 + mid * 0.05,
                      0.16 + cos(time * 0.17) * 0.08 + treble * 0.08);
    float distanceField = 0.0;
    float escape = 0.0;
    int iterations = 8 + int(treble * 14.0);
    for (int index = 0; index < 24; ++index) {
        if (index >= iterations) { break; }
        float2 squared = float2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y);
        z = squared + c + float2(sin(time * 0.13 + float(index)) * bass * 0.012,
                                 cos(time * 0.11 + float(index)) * mid * 0.012);
        float magnitude = length(z);
        distanceField += exp(-abs(magnitude - (0.72 + bass * 0.22)) * 9.0);
        if (magnitude > 3.0) { escape = 1.0; break; }
    }
    float bloom = clamp(distanceField / max(float(iterations), 1.0), 0.0, 1.0);
    float edge = smoothstep(1.08, 0.08, radius);
    float spectrum = spectrumSamples.sample(frameSampler,
        float2(clamp(0.12 + treble * 0.62, 0.0, 1.0), 0.5)).r;
    float3 palette = float3(
        0.18 + bloom * 0.76 + treble * 0.20,
        0.025 + bloom * 0.20 + mid * 0.46,
        0.24 + bloom * 0.70 + bass * 0.34);
    palette += float3(sin(time * 0.7) * 0.05, cos(time * 0.5) * 0.04,
                      sin(time * 0.4 + 2.0) * 0.06);
    float3 prior = previousFrame.sample(frameSampler, fract(in.uv + p * 0.025)).rgb;
    float3 color = mix(prior * 0.42, palette, clamp(0.42 + bloom * 0.72
        + spectrum * 0.24 + bass * 0.18, 0.0, 1.0));
    color *= edge * (0.74 + bloom * 0.70);
    color += (1.0 - escape) * bloom * float3(0.22, 0.06, 0.34);
    return float4(projectmd_apply_effects(color, uniforms), 1.0);
}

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

// projectM's blur quad uploads texture V coordinates in the OpenGL order
// (bottom-left = 0, top-left = 1).  The general Metal fullscreen quad uses
// the app's display-oriented order, so keep a dedicated blur vertex stage to
// preserve projectM's pass-0-only vertical flip contract exactly.
vertex VertexOut projectmd_blur_vertex(uint vertexID [[vertex_id]]) {
    constexpr float2 positions[4] = {
        float2(-1.0, -1.0), float2(1.0, -1.0),
        float2(-1.0, 1.0), float2(1.0, 1.0)
    };
    constexpr float2 uvs[4] = {
        float2(0.0, 0.0), float2(1.0, 0.0),
        float2(0.0, 1.0), float2(1.0, 1.0)
    };

    VertexOut output;
    output.position = float4(positions[vertexID], 0.0, 1.0);
    output.uv = uvs[vertexID];
    return output;
}

// This is the Metal equivalent of projectM's PerPixelMesh +
// PresetWarpVertexShader pair.  The CPU side supplies the evaluated
// per-vertex transform fields; this stage performs the same aspect-aware
// zoom, stretch, warp, rotation, and translation math before sampling the
// previous frame.
struct ProjectMDPerPixelMeshVertex {
    float2 position;
    float2 radiusAngle;
    float4 transforms;
    float2 warpCenter;
    float2 warpDistance;
    float2 stretch;
};

struct ProjectMDWarpVertexOut {
    float4 position [[position]];
    float2 textureUV;
    float decay;
};

struct ProjectMDWarpFragmentOut {
    float4 color [[color(0)]];
    float2 warpCoordinates [[color(1)]];
};

vertex ProjectMDWarpVertexOut projectmd_warp_vertex(
    const device ProjectMDPerPixelMeshVertex *vertices [[buffer(0)]],
    uint vertexID [[vertex_id]],
    constant MilkdropFrameUniforms &uniforms [[buffer(1)]]) {
    ProjectMDPerPixelMeshVertex meshVertex = vertices[vertexID];
    float aspectX = uniforms.renderContext.x;
    float aspectY = uniforms.renderContext.y;
    float inverseAspectX = uniforms.renderContext.z;
    float inverseAspectY = uniforms.renderContext.w;
    float radius = meshVertex.radiusAngle.x;
    float zoom = projectmd_signed_epsilon(meshVertex.transforms.x);
    float zoomExponent = projectmd_signed_epsilon(meshVertex.transforms.y);
    float zoom2 = pow(zoom, pow(zoomExponent, radius * 2.0 - 1.0));
    // A negative zoom2 is a real OpenGL mirror. Only malformed fractional
    // powers of a negative base need the finite positive-base fallback.
    if (isnan(zoom2) || isinf(zoom2)) {
        zoom2 = pow(abs(zoom), pow(abs(zoomExponent), radius * 2.0 - 1.0));
    }
    float zoom2Inverse = 1.0 / projectmd_signed_epsilon(zoom2);

    float u = meshVertex.position.x * aspectX * 0.5 * zoom2Inverse + 0.5;
    float v = meshVertex.position.y * aspectY * 0.5 * zoom2Inverse + 0.5;
    u = (u - meshVertex.warpCenter.x) / projectmd_signed_epsilon(meshVertex.stretch.x)
        + meshVertex.warpCenter.x;
    v = (v - meshVertex.warpCenter.y) / projectmd_signed_epsilon(meshVertex.stretch.y)
        + meshVertex.warpCenter.y;

    float warp = meshVertex.transforms.w;
    float warpTime = uniforms.timeAudio.x * uniforms.warpAnimSpeed;
    float warpScaleInverse = 1.0 / projectmd_signed_epsilon(uniforms.geometry.z);
    float4 warpFactors = float4(
        11.68 + 4.0 * cos(warpTime * 1.413 + 10.0),
        8.77 + 3.0 * cos(warpTime * 1.113 + 7.0),
        10.54 + 3.0 * cos(warpTime * 1.233 + 3.0),
        11.49 + 4.0 * cos(warpTime * 0.933 + 5.0));
    u += warp * 0.0035 * sin(warpTime * 0.333
        + warpScaleInverse * (meshVertex.position.x * warpFactors.x
            - meshVertex.position.y * warpFactors.w));
    v += warp * 0.0035 * cos(warpTime * 0.375
        - warpScaleInverse * (meshVertex.position.x * warpFactors.z
            + meshVertex.position.y * warpFactors.y));
    u += warp * 0.0035 * cos(warpTime * 0.753
        - warpScaleInverse * (meshVertex.position.x * warpFactors.y
            - meshVertex.position.y * warpFactors.z));
    v += warp * 0.0035 * sin(warpTime * 0.825
        + warpScaleInverse * (meshVertex.position.x * warpFactors.x
            + meshVertex.position.y * warpFactors.w));

    float cosineRotation = cos(meshVertex.transforms.z);
    float sineRotation = sin(meshVertex.transforms.z);
    float u2 = u - meshVertex.warpCenter.x;
    float v2 = v - meshVertex.warpCenter.y;
    u = u2 * cosineRotation - v2 * sineRotation + meshVertex.warpCenter.x;
    v = u2 * sineRotation + v2 * cosineRotation + meshVertex.warpCenter.y;
    u -= meshVertex.warpDistance.x;
    v -= meshVertex.warpDistance.y;
    u = (u - 0.5) * inverseAspectX + 0.5;
    v = (v - 0.5) * inverseAspectY + 0.5;

    ProjectMDWarpVertexOut output;
    // projectM binds the warp mesh with PresetState::orthogonalProjection,
    // whose Y axis is inverted. Metal clip space is already the target-space
    // coordinate system, so carry that projection explicitly here.
    output.position = float4(meshVertex.position.x, -meshVertex.position.y, 0.0, 1.0);
    output.textureUV = uniforms.specials.w > 0.5
        ? fract(float2(u, v)) : clamp(float2(u, v), 0.0, 1.0);
    output.decay = clamp(uniforms.motion.z, 0.0, 1.0);
    return output;
}

fragment ProjectMDWarpFragmentOut projectmd_warp_fragment(
    ProjectMDWarpVertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    sampler frameSampler [[sampler(0)]]) {
    ProjectMDWarpFragmentOut output;
    // The Swift renderer binds projectM's explicit flipped mainTexture copy
    // here. Keep this shader in the same UV space as the upstream warp
    // fragment; orientation is established once at the engine boundary.
    output.color = float4(previousFrame.sample(frameSampler, in.textureUV).rgb
        * in.decay, 1.0);
    output.warpCoordinates = in.textureUV;
    return output;
}

struct ProjectMDMotionVectorVertex {
    float2 position;
    int index;
};

struct ProjectMDMotionVectorOut {
    float4 position [[position]];
    float4 color;
};

vertex ProjectMDMotionVectorOut projectmd_motion_vector_vertex(
    const device ProjectMDMotionVectorVertex *vertices [[buffer(0)]],
    uint vertexID [[vertex_id]],
    texture2d<float> warpCoordinates [[texture(0)]],
    sampler frameSampler [[sampler(0)]],
    constant float4 &motionParameters [[buffer(1)]],
    constant float4 &motionColor [[buffer(2)]]) {
    ProjectMDMotionVectorVertex motionVertex = vertices[vertexID];
    float2 position = motionVertex.position;
    if ((motionVertex.index & 1) == 1) {
        float2 oldUV = warpCoordinates.sample(
            frameSampler, float2(position.x, 1.0 - position.y)
        ).xy;
        float2 distance = (oldUV - position) * motionParameters.x;
        float lengthValue = length(distance);
        if (lengthValue > 0.00000001 && lengthValue <= motionParameters.y) {
            distance *= motionParameters.y / lengthValue;
        } else if (lengthValue <= 0.00000001) {
            distance = float2(motionParameters.y);
        }
        position += distance;
    }
    position = position * 2.0 - 1.0;
    position.y = -position.y;

    ProjectMDMotionVectorOut output;
    output.position = float4(position, 0.0, 1.0);
    output.color = motionColor;
    return output;
}

fragment float4 projectmd_motion_vector_fragment(
    ProjectMDMotionVectorOut in [[stage_in]]) {
    return in.color;
}

// projectM's classic blur path is a six-pass separable pyramid: horizontal
// and vertical passes for each of blur1, blur2, and blur3.  The CPU side
// allocates the same half/quarter/eighth-resolution surfaces and supplies the
// progressively normalized min/max range for each level.
fragment float4 projectmd_blur_horizontal_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> blurSource [[texture(0)]],
    sampler blurSampler [[sampler(0)]],
    constant float4 &sourceInfo [[buffer(0)]],
    constant float4 &weights [[buffer(1)]],
    constant float4 &distances [[buffer(2)]],
    constant float4 &scaleBiasDiv [[buffer(3)]],
    constant float4 &options [[buffer(4)]]) {
    float2 uv = in.uv;
    if (options.x > 0.5) {
        uv.y = 1.0 - uv.y;
    }
    uv += sourceInfo.zw;
    float3 blur = (
        blurSource.sample(blurSampler, uv + float2(distances.x * sourceInfo.z, 0.0)).rgb
            + blurSource.sample(blurSampler, uv - float2(distances.x * sourceInfo.z, 0.0)).rgb
    ) * weights.x;
    blur += (
        blurSource.sample(blurSampler, uv + float2(distances.y * sourceInfo.z, 0.0)).rgb
            + blurSource.sample(blurSampler, uv - float2(distances.y * sourceInfo.z, 0.0)).rgb
    ) * weights.y;
    blur += (
        blurSource.sample(blurSampler, uv + float2(distances.z * sourceInfo.z, 0.0)).rgb
            + blurSource.sample(blurSampler, uv - float2(distances.z * sourceInfo.z, 0.0)).rgb
    ) * weights.z;
    blur += (
        blurSource.sample(blurSampler, uv + float2(distances.w * sourceInfo.z, 0.0)).rgb
            + blurSource.sample(blurSampler, uv - float2(distances.w * sourceInfo.z, 0.0)).rgb
    ) * weights.w;
    blur *= scaleBiasDiv.z;
    blur = blur * scaleBiasDiv.x + scaleBiasDiv.y;
    return float4(blur, 1.0);
}

fragment float4 projectmd_blur_vertical_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> blurSource [[texture(0)]],
    sampler blurSampler [[sampler(0)]],
    constant float4 &sourceInfo [[buffer(0)]],
    constant float4 &weightsAndDistances [[buffer(1)]],
    constant float4 &options [[buffer(2)]]) {
    float2 uv = in.uv;
    float3 blur = (
        blurSource.sample(blurSampler,
            uv + float2(0.0, weightsAndDistances.z * sourceInfo.w)).rgb
            + blurSource.sample(blurSampler,
                uv - float2(0.0, weightsAndDistances.z * sourceInfo.w)).rgb
    ) * weightsAndDistances.x;
    blur += (
        blurSource.sample(blurSampler,
            uv + float2(0.0, weightsAndDistances.w * sourceInfo.w)).rgb
            + blurSource.sample(blurSampler,
                uv - float2(0.0, weightsAndDistances.w * sourceInfo.w)).rgb
    ) * weightsAndDistances.y;
    blur *= options.x;

    float edgeDistance = min(min(in.uv.x, in.uv.y),
        1.0 - max(in.uv.x, in.uv.y));
    float edge = sqrt(max(edgeDistance, 0.0));
    edge = options.y + options.z * clamp(edge * options.w, 0.0, 1.0);
    blur *= edge;
    return float4(blur, 1.0);
}

struct ProjectMDCompositeVertex {
    float2 position;
    float4 color;
    float2 textureUV;
    float2 radiusAngle;
};

struct ProjectMDCompositeVertexOut {
    float4 position [[position]];
    float4 color;
    float2 textureUV;
    float2 radiusAngle;
};

vertex ProjectMDCompositeVertexOut projectmd_composite_vertex(
    const device ProjectMDCompositeVertex *vertices [[buffer(0)]],
    uint vertexID [[vertex_id]]) {
    ProjectMDCompositeVertex compositeVertex = vertices[vertexID];
    ProjectMDCompositeVertexOut output;
    output.position = float4(compositeVertex.position, 0.0, 1.0);
    output.color = compositeVertex.color;
    output.textureUV = compositeVertex.textureUV;
    output.radiusAngle = compositeVertex.radiusAngle;
    return output;
}

// Faithful post-warp equivalent of projectM's old-school FinalComposite
// branch.  projectM applies video echo and filters after the waveform/shape
// passes have been drawn.  Keeping this as a distinct pass is important: the
// result is both the displayed frame and the next frame's feedback source.
fragment float4 projectmd_semantic_composite_fragment(
    ProjectMDCompositeVertexOut in [[stage_in]],
    texture2d<float> renderedFrame [[texture(0)]],
    texture2d<float> blur1Texture [[texture(1)]],
    texture2d<float> blur2Texture [[texture(2)]],
    texture2d<float> blur3Texture [[texture(3)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float2 uv = in.textureUV;
    // The Swift renderer binds the explicit flipped mainTexture copy used by
    // projectM's FinalComposite stage.
    float3 source = renderedFrame.sample(frameSampler, uv).rgb * in.color.rgb;
    float advancedFeatures = step(0.5, uniforms.textureInput.z);

    // VideoEcho::Draw renders the base image and an optionally transformed
    // second copy with the configured alpha.  projectM's orientation values
    // are independent horizontal/vertical flips: 1 flips U, 2 flips V, and
    // 3 flips both. They are not quarter-turn rotations.
    float echoZoom = max(abs(uniforms.wave.w), 0.001);
    // OpenGL's VideoEcho maps the output UV into [0.5 - 0.5/zoom,
    // 0.5 + 0.5/zoom]. A larger fVideoEchoZoom therefore shrinks the
    // sampled image toward the center.
    float2 echoUV = (uv - 0.5) / echoZoom + 0.5;
    int echoOrientation = advancedFeatures > 0.5
        ? int(clamp(floor(uniforms.effects2.z + 0.5), 0.0, 3.0)) : 0;
    if (echoOrientation == 1) {
        echoUV.x = 1.0 - echoUV.x;
    } else if (echoOrientation == 3) {
        echoUV.x = 1.0 - echoUV.x;
        echoUV.y = 1.0 - echoUV.y;
    } else if (echoOrientation == 2) {
        echoUV.y = 1.0 - echoUV.y;
    }
    float2 echoSourceUV = uniforms.specials.w > 0.5
        ? fract(echoUV) : clamp(echoUV, 0.0, 1.0);
    float3 echo = renderedFrame.sample(frameSampler, echoSourceUV).rgb
        * in.color.rgb;
    float echoAlpha = clamp(uniforms.wave.z, 0.0, 1.0) * advancedFeatures;
    float gamma = clamp(uniforms.geometry.w, 0.0, 8.0);
    int gammaRedrawCount = int(max(gamma - 0.0001, 0.0));
    // VideoEcho's source pass starts with an overwrite and then adds every
    // gamma redraw. Keep that initial overwrite separate from the redraw
    // helper: for gamma 2.7 the source gain is 1.0 + 1.0 + 0.7, while for
    // gamma 0.5 it remains 1.0 because projectM emits no redraw.
    float sourceGamma = 1.0 + projectmd_legacy_gamma_gain(gamma, true);
    float3 color;
    if (echoAlpha > 0.001) {
        color = source * ((1.0 - echoAlpha) * sourceGamma)
            + echo * (echoAlpha * (gammaRedrawCount > 0 ? gamma : 1.0));
    } else {
        color = source * projectmd_legacy_gamma_gain(gamma, false);
    }

    // BlurTexture uses separable passes in the OpenGL renderer.  This
    // nine-tap reconstruction uses the same horizontal/vertical support and
    // edge-darkening control while remaining a single bounded Metal pass.
    float blurRequest = clamp(max(uniforms.effects.z,
        max(max(abs(uniforms.blur1.x), abs(uniforms.blur1.y)),
        max(max(abs(uniforms.blur2.x), abs(uniforms.blur2.y)),
            max(abs(uniforms.blur3.x), abs(uniforms.blur3.y))))), 0.0, 1.0)
        * advancedFeatures;
    float3 blur1 = blur1Texture.sample(frameSampler, uv).rgb;
    float3 blur2 = blur2Texture.sample(frameSampler, uv).rgb;
    float3 blur3 = blur3Texture.sample(frameSampler, uv).rgb;
    float level2 = clamp(abs(uniforms.blur2.y - uniforms.blur2.x), 0.0, 1.0);
    float level3 = clamp(abs(uniforms.blur3.y - uniforms.blur3.x), 0.0, 1.0);
    float3 blurred = mix(blur1, blur2, level2 * 0.65);
    blurred = mix(blurred, blur3, level3 * 0.45);
    float edgeDistance = min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y));
    float edgeFactor = mix(1.0,
        sqrt(clamp(edgeDistance * 4.0, 0.0, 1.0)),
        clamp(uniforms.blur1.z, 0.0, 1.0));
    color = mix(color, blurred * edgeFactor, blurRequest * 0.72);

    // Filters.cpp applies these full-screen filter primitives in source
    // order. Keep the same nonlinear transfer functions and order here;
    // changing the order is observable when more than one flag is enabled.
    float brighten = clamp(uniforms.effects.w, 0.0, 1.0) * advancedFeatures;
    float darken = clamp(uniforms.effects2.x, 0.0, 1.0) * advancedFeatures;
    float invert = clamp(uniforms.effects.x, 0.0, 1.0) * advancedFeatures;
    float solarize = clamp(uniforms.effects.y, 0.0, 1.0) * advancedFeatures;
    // Filters::Brighten draws white with (1-D, 0), then (0, D), then
    // (1-D, 0).  The fixed-function sequence is 2D-D^2, not the common
    // screen blend approximation 1-(1-D)^2.
    float3 brightened = 2.0 * color - color * color;
    float3 darkened = color * color;
    // Filters::Solarize performs D*(1-D), then adds a white-source draw with
    // destination-color source blending: 2D*(1-D).
    float3 solarized = clamp(2.0 * color * (1.0 - color), 0.0, 1.0);
    color = mix(color, brightened, brighten);
    color = mix(color, darkened, darken);
    color = mix(color, solarized, solarize);
    color = mix(color, 1.0 - color, invert);

    // DarkenCenter.cpp draws a small alpha-ramped fan at the center.
    float centerRadius = length((uv - 0.5) * float2(1.0, 1.0));
    float centerDarken = clamp(uniforms.specials.x, 0.0, 1.0)
        * smoothstep(0.075, 0.0, centerRadius) * (3.0 / 32.0);
    color *= 1.0 - centerDarken;

    // Border.cpp draws two square rings, rotated through all four sides.
    // The distance-field formulation is equivalent for a fullscreen quad and
    // avoids four additional render encoders per frame.
    float frameEdge = min(min(uv.x, uv.y), min(1.0 - uv.x, 1.0 - uv.y));
    float outerWidth = clamp(abs(uniforms.outerShape.x), 0.0, 0.5);
    float innerWidth = clamp(abs(uniforms.innerShape.x), 0.0, 0.5);
    float outerMask = outerWidth > 0.0001
        ? 1.0 - smoothstep(outerWidth * 0.55, outerWidth, frameEdge) : 0.0;
    float innerEdge = max(frameEdge - outerWidth, 0.0);
    float innerMask = innerWidth > 0.0001
        ? 1.0 - smoothstep(innerWidth * 0.55, innerWidth, innerEdge) : 0.0;
    float outerAlpha = outerMask * clamp(uniforms.outerShapeColor.a, 0.0, 1.0);
    float innerAlpha = innerMask * clamp(uniforms.innerShapeColor.a, 0.0, 1.0);
    color = mix(color, uniforms.outerShapeColor.rgb, outerAlpha);
    color = mix(color, uniforms.innerShapeColor.rgb, innerAlpha);

    // Motion-vector stereo is a final channel separation in the legacy
    // renderer. The actual vector UV map is retained by the warp mesh; this
    // channel operation covers the visible red/blue contract until the line
    // trail pass is enabled.
    float stereo = clamp(uniforms.specials.z, 0.0, 1.0) * advancedFeatures;
    float2 texel = float2(
        1.0 / max(float(renderedFrame.get_width()), 1.0),
        1.0 / max(float(renderedFrame.get_height()), 1.0)
    );
    float2 stereoOffset = texel * float2(2.0 + 4.0 * uniforms.motionVectorColor.x, 0.0);
    float2 redUV = clamp(uv + stereoOffset, 0.0, 1.0);
    float2 blueUV = clamp(uv - stereoOffset, 0.0, 1.0);
    float red = renderedFrame.sample(frameSampler, redUV).r;
    float blue = renderedFrame.sample(frameSampler, blueUV).b;
    color = mix(color, float3(red, color.g, blue), stereo);

    // VideoEcho's gamma adjustment is a sequence of additive redraws, not a
    // single multiply. Preserve the exact legacy loop for both the echo and
    // no-echo branches.
    return float4(clamp(color, 0.0, 1.0), 1.0);
}

// Legacy projectM presets without comp_1 use the fullscreen VideoEcho and
// Filters path. This deliberately has no composite mesh: the OpenGL quad
// receives the current framebuffer as a single texture and applies the
// per-corner hue shade plus the old-school post effects.
fragment float4 projectmd_legacy_composite_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> renderedFrame [[texture(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]],
    constant float4 &shade0 [[buffer(1)]],
    constant float4 &shade1 [[buffer(2)]],
    constant float4 &shade2 [[buffer(3)]],
    constant float4 &shade3 [[buffer(4)]],
    sampler frameSampler [[sampler(0)]]) {
    float2 uv = in.uv;
    // projectM's fullscreen mesh is ordered top-left, top-right,
    // bottom-left, bottom-right.  The Metal fullscreen vertex emits
    // top-left UVs as (0,1), so keep that exact corner correspondence.
    // VideoEcho's vertex order is top-left, top-right, bottom-left,
    // bottom-right, and the fullscreen vertex supplies v=0 at the top of
    // the drawable. Keep the interpolation in that same order. The prior
    // implementation treated v as bottom-origin here, swapping the two
    // vertical hue fields and producing a hard-looking color split on a
    // large class of source presets.
    float3 shade = shade0.rgb * ((1.0 - uv.x) * (1.0 - uv.y))
        + shade1.rgb * (uv.x * (1.0 - uv.y))
        + shade2.rgb * ((1.0 - uv.x) * uv.y)
        + shade3.rgb * (uv.x * uv.y);
    float3 source = renderedFrame.sample(frameSampler, uv).rgb * shade;
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float echoZoom = max(abs(uniforms.wave.w), 0.001);
    float2 echoUV = (uv - 0.5) / echoZoom + 0.5;
    int orientation = advancedFeatures > 0.5
        ? int(clamp(floor(uniforms.effects2.z + 0.5), 0.0, 3.0)) : 0;
    if (orientation == 1 || orientation == 3) { echoUV.x = 1.0 - echoUV.x; }
    if (orientation >= 2) { echoUV.y = 1.0 - echoUV.y; }
    float2 echoSourceUV = uniforms.specials.w > 0.5
        ? fract(echoUV) : clamp(echoUV, 0.0, 1.0);
    float3 echo = renderedFrame.sample(frameSampler, echoSourceUV).rgb * shade;
    float echoAlpha = clamp(uniforms.wave.z, 0.0, 1.0) * advancedFeatures;
    float gamma = clamp(uniforms.geometry.w, 0.0, 8.0);
    int gammaRedrawCount = int(max(gamma - 0.0001, 0.0));
    float sourceGamma = 1.0 + projectmd_legacy_gamma_gain(gamma, true);
    float3 color;
    if (echoAlpha > 0.001) {
        color = source * ((1.0 - echoAlpha) * sourceGamma)
            + echo * (echoAlpha * (gammaRedrawCount > 0 ? gamma : 1.0));
    } else {
        color = source * projectmd_legacy_gamma_gain(gamma, false);
    }

    float brighten = clamp(uniforms.effects.w, 0.0, 1.0) * advancedFeatures;
    float darken = clamp(uniforms.effects2.x, 0.0, 1.0) * advancedFeatures;
    float invert = clamp(uniforms.effects.x, 0.0, 1.0) * advancedFeatures;
    float solarize = clamp(uniforms.effects.y, 0.0, 1.0) * advancedFeatures;
    color = mix(color, 2.0 * color - color * color, brighten);
    color = mix(color, color * color, darken);
    color = mix(color, 2.0 * color * (1.0 - color), solarize);
    color = mix(color, 1.0 - color, invert);

    return float4(clamp(color, 0.0, 1.0), 1.0);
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

// projectM starts a newly created preset from the outgoing rendered image,
// not from an all-zero framebuffer.  A deterministic, spatially varying seed
// keeps self-referential MilkDrop presets alive on their first frame when the
// Metal surface has no outgoing image yet.
fragment float4 projectmd_initial_seed_fragment(
    VertexOut in [[stage_in]],
    constant FrameUniforms &uniforms [[buffer(0)]]) {
    float2 centered = in.uv * 2.0 - 1.0;
    float radius = length(centered);
    float angle = atan2(centered.y, centered.x);
    float time = uniforms.timing.x;
    float rings = 0.5 + 0.5 * sin(radius * 23.0 - time * 0.7);
    float spiral = 0.5 + 0.5 * sin(angle * 7.0 + radius * 17.0 + time * 0.4);
    float glow = smoothstep(1.25, 0.08, radius);
    // A Gray-Scott-like U/V seed is a better deterministic stand-in for
    // projectM's outgoing framebuffer than a flat white or low-green image:
    // this class of source shader reads the V channel as its visible result.
    float spots = smoothstep(0.58, 0.92, rings * 0.58 + spiral * 0.42);
    float3 color = float3(
        0.92 * glow,
        (0.015 + 0.82 * spots) * glow,
        (0.04 + 0.18 * (1.0 - spots)) * glow
    );
    return float4(clamp(color, 0.0, 1.0), 1.0);
}

fragment float4 projectmd_present_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> renderedFrame [[texture(0)]],
    texture2d<float> transitionFrame [[texture(1)]],
    constant float &transitionProgress [[buffer(0)]],
    sampler frameSampler [[sampler(0)]]) {
    float3 incoming = renderedFrame.sample(frameSampler, in.uv).rgb;
    float3 outgoing = transitionFrame.sample(frameSampler, in.uv).rgb;
    float blend = smoothstep(0.0, 1.0, clamp(transitionProgress, 0.0, 1.0));
    float3 crossfade = mix(outgoing, incoming, blend);
    // A short fade-through-black makes the temporal handoff unmistakable
    // even when adjacent presets share a similar palette or geometry.
    float fadeToBlack = smoothstep(0.30, 0.50, blend)
        * (1.0 - smoothstep(0.50, 0.70, blend));
    return float4(mix(crossfade, float3(0.0), fadeToBlack), 1.0);
}

// projectM's no-comp_1 path flips the final previous framebuffer in place
// after VideoEcho/Filters. Metal cannot safely sample and render to the same
// texture, so the Swift renderer uses a dedicated intermediate and this
// equivalent copy pass to preserve the feedback orientation.
fragment float4 projectmd_legacy_flip_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> renderedFrame [[texture(0)]],
    sampler frameSampler [[sampler(0)]]) {
    return renderedFrame.sample(frameSampler, float2(in.uv.x, 1.0 - in.uv.y));
}

// First explicit MilkDrop subset: per-frame audio/time variables, zoom/rot/
// decay/warp, center/translation, and wave color. This is deliberately a
// small translated stage; it is not the upstream projectM C++ engine.
fragment float4 projectmd_milkdrop_subset_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> pixelEquation [[texture(1)]],
    texture2d<float> userTexture [[texture(6)]],
    texture2d<float> pixelEquationTransform [[texture(7)]],
    texture2d<float> pixelEquationScale [[texture(8)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float expressionPulse = clamp(uniforms.textureInput.w, 0.0, 1.0);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float4 pixelState = pixelEquation.sample(frameSampler, in.uv);
    float4 pixelTransform = pixelEquationTransform.sample(frameSampler, in.uv);
    float4 pixelScaleState = pixelEquationScale.sample(frameSampler, in.uv);
    float perPixelStateEnabled = step(0.5, uniforms.advanced.z) * advancedFeatures;
    float zoom = mix(uniforms.motion.x, pixelState.y, perPixelStateEnabled);
    float rotation = mix(uniforms.motion.y, pixelState.z, perPixelStateEnabled);
    float decay = clamp(uniforms.motion.z, 0.0, 1.0);
    float warp = uniforms.motion.w;
    float zoomExponent = clamp(
        mix(uniforms.modulation.z, pixelState.w, perPixelStateEnabled), 0.5, 2.0
    );
    float waveAlpha = clamp(uniforms.wave.x, 0.0, 1.0);
    // Do not impose a 0.1 floor.  MilkDrop presets legitimately use much
    // smaller fWaveScale values, especially custom wavecode presets.
    float waveScale = clamp(uniforms.wave.y, 0.0, 4.0);
    float echoAlpha = clamp(uniforms.wave.z, 0.0, 1.0);
    float echoZoom = clamp(uniforms.wave.w, 0.5, 2.0);
    float perPixelWarp = clamp(uniforms.advanced.z, 0.0, 1.0) * advancedFeatures;
    float pixelEquationValue = pixelState.x;
    int styleMode = int(clamp(floor(uniforms.style.x + 0.5), 0.0, 4.0));
    float ringFrequency = max(uniforms.pattern.x, 1.0);
    float ringSpeed = uniforms.pattern.y;
    float orbitFrequency = max(uniforms.pattern.z, 1.0);
    float orbitSpeed = uniforms.pattern.w;

    float2 pixelCenter = mix(uniforms.center.xy, pixelTransform.xy, perPixelStateEnabled);
    float2 pixelTranslate = mix(uniforms.center.zw, pixelTransform.zw, perPixelStateEnabled);
    float2 centered = in.uv - pixelCenter;
    // Give each analyzer band a distinct visual responsibility:
    // bass breathes the scale, mid rotates the field, and treble sharpens
    // the high-frequency contour/color response.
    centered *= zoom * (1.0 + bass * 0.22);
    float2 pixelScale = mix(uniforms.geometry.xy, pixelScaleState.xy,
        perPixelStateEnabled);
    centered *= float2(clamp(pixelScale.x, 0.5, 1.5),
        clamp(pixelScale.y, 0.5, 1.5));
    float angle = rotation * time + sin(time * 1.4) * mid * 0.85
        + expressionPulse * 0.18;
    float2 rotated = float2(
        centered.x * cos(angle) - centered.y * sin(angle),
        centered.x * sin(angle) + centered.y * cos(angle));
    float radius = length(rotated);
    float bassKick = bass * bass + expressionPulse * 0.08;
    float midPulse = mid * mid;
    float radialAngle = atan2(rotated.y, rotated.x);
    if (styleMode == 1) {
        float tunnel = max(radius, 0.015);
        rotated *= 0.72 + 0.28 / tunnel;
        rotated += float2(sin(radialAngle * 3.0 + time), cos(radialAngle * 2.0 - time * 0.7))
            * (0.018 + bass * 0.045);
    } else if (styleMode == 2) {
        float sectors = clamp(orbitFrequency + 3.0, 4.0, 12.0);
        float sector = 6.2831853 / sectors;
        float folded = abs(fract(radialAngle / sector + 0.5) - 0.5) * sector;
        rotated = float2(cos(folded), sin(folded)) * radius;
    } else if (styleMode == 3) {
        float swirl = (0.35 + bass * 0.9) * radius * radius;
        float cs = cos(swirl), sn = sin(swirl);
        rotated = float2(rotated.x * cs - rotated.y * sn, rotated.x * sn + rotated.y * cs);
    } else if (styleMode == 4) {
        float2 lattice = fract(rotated * (8.0 + mid * 5.0) + 0.5) - 0.5;
        rotated = mix(rotated, lattice * 0.25, 0.72);
    }
    radius = length(rotated);
    float sectorCount = clamp(orbitFrequency + mid * 4.0, 3.0, 14.0);
    float sectorAngle = 6.2831853 / sectorCount;
    float foldedAngle = abs(fract(radialAngle / sectorAngle + 0.5) - 0.5) * sectorAngle;
    float kaleidoRibbon = 0.5 + 0.5 * sin(foldedAngle * (20.0 + waveScale * 9.0)
        + radius * 42.0 - time * (1.5 + treble * 4.0));
    float2 warped = rotated + float2(
        sin(rotated.y * 18.0 + time * 1.4),
        cos(rotated.x * 16.0 - time * 1.1)) * warp
        * clamp(uniforms.geometry.z, 0.1, 3.0) * (0.5 + bass);
    float petalAngle = atan2(rotated.y, rotated.x);
    float petals = 0.5 + 0.5 * sin(petalAngle * (6.0 + mid * 8.0) + time * (1.0 + treble * 3.0));
    warped += float2(cos(petalAngle), sin(petalAngle))
        * petals * bassKick * (0.018 + warp * 1.5);
    float warpedRadius = length(warped);
    warped = normalize(warped) * pow(max(warpedRadius, 0.001), zoomExponent);
    float2 sampleUV = (warped * echoZoom) + 0.5 + pixelTranslate;
    sampleUV += float2(sin(sampleUV.y * 18.0 + time * 1.7),
        cos(sampleUV.x * 16.0 - time * 1.2)) * perPixelWarp * (0.006 + bass * 0.012);
    sampleUV += float2(pixelEquationValue, -pixelEquationValue)
        * (0.004 * perPixelStateEnabled + perPixelWarp * 0.026);
    sampleUV = mix(sampleUV, fract(sampleUV), clamp(uniforms.specials.w, 0.0, 1.0));
    float mirrorAmount = clamp(uniforms.effects2.y, 0.0, 1.0) * advancedFeatures;
    float2 mirroredSampleUV = float2(abs(sampleUV.x * 2.0 - 1.0), sampleUV.y);
    sampleUV = mix(sampleUV, mirroredSampleUV, mirrorAmount);
    int echoOrientation = advancedFeatures > 0.5
        ? int(clamp(floor(uniforms.effects2.z + 0.5), 0.0, 3.0)) : 0;
    if (echoOrientation == 1) {
        sampleUV = float2(1.0 - sampleUV.y, sampleUV.x);
    } else if (echoOrientation == 2) {
        sampleUV = float2(1.0 - sampleUV.x, 1.0 - sampleUV.y);
    } else if (echoOrientation == 3) {
        sampleUV = float2(sampleUV.y, 1.0 - sampleUV.x);
    }
    float2 echoVector = float2(cos(time * 0.7), sin(time * 0.9))
        * (0.006 + mid * 0.018 + abs(rotation) * 0.002);
    float3 feedbackCenter = previousFrame.sample(frameSampler, sampleUV).rgb;
    float3 feedbackA = previousFrame.sample(frameSampler, sampleUV + echoVector).rgb;
    float3 feedbackB = previousFrame.sample(frameSampler, sampleUV - echoVector * 1.35).rgb;
    float echoWeight = mix(0.10, 0.34, echoAlpha);
    float3 feedback = (feedbackCenter * (1.0 - echoWeight * 2.0)
        + feedbackA * echoWeight + feedbackB * echoWeight) * decay;
    if (uniforms.textureInput.x > 0.5) {
        float textureStrength = clamp(uniforms.textureInput.y, 0.0, 1.0);
        float3 importedTexture = userTexture.sample(frameSampler, fract(sampleUV)).rgb;
        float textureFeedbackAmount = 0.10
            + clamp(uniforms.advanced.w * 0.12, 0.0, 0.14)
            + treble * 0.06;
        float3 textureFeedback = feedback * (0.58 + importedTexture * 0.64)
            + importedTexture * (0.025 + mid * 0.045);
        feedback = mix(feedback, textureFeedback,
            clamp(textureFeedbackAmount * textureStrength, 0.0, 0.28));
    }
    float stereoAmount = clamp(uniforms.specials.z, 0.0, 1.0) * advancedFeatures;
    float2 stereoOffset = float2(0.006 + treble * 0.004, 0.0);
    float3 stereoRed = previousFrame.sample(frameSampler, sampleUV + stereoOffset).rgb;
    float3 stereoBlue = previousFrame.sample(frameSampler, sampleUV - stereoOffset).rgb;
    float3 stereoFeedback = float3(stereoRed.r, feedback.g, stereoBlue.b) * decay;
    feedback = mix(feedback, stereoFeedback, stereoAmount);
    float blur1Request = clamp(max(abs(uniforms.blur1.x), abs(uniforms.blur1.y)), 0.0, 1.0);
    float blur2Request = clamp(max(abs(uniforms.blur2.x), abs(uniforms.blur2.y)), 0.0, 1.0);
    float blur3Request = clamp(max(abs(uniforms.blur3.x), abs(uniforms.blur3.y)), 0.0, 1.0);
    float blurAmount = clamp(max(uniforms.effects.z,
        max(blur1Request, max(blur2Request, blur3Request))), 0.0, 1.0)
        * advancedFeatures;
    float blurRadius = 0.004 + mid * 0.004 + max(blur1Request,
        max(blur2Request, blur3Request)) * 0.014;
    float2 blurOffset = float2(blurRadius, 0.0);
    float2 blurDiagonal = float2(blurRadius * 0.72, blurRadius * 0.72);
    float3 blurredFeedback = (
        previousFrame.sample(frameSampler, sampleUV + blurOffset).rgb
        + previousFrame.sample(frameSampler, sampleUV - blurOffset).rgb
        + previousFrame.sample(frameSampler, sampleUV + blurOffset.yx).rgb
        + previousFrame.sample(frameSampler, sampleUV - blurOffset.yx).rgb
        + previousFrame.sample(frameSampler, sampleUV + blurDiagonal).rgb
        + previousFrame.sample(frameSampler, sampleUV - blurDiagonal).rgb
        + previousFrame.sample(frameSampler, sampleUV + float2(blurDiagonal.x, -blurDiagonal.y)).rgb
        + previousFrame.sample(frameSampler, sampleUV + float2(-blurDiagonal.x, blurDiagonal.y)).rgb
    ) * 0.125 * decay;
    float edgeDistance = min(min(sampleUV.x, sampleUV.y),
        min(1.0 - sampleUV.x, 1.0 - sampleUV.y));
    float blurEdgeFactor = mix(1.0,
        sqrt(clamp(edgeDistance * 4.0, 0.0, 1.0)),
        clamp(uniforms.blur1.z, 0.0, 1.0));
    feedback = mix(feedback, blurredFeedback * blurEdgeFactor, blurAmount * 0.72);

    float ring = 0.5 + 0.5 * sin(radius * (ringFrequency + bass * 18.0)
        - time * (abs(ringSpeed) + mid * 3.0));
    float orbitPattern = 0.5 + 0.5 * sin(radialAngle * orbitFrequency
        - time * (orbitSpeed + treble * 2.0) + radius * 8.0);
    float glow = smoothstep(0.72, 0.0, radius) * (0.35 + treble * 0.65);
    float trebleContour = pow(max(0.0, 0.5 + 0.5 * sin(radius * 96.0
        - time * 7.0)), 5.0) * treble;
    float palettePhase = time * (0.10 + treble * 0.22) + mid * 1.8;
    float3 paletteDrift = float3(
        sin(palettePhase) * 0.08,
        sin(palettePhase + 2.094) * 0.08,
        sin(palettePhase + 4.188) * 0.08);
    float3 audioColor = float3(
        bass * 0.24 + treble * 0.08,
        mid * 0.26 + bass * 0.06,
        treble * 0.34 + mid * 0.10);
    float3 generated = (uniforms.color.rgb + paletteDrift) * (0.60 + ring * 0.48)
        + audioColor + glow + trebleContour * float3(0.22, 0.32, 0.55)
        + petals * bassKick * float3(0.10, 0.16, 0.22)
        + kaleidoRibbon * (0.06 + midPulse * 0.16) * float3(0.18, 0.10, 0.24)
        + orbitPattern * (0.04 + treble * 0.12) * float3(0.12, 0.20, 0.16);
    float vectorPhase = radialAngle * 18.0 + radius * 24.0
        - time * (2.0 + mid * 3.0);
    float vectorStreaks = pow(max(0.0, 0.5 + 0.5 * sin(vectorPhase)), 14.0)
        * clamp(uniforms.specials.y, 0.0, 1.0) * (0.25 + treble * 0.75);
    generated += vectorStreaks * float3(0.16, 0.28, 0.48);
    float motionEnabled = clamp(uniforms.specials.y, 0.0, 1.0)
        * clamp(uniforms.frameExtras.w, 0.0, 1.0) * advancedFeatures;
    float motionCountX = max(uniforms.motionVectors.x, 1.0);
    float motionCountY = max(uniforms.motionVectors.y, 1.0);
    float2 motionCell = fract(float2(in.uv.x * motionCountX + uniforms.motionVectors.z,
        in.uv.y * motionCountY - uniforms.motionVectors.w)) - 0.5;
    float2 motionDirection = normalize(float2(
        cos(time * 0.35 + uniforms.motionVectors.z * 2.0),
        sin(time * 0.29 + uniforms.motionVectors.w * 2.0)));
    float2 motionNormal = float2(-motionDirection.y, motionDirection.x);
    float motionLine = smoothstep(0.018 + uniforms.motionVectorColor.x * 0.018, 0.0,
        abs(dot(motionCell, motionNormal)));
    float motionTip = smoothstep(0.42, 0.0, abs(dot(motionCell, motionDirection)));
    float3 motionColor = uniforms.motionVectorColor.yzw;
    generated += (motionLine * (0.32 + motionTip * 0.68)
        * (0.18 + uniforms.motionVectorColor.x * 0.72)
        * motionColor * motionEnabled);
    float centerDarken = clamp(uniforms.specials.x, 0.0, 1.0)
        * smoothstep(0.34, 0.0, radius);
    generated *= 1.0 - centerDarken * 0.72;
    float frameEdgeDistance = min(min(in.uv.x, in.uv.y),
        min(1.0 - in.uv.x, 1.0 - in.uv.y));
    float innerBorderWidth = clamp(abs(uniforms.innerShape.x), 0.0, 0.5);
    float outerBorderWidth = clamp(abs(uniforms.outerShape.x), 0.0, 0.5);
    float innerBorder = innerBorderWidth > 0.0001
        ? 1.0 - smoothstep(innerBorderWidth * 0.55, innerBorderWidth, frameEdgeDistance)
        : 0.0;
    float outerBorder = outerBorderWidth > 0.0001
        ? 1.0 - smoothstep(outerBorderWidth * 0.55, outerBorderWidth, frameEdgeDistance)
        : 0.0;
    generated += innerBorder * uniforms.innerShapeColor.rgb * uniforms.innerShapeColor.a;
    generated += outerBorder * uniforms.outerShapeColor.rgb * uniforms.outerShapeColor.a;
    if (styleMode == 1) {
        float tunnelEdge = smoothstep(0.018, 0.0, abs(radius - (0.18 + bass * 0.12)));
        float tunnelBands = pow(max(0.0, 0.5 + 0.5 * sin(1.0 / max(radius, 0.018) * 0.22
            - time * (1.4 + bass * 2.0))), 7.0);
        float tunnelSpokes = pow(max(0.0, cos(radialAngle * 12.0 + time * 0.8)), 18.0);
        generated += tunnelEdge * (0.38 + treble * 0.52)
            + (tunnelBands * 0.42 + tunnelSpokes * 0.22) * float3(0.12, 0.24, 0.48);
    } else if (styleMode == 2) {
        float sectors = max(4.0, floor(orbitFrequency + 3.0));
        float sectorWidth = 6.2831853 / sectors;
        float folded = abs(fract(radialAngle / sectorWidth + 0.5) - 0.5) * sectorWidth;
        float fan = smoothstep(0.075, 0.0, folded) * smoothstep(0.95, 0.08, radius);
        float fanRipple = 0.5 + 0.5 * sin(radius * 54.0 - time * 2.0 + folded * 18.0);
        generated += (fan * (0.62 + treble * 0.38) + fanRipple * 0.18)
            * float3(0.04, 0.48, 0.30);
    } else if (styleMode == 3) {
        float spiral = radialAngle * 5.0 + radius * 30.0 - time * (1.2 + mid * 2.0);
        float spiralLine = pow(max(0.0, 0.5 + 0.5 * cos(spiral)), 12.0);
        float spiralGlow = smoothstep(0.9, 0.05, radius) * spiralLine;
        generated += spiralGlow * float3(0.72 + treble * 0.25, 0.16 + mid * 0.28, 0.03);
    } else if (styleMode == 4) {
        float2 grid = abs(fract(in.uv * (9.0 + bass * 2.0)) - 0.5);
        float gridLine = smoothstep(0.024, 0.0, min(grid.x, grid.y));
        float gridPulse = 0.5 + 0.5 * sin((in.uv.x + in.uv.y) * 30.0 - time * 1.6);
        float gridStrength = 0.10 + mid * 0.16 + treble * 0.10;
        generated += gridLine * gridStrength * (0.60 + gridPulse * 0.40)
            * float3(0.14 + bass * 0.08, 0.28 + mid * 0.18, 0.62 + treble * 0.20);
    }
    float blend = clamp((waveAlpha + bass * 0.20 + midPulse * 0.08
        + uniforms.wave.z * 0.12) * uniforms.stages.x, 0.0, 1.0);
    float compositeMode = clamp(uniforms.advanced.x, 0.0, 3.0);
    float3 composite = mix(feedback, generated, blend);
    if (compositeMode > 0.5 && compositeMode < 1.5) {
        composite = min(feedback + generated * blend, 1.0);
    } else if (compositeMode >= 1.5 && compositeMode < 2.5) {
        composite = mix(feedback, feedback * generated, blend);
    } else if (compositeMode >= 2.5) {
        float3 screen = 1.0 - (1.0 - feedback) * (1.0 - generated);
        composite = mix(feedback, screen, blend);
    }
    if (uniforms.effects.w > 0.5) {
        composite = 1.0 - (1.0 - composite) * (1.0 - composite);
    }
    if (uniforms.effects2.x > 0.5) {
        composite *= composite;
    }
    if (uniforms.effects.y > 0.5) {
        composite = clamp(2.0 * composite * (1.0 - composite), 0.0, 1.0);
    }
    if (uniforms.effects.x > 0.5) {
        composite = 1.0 - composite;
    }
    return float4(composite, 1.0);
}

fragment float4 projectmd_volumetric_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    texture2d<float> spectrumHistory [[texture(3)]],
    texture2d<float> stereoWaveform [[texture(5)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.32, 1.0, advancedFeatures);
    float spectrumBand = spectrumSamples.sample(frameSampler, in.uv).r;
    float stereoDifference = stereoWaveform.sample(frameSampler, in.uv).r
        - stereoWaveform.sample(frameSampler, in.uv).g;
    float spectralTrail = spectrumHistory.sample(frameSampler,
        float2(clamp(in.uv.x, 0.0, 1.0), clamp(0.34 + in.uv.y * 0.5, 0.0, 1.0))).r;
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float3 rayOrigin = float3(centered * 1.25, -1.1);
    float3 rayDirection = normalize(float3(centered * 0.52, 1.0));
    float3 color = float3(0.0);
    float transmittance = 1.0;
    for (int stepIndex = 0; stepIndex < 16; stepIndex++) {
        float distanceAlongRay = 0.045 + float(stepIndex) * 0.127;
        float3 point = rayOrigin + rayDirection * distanceAlongRay;
        float twist = time * (0.16 + uniforms.style.y * 0.08)
            + point.z * (1.8 + mid * 1.2 + uniforms.style.y * 0.6)
            + stereoDifference * 0.22;
        float cs = cos(twist), sn = sin(twist);
        float2 twisted = float2(point.x * cs - point.y * sn, point.x * sn + point.y * cs);
        float shell = exp(-length(twisted) * (2.5 - bass * 0.9));
        float bands = 0.5 + 0.5 * sin(point.z * 9.0 - time * (1.6 + bass * 2.0)
            + twisted.x * 7.0 + twisted.y * 5.0);
        float wisps = 0.5 + 0.5 * sin(twisted.x * 18.0 + time * 1.3)
            * cos(twisted.y * 16.0 - time * 0.9);
        float density = shell * (0.10 + bands * 0.14 * familyFeatureStrength
            + wisps * treble * 0.15 * familyFeatureStrength
            + spectrumBand * 0.10 + spectralTrail * 0.08);
        float3 sampleColor = float3(
            0.14 + treble * 0.34,
            0.16 + mid * 0.36,
            0.28 + bass * 0.52);
        color += sampleColor * density * transmittance;
        transmittance *= 1.0 - density * 0.18;
    }
    float3 previous = previousFrame.sample(frameSampler, in.uv).rgb * (0.05 + transmittance * 0.08);
    color += previous;
    return float4(projectmd_apply_effects(min(color * (1.0 + familyFeatureStrength * 0.55), 1.0), uniforms), 1.0);
}

fragment float4 projectmd_plasma_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    texture2d<float> spectrumHistory [[texture(3)]],
    texture2d<float> stereoWaveform [[texture(5)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.35, 1.0, advancedFeatures);
    float spectrumBand = spectrumSamples.sample(frameSampler, in.uv).r;
    float stereoDifference = stereoWaveform.sample(frameSampler, in.uv).r
        - stereoWaveform.sample(frameSampler, in.uv).g;
    float spectralTrail = spectrumHistory.sample(frameSampler,
        float2(clamp(in.uv.x, 0.0, 1.0), clamp(0.25 + in.uv.y * 0.55, 0.0, 1.0))).r;
    float2 point = (in.uv - 0.5) * float2(1.0, 0.62);
    point.x += stereoDifference * 0.035;
    float field = 0.0;
    float energy = 1.0;
    for (int octave = 0; octave < 6; octave++) {
        point = abs(point) / max(dot(point, point), 0.18) - float2(0.74, 0.46);
        float radius = length(point);
        float waves = sin(point.x * (3.0 + float(octave)) + time * (0.8 + bass * 1.8))
            + cos(point.y * (4.0 + float(octave)) - time * (0.6 + mid * 1.4));
        field += abs(waves) * energy / (1.0 + radius * 1.7);
        energy *= 0.58;
    }
    float contour = 0.5 + 0.5 * sin(field * (4.0 + treble * 5.0 + spectrumBand * 4.0
        + spectralTrail * 3.0)
        - time * 1.2);
    float3 plasmaColor = float3(
        0.10 + contour * 0.34 + treble * 0.18,
        0.08 + (1.0 - contour) * 0.40 + mid * 0.20,
        0.22 + field * 0.10 + bass * 0.30);
    float3 feedback = previousFrame.sample(frameSampler, in.uv).rgb * 0.16;
    return float4(projectmd_apply_effects(min(feedback + plasmaColor
        * (0.22 + field * 0.04 + familyFeatureStrength * 0.38), 1.0), uniforms), 1.0);
}

fragment float4 projectmd_vector_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    texture2d<float> stereoWaveform [[texture(5)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.35, 1.0, advancedFeatures);
    float spectrumBand = spectrumSamples.sample(frameSampler, in.uv).r;
    float stereoDifference = stereoWaveform.sample(frameSampler, in.uv).r
        - stereoWaveform.sample(frameSampler, in.uv).g;
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float3 base = previousFrame.sample(frameSampler, in.uv).rgb * 0.42;
    float3 lines = float3(0.0);
    for (int trace = 0; trace < 3; trace++) {
        float tracePhase = time * (1.1 + float(trace) * 0.43 + uniforms.style.y * 0.3)
            + float(trace) * (2.1 + uniforms.style.y * 1.4);
        float traceBand = trace == 0 ? bass : (trace == 1 ? mid : treble);
        float frequency = 5.0 + float(trace) * 3.0 + traceBand * 7.0
            + spectrumBand * (2.0 + float(trace));
        frequency += uniforms.family.w * (2.0 + float(trace));
        float wave = sin(centered.x * frequency * 6.2831853 + tracePhase)
            * (0.045 + traceBand * 0.16);
        wave += sin(centered.x * (frequency * 2.3) - tracePhase * 0.7)
            * (0.014 + traceBand * 0.045);
        float targetY = (float(trace) - 1.0) * 0.22 + wave
            + stereoDifference * (float(trace) - 1.0) * 0.035;
        float lineDistance = abs(centered.y - targetY);
        float line = smoothstep(0.012 + traceBand * 0.012, 0.0, lineDistance);
        float3 lineColor = trace == 0
            ? float3(0.22, 0.38 + bass * 0.3, 0.72)
            : (trace == 1 ? float3(0.22, 0.72, 0.42) : float3(0.72, 0.34, 0.24));
        lines += line * lineColor * (0.55 + traceBand * 1.4);
    }
    float radius = length(centered);
    float angle = atan2(centered.y, centered.x);
    float radialWave = sin(angle * 18.0 - time * 1.7) * (0.02 + treble * 0.10)
        + sin(angle * 7.0 + time * 0.9) * (0.014 + mid * 0.06);
    float radialLine = smoothstep(0.014 + bass * 0.012, 0.0,
        abs(radius - (0.24 + radialWave + bass * 0.08)));
    lines += radialLine * float3(0.34 + treble * 0.35, 0.18 + mid * 0.28, 0.65);
    float spoke = pow(max(0.0, 0.5 + 0.5 * cos(angle * (12.0 + mid * 8.0) + time)), 20.0);
    lines += spoke * smoothstep(0.78, 0.02, radius) * float3(0.25, 0.30, 0.54) * (0.4 + treble);
    for (int bar = 0; bar < 12; bar++) {
        float barX = (float(bar) - 5.5) / 12.0;
        float barLevel = 0.035 + (bass * (1.0 - float(bar) / 18.0)
            + mid * 0.6 + treble * float(bar) / 20.0) * 0.12;
        float barMask = step(abs(centered.x - barX), 0.012)
            * step(abs(centered.y - 0.40), barLevel);
        lines += barMask * float3(0.20 + treble * 0.32, 0.42 + mid * 0.32, 0.58 + bass * 0.3);
    }
    return float4(projectmd_apply_effects(min(base + lines * familyFeatureStrength, 1.0), uniforms), 1.0);
}

fragment float4 projectmd_primitives_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    texture2d<float> stereoWaveform [[texture(5)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.28, 1.0, advancedFeatures);
    float spectrumBand = spectrumSamples.sample(frameSampler, in.uv).r;
    float stereoDifference = stereoWaveform.sample(frameSampler, in.uv).r
        - stereoWaveform.sample(frameSampler, in.uv).g;
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float3 base = previousFrame.sample(frameSampler, in.uv).rgb * (0.24 + bass * 0.04);
    float3 shapes = float3(0.0);
    for (int objectIndex = 0; objectIndex < 6; objectIndex++) {
        float object = float(objectIndex);
        float seed = object * 1.731;
        float orbit = time * (0.18 + object * 0.035 + uniforms.style.y * 0.08) + seed;
        float2 center = float2(cos(orbit * (1.13 + uniforms.style.y * 0.3)), sin(orbit * 0.87))
            * (0.10 + object * 0.045 + bass * 0.035);
        center.x += stereoDifference * (0.018 + object * 0.004);
        float rotation = time * (0.32 + object * 0.10) * (objectIndex % 2 == 0 ? 1.0 : -1.0);
        float cs = cos(rotation), sn = sin(rotation);
        float2 local = centered - center;
        local = float2(local.x * cs + local.y * sn, -local.x * sn + local.y * cs);
        float localRadius = length(local);
        float localAngle = atan2(local.y, local.x);
        int sides = 3 + (objectIndex % 4);
        float sector = 6.2831853 / float(sides);
        float folded = abs(fract(localAngle / sector + 0.5) - 0.5) * sector;
        float polygonRadius = (0.085 + object * 0.012 + bass * 0.055
            + uniforms.family.y * 0.022)
            * cos(3.1415926 / float(sides)) / max(cos(folded), 0.2);
        float vertexPulse = sin(localAngle * float(sides) + time * 1.8 + object)
            * (0.008 + mid * 0.025 + treble * 0.012 + spectrumBand * 0.018);
        polygonRadius += vertexPulse;
        float edge = smoothstep(0.012 + treble * 0.008, 0.0,
            abs(localRadius - polygonRadius));
        float inside = 1.0 - step(polygonRadius, localRadius);
        float fill = inside * (0.04 + bass * 0.08 * familyFeatureStrength);
        float outline = edge * (0.24 + treble * 0.36 * familyFeatureStrength);
        float3 objectColor = float3(
            0.12 + treble * 0.32 + object * 0.012,
            0.18 + mid * 0.30,
            0.28 + bass * 0.45);
        shapes += objectColor * (fill + outline);
    }
    float2 grid = abs(fract(centered * (8.0 + treble * 5.0)) - 0.5);
    float gridLines = smoothstep(0.035, 0.0, min(grid.x, grid.y))
        * (0.04 + mid * 0.08 * familyFeatureStrength);
    shapes += gridLines * float3(0.16, 0.20, 0.28);
    return float4(projectmd_apply_effects(min(base + shapes, 1.0), uniforms), 1.0);
}

fragment float4 projectmd_tunnel_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    texture2d<float> stereoWaveform [[texture(5)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.35, 1.0, advancedFeatures);
    float spectrumBand = spectrumSamples.sample(frameSampler, in.uv).r;
    float stereoDifference = stereoWaveform.sample(frameSampler, in.uv).r
        - stereoWaveform.sample(frameSampler, in.uv).g;
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float radius = length(centered);
    float angle = atan2(centered.y, centered.x);
    float2 cameraDrift = float2(sin(time * 0.42), cos(time * 0.31))
        * (0.025 + bass * 0.04);
    cameraDrift.x += stereoDifference * 0.04;
    float2 feedbackUV = centered - cameraDrift;
    float feedbackRadius = length(feedbackUV);
    float feedbackAngle = atan2(feedbackUV.y, feedbackUV.x);
    feedbackUV = float2(cos(feedbackAngle + 0.012 * sin(time)), sin(feedbackAngle + 0.012 * sin(time)))
        * pow(max(feedbackRadius, 0.001), 1.0 + bass * 0.05) + 0.5;
    float3 trails = previousFrame.sample(frameSampler, feedbackUV).rgb * (0.36 + bass * 0.06);
    float3 tunnel = float3(0.0);
    float depthSpeed = 0.07 + bass * 0.11 + mid * 0.05
        + uniforms.family.y * 0.08;
    for (int layer = 0; layer < 14; layer++) {
        float layerSeed = float(layer) * 0.071;
        float depth = fract(float(layer) / 14.0 + time * depthSpeed + layerSeed);
        float perspective = 0.035 + depth * 0.92;
        float twist = time * (0.12 + mid * 0.24 + uniforms.style.y * 0.35)
            + depth * (1.6 + treble * 1.8 + uniforms.style.y * 1.1);
        float ringRadius = perspective * (0.84 + bass * 0.16
            + spectrumBand * 0.10 + uniforms.family.z * 0.08);
        float ringDistance = abs(radius - ringRadius);
        float ringWidth = 0.004 + (1.0 - depth) * 0.012 + bass * 0.006;
        float ringGlow = smoothstep(ringWidth, 0.0, ringDistance)
            * (1.0 - depth * 0.58) * familyFeatureStrength;
        float spokePhase = angle + twist;
        float spokes = pow(max(0.0, 0.5 + 0.5 * cos(spokePhase * (6.0 + float(layer % 4)) )), 18.0);
        float3 layerColor = float3(
            0.11 + treble * 0.28,
            0.16 + mid * 0.35,
            0.24 + bass * 0.48);
        tunnel += layerColor * (ringGlow * (0.28 + treble * 0.48) + spokes * ringGlow * 0.55);
    }
    float corridor = smoothstep(0.022, 0.0, abs(fract(angle * 6.0 / 6.2831853 + time * 0.08) - 0.5) - 0.44);
    corridor *= smoothstep(0.95, 0.05, radius) * (0.12 + treble * 0.38);
    tunnel += corridor * float3(0.16, 0.22, 0.35);
    float vanishingPoint = exp(-dot(centered - cameraDrift, centered - cameraDrift)
        / (0.004 + bass * 0.018));
    tunnel += vanishingPoint * float3(0.24 + treble * 0.22, 0.18 + mid * 0.20, 0.26 + bass * 0.32);
    return float4(projectmd_apply_effects(min(trails + tunnel * (0.70 + familyFeatureStrength * 0.65), 1.0), uniforms), 1.0);
}

fragment float4 projectmd_particle_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    texture2d<float> stereoWaveform [[texture(5)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.35, 1.0, advancedFeatures);
    float spectrumBand = spectrumSamples.sample(frameSampler, in.uv).r;
    float stereoDifference = stereoWaveform.sample(frameSampler, in.uv).r
        - stereoWaveform.sample(frameSampler, in.uv).g;
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float2 trailUV = in.uv + float2(sin(time * 0.31), cos(time * 0.23))
        * (0.003 + mid * 0.01);
    float3 trails = previousFrame.sample(frameSampler, trailUV).rgb * (0.72 + bass * 0.12);
    float3 particles = float3(0.0);
    for (int index = 0; index < 28; index++) {
        float seed = float(index) * 12.9898;
        float randomA = fract(sin(seed) * 43758.5453);
        float randomB = fract(sin(seed + 4.17) * 19231.113);
        float speed = 0.12 + randomA * 0.34 + bass * 0.28
            + uniforms.family.x * 0.22;
        float age = fract(time * speed * (0.15 + uniforms.style.y * 0.08) + randomB);
        float angle = randomA * 6.2831853 + time * (0.18 + randomB * 0.42);
        float radius = 0.04 + age * (0.64 + bass * 0.22);
        radius += sin(time * (1.4 + randomA * 2.0) + float(index))
            * (0.012 + mid * 0.028);
        float2 point = float2(cos(angle), sin(angle)) * radius;
        point.x *= 1.0 + sin(time * 0.6 + randomB * 5.0) * 0.24;
        point.y += stereoDifference * (0.012 + randomB * 0.01);
        point.y *= 0.72 + treble * 0.22;
        float size = (0.003 + (1.0 - age) * 0.018) * (1.0 + bass * 1.8
            + spectrumBand * 0.9 + uniforms.family.x * 0.45);
        float distanceSquared = dot(centered - point, centered - point);
        float glow = exp(-distanceSquared / max(size * size, 0.00001));
        float3 particleColor = float3(
            0.22 + treble * 0.48,
            0.18 + mid * 0.46,
            0.30 + bass * 0.55);
        particles += glow * particleColor * (0.35 + (1.0 - age) * 0.95);
    }
    float core = exp(-dot(centered, centered) / (0.018 + bass * 0.025));
    particles += core * float3(0.22 + treble * 0.3,
        0.15 + mid * 0.25, 0.28 + bass * 0.35);
    return float4(projectmd_apply_effects(min(trails * 0.55
        + particles * familyFeatureStrength, 1.0), uniforms), 1.0);
}

fragment float4 projectmd_kaleidoscope_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.35, 1.0, advancedFeatures);
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float radius = length(centered);
    float angle = atan2(centered.y, centered.x) + time * (0.08 + mid * 0.2);
    float sector = 6.2831853 / (6.0 + floor(uniforms.style.y * 5.0));
    float foldedAngle = abs(fract(angle / sector + 0.5) - 0.5) * sector;
    float2 folded = float2(cos(foldedAngle), sin(foldedAngle)) * radius;
    float2 sampleUV = folded + 0.5 + float2(uniforms.center.z, uniforms.center.w);
    float3 feedback = previousFrame.sample(frameSampler, sampleUV).rgb * (0.72 + bass * 0.14);
    float radial = 0.5 + 0.5 * sin(radius * (30.0 + uniforms.family.w * 18.0 * familyFeatureStrength) - time * (1.0 + treble * familyFeatureStrength));
    float mirror = smoothstep(0.06 * familyFeatureStrength, 0.0, abs(foldedAngle - sector * 0.5));
    float3 color = float3(0.12 + treble * 0.34, 0.18 + mid * 0.30, 0.32 + bass * 0.42);
    return float4(projectmd_apply_effects(min(feedback + color * (radial * 0.14 + mirror * 0.12) * familyFeatureStrength, 1.0), uniforms), 1.0);
}

fragment float4 projectmd_ribbon_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.35, 1.0, advancedFeatures);
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float3 ribbons = float3(0.0);
    for (int index = 0; index < 6; index++) {
        float band = float(index);
        float phase = time * (0.45 + band * 0.08 + uniforms.style.y * 0.12)
            + band * (1.7 + uniforms.style.y * 0.8);
        float targetY = (band - 2.5) * 0.16
            + sin(centered.x * (4.0 + band + uniforms.family.w * 4.0) + phase)
            * (0.055 + bass * 0.05 * familyFeatureStrength + mid * 0.025 * familyFeatureStrength);
        float thickness = 0.008 + treble * 0.01 * familyFeatureStrength;
        float line = smoothstep(thickness, 0.0, abs(centered.y - targetY));
        float3 color = float3(0.16 + treble * 0.32 + band * 0.015,
            0.24 + mid * 0.36, 0.32 + bass * 0.42);
        ribbons += line * color * (0.45 + treble * 0.65);
    }
    float3 feedback = previousFrame.sample(frameSampler, in.uv).rgb * (0.70 + bass * 0.12);
    return float4(projectmd_apply_effects(min(feedback + ribbons * familyFeatureStrength, 1.0), uniforms), 1.0);
}

fragment float4 projectmd_starfield_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.35, 1.0, advancedFeatures);
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float3 stars = float3(0.0);
    for (int index = 0; index < 48; index++) {
        float seed = float(index);
        float randomA = fract(sin(seed * 12.9898) * 43758.5453);
        float randomB = fract(sin(seed * 78.233 + 4.17) * 19231.113);
        float depth = fract(randomA + time * (0.025 + uniforms.family.x * 0.08 + uniforms.style.y * 0.04));
        float perspective = 0.025 + depth * 0.86;
        float angle = randomB * 6.2831853 + time * (0.04 + mid * 0.12);
        float2 point = float2(cos(angle), sin(angle)) * perspective;
        point.x *= 1.0 + sin(time * 0.4 + randomB) * 0.08;
        float size = (0.0015 + (1.0 - depth) * 0.012 * familyFeatureStrength)
            * (1.0 + bass * 1.8 * familyFeatureStrength);
        float glow = exp(-dot(centered - point, centered - point) / max(size * size, 0.00001));
        stars += glow * float3(0.20 + treble * 0.55, 0.28 + mid * 0.42, 0.45 + bass * 0.48);
    }
    float3 feedback = previousFrame.sample(frameSampler, in.uv).rgb * 0.68;
    return float4(projectmd_apply_effects(min(feedback + stars * 0.22 * familyFeatureStrength, 1.0), uniforms), 1.0);
}

inline float projectmd_box_distance(float3 point, float3 bounds) {
    float3 outside = max(abs(point) - bounds, 0.0);
    return length(outside) + min(max(abs(point.x) - bounds.x,
        max(abs(point.y) - bounds.y, abs(point.z) - bounds.z)), 0.0);
}

fragment float4 projectmd_depth_mesh_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    texture2d<float> stereoWaveform [[texture(5)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    float familyFeatureStrength = mix(0.35, 1.0, advancedFeatures);
    float spectrumBand = spectrumSamples.sample(frameSampler, in.uv).r;
    float stereoDifference = stereoWaveform.sample(frameSampler, in.uv).r
        - stereoWaveform.sample(frameSampler, in.uv).g;
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float3 rayOrigin = float3(centered * 1.15, -2.4);
    float3 rayDirection = normalize(float3(centered * 0.42, 1.0));
    float3 color = float3(0.0);
    float transmittance = 1.0;
    float cameraAngle = time * (0.12 + uniforms.style.y * 0.08) + stereoDifference * 0.3;
    for (int stepIndex = 0; stepIndex < 14; stepIndex++) {
        float depth = 0.18 + float(stepIndex) * 0.18;
        float3 point = rayOrigin + rayDirection * depth;
        float cs = cos(cameraAngle + depth * 0.22);
        float sn = sin(cameraAngle + depth * 0.22);
        point = float3(point.x * cs - point.z * sn, point.y,
            point.x * sn + point.z * cs);
        float cell = 0.72 + uniforms.style.y * 0.24;
        point.xz = (fract((point.xz + cell * 0.5) / cell) - 0.5) * cell;
        point.y += sin(time * 0.55 + depth * 1.8) * (0.04 + mid * 0.08);
        float3 bounds = float3(0.13 + bass * 0.08, 0.13 + mid * 0.08,
            0.13 + treble * 0.08);
        float distanceToMesh = projectmd_box_distance(point, bounds);
        float edge = exp(-abs(distanceToMesh) * (24.0 + spectrumBand * 18.0 * familyFeatureStrength));
        float face = smoothstep(0.035, 0.0, abs(distanceToMesh))
            * (0.10 + bass * 0.28 * familyFeatureStrength);
        float3 meshColor = float3(0.14 + treble * 0.38,
            0.22 + mid * 0.40, 0.42 + bass * 0.42);
        color += meshColor * (edge * (0.12 + treble * 0.62 * familyFeatureStrength) + face)
            * transmittance;
        transmittance *= 0.88 - edge * 0.08;
    }
    float3 feedback = previousFrame.sample(frameSampler, in.uv).rgb
        * (0.28 + transmittance * 0.22);
    return float4(projectmd_apply_effects(min(feedback + color * familyFeatureStrength, 1.0), uniforms), 1.0);
}

// Ten new visual styles share a bounded procedural family so the test build
// can review ten genuinely different color/shape treatments without pulling
// the full human preset catalog into the picker.
fragment float4 projectmd_batch_styles_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> waveformSamples [[texture(1)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    int mode = int(clamp(floor(uniforms.style.x + 0.5), 21.0, 40.0));
    float2 p = (in.uv - 0.5) * float2(1.0, 0.62);
    float radius = length(p);
    float angle = atan2(p.y, p.x);
    float sample = 0.5 + 0.5 * sin(angle * 2.0 + time * 0.12);
    sample = waveformSamples.sample(frameSampler, float2(sample, 0.5)).r;
    float spectrum = spectrumSamples.sample(frameSampler, float2(fract(radius * 1.7), 0.5)).r;
    float3 previous = previousFrame.sample(frameSampler, fract(in.uv + float2(0.004 * sin(time), 0.003 * cos(time)))).rgb * 0.38;
    float3 color = float3(0.0);

    if (mode == 21) {
        float petals = 7.0 + floor(treble * 4.0);
        float folded = abs(fract(angle / (6.2831853 / petals) + 0.5) - 0.5);
        float bloom = 0.5 + 0.5 * sin(folded * petals * 18.0 + radius * 24.0 - time * 1.4);
        float edge = smoothstep(0.045, 0.0, abs(radius - (0.20 + sample * 0.30 + bloom * 0.05)));
        color = float3(0.35 + treble * 0.35, 0.08 + mid * 0.40, 0.48 + bass * 0.45) * (edge + bloom * 0.10);
    } else if (mode == 22) {
        float helix = sin(angle * 3.0 + radius * 35.0 - time * (2.0 + mid * 2.0));
        float line = smoothstep(0.18, 0.0, abs(helix)) * smoothstep(0.95, 0.04, radius);
        color = line * float3(0.04 + bass * 0.22, 0.30 + mid * 0.46, 0.65 + treble * 0.30);
    } else if (mode == 23) {
        float2 grid = abs(fract(p * (8.0 + bass * 5.0) + time * 0.04) - 0.5);
        float lines = smoothstep(0.055, 0.0, min(grid.x, grid.y));
        float flow = 0.5 + 0.5 * sin(radius * 25.0 - angle * 4.0 - time);
        color = lines * (0.22 + flow * 0.35) * float3(0.05 + bass * 0.24, 0.42 + mid * 0.34, 0.22 + treble * 0.40);
    } else if (mode == 24) {
        float cometAngle = time * 0.45 + bass * 0.5;
        float2 comet = float2(cos(cometAngle), sin(cometAngle)) * (0.22 + bass * 0.12);
        float glow = exp(-dot(p - comet, p - comet) / (0.006 + treble * 0.012));
        float tail = exp(-abs(cross(float3(p, 0), float3(comet, 0)).z) / 0.035) * smoothstep(0.8, 0.05, dot(p, comet));
        color = (glow + tail * 0.55) * float3(0.80 + treble * 0.18, 0.18 + mid * 0.38, 0.03 + bass * 0.25);
    } else if (mode == 25) {
        float petal = 0.5 + 0.5 * sin(angle * 9.0 + time * 0.8 + radius * 16.0);
        float ring = smoothstep(0.04, 0.0, abs(radius - (0.16 + petal * (0.25 + bass * 0.12))));
        color = ring * float3(0.62 + treble * 0.25, 0.06 + mid * 0.35, 0.36 + bass * 0.48);
    } else if (mode == 26) {
        float shard = abs(sin(p.x * 18.0 + p.y * 7.0 + time)) + abs(cos(p.y * 21.0 - p.x * 5.0 - time * 0.7));
        float facets = smoothstep(0.55, 0.0, abs(shard - (0.8 + sample * 0.8)));
        color = facets * float3(0.10 + treble * 0.22, 0.36 + mid * 0.42, 0.70 + bass * 0.25);
    } else if (mode == 27) {
        for (int threadIndex = 0; threadIndex < 5; threadIndex++) {
            float t = float(threadIndex);
            float curve = (t - 2.0) * 0.13 + sin(p.x * (5.0 + t) + time * (0.6 + t * 0.1)) * (0.07 + mid * 0.05);
            float line = smoothstep(0.028 + treble * 0.01, 0.0, abs(p.y - curve));
            color += line * float3(0.06 + bass * 0.20 + t * 0.03, 0.38 + mid * 0.36, 0.22 + treble * 0.48);
        }
    } else if (mode == 28) {
        float rings = 0.5 + 0.5 * sin(radius * (32.0 + bass * 18.0) - time * (2.0 + treble * 2.0));
        float edge = smoothstep(0.18, 0.0, abs(rings - 0.5));
        color = edge * float3(0.76 + treble * 0.18, 0.22 + mid * 0.34, 0.04 + bass * 0.32);
    } else if (mode == 29) {
        float ink = sin(p.x * 8.0 + sin(p.y * 10.0 + time) * 3.0 - time)
            + cos(p.y * 11.0 + sin(p.x * 7.0 - time * 0.8) * 2.0);
        float plume = smoothstep(0.55, 0.0, abs(ink * 0.5));
        color = plume * float3(0.08 + bass * 0.25, 0.10 + mid * 0.25, 0.46 + treble * 0.38);
    } else if (mode == 30) {
        float flare = exp(-radius * radius / (0.02 + bass * 0.05));
        float rays = pow(max(0.0, cos(angle * 8.0 + time * 0.7)), 18.0) * (0.3 + treble);
        float corona = smoothstep(0.72, 0.05, radius) * (0.5 + 0.5 * sin(radius * 30.0 - time * 2.0));
        color = (flare + rays * 0.55 + corona * 0.18) * float3(0.95, 0.28 + mid * 0.4, 0.03 + bass * 0.32);
    } else if (mode == 31) {
        float prism = abs(sin((p.x + p.y) * 15.0 - time * 1.4)) + abs(cos((p.x - p.y) * 12.0 + time));
        float facets = smoothstep(0.45, 0.0, abs(prism - (0.8 + sample * 0.8)));
        color = facets * float3(0.24 + treble * 0.42, 0.20 + mid * 0.35, 0.72 + bass * 0.22);
    } else if (mode == 32) {
        float laceA = sin(p.x * 24.0 + sin(p.y * 8.0 + time) * 4.0);
        float laceB = cos(p.y * 22.0 + cos(p.x * 7.0 - time * 0.8) * 4.0);
        float lace = smoothstep(0.20, 0.0, abs(laceA * laceB));
        color = lace * float3(0.04 + bass * 0.22, 0.62 + mid * 0.28, 0.70 + treble * 0.26);
    } else if (mode == 33) {
        for (int orbit = 0; orbit < 6; orbit++) {
            float o = float(orbit);
            float orbitAngle = time * (0.3 + o * 0.07) + o * 1.047;
            float orbitRadius = 0.10 + o * 0.055 + sample * 0.10;
            float2 point = float2(cos(orbitAngle), sin(orbitAngle)) * orbitRadius;
            float flower = exp(-dot(p - point, p - point) / (0.0015 + bass * 0.004));
            color += flower * float3(0.12 + o * 0.04, 0.42 + mid * 0.30, 0.16 + treble * 0.32);
        }
    } else if (mode == 34) {
        float arches = abs(sin(p.x * 10.0 + time * 0.35)) * (0.5 + 0.5 * cos(p.y * 8.0 - time));
        float pillars = smoothstep(0.18, 0.0, abs(arches - (0.42 + sample * 0.35)));
        float dome = smoothstep(0.03, 0.0, abs(radius - (0.35 + sin(angle * 6.0 + time) * 0.06)));
        color = (pillars + dome) * float3(0.30 + treble * 0.32, 0.12 + mid * 0.40, 0.58 + bass * 0.28);
    } else if (mode == 35) {
        float rain = 0.5 + 0.5 * sin(p.x * 42.0 + sin(p.y * 6.0 + time) * 2.0 - time * 2.0);
        float drops = smoothstep(0.28, 0.0, abs(rain - 0.5)) * smoothstep(0.9, 0.0, abs(p.y + 0.2 * sin(p.x * 8.0 + time)));
        color = drops * float3(0.10 + bass * 0.22, 0.30 + mid * 0.42, 0.72 + treble * 0.25);
    } else if (mode == 36) {
        float foam = sin(p.x * 13.0 + time) * sin(p.y * 14.0 - time * 0.7);
        float bubbles = smoothstep(0.20, 0.0, abs(foam - sample * 0.8));
        color = bubbles * float3(0.58 + treble * 0.24, 0.16 + mid * 0.42, 0.42 + bass * 0.36);
    } else if (mode == 37) {
        float field = sin(radius * 28.0 - angle * 4.0 - time * 1.3 + sample * 3.0);
        float halo = smoothstep(0.22, 0.0, abs(field)) * smoothstep(0.9, 0.05, radius);
        color = halo * float3(0.82 + treble * 0.16, 0.34 + mid * 0.38, 0.06 + bass * 0.28);
    } else if (mode == 38) {
        float storm = sin(p.x * 7.0 + sin(p.y * 9.0 + time) * 4.0)
            + cos(p.y * 8.0 + sin(p.x * 6.0 - time * 0.8) * 3.0);
        float velvet = smoothstep(0.50, 0.0, abs(storm * 0.25));
        color = velvet * float3(0.38 + treble * 0.38, 0.04 + mid * 0.30, 0.48 + bass * 0.40);
    } else if (mode == 39) {
        float2 cell = fract((p + 0.5) * (18.0 + bass * 8.0)) - 0.5;
        float pixel = smoothstep(0.42, 0.10, max(abs(cell.x), abs(cell.y)));
        float nebula = 0.5 + 0.5 * sin(radius * 20.0 - time + angle * 5.0);
        color = pixel * nebula * float3(0.16 + treble * 0.38, 0.22 + mid * 0.32, 0.62 + bass * 0.30);
    } else {
        float tide = sin(p.y * 14.0 + sin(p.x * 5.0 + time) * 3.0 - time * 1.2);
        float crest = smoothstep(0.16, 0.0, abs(tide)) * (0.5 + bass * 0.8);
        float sun = exp(-dot(p - float2(0.22 * cos(time * 0.3), 0.18 * sin(time * 0.4)), p - float2(0.22 * cos(time * 0.3), 0.18 * sin(time * 0.4))) / 0.025);
        color = (crest + sun) * float3(0.92 + treble * 0.08, 0.28 + mid * 0.42, 0.03 + bass * 0.30);
    }
    color += spectrum * (0.04 + bass * 0.08) * float3(0.20, 0.28, 0.48);
    return float4(projectmd_apply_effects(min(previous + color, 1.0), uniforms), 1.0);
}

// A new liquid ribbon family: broad audio-reactive bands flow through the
// frame, twist around a moving vortex, and leave colored feedback trails.
fragment float4 projectmd_liquid_ribbon_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> waveformSamples [[texture(1)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float2 p = (in.uv - 0.5) * float2(1.0, 0.62);
    float2 vortex = float2(sin(time * 0.23), cos(time * 0.19)) * (0.05 + bass * 0.08);
    p -= vortex;
    float radius = length(p);
    float angle = atan2(p.y, p.x);
    float3 previous = previousFrame.sample(frameSampler, fract(in.uv + vortex * 0.018)).rgb * 0.46;
    float3 bands = float3(0.0);
    for (int ribbon = 0; ribbon < 7; ribbon++) {
        float index = float(ribbon);
        float phase = time * (0.42 + index * 0.035) + index * 0.91;
        float samplePosition = 0.5 + 0.5 * sin(angle * (1.0 + fmod(index, 3.0)) + phase * 0.17);
        float sample = waveformSamples.sample(frameSampler, float2(samplePosition, 0.5)).r;
        float wave = sin(p.x * (4.0 + index * 0.8) + phase + sample * 2.4);
        float targetY = (index - 3.0) * 0.105 + wave * (0.045 + mid * 0.06)
            + sin(radius * 8.0 - phase * 0.8) * (0.018 + bass * 0.035);
        float line = smoothstep(0.026 + treble * 0.014, 0.0, abs(p.y - targetY));
        float glow = smoothstep(0.11, 0.0, abs(p.y - targetY));
        float3 ribbonColor = float3(
            0.10 + sin(index + time * 0.3) * 0.10 + treble * 0.34,
            0.18 + mid * 0.46 + index * 0.018,
            0.36 + bass * 0.52 + cos(index + time * 0.2) * 0.08);
        bands += ribbonColor * (line * 0.82 + glow * 0.11);
    }
    float liquid = 0.5 + 0.5 * sin(radius * (18.0 + bass * 12.0)
        - angle * (3.0 + mid * 2.0) - time * (1.1 + treble * 1.8));
    float spectrum = spectrumSamples.sample(frameSampler, float2(fract(radius * 1.4), 0.5)).r;
    bands += liquid * (0.035 + spectrum * 0.12) * float3(0.16, 0.28, 0.48);
    return float4(projectmd_apply_effects(min(previous + bands, 1.0), uniforms), 1.0);
}

// Dedicated visual treatments for the first wavecode/equation fixtures. These
// are intentionally not another parameterized ring pass: each mode constructs
// visible audio-reactive geometry from the waveform texture.
fragment float4 projectmd_wavecode_feature_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> previousFrame [[texture(0)]],
    texture2d<float> waveformSamples [[texture(1)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float time = uniforms.timeAudio.x;
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    int mode = int(clamp(floor(uniforms.style.x + 0.5), 16.0, 19.0));
    float2 centered = (in.uv - 0.5) * float2(1.0, 0.62);
    float radius = length(centered);
    float angle = atan2(centered.y, centered.x);
    float spectrum = spectrumSamples.sample(frameSampler, float2(fract(radius * 1.8), 0.5)).r;
    float3 color = previousFrame.sample(frameSampler, fract(in.uv + float2(
        sin(time * 0.17), cos(time * 0.13)) * 0.006)).rgb * 0.34;

    if (mode == 16) {
        for (int strand = 0; strand < 5; strand++) {
            float strandPhase = time * (0.34 + float(strand) * 0.09) + float(strand) * 1.25;
            float samplePosition = fract(angle / 6.2831853 + 0.5 + strand * 0.13 + time * 0.018);
            float sample = waveformSamples.sample(frameSampler, float2(samplePosition, 0.5)).r;
            float targetRadius = 0.10 + float(strand) * 0.105 + sample * (0.07 + bass * 0.16);
            targetRadius += sin(angle * (3.0 + float(strand)) + strandPhase) * (0.018 + mid * 0.035);
            float line = smoothstep(0.016 + treble * 0.012, 0.0, abs(radius - targetRadius));
            color += line * float3(0.34 + treble * 0.42, 0.05 + mid * 0.34, 0.16 + bass * 0.52);
        }
    } else if (mode == 17) {
        for (int arm = 0; arm < 2; arm++) {
            float armAngle = angle + float(arm) * 3.1415926 + time * (0.32 + mid * 0.18);
            // Map the circular arm to a continuous sample coordinate. A raw
            // fract(angle) wrap creates a visible horizontal seam where the
            // left edge meets the center-facing polar boundary.
            float samplePosition = 0.5 + 0.5 * sin(armAngle);
            float sample = waveformSamples.sample(frameSampler, float2(samplePosition, 0.5)).r;
            float spiral = 0.16
                // Integer angular harmonics meet exactly at the atan2 seam;
                // fractional harmonics leave a visible radial discontinuity.
                + 0.12 * sin(armAngle * 2.0 - time * 0.85)
                + sample * (0.16 + bass * 0.14);
            float line = smoothstep(0.040 + treble * 0.012, 0.0, abs(radius - spiral));
            color += line * float3(0.08 + bass * 0.32, 0.34 + mid * 0.50, 0.68 + treble * 0.30);
            float halo = smoothstep(0.095, 0.0, abs(radius - spiral));
            color += halo * float3(0.025, 0.12, 0.24);
        }
        float core = exp(-radius * radius / (0.025 + bass * 0.035));
        color += core * float3(0.10 + treble * 0.28, 0.16 + mid * 0.32, 0.28 + bass * 0.38);
    } else if (mode == 18) {
        float sectors = 3.0 + floor(treble * 3.0);
        float folded = abs(fract(angle / (6.2831853 / sectors) + 0.5) - 0.5);
        float wave = waveformSamples.sample(frameSampler, float2(fract(folded * sectors + time * 0.025), 0.5)).r;
        float petals = 0.5 + 0.5 * sin(folded * sectors * 18.0 - time * (1.2 + bass * 2.0));
        float edge = smoothstep(0.018 + mid * 0.02, 0.0,
            abs(radius - (0.18 + wave * 0.46 + petals * 0.06)));
        float lattice = pow(max(0.0, cos(folded * sectors * 9.0 + time)), 12.0);
        color += edge * float3(0.46 + treble * 0.4, 0.18 + bass * 0.42, 0.04 + mid * 0.45);
        color += lattice * (0.08 + spectrum * 0.20) * float3(0.34, 0.26, 0.58);
    } else {
        float field = sin(centered.x * (11.0 + bass * 8.0) + time * 0.8)
            + cos(centered.y * (13.0 + treble * 7.0) - time * 0.6);
        float equation = sin(field * (2.0 + mid * 3.0) + radius * 18.0 - time * 1.7);
        float contour = smoothstep(0.16, 0.0, abs(equation)) * (0.5 + spectrum * 0.7);
        float whirl = 0.5 + 0.5 * sin(angle * (5.0 + bass * 4.0) + radius * 24.0 - time * 1.3);
        color += contour * float3(0.52 + treble * 0.35, 0.08 + mid * 0.45, 0.40 + bass * 0.44);
        color += whirl * 0.08 * float3(0.18, 0.42, 0.56);
    }
    color += (0.025 + bass * 0.07) * float3(0.18, 0.10, 0.24);
    return float4(projectmd_apply_effects(min(color, 1.0), uniforms), 1.0);
}

fragment float4 projectmd_waveform_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> renderedFrame [[texture(0)]],
    texture2d<float> waveformSamples [[texture(1)]],
    texture2d<float> spectrumSamples [[texture(2)]],
    texture2d<float> pixelEquation [[texture(3)]],
    texture2d<float> waveformHistory [[texture(4)]],
    texture2d<float> stereoWaveform [[texture(5)]],
    texture2d<float> userTexture [[texture(6)]],
    sampler frameSampler [[sampler(0)]],
    constant MilkdropFrameUniforms &uniforms [[buffer(0)]]) {
    float2 centered = in.uv * 2.0 - 1.0;
    float angle = atan2(centered.y, centered.x);
    float bass = projectmd_audio_band(uniforms.timeAudio.y);
    float mid = projectmd_audio_band(uniforms.timeAudio.z);
    float treble = projectmd_audio_band(uniforms.timeAudio.w);
    float advancedFeatures = step(0.5, uniforms.textureInput.z);
    int waveMode = advancedFeatures > 0.5
        ? int(clamp(floor(uniforms.effects2.w + 0.5), 0.0, 15.0)) : 0;
    float waveAdditive = clamp(uniforms.options.x, 0.0, 1.0) * advancedFeatures;
    float waveDots = clamp(uniforms.options.y, 0.0, 1.0) * advancedFeatures;
    float waveThick = clamp(uniforms.options.z, 0.0, 1.0) * advancedFeatures;
    float spectrumMode = clamp(uniforms.options.w, 0.0, 1.0) * advancedFeatures;
    float bandEnergy = bass * 0.45 + mid * 0.35 + treble * 0.20;
    float spectrumGain = mix(1.0, 0.62 + bandEnergy * 1.35, spectrumMode);
    float waveSmoothing = clamp(uniforms.modulation.w, 0.0, 1.0);
    float waveCodeEnabled = clamp(uniforms.wavecode.x, 0.0, 1.0) * advancedFeatures;
    float waveCodeScaling = clamp(uniforms.wavecode.y, 0.0, 4.0);
    float waveCodeSmoothing = clamp(uniforms.wavecode.z, 0.0, 1.0);
    float waveCodeAlpha = clamp(uniforms.wavecodePosition.x, 0.0, 1.0);
    float waveCodeX = clamp(uniforms.wavecodePosition.y, 0.0, 1.0);
    float waveCodeY = clamp(uniforms.wavecodePosition.z, 0.0, 1.0);
    float waveCodePhase = (waveCodeX - 0.5) * 6.2831853
        + (waveCodeY - 0.5) * 3.1415926;
    float waveCode0Phase = waveCodePhase + uniforms.wavecodeSeparation.x * 3.1415926;
    float waveCode1Phase = waveCodePhase + uniforms.wavecodeSeparation.y * 3.1415926;
    float waveCode2Phase = waveCodePhase + uniforms.wavecodeSeparation.z * 3.1415926;
    int waveCodeMode = int(clamp(floor(uniforms.wavecode.w + 0.5), 0.0, 3.0));
    float waveCodeSamples = clamp(uniforms.wavecode1.w, 8.0, 96.0);
    float samplePhase = floor(angle * waveCodeSamples) / waveCodeSamples;
    float waveformSampleX = fract(angle / 6.2831853 + 0.5);
    float realWaveform = waveformSamples.sample(frameSampler, float2(waveformSampleX, 0.5)).r;
    float2 stereoSamples = stereoWaveform.sample(frameSampler, float2(waveformSampleX, 0.5)).rg;
    float stereoDifference = stereoSamples.x - stereoSamples.y;
    float historyDepth = clamp((length(centered) - 0.16) / 0.72, 0.0, 1.0);
    float waveformTrail = waveformHistory.sample(frameSampler,
        float2(waveformSampleX, 0.04 + historyDepth * 0.92)).r;
    float spectrumSampleX = fract(abs(angle) / 6.2831853 * 2.0);
    float spectrumBand = spectrumSamples.sample(frameSampler, float2(spectrumSampleX, 0.5)).r;
    float modeFrequency = 26.0 + float(waveCodeMode) * 11.0;
    float alphaVolume = (uniforms.waveRanges.y > uniforms.waveRanges.x)
        ? smoothstep(uniforms.waveRanges.x, uniforms.waveRanges.y, bandEnergy)
        : step(uniforms.waveRanges.x, bandEnergy);
    float scaleVolume = (uniforms.waveRanges.w > uniforms.waveRanges.z)
        ? smoothstep(uniforms.waveRanges.z, uniforms.waveRanges.w, bandEnergy)
        : step(uniforms.waveRanges.z, bandEnergy);
    float modulatedAlpha = uniforms.wave.x
        * (1.0 + clamp(uniforms.modulation.x, 0.0, 1.0) * alphaVolume * 1.6);
    float modulatedScale = uniforms.wave.y
        * (1.0 + clamp(uniforms.modulation.y, 0.0, 1.0) * scaleVolume
            * (bass * 0.95 + mid * 0.35));
    float waveform = abs(sin(angle * 72.0 + uniforms.timeAudio.x * 4.0
        + sin(angle * 9.0) * bass * 3.0)) * uniforms.wave.y * spectrumGain;
    waveform += abs(realWaveform) * (0.28 + bass * 0.65);
    float smoothWaveform = 0.5 + 0.5 * sin(angle * 72.0
        + uniforms.timeAudio.x * 4.0 + sin(angle * 9.0) * bass * 3.0);
    waveform = mix(waveform, smoothWaveform, waveSmoothing);
    float waveCodeLayer = abs(sin(samplePhase * modeFrequency + waveCode0Phase + uniforms.timeAudio.x * 3.4
        + cos(angle * 5.0) * (mid * 5.0 + treble * 2.0))) * waveCodeScaling;
    waveCodeLayer *= 1.0 + clamp(uniforms.registers0.x, -1.0, 1.0) * 0.18;
    float smoothWaveCode = 0.5 + 0.5 * sin(samplePhase * modeFrequency + waveCode0Phase
        + uniforms.timeAudio.x * 3.4 + cos(angle * 5.0) * (mid * 5.0 + treble * 2.0));
    waveCodeLayer = mix(waveCodeLayer, smoothWaveCode * waveCodeScaling, waveCodeSmoothing);
    waveform += waveCodeLayer * waveCodeEnabled * 0.35;
    float waveCode1Enabled = clamp(uniforms.wavecode1.x, 0.0, 1.0) * advancedFeatures;
    float waveCode1Scaling = clamp(uniforms.wavecode1.y, 0.0, 4.0);
    float waveCode1Smoothing = clamp(uniforms.wavecode1.z, 0.0, 1.0);
    float waveCode1Layer = abs(sin(angle * 42.0 + waveCode1Phase - uniforms.timeAudio.x * 2.6
        + sin(angle * 8.0) * (bass * 3.0 + treble * 5.0))) * waveCode1Scaling;
    waveCode1Layer *= 1.0 + clamp(uniforms.registers0.y, -1.0, 1.0) * 0.18;
    float smoothWaveCode1 = 0.5 + 0.5 * sin(angle * 42.0 + waveCode1Phase
        - uniforms.timeAudio.x * 2.6 + sin(angle * 8.0) * (bass * 3.0 + treble * 5.0));
    waveCode1Layer = mix(waveCode1Layer, smoothWaveCode1 * waveCode1Scaling, waveCode1Smoothing);
    waveform += waveCode1Layer * waveCode1Enabled * 0.28;
    float waveCode2Enabled = clamp(uniforms.wavecode2.x, 0.0, 1.0) * advancedFeatures;
    float waveCode2Scaling = clamp(uniforms.wavecode2.y, 0.0, 4.0);
    float waveCode2Smoothing = clamp(uniforms.wavecode2.z, 0.0, 1.0);
    float waveCode2Layer = abs(sin(angle * 31.0 + waveCode2Phase + uniforms.timeAudio.x * 4.1
        + cos(angle * 11.0) * (bass * 6.0 + mid * 3.0))) * waveCode2Scaling;
    waveCode2Layer *= 1.0 + clamp(uniforms.registers0.z, -1.0, 1.0) * 0.18;
    float smoothWaveCode2 = 0.5 + 0.5 * sin(angle * 31.0 + waveCode2Phase
        + uniforms.timeAudio.x * 4.1 + cos(angle * 11.0) * (bass * 6.0 + mid * 3.0));
    waveCode2Layer = mix(waveCode2Layer, smoothWaveCode2 * waveCode2Scaling, waveCode2Smoothing);
    float waveCode2Amplitude = waveCode2Layer * waveCode2Enabled;
    float waveCode2Additive = clamp(uniforms.wavecode2.w, 0.0, 1.0);
    if (waveMode == 1) {
        waveform = abs(sin(angle * 36.0 + uniforms.timeAudio.x * 3.0
            + length(centered) * 18.0 * mid)) * modulatedScale * spectrumGain;
    } else if (waveMode == 2) {
        waveform = abs(sin(angle * 18.0 + uniforms.timeAudio.x * 2.2
            + sin(angle * 6.0) * (bass * 5.0 + treble * 2.0)))
            * modulatedScale * spectrumGain;
    } else if (waveMode == 3) {
        waveform = pow(abs(sin(angle * 54.0 + uniforms.timeAudio.x * 5.0)), 0.45)
            * modulatedScale * spectrumGain;
    } else if (waveMode == 4) {
        waveform = (abs(sin(angle * 11.0 + uniforms.timeAudio.x * 2.1))
            + abs(sin(angle * 37.0 - uniforms.timeAudio.x * 3.7)) * 0.42)
            * modulatedScale * spectrumGain;
    } else if (waveMode == 5) {
        float pulsePhase = fract(angle * 18.0 + uniforms.timeAudio.x * 1.8);
        waveform = smoothstep(0.58, 0.48, pulsePhase)
            * (0.55 + spectrumBand * 1.2) * modulatedScale;
    } else if (waveMode == 6) {
        float ringPhase = length(centered) * (42.0 + mid * 24.0)
            - uniforms.timeAudio.x * (2.0 + treble * 4.0);
        waveform = pow(abs(sin(ringPhase)), 0.38)
            * (0.65 + spectrumBand * 0.9) * modulatedScale;
    } else if (waveMode == 7) {
        float spokePhase = floor(angle * 24.0) / 24.0;
        waveform = pow(max(0.0, 0.5 + 0.5 * cos(spokePhase * 24.0
            + uniforms.timeAudio.x * 2.4)), 7.0)
            * (0.4 + spectrumBand * 1.8 + treble * 0.55) * modulatedScale;
    }
    // MilkDrop's additive wavecode is a separate compositing pass, not a
    // scalar variation of the normal wave. Keep it visibly distinct from
    // the non-additive path, including for presets whose wave mode replaces
    // the base waveform above.
    if (waveCode2Additive > 0.5) {
        waveform += waveCode2Amplitude * (0.42 + treble * 0.30);
    } else {
        waveform = mix(waveform, max(waveform, waveCode2Amplitude), 0.34);
    }
    waveform += spectrumBand * (0.12 + bass * 0.28 + treble * 0.22);
    waveform += abs(waveformTrail) * (0.08 + mid * 0.18);
    float secondaryWave = abs(sin(angle * 36.0 - uniforms.timeAudio.x * 2.2
        + cos(angle * 7.0) * mid * 4.0))
        * (0.55 + uniforms.wave.y * 0.35) * spectrumGain;
    float2 waveOffset = (uniforms.stages.zw - 0.5) * 2.0;
    float positionedRadius = length(centered - waveOffset * 0.16);
    float thickness = mix(1.0, 1.65, waveThick);
    float primaryRadius = 0.50 + waveform * (0.08 + treble * 0.18) + bass * 0.12;
    primaryRadius += stereoDifference * (0.035 + treble * 0.06);
    primaryRadius += sin(angle * 7.0 + uniforms.timeAudio.x * 2.0)
        * clamp(uniforms.advanced.y, 0.0, 1.0) * (0.012 + mid * 0.035);
    float secondaryRadius = 0.50 - secondaryWave * (0.045 + mid * 0.14);
    secondaryRadius -= stereoDifference * (0.025 + mid * 0.04);
    float line = smoothstep((0.11 + bass * 0.04) * thickness, 0.0,
        abs(positionedRadius - primaryRadius));
    float secondaryLine = smoothstep((0.075 + mid * 0.045) * thickness, 0.0,
        abs(positionedRadius - secondaryRadius));
    float spokes = pow(max(0.0, 0.5 + 0.5 * sin(angle * 12.0
        + uniforms.timeAudio.x * 1.5)), 6.0) * bass * 0.7;
    float orbitRadius = 0.24 + bass * 0.10;
    float orbitPhase = uniforms.timeAudio.x * (0.8 + mid * 1.8);
    float2 orbitCenter = float2(cos(orbitPhase), sin(orbitPhase)) * orbitRadius;
    float orbitDistance = length(centered - orbitCenter);
    float orbitGlow = smoothstep(0.055 + treble * 0.035, 0.0, orbitDistance)
        * (0.35 + treble * 0.65);
    float3 accent = uniforms.color.rgb + float3(0.12, 0.20, 0.30)
        * (0.5 + treble) + float3(0.10, 0.06, 0.18) * mid;
    float wavecodePresence = clamp((waveCodeEnabled + waveCode1Enabled
        + waveCode2Enabled) / 3.0, 0.0, 1.0);
    float3 wavecodeAccent = clamp(uniforms.wavecodeColor.rgb, 0.0, 1.0)
        * (0.65 + treble * 0.45);
    float colorPeak = max(max(wavecodeAccent.r, wavecodeAccent.g), wavecodeAccent.b);
    float3 maximizedWavecodeAccent = wavecodeAccent / max(colorPeak, 0.001);
    wavecodeAccent = mix(wavecodeAccent, maximizedWavecodeAccent,
        clamp(uniforms.wavecodePosition.w, 0.0, 1.0));
    float3 layeredAccent = mix(accent, wavecodeAccent, wavecodePresence);
    float alpha = (line * (modulatedAlpha + bass * 0.32)
        + secondaryLine * (0.35 + mid * 0.75) + spokes + orbitGlow)
        * uniforms.stages.y;
    // For simple built-in waveform presets, the CPU path below emits the
    // exact projectM 4.1.7 waveform vertices. Keep the fullscreen shader's
    // historical procedural approximation available for presets with custom
    // wave/shape programs, but never draw both representations together.
    alpha *= 1.0 - step(0.5, uniforms.builtInWaveformGeometry);
    alpha *= mix(1.0, waveCodeAlpha, wavecodePresence);
    // Some catalog presets intentionally set fWaveAlpha near zero while
    // relying on wavecode layers for the visible structure. Preserve that
    // behavior by giving active translated wavecode a bounded alpha path.
    alpha += wavecodePresence * (0.08 + treble * 0.06);
    float wavecode2Radius = 0.50 + waveCode2Amplitude
        * (0.10 + treble * 0.12);
    float wavecode2Line = smoothstep(0.075 + treble * 0.04, 0.0,
        abs(positionedRadius - wavecode2Radius));
    alpha += wavecode2Line * (waveCode2Additive > 0.5
        ? (0.34 + treble * 0.30) : 0.10);
    // Render the translated wavecode layers as independent rings as well as
    // using them to modulate the primary waveform. This makes multi-wavecode
    // MilkDrop presets retain their layered structure instead of collapsing
    // all three programs into one silhouette.
    float wavecode0Radius = 0.50 + waveCodeLayer
        * (0.055 + bass * 0.045);
    float wavecode1Radius = 0.50 - waveCode1Layer
        * (0.050 + mid * 0.055);
    float wavecode0Line = smoothstep(0.030 + treble * 0.018, 0.0,
        abs(positionedRadius - wavecode0Radius)) * waveCodeEnabled;
    float wavecode1Line = smoothstep(0.026 + mid * 0.018, 0.0,
        abs(positionedRadius - wavecode1Radius)) * waveCode1Enabled;
    alpha += wavecode0Line * (0.14 + bass * 0.12);
    alpha += wavecode1Line * (0.12 + mid * 0.14);
    float3 base = renderedFrame.sample(frameSampler, in.uv).rgb;
    float amount = clamp(alpha, 0.0, 1.0);
    float3 composited = mix(base, layeredAccent, amount);
    float3 additive = base + layeredAccent * amount;
    float3 shapeBaseComposited = composited;
    float3 shapeBaseAdditive = additive;
    float shapeEnabled = clamp(uniforms.shapeCode.x, 0.0, 1.0) * advancedFeatures;
    float shapeCodeAlpha = clamp(uniforms.shapeCodeColor.a, 0.0, 1.0);
    float shapeSides = clamp(uniforms.shapeCode.y, 3.0, 32.0);
    float2 shapeCenter = uniforms.shapeCode.zw;
    float2 shapePoint = in.uv - shapeCenter;
    float shapeRadius = length(shapePoint);
    float shapeAngle = atan2(shapePoint.y, shapePoint.x) + uniforms.timeAudio.x * 0.10;
    float shapeSector = 6.2831853 / shapeSides;
    float shapeFolded = abs(fract(shapeAngle / shapeSector + 0.5) - 0.5) * shapeSector;
    float polygonRadius = 0.18 * cos(3.1415926 / shapeSides) / max(cos(shapeFolded), 0.2);
    float shapeFill = (1.0 - step(polygonRadius, shapeRadius)) * shapeCodeAlpha;
    float shapeEdge = smoothstep(0.012, 0.0, abs(shapeRadius - polygonRadius));
    float shapeAmount = shapeEnabled * clamp(shapeFill + shapeEdge * uniforms.shapeCodeBorder.w, 0.0, 1.0);
    float3 shapeColor = mix(uniforms.shapeCodeColor.rgb, uniforms.shapeCodeBorder.rgb,
        clamp(shapeEdge * uniforms.shapeCodeBorder.w, 0.0, 1.0));
    if (uniforms.textureInput.x > 0.5) {
        float textureStrength = clamp(uniforms.textureInput.y, 0.0, 1.0);
        float2 shapeTextureUV = shapePoint * 2.8 + 0.5
            + float2(uniforms.timeAudio.x * 0.018, 0.0);
        shapeTextureUV = uniforms.specials.w > 0.5
            ? fract(shapeTextureUV) : clamp(shapeTextureUV, 0.0, 1.0);
        float3 shapeTexture = pow(
            clamp(userTexture.sample(frameSampler, shapeTextureUV).rgb, 0.0, 1.0),
            float3(0.72));
        shapeColor = mix(shapeColor, shapeTexture, 0.62 * textureStrength);
    }
    float3 shapeComposite = composited + shapeColor * shapeAmount;
    composited = mix(composited, shapeComposite, shapeEnabled);
    additive += shapeColor * shapeAmount;
    float shape1Enabled = clamp(uniforms.shapeCode1.x, 0.0, 1.0) * advancedFeatures;
    float shape1Alpha = clamp(uniforms.shapeCode1Color.a, 0.0, 1.0);
    float shape1Sides = clamp(uniforms.shapeCode1.y, 3.0, 32.0);
    float2 shape1Point = in.uv - uniforms.shapeCode1.zw;
    float shape1Radius = length(shape1Point);
    float shape1Angle = atan2(shape1Point.y, shape1Point.x) - uniforms.timeAudio.x * 0.14;
    float shape1Sector = 6.2831853 / shape1Sides;
    float shape1Folded = abs(fract(shape1Angle / shape1Sector + 0.5) - 0.5) * shape1Sector;
    float shape1PolygonRadius = 0.13 * cos(3.1415926 / shape1Sides)
        / max(cos(shape1Folded), 0.2);
    float shape1Fill = (1.0 - step(shape1PolygonRadius, shape1Radius)) * shape1Alpha;
    float shape1Edge = smoothstep(0.010, 0.0, abs(shape1Radius - shape1PolygonRadius));
    float shape1Amount = shape1Enabled * clamp(shape1Fill
        + shape1Edge * uniforms.shapeCode1Border.w, 0.0, 1.0);
    float3 shape1Color = mix(uniforms.shapeCode1Color.rgb,
        uniforms.shapeCode1Border.rgb,
        clamp(shape1Edge * uniforms.shapeCode1Border.w, 0.0, 1.0));
    if (uniforms.textureInput.x > 0.5) {
        float textureStrength = clamp(uniforms.textureInput.y, 0.0, 1.0);
        float2 shape1TextureUV = shape1Point * 3.2 + 0.5
            - float2(uniforms.timeAudio.x * 0.014, 0.0);
        shape1TextureUV = uniforms.specials.w > 0.5
            ? fract(shape1TextureUV) : clamp(shape1TextureUV, 0.0, 1.0);
        float3 shape1Texture = pow(
            clamp(userTexture.sample(frameSampler, shape1TextureUV).rgb, 0.0, 1.0),
            float3(0.72));
        shape1Color = mix(shape1Color, shape1Texture, 0.62 * textureStrength);
    }
    composited += shape1Color * shape1Amount;
    additive += shape1Color * shape1Amount;
    float3 shapeContributionComposited = composited - shapeBaseComposited;
    float3 shapeContributionAdditive = additive - shapeBaseAdditive;
    float dotPhase = abs(fract(angle * 28.0 + uniforms.timeAudio.x * 0.45) - 0.5);
    float dotMask = smoothstep(0.20, 0.0, dotPhase);
    float dottedAmount = mix(amount, amount * dotMask, waveDots);
    composited = mix(base, layeredAccent, dottedAmount) + shapeContributionComposited;
    additive = base + layeredAccent * dottedAmount + shapeContributionAdditive;
    float3 finalColor = mix(composited, additive, waveAdditive);
    if (uniforms.textureInput.x > 0.5) {
        float textureStrength = clamp(uniforms.textureInput.y, 0.0, 1.0);
        float2 texturePoint = in.uv - 0.5;
        float textureAngle = uniforms.motion.y * 0.22
            + uniforms.timeAudio.x * 0.08
            + sin(uniforms.timeAudio.x * 2.4) * treble * 0.12;
        float textureCosine = cos(textureAngle);
        float textureSine = sin(textureAngle);
        texturePoint = float2(
            texturePoint.x * textureCosine - texturePoint.y * textureSine,
            texturePoint.x * textureSine + texturePoint.y * textureCosine
        );
        float textureRadius = length(texturePoint);
        float textureAnglePosition = atan2(texturePoint.y, texturePoint.x);
        texturePoint += float2(cos(textureAnglePosition), sin(textureAnglePosition))
            * sin(textureRadius * 18.0 - uniforms.timeAudio.x * 1.8)
            * mid * 0.035;
        float textureScale = max(0.58, uniforms.motion.x * 0.72)
            / (1.0 + bass * 0.16);
        float2 textureUV = texturePoint / textureScale + 0.5
            + float2(uniforms.timeAudio.x * 0.012,
                sin(uniforms.timeAudio.x * 0.35) * 0.018);
        float textureEquation = pixelEquation.sample(frameSampler, in.uv).r;
        textureUV += float2(textureEquation, -textureEquation)
            * (0.010 + clamp(uniforms.advanced.z, 0.0, 1.0) * 0.028)
            * (0.55 + mid * 0.45) * advancedFeatures;
        if (uniforms.specials.w > 0.5) {
            textureUV = fract(textureUV);
        } else {
            textureUV = clamp(textureUV, 0.0, 1.0);
        }
        float3 importedTexture = userTexture.sample(frameSampler, textureUV).rgb;
        // Lift low-light source pixels without flattening the image's hue.
        float3 textureSignal = pow(clamp(importedTexture, 0.0, 1.0),
            float3(0.72));
        // Keep the imported image unmistakable during manual verification while
        // retaining the preset's geometry and audio-driven color as the base.
        float texturePulse = (0.46 + bandEnergy * 0.14 + spectrumBand * 0.10)
            * textureStrength;
        float3 texturedColor = finalColor * (0.38 + textureSignal * 0.72)
            + textureSignal * (0.18 + treble * 0.12);
        finalColor = mix(finalColor, texturedColor, clamp(texturePulse, 0.48, 0.74));
        float baseLuminance = dot(finalColor, float3(0.2126, 0.7152, 0.0722));
        float textureVisibility = clamp(0.74 - baseLuminance * 0.42, 0.52, 0.76)
            * textureStrength;
        float3 visibleTexture = max(finalColor, textureSignal * 0.86);
        finalColor = mix(finalColor, visibleTexture, textureVisibility);
    }
    return float4(finalColor, 1.0);
}
