import Foundation

private func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        fputs("shader translation check failed: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct ShaderTranslationChecks {
    static func main() {
        let translated = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            // comments must not affect the entry point
            sampler2D sampler_fc_main;
            float4 texsize_fc_main;
            shader_body
            {
                float2 sampleUV = uv_orig;
                ret = tex2D(sampler_fc_main, sampleUV).rgb;
            }
            """
        )
        require(translated.status == .translated, "simple warp source should translate")
        require(translated.resources.count == 1, "main sampler should produce one resource")
        require(translated.resources[0].className == "main", "main sampler class")
        require(translated.metalSource.contains("projectmd_sample_0"), "sample helper should be emitted")
        require(translated.metalSource.contains("sampler projectmd_sampler_0 [[sampler(0)]],"), "sampler argument list must be emitted with the resource ABI")
        require(translated.metalSource.contains("projectmd_dynamic_warp_vertex"), "warp vertex wrapper should be emitted")
        require(translated.metalSource.contains("#define aspect projectmd_uniforms.c0"), "aspect binding should be emitted")
        require(translated.metalSource.contains("#define q1 projectmd_uniforms.register0.x"), "q binding should be emitted")
        require(translated.metalSource.contains("float3x4 rot_d1"), "projectM rotation matrix ABI should be emitted")
        require(translated.metalSource.contains("#define rot_d1 projectmd_uniforms.rot_d1"), "rotation matrix alias should be emitted")
        require(translated.metalSource.contains("projectmd_mul(float3 lhs, float3x4 rhs)"), "rotation matrix multiplication overload should be emitted")

        let graphOwnedBlur = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 3,
            source: """
            sampler2D sampler_main;
            sampler sampler_noise_lq;
            float4 texsize_main;
            float4 texsize_noise_lq;
            shader_body {
                float3 blur1 = GetBlur1(uv);
                float3 blur2 = GetBlur2(uv);
                float3 blur3 = GetBlur3(uv);
                ret = tex2D(sampler_main, uv) + blur1 + blur2 + blur3
                    + tex2D(sampler_noise_lq, uv).xyz * texsize_noise_lq.z;
            }
            """
        )
        require(graphOwnedBlur.status == .translated, "graph-owned blur fixture should translate")
        require(graphOwnedBlur.resources.contains { $0.className == "blur1" && $0.textureIndex == 16 }, "GetBlur1 must reserve texture 16")
        require(graphOwnedBlur.resources.contains { $0.className == "blur2" && $0.textureIndex == 17 }, "GetBlur2 must reserve texture 17")
        require(graphOwnedBlur.resources.contains { $0.className == "blur3" && $0.textureIndex == 18 }, "GetBlur3 must reserve texture 18")
        require(graphOwnedBlur.metalSource.contains("sampler projectmd_sampler_13 [[sampler(13)]]"), "blur1 sampler must stay in Metal's legal sampler range")
        require(graphOwnedBlur.metalSource.contains("sampler projectmd_sampler_14 [[sampler(14)]]"), "blur2 sampler must stay in Metal's legal sampler range")
        require(graphOwnedBlur.metalSource.contains("sampler projectmd_sampler_15 [[sampler(15)]]"), "blur3 sampler must stay in Metal's legal sampler range")
        require(graphOwnedBlur.metalSource.contains("projectmd_texture_18 [[texture(18)]]"), "blur3 texture binding must be emitted")
        require(graphOwnedBlur.metalSource.contains("projectmd_uniforms.texture_size1"), "per-resource texture dimensions must be emitted")
        require(!graphOwnedBlur.metalSource.contains("1.0 - (value).y"), "translated stages must not apply a second feedback Y flip")

        let returnForm = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            shader_body
            {
                float4 sample_color = tex2D(sampler_main, uv);
                return sample_color;
            }
            """
        )
        require(returnForm.status == .translated, "return-form warp source should translate")
        require(returnForm.normalizedSource.contains("ret = (sample_color).rgb;"), "return form should lower to ret")

        let commonVocabulary = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            sampler sampler_noise_lq;
            float4 texsize_noise_lq;
            shader_body {
                float1 level = saturate(lum(tex2d(sampler_noise_lq, uv)).x + q1 + rand_frame.x);
                ret = float3(level, aspect.x, roam_sin.x);
            }
            """
        )
        require(commonVocabulary.status == .translated, "common projectM vocabulary should translate")
        require(commonVocabulary.normalizedSource.contains("float level"), "float1 should lower")
        require(commonVocabulary.metalSource.contains("texsize_noise_lq"), "texture-size alias should be emitted")
        require(commonVocabulary.metalSource.contains("projectmd_lum"), "lum helper should be emitted")

        let scalarVectorConversions = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            sampler sampler_main;
            shader_body {
                float4 noise2 = float4(1.0);
                float scalarFrame = projectmd_length(uv) + rand_frame.xyz * 64.0;
                float scalarRoam = abs(scalarFrame - (roam_sin.xyz));
                float scalarSwizzle = ret.xz;
                float scalarMix = 1.2 * noise2.yzx;
                if (ret.x > 0.3) ret.z *= noise2 * 0.2;
                ret.x += (ret.x - GetBlur3(uv)) * 0.1 + scalarRoam + scalarSwizzle + scalarMix;
            }
            """
        )
        require(scalarVectorConversions.status == .translated, "scalar/vector compatibility fixture should translate")
        require(scalarVectorConversions.metalSource.contains("rand_frame.x * 64.0"), "scalar ABI vector should project")
        require(scalarVectorConversions.metalSource.contains("(roam_sin.x)"), "scalar ABI parenthesized vector should project")
        require(scalarVectorConversions.metalSource.contains("float scalarSwizzle = ret.x;"), "scalar local swizzle should project")
        require(scalarVectorConversions.metalSource.contains("noise2.x * 0.2"), "inline compound assignment should project vector local")
        require(scalarVectorConversions.metalSource.contains("projectmd_get_blur3((uv).xy).x"), "scalar helper result should project")

        let scalarNestedProjectM = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            shader_body {
                ret.x += frac(GetPixel(uv + float2(1, 2) * texsize.zw * GetPixel(uv).x).x);
                ret.z = GetPixel(uv).z - 0.03;
                float rad_lq = rad * projectmd_length(texsize.xy) * 0.5;
                float use_it = abs(lum + 0.25 - roam_cos.xy * 0.15);
                ret.y += use_it;
            }
            """
        )
        require(scalarNestedProjectM.status == .translated, "nested projectM scalar fixture should translate")
        require(
            scalarNestedProjectM.metalSource.contains("fract(projectmd_get_pixel")
                && !scalarNestedProjectM.metalSource.contains(")).x;"),
            "scalar texture arithmetic must not receive an outer projection"
        )
        require(
            scalarNestedProjectM.metalSource.contains("projectmd_get_pixel((uv).xy).z - 0.03")
                && !scalarNestedProjectM.metalSource.contains("0.03).x"),
            "scalar texture components must remain scalar through arithmetic"
        )
        require(
            scalarNestedProjectM.metalSource.contains("projectmd_length(texsize.xy)")
                && !scalarNestedProjectM.metalSource.contains("texsize.xy)*0.5).x"),
            "scalar length expressions must not receive an outer projection"
        )
        require(
            scalarNestedProjectM.metalSource.contains("roam_cos.x * 0.15"),
            "scalar built-in swizzles must narrow at their source"
        )

        let scalarCompoundAssignment = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            shader_body {
                float2 tmp = float2(1.0);
                float s = 1.0;
                s *= 3.0 + tmp * 0.002 * ret.z;
                s *= 3.0 + saturate(tmp) * ret.z;
            }
            """
        )
        require(scalarCompoundAssignment.status == .translated, "scalar compound fixture should translate")
        require(scalarCompoundAssignment.normalizedSource.contains("s *= 3.0 + tmp.x * 0.002 * ret.z"), "scalar compound local should project")
        require(scalarCompoundAssignment.normalizedSource.contains("s *= (3.0 + saturate(tmp) * ret.z).x"), "scalar compound vector result should project")

        let nestedScalarMatrixAndMix = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 3,
            source: """
            float z = 0.25;
            float3 helper(float2 p) {
                return float3(p, z + rand_preset.z);
            }
            shader_body {
                float2x2 ofs = float2x2(texsize.z, 0.0, 0.0, texsize.w) * 4;
                float scalar = (uv.y - z).x;
                ret.xyz = lerp(ret.xyzz, lum(ret.xyz * ret), 0.001 * cos(ret * cos(ret)));
                ret += helper(uv) * scalar;
            }
            """
        )
        require(nestedScalarMatrixAndMix.status == .translated, "nested scalar/matrix/mix fixture should translate")
        require(
            nestedScalarMatrixAndMix.normalizedSource.contains("float2x2(texsize.z, 0.0, 0.0, texsize.w) * 4.0"),
            "matrix scalar literals must become floating point"
        )
        require(
            nestedScalarMatrixAndMix.normalizedSource.contains("float scalar = (uv.y - z);"),
            "scalar arithmetic projections must be removed"
        )
        require(
            nestedScalarMatrixAndMix.normalizedSource.contains("mix((ret.xyzz).xyz, float3(lum(ret.xyz * ret)),"),
            "mix arguments must match the destination vector width"
        )
        require(
            nestedScalarMatrixAndMix.metalSource.contains("rand_preset.z")
                && !nestedScalarMatrixAndMix.metalSource.contains("rand_preset.projectmd_ctx_z"),
            "helper context names must not corrupt vector swizzles"
        )

        let nestedFeedback = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            shader_body {
                ret = GetPixel(lerp(uv_orig, uv, dot(GetPixel(uv), GetBlur1(uv))));
            }
            """
        )
        require(nestedFeedback.status == .translated, "nested feedback helper fixture should translate")
        require(
            nestedFeedback.normalizedSource.contains("projectmd_get_pixel(mix(")
                && nestedFeedback.normalizedSource.range(
                    of: #"dot\s*\(\s*projectmd_get_pixel\(uv\)\.xy\s*,\s*projectmd_get_blur1\(uv\)\.xy\s*\)"#,
                    options: .regularExpression
                ) != nil,
            "nested feedback calls must retain balanced outer coordinates"
        )
        require(!nestedFeedback.metalSource.contains(")(uv).xy"), "nested helper lowering must not splice call suffixes")

        let matrixNegationAndProjectedMix = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            sampler sampler_main;
            float2x2 rot = { 1, 0, 0, 1 };
            shader_body {
                float2 uv_echo = (uv - 0.5) * float2(-1, -1) + 0.5;
                ret = lerp(
                    tex2D(sampler_main, frac(mul(uv - 0.5, rot) * 0.9 + 0.5)).xyz,
                    tex2D(sampler_main, frac(mul(uv_echo - 0.5, -rot) * 0.9 + 0.5)).xyz,
                    0.5);
                float2 b = lerp(GetBlur2(uv), GetBlur1(uv), uv_orig.x).xz;
                ret.xy += b;
            }
            """
        )
        require(matrixNegationAndProjectedMix.status == .translated, "matrix/projected mix fixture should translate")
        require(
            matrixNegationAndProjectedMix.metalSource.contains("-1.0 * rot")
                || matrixNegationAndProjectedMix.metalSource.contains("float(-1.0) * rot"),
            "matrix negation must retain a valid floating-point scalar"
        )
        require(
            !matrixNegationAndProjectedMix.metalSource.contains("-1.float(0)")
                && matrixNegationAndProjectedMix.metalSource.contains("mix(projectmd_get_blur2")
                && matrixNegationAndProjectedMix.metalSource.contains(").xz"),
            "projected three-lane mix must preserve its source width before .xz"
        )

        let legacyMetalLowerings = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 3,
            source: """
            sampler sampler_asset;
            static const float zoom = q7,
                               res = 128,
                               res2 = 64;
            float2 quantize(float2 value) { return 1.0 / res * round(res * value); }
            shader_body {
                float z = 1.0 - cos(time);
                float2 uv_matrix = mul(uv, float2x2(_qb * .150));
                float2 lod_sample = tex2Dlod(sampler_asset, float4(uv_orig, 0, 0)).xy;
                ret.xy += quantize(uv_matrix) + lod_sample * normalize(z.x);
            }
            """
        )
        require(legacyMetalLowerings.status == .translated, "legacy Metal lowering fixture should translate")
        require(
            legacyMetalLowerings.metalSource.contains("projectmd_ctx_res")
                && legacyMetalLowerings.metalSource.contains("quantize(float2 value")
                && !legacyMetalLowerings.metalSource.contains("use of undeclared"),
            "multiline helper globals must enter the explicit helper context"
        )
        require(
            legacyMetalLowerings.metalSource.contains("projectmd_sample_")
                && !legacyMetalLowerings.metalSource.contains("tex2Dlod"),
            "explicit LOD texture calls must lower to the projectM texture ABI"
        )
        require(
            legacyMetalLowerings.metalSource.contains("float2x2(float2(_qb.x*.150")
                && legacyMetalLowerings.metalSource.contains("max(abs(z), 0.000001)"),
            "scaled register matrices and scalar normalize calls must be explicit in Metal"
        )

        let scalarVectorAssignment = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 3,
            source: """
            shader_body {
                float dist;
                dist = 0.25 + float2(0.1, 0.2);
                ret = float3(dist);
            }
            """
        )
        require(scalarVectorAssignment.status == .translated, "scalar/vector assignment fixture should translate")
        require(
            scalarVectorAssignment.metalSource.contains("dist = (0.25 + float2(0.1,0.2)).x")
                || scalarVectorAssignment.metalSource.contains("dist = (0.25 + float2(0.1, 0.2)).x"),
            "scalar destinations must explicitly select the legacy first vector component"
        )

        let vectorCoordinateUnary = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            sampler sampler_main;
            shader_body {
                ret = tex2D(sampler_main, uv * (cos(ret.xyz*.7))).xyz;
            }
            """
        )
        require(vectorCoordinateUnary.status == .translated, "vector coordinate unary fixture should translate")
        require(
            vectorCoordinateUnary.metalSource.contains("cos(ret.xyz*.7)).xy")
                || vectorCoordinateUnary.metalSource.contains("cos(ret.xyz * .7)).xy"),
            "vector-valued coordinate intrinsics must narrow to float2"
        )

        let mixFactorWidth = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            sampler sampler_main;
            shader_body {
                ret = mix(GetPixel(uv), GetBlur1(uv), float4(.5));
            }
            """
        )
        require(mixFactorWidth.status == .translated, "mix factor width fixture should translate")
        require(
            mixFactorWidth.metalSource.contains("mix(projectmd_get_pixel")
                && (mixFactorWidth.metalSource.contains("float4(.5).xyz")
                    || mixFactorWidth.metalSource.contains("(float4(.5)).xyz")),
            "mix factors must match the helper color width"
        )

        let vectorAssignmentExpression = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            sampler sampler_main;
            shader_body {
                float3 tmp;
                ret = lerp(
                    tex2D(sampler_main, uv).xyz,
                    tmp = tex2D(sampler_main, uv_orig).xyz,
                    0.5);
            }
            """
        )
        require(vectorAssignmentExpression.status == .translated, "vector assignment expression fixture should translate")
        require(
            vectorAssignmentExpression.metalSource.contains("tmp = projectmd_sample_")
                && !vectorAssignmentExpression.metalSource.contains("tmp = projectmd_sample_0(uv_orig).x"),
            "vector assignment expressions must retain their full color value"
        )

        let numericAll = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 3,
            source: """
            shader_body {
                float2 modi = float2(q1, q2);
                if (all(modi)) { ret.xy += modi; }
            }
            """
        )
        require(numericAll.status == .translated, "numeric all fixture should translate")
        require(
            numericAll.metalSource.contains("all(modi != float2(0.0))")
                && !numericAll.metalSource.contains("all(modi != float2(0.0))).x"),
            "numeric vector reducers must become explicit boolean masks"
        )

        let shadowedDot = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            shader_body {
                float2 m = float2(0.2, 0.4);
                float dot = dot(m, m);
                ret = float3(dot);
            }
            """
        )
        require(shadowedDot.status == .translated, "shadowed dot fixture should translate")
        require(
            shadowedDot.metalSource.contains("projectmd_local_dot = dot(m,m)")
                || shadowedDot.metalSource.contains("projectmd_local_dot = dot(m, m)"),
            "local dot declarations must not shadow the Metal builtin call"
        )

        let legacyScalarEdges = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 3,
            source: """
            float figure_border(float2 domain, float thickness) {
                return domain.x - thickness;
            }
            shader_body {
                float2 uv3 = uv;
                ret.r = lerp(float3(0.2), float3(1.0), figure_border(uv, 0.25));
                ret.x -= rot_f3;
                uv3.y += int(uv3.x * 64) % (8 - 4);
            }
            """
        )
        require(legacyScalarEdges.status == .translated, "legacy scalar edge fixture should translate")
        require(
            legacyScalarEdges.metalSource.contains("rot_f3[0].x")
                && legacyScalarEdges.metalSource.contains("fmod(float(int(uv3.x * 64)), float(")
                && legacyScalarEdges.metalSource.contains("float3(figure_border("),
            "matrix, integer modulo, and scalar mix boundaries must be explicit"
        )

        let scalarTextureWrapper = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            sampler sampler_main;
            shader_body {
                float3 dx = float3(0.1);
                ret.z = max(length(float2(dx.x, dx.y)),
                            GetPixel(float2(saturate(lerp(uv_orig, uv, -1.0))
                                            - float2(dx.z, dx.z))).z) - 0.004;
                ret = lerp(ret, 1, length(float2(dx.z, dx.z)) * float3(2, 2, 2));
            }
            """
        )
        require(scalarTextureWrapper.status == .translated, "scalar texture wrapper fixture should translate")
        require(
            scalarTextureWrapper.metalSource.contains("projectmd_get_pixel")
                && scalarTextureWrapper.metalSource.contains(").z) - 0.004")
                && !scalarTextureWrapper.metalSource.contains("-1.float(0)"),
            "texture component projections must survive nested scalar wrappers"
        )
        require(
            scalarTextureWrapper.metalSource.contains("projectmd_length(float2(dx.z,dx.z))*float3(2.0,2.0,2.0)")
                || scalarTextureWrapper.metalSource.contains("projectmd_length(float2(dx.z, dx.z)) * float3(2.0, 2.0, 2.0)"),
            "scalar length factors must not gain an invalid padding component"
        )

        let scalarHalf1 = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            sampler sampler_main;
            shader_body {
                half1 mod = 0;
                ret.xy = tex2D(sampler_main, uv).xy - mod.xx;
                if (mod.x > 0) ret = mod.x * .25;
            }
            """
        )
        require(scalarHalf1.status == .translated, "half1 scalar swizzle fixture should translate")
        require(scalarHalf1.normalizedSource.contains("float mod"), "half1 must lower to scalar float")
        require(!scalarHalf1.metalSource.contains("mod.xx"), "scalar half1 must not retain replicated swizzles")
        require(!scalarHalf1.metalSource.contains("mod.x"), "scalar half1 component access must be removed")

        let matrixSubtraction = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            shader_body {
                ret = float3(ret.y * abs(rot_f3[1].x),
                             ret.z * abs(1 - rot_f3[1].x),
                             ret.x * abs(rot_f3[1].y));
            }
            """
        )
        require(matrixSubtraction.status == .translated, "matrix subtraction fixture should translate")
        require(!matrixSubtraction.metalSource.contains("1(-1.0 * rot_f3)"), "binary matrix subtraction must not become unary negation")
        require(matrixSubtraction.metalSource.contains("1 - rot_f3[1].x"), "matrix subtraction must retain its binary operator")

        let whileCondition = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            shader_body {
                int n = 2;
                while (n >= 0) {
                    ret += float3(0.01);
                    n = n - 1;
                }
            }
            """
        )
        require(whileCondition.status == .translated, "while-condition fixture should translate")
        require(whileCondition.metalSource.contains("while (step(0.0, n))"), "comparison lowering must retain while parentheses")
        require(!whileCondition.metalSource.contains("while step("), "while condition must remain a condition expression")

        let projectedTextureScalars = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            sampler sampler_main;
            float2 uv_green, uv_z;
            float mask;
            float2 uv_polar(float2 domain, float2 center) {
                return domain - center;
            }
            float2 uv_lens(float2 domain) {
                float2 polar = uv_polar(domain, domain);
                bool mask = polar.x > 0.0;
                return mask ? polar : domain;
            }
            shader_body {
                uv_green = uv;
                uv_z = uv;
                ret.y = max(saturate(GetBlur1(uv_orig).x - 0.4) * 1.2 * ret.x,
                            tex2D(sampler_main, uv_green).y - 0.004);
                ret.z += (tex2D(sampler_main, uv_z).z - GetBlur1(uv_z).z) * 0.02;
                ret.xy += uv_lens(uv).xy;
            }
            """
        )
        require(projectedTextureScalars.status == .translated, "projected texture scalar fixture should translate")
        require(
            projectedTextureScalars.metalSource.range(
                of: #"projectmd_sample_0\(\s*uv_green(?:\.xy)?\)\.y\s*-\s*0\.004"#,
                options: .regularExpression
            ) != nil,
            "projected sample scalar should remain scalar"
        )
        require(!projectedTextureScalars.metalSource.contains(".y - 0.004)).x"), "scalar texture arithmetic must not receive an outer projection")
        require(projectedTextureScalars.metalSource.contains("projectmd_ctx_mask"), "shadowed helper context should use generated parameter")
        require(projectedTextureScalars.metalSource.contains("uv_polar(domain, domain, projectmd_uniforms"), "helper calls must append the runtime ABI")

        let typedHelperArguments = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 3,
            source: """
            float2 project_domain(float2 domain, float4 domainAspect) {
                return domain + domainAspect.xy * 0.0;
            }
            shader_body {
                float2 projected = project_domain(uv, aspect.xy);
                ret = float3(projected, 0.0);
            }
            """
        )
        require(typedHelperArguments.status == .translated, "typed helper argument fixture should translate")
        require(
            typedHelperArguments.metalSource.contains("float4(aspect.xy, 0.0, 0.0)"),
            "helper vector arguments should be explicitly widened"
        )

        let scalarHelperVectorArgument = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            float3 lavcol(float t) { return float3(t); }
            shader_body {
                ret = lavcol(ret * 2.0);
            }
            """
        )
        require(scalarHelperVectorArgument.status == .translated, "scalar helper vector argument fixture should translate")
        require(
            scalarHelperVectorArgument.metalSource.range(
                of: #"lavcol\(\s*\(ret\s*\*\s*2\.0\)\.x"#,
                options: .regularExpression
            ) != nil,
            "vector expression passed to scalar helper must select the HLSL first component"
        )

        let scalarHelperReturn = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            float GetDist(float4 nb) { return min(nb.x, nb.y); }
            shader_body {
                ret = float3(GetDist(float4(ret, 1.0)));
            }
            """
        )
        require(scalarHelperReturn.status == .translated, "scalar helper return fixture should translate")
        require(
            scalarHelperReturn.metalSource.contains("return min(nb.x, nb.y);"),
            "scalar helper returns using scalar swizzles must not receive an outer projection"
        )
        require(
            !scalarHelperReturn.metalSource.contains("min(nb.x, nb.y)).x"),
            "scalar helper return must not project an already-scalar expression"
        )

        let scalarTextureCoordinate = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            shader_body {
                ret = GetPixel(0.5);
            }
            """
        )
        require(scalarTextureCoordinate.status == .translated, "scalar texture coordinate fixture should translate")
        require(
            scalarTextureCoordinate.metalSource.contains("projectmd_get_pixel(float2(0.5))"),
            "scalar texture coordinates must use explicit float2 construction"
        )

        let vectorWidthArithmetic = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            shader_body {
                float2 l = lum(ret);
                float sat = length(ret - l);
                float4 noise = float4(1.0);
                noise -= roam_sin.wzyx * roam_cos.xyz;
                ret.xy += GetPixel(uv) * 2.0;
                ret += float3(sat);
            }
            """
        )
        require(vectorWidthArithmetic.status == .translated, "vector width arithmetic fixture should translate")
        require(
            vectorWidthArithmetic.metalSource.contains("ret - float3(l.x)"),
            "scalar-to-vector luminance promotion must be explicit"
        )
        require(
            vectorWidthArithmetic.metalSource.contains("noise.xyz-= (roam_sin.wzyx).xyz * roam_cos.xyz")
                || vectorWidthArithmetic.metalSource.contains("noise.xyz -= (roam_sin.wzyx).xyz * roam_cos.xyz"),
            "mixed-width compound vector arithmetic must project the RGB lanes"
        )
        require(
            vectorWidthArithmetic.metalSource.range(
                of: #"ret\.xy\s*\+=\s*(?:\([^;\n]*projectmd_get_pixel[^;\n]*\)\.xy|[^;\n]*projectmd_get_pixel[^;\n]*\.xy)\s*\*\s*2\.0;"#,
                options: .regularExpression
            ) != nil,
            "component assignments must project an arithmetic vector result"
        )

        let scalarCompoundProjection = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            sampler sampler_main;
            shader_body {
                float scalar = (GetBlur1(uv).x - GetBlur3(uv).x).z;
                ret.x = scalar;
            }
            """
        )
        require(scalarCompoundProjection.status == .translated, "scalar compound projection fixture should translate")
        require(
            scalarCompoundProjection.metalSource.contains("projectmd_get_blur1((uv).xy).x - projectmd_get_blur3((uv).xy).x"),
            "scalar compound projection should retain scalar helper components"
        )
        require(!scalarCompoundProjection.metalSource.contains(").z;"), "scalar compound projection must not retain an outer component")

        let commaScalarAndModulo = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: """
            sampler sampler_main;
            shader_body {
                float scale, i, average, j;
                float delta = 0.1;
                int2 cell = texsize.xy * uv % 2;
                i = tex2D(sampler_main, float2(q1, j)).xyz;
                ret.x = i + delta + float(cell.x);
            }
            """
        )
        require(commaScalarAndModulo.status == .translated, "comma scalar/modulo fixture should translate")
        require(
            commaScalarAndModulo.metalSource.range(
                of: #"i\s*=\s*projectmd_sample_0\(\s*float2\(q1, j\)\)\.x"#,
                options: .regularExpression
            ) != nil,
            "comma scalar declaration should type sampled assignment"
        )
        require(commaScalarAndModulo.metalSource.contains("float2 cell"), "vector modulo declaration should lower to float vector")
        require(commaScalarAndModulo.metalSource.contains("float delta = 0.1"), "scalar delta must not receive a vector projection")

        let vectorMaskAndModulo = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 3,
            source: """
            shader_body {
                float2 z = float2(1.0, 2.0);
                float2 c = float2(0.5, 0.75);
                float3 blured = float3(0.1);
                ret += (ret == 0) * blured * 2;
                z = z % c;
            }
            """
        )
        require(vectorMaskAndModulo.status == .translated, "vector mask/modulo fixture should translate")
        require(vectorMaskAndModulo.normalizedSource.contains("fmod(z, c)"), "vector modulo should lower to componentwise fmod")
        require(vectorMaskAndModulo.normalizedSource.contains("step(float3(0.000001), abs(ret - float3(0)))"), "vector equality mask should lower to numeric mask")

        let scalarAtan2 = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 3,
            source: """
            shader_body {
                float2 c = float2(0.25, 0.75);
                float scalar = 2.0 * atan2(c.x, c.y);
                ret.x = scalar;
            }
            """
        )
        require(scalarAtan2.status == .translated, "scalar atan2 fixture should translate")
        require(scalarAtan2.metalSource.contains("atan2(c.x, c.y)"), "scalar atan2 inputs must retain source component order")

        let aliasedSamplers = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            #define main sampler_pw_main
            #define base01 sampler_pw_noise_lq
            #define base02 base01
            sampler main;
            sampler base01;
            sampler base02;
            shader_body { ret = tex2D(main, uv).rgb + tex2D(base02, uv).rgb; }
            """
        )
        require(aliasedSamplers.status == .translated, "sampler aliases should translate")
        require(aliasedSamplers.normalizedSource.contains("projectmd_sample_"), "aliased texture call should lower")
        require(!aliasedSamplers.normalizedSource.contains("#define main"), "main alias must not rewrite Metal entry point")
        let aliasedNoise = aliasedSamplers.resources.first { $0.normalizedName == "noise_lq" }
        require(aliasedNoise?.usesNearestFilter == true, "pw sampler must preserve nearest filtering")
        require(aliasedNoise?.usesClampToEdge == false, "pw sampler must preserve repeat addressing")

        let volume = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 3,
            source: """
            sampler3D sampler_noisevol_lq;
            shader_body { ret = tex3D(sampler_noisevol_lq, float3(uv, time / 10.0)).xyz; }
            """
        )
        require(volume.status == .translated, "volume sampler should translate")
        require(volume.resources.contains { $0.isVolume }, "volume sampler type should be reflected")
        require(volume.metalSource.contains("texture3d<float>"), "volume texture binding should be emitted")
        require(volume.metalSource.contains("projectmd_sample3d_"), "volume sample helper should be emitted")
        let volumeResolution = ProjectMDTextureResourceResolver.resolve(
            resource: volume.resources.first { $0.isVolume }!, presetURL: nil, explicitURL: nil
        )
        require(volumeResolution.status == .internalNoise, "built-in volume noise should be graph-owned")

        let commaAndVolume = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 3,
            source: """
            sampler3D sampler_noisevol_hq;
            shader_body {
                float magic = lum(float3(uv.x, uv.y, 1.0));
                float4 noise = tex3D(
                    sampler_noisevol_hq,
                    ((uv.xyy * q1) * texsize.xyy * texsize_noisevol_hq.zww).xyz
                );
                ret = noise.xyz + magic;
            }
            """
        )
        require(commaAndVolume.status == .translated, "comma-bearing volume source should translate")
        require(commaAndVolume.normalizedSource.contains("uv.xyy"), "function argument commas must not classify uv as scalar")
        require(commaAndVolume.metalSource.contains("projectmd_sample3d_"), "comma-bearing volume sample should lower")

        let arraySource = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            sampler sampler_main;
            shader_body {
                const float4 samples[2] = {
                    0.0, 0.0, 0.0, 1.0,
                    1.0, 0.0, 0.0, 1.0
                };
                for (int i = 0; i < 2; i++) {
                    ret = tex2D(sampler_main, uv + float2(samples[i].x, samples[i].y)).rgb;
                }
            }
            """
        )
        require(arraySource.status == .translated, "flattened vector array should translate")
        require(arraySource.normalizedSource.contains("float4(0.0, 0.0, 0.0, 1.0)"), "array initializer should emit vector constructors")
        require(arraySource.normalizedSource.contains("samples[i].x"), "array indexing must remain index-first")
        require(!arraySource.normalizedSource.contains("samples.xy[i]"), "array names must not receive vector projections")

        let commentReturn = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            shader_body {
                float3 pret = float3(1.0);
                float3 blpiii = float3(1.0);
                // final return value
                float3 fret = (.17 * blpiii / (pret * blpiii)).x;
                ret = fret;
            }
            """
        )
        require(commentReturn.status == .translated, "comment-return source should translate")
        require(commentReturn.normalizedSource.contains("float3 fret"), "comment text must not become executable return code")
        require(!commentReturn.normalizedSource.contains("ret = (value"), "comment return phrase must remain inert")

        let external = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: 2,
            source: """
            sampler2D sampler_custom_texture;
            shader_body { ret = tex2D(sampler_custom_texture, uv).rgb; }
            """
        )
        require(external.status == .translated, "declared external source should translate with a warning")
        require(external.externalResourceCount == 1, "external sampler must be explicit")
        require(external.diagnostics.contains { $0.code == "PMD-SHADER-EXTERNAL-RESOURCE" }, "external resource diagnostic")

        let unsupported = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: "shader_body { ret = tex3D(sampler_volume, float3(uv, 0.5)).rgb; }"
        )
        require(unsupported.status == .unsupported, "tex3D must not silently lower")
        require(unsupported.diagnostics.contains { $0.code == "PMD-SHADER-TEX3D" }, "tex3D diagnostic")

        let malformed = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: 2,
            source: "float4 not_a_shader(float2 uv) { return 0; }"
        )
        require(malformed.status == .unsupported, "missing shader_body must be rejected")
        require(malformed.diagnostics.contains { $0.code == "PMD-SHADER-BODY" }, "missing body diagnostic")

        let mainResource = ProjectMDShaderResource(
            sourceName: "sampler_fc_main", normalizedName: "fc_main",
            className: "main", textureIndex: 0, externalAsset: false
        )
        let mainResolution = ProjectMDTextureResourceResolver.resolve(
            resource: mainResource, presetURL: nil, explicitURL: nil
        )
        require(mainResolution.status == .internalFeedback, "main sampler must be graph-owned")

        let externalResource = ProjectMDShaderResource(
            sourceName: "sampler_custom_texture", normalizedName: "custom_texture",
            className: "external", textureIndex: 0, externalAsset: true
        )
        let temporaryDirectory = URL(fileURLWithPath: "/tmp/projectmd-shader-resource-check")
        try? FileManager.default.removeItem(at: temporaryDirectory)
        try! FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        let textureURL = temporaryDirectory.appendingPathComponent("custom_texture.png")
        try! Data([0, 1, 2, 3]).write(to: textureURL)
        let externalResolution = ProjectMDTextureResourceResolver.resolve(
            resource: externalResource,
            presetURL: temporaryDirectory.appendingPathComponent("demo.milk"),
            explicitURL: nil
        )
        require(externalResolution.status == .resolved, "preset-relative external resource should resolve")
        require(externalResolution.url == textureURL.standardizedFileURL, "resolved resource path")

        let rejectedResource = ProjectMDShaderResource(
            sourceName: "sampler_../escape", normalizedName: "../escape",
            className: "external", textureIndex: 0, externalAsset: true
        )
        let rejectedResolution = ProjectMDTextureResourceResolver.resolve(
            resource: rejectedResource, presetURL: nil, explicitURL: nil
        )
        require(rejectedResolution.status == .rejected, "path traversal sampler must be rejected")

        if CommandLine.arguments.count > 1 {
            let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
            try! translated.metalSource.write(to: outputURL, atomically: true, encoding: .utf8)
        }
        print("Shader translation checks passed")
    }
}
