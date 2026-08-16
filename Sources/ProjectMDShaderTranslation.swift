import Foundation

/// The two programmable stages exposed by a MilkDrop/projectM preset.
enum ProjectMDShaderStage: String {
    case warp
    case composite
}

enum ProjectMDShaderDiagnosticSeverity: String {
    case warning
    case error
}

struct ProjectMDShaderDiagnostic {
    let severity: ProjectMDShaderDiagnosticSeverity
    let code: String
    let message: String
    let line: Int?
}

/// A texture or sampler symbol referenced by a translated preset program.
/// `externalAsset` is deliberately explicit: a program that names a
/// user-provided noise/random texture is not equivalent to a program that only
/// samples projectM's feedback/blur surfaces.
struct ProjectMDShaderResource {
    let sourceName: String
    let normalizedName: String
    let className: String
    let textureIndex: Int
    let externalAsset: Bool
    let isVolume: Bool
    let usesClampToEdge: Bool
    let usesNearestFilter: Bool

    init(
        sourceName: String,
        normalizedName: String,
        className: String,
        textureIndex: Int,
        externalAsset: Bool,
        isVolume: Bool = false,
        usesClampToEdge: Bool = false,
        usesNearestFilter: Bool = false
    ) {
        self.sourceName = sourceName
        self.normalizedName = normalizedName
        self.className = className
        self.textureIndex = textureIndex
        self.externalAsset = externalAsset
        self.isVolume = isVolume
        self.usesClampToEdge = usesClampToEdge
        self.usesNearestFilter = usesNearestFilter
    }

    var metalSamplerName: String {
        "projectmd_sampler_\(metalSamplerIndex)"
    }

    // Metal exposes sampler arguments only in the 0...15 range. Keep the
    // graph-owned blur textures at their reserved texture slots 16...18 but
    // place their sampler arguments in the final three legal sampler slots.
    var metalSamplerIndex: Int {
        textureIndex >= 16 ? 13 + (textureIndex - 16) : textureIndex
    }
}

enum ProjectMDShaderTranslationStatus: String {
    case absent
    case translated
    case unsupported
}

/// Lossless source plus a deterministic, reviewable HLSL-to-MSL lowering.
///
/// This is intentionally a renderer-neutral value. Runtime Metal library
/// creation and argument binding are a later graph phase; keeping the source
/// translation here means parser/conformance tests can exercise shader
/// handling without a GPU or without silently substituting a procedural
/// family.
struct ProjectMDShaderProgram {
    let stage: ProjectMDShaderStage
    let version: Int
    let source: String
    let normalizedSource: String
    let metalSource: String
    let resources: [ProjectMDShaderResource]
    let diagnostics: [ProjectMDShaderDiagnostic]
    let status: ProjectMDShaderTranslationStatus

    var sourceBytes: Int { source.utf8.count }
    var externalResourceCount: Int { resources.filter(\.externalAsset).count }
    var errorCount: Int {
        diagnostics.filter { $0.severity == .error }.count
    }
}

enum ProjectMDShaderTranslator {
    private static let samplerPattern = #"\bsampler_[A-Za-z0-9_]+\b"#
    private static let textureDeclarationPattern = #"(?mi)^[ \t]*(?:(?:uniform|static|const)[ \t]+)*(?:sampler(?:2D|3D)?[ \t]+[A-Za-z_][A-Za-z0-9_]*|float4[ \t]+texsize_[A-Za-z0-9_]+)[^;\n]*;[ \t]*\n?"#
    private static let shaderBodyBoundary = "/*__PROJECTMD_SHADER_BODY_BOUNDARY__*/"

    private struct HelperContextVariable {
        let type: String
        let name: String
        let isConst: Bool
        let initializer: String?
    }

    private struct HelperFunctionSignature {
        let name: String
        let parameterTypes: [String]
    }

    static func translate(
        stage: ProjectMDShaderStage,
        version: Int,
        source: String
    ) -> ProjectMDShaderProgram {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ProjectMDShaderProgram(
                stage: stage,
                version: version,
                source: source,
                normalizedSource: "",
                metalSource: "",
                resources: [],
                diagnostics: [],
                status: .absent
            )
        }

        var diagnostics: [ProjectMDShaderDiagnostic] = []
        let stripped = stripCommentsPreservingLines(source)
        let lowercased = stripped.lowercased()

        guard let marker = lowercased.range(of: "shader_body") else {
            diagnostics.append(ProjectMDShaderDiagnostic(
                severity: .error,
                code: "PMD-SHADER-BODY",
                message: "shader program is missing the projectM shader_body entry point",
                line: lineNumber(in: source, at: lowercased.startIndex)
            ))
            return makeUnsupported(stage: stage, version: version, source: source, diagnostics: diagnostics)
        }

        guard let openBrace = lowercased[marker.upperBound...].firstIndex(of: "{"),
              let closeBrace = matchingBrace(in: stripped, opening: openBrace) else {
            diagnostics.append(ProjectMDShaderDiagnostic(
                severity: .error,
                code: "PMD-SHADER-BRACES",
                message: "shader_body has no balanced body braces",
                line: lineNumber(in: source, at: marker.lowerBound)
            ))
            return makeUnsupported(stage: stage, version: version, source: source, diagnostics: diagnostics)
        }

        let preamble = String(source[..<marker.lowerBound])
        let bodyStart = source.index(after: openBrace)
        let body = String(source[bodyStart..<closeBrace])
        let sourceForAnalysis = stripCommentsPreservingLines(preamble + "\n" + body)

        if lowercased.contains("sampler_state") {
            diagnostics.append(ProjectMDShaderDiagnostic(
                severity: .warning,
                code: "PMD-SHADER-SAMPLER-STATE",
                message: "sampler_state overrides are removed during projectM shader preprocessing",
                line: firstLine(in: source, containing: "sampler_state")
            ))
        }
        if lowercased.range(of: #"\btex3d\s*\("#, options: .regularExpression) != nil {
            diagnostics.append(ProjectMDShaderDiagnostic(
                severity: .warning,
                code: "PMD-SHADER-TEX3D",
                message: "tex3D is lowered to a volume texture binding",
                line: firstLine(in: source, containing: "tex3D")
            ))
        }
        if lowercased.range(of: #"\btex2dproj\s*\("#, options: .regularExpression) != nil {
            diagnostics.append(ProjectMDShaderDiagnostic(
                severity: .error,
                code: "PMD-SHADER-TEX2DPROJ",
                message: "projected texture sampling requires an explicit coordinate lowering",
                line: firstLine(in: source, containing: "tex2Dproj")
            ))
        }
        if lowercased.range(of: #"\bfloat1\b"#, options: .regularExpression) != nil {
            diagnostics.append(ProjectMDShaderDiagnostic(
                severity: .warning,
                code: "PMD-SHADER-FLOAT1",
                message: "float1 is normalized to the scalar Metal float type",
                line: firstLine(in: source, containing: "float1")
            ))
        }
        var samplerNames = uniqueMatches(
            pattern: samplerPattern,
            in: sourceForAnalysis
        )
        // projectM always binds the feedback surface, even when a shader only
        // uses GetPixel/GetBlur helpers and never spells sampler_main.
        let hasFeedbackSampler = samplerNames.contains { name in
            let normalized = name.lowercased().hasPrefix("sampler_")
                ? String(name.dropFirst("sampler_".count))
                : name.lowercased()
            return normalized == "main" || normalized.hasSuffix("_main")
        }
        if !hasFeedbackSampler {
            samplerNames.append("sampler_main")
        }
        // Upstream discovers texture dependencies from texsize_* symbols as
        // well as sampler declarations. Keep a canonical sampler symbol in
        // the resource table so the same resolver/binding path handles both.
        for stem in uniqueCaptureMatches(
            pattern: #"(?i)\btexsize_([A-Za-z0-9_]+)\b"#,
            capture: 1,
            in: sourceForAnalysis
        ) {
            let canonical = "sampler_\(stem)"
            if !samplerNames.contains(where: { $0.caseInsensitiveCompare(canonical) == .orderedSame }) {
                samplerNames.append(canonical)
            }
        }
        samplerNames.sort()
        var resources: [ProjectMDShaderResource] = []
        let volumeSamplerNames = Set(uniqueCaptureMatches(
            pattern: #"(?i)\bsampler3D\s+([A-Za-z_][A-Za-z0-9_]*)"#,
            capture: 1,
            in: sourceForAnalysis
        ).map { $0.lowercased() })
        for (index, name) in samplerNames.enumerated() {
            let samplerStem = name.lowercased().hasPrefix("sampler_")
                ? String(name.dropFirst("sampler_".count)).lowercased()
                : name.lowercased()
            let qualifier = samplerStem.count >= 3
                && samplerStem[samplerStem.index(samplerStem.startIndex, offsetBy: 2)] == "_"
                ? String(samplerStem.prefix(2))
                : ""
            let normalized = ["fc", "cf", "fw", "wf", "pc", "cp", "pw", "wp"].contains(qualifier)
                ? String(samplerStem.dropFirst(3))
                : samplerStem
            let usesClampToEdge = qualifier == "fc" || qualifier == "cf" || qualifier == "pc" || qualifier == "cp"
            let usesNearestFilter = qualifier == "pc" || qualifier == "cp" || qualifier == "pw" || qualifier == "wp"
            let className: String
            let external: Bool
            if normalized == "blur1" || normalized.hasSuffix("_blur1") {
                className = "blur1"
                external = false
            } else if normalized == "blur2" || normalized.hasSuffix("_blur2") {
                className = "blur2"
                external = false
            } else if normalized == "blur3" || normalized.hasSuffix("_blur3") {
                className = "blur3"
                external = false
            } else if normalized == "main" || normalized.hasSuffix("_main") {
                className = "main"
                external = false
            } else {
                className = "external"
                let builtinNoise = [
                    "noise_lq_lite", "noise_lq", "noise_mq", "noise_hq",
                    "noisevol_lq", "noisevol_hq"
                ].contains(normalized)
                let builtinRandom = normalized.range(
                    of: #"^rand(?:0[0-9]|1[0-5])$"#,
                    options: .regularExpression
                ) != nil
                external = !(builtinNoise || builtinRandom)
                if external {
                    diagnostics.append(ProjectMDShaderDiagnostic(
                        severity: .warning,
                        code: "PMD-SHADER-EXTERNAL-RESOURCE",
                        message: "resource \(name) needs a verified preset texture descriptor",
                        line: firstLine(in: source, containing: name)
                    ))
                }
            }
            resources.append(ProjectMDShaderResource(
                sourceName: name,
                normalizedName: normalized,
                className: className,
                textureIndex: index,
                externalAsset: external,
                isVolume: volumeSamplerNames.contains(name.lowercased())
                    || normalized.contains("noisevol"),
                usesClampToEdge: usesClampToEdge,
                usesNearestFilter: usesNearestFilter
            ))
        }

        // GetBlur1/2/3 are graph-owned projectM surfaces. Reserve their
        // bindings outside the declared sampler range so helper calls never
        // alias sampler_main when the source omits explicit blur samplers.
        for (offset, blurName) in ["blur1", "blur2", "blur3"].enumerated() {
            let helperName = "Get\(blurName.capitalized)"
            guard sourceForAnalysis.range(of: helperName, options: .caseInsensitive) != nil,
                  !resources.contains(where: { $0.className == blurName }) else {
                continue
            }
            resources.append(ProjectMDShaderResource(
                sourceName: "sampler_\(blurName)",
                normalizedName: blurName,
                className: blurName,
                textureIndex: 16 + offset,
                externalAsset: false,
                isVolume: false,
                usesClampToEdge: true,
                usesNearestFilter: false
            ))
        }

        let normalized = normalizeSource(
            stage: stage,
            preamble: preamble,
            body: body,
            resources: resources,
            diagnostics: &diagnostics
        )
        let metalSource = emitMetalSource(
            stage: stage,
            version: version,
            normalizedSource: normalized,
            resources: resources,
            helperPreamble: preamble
        )
        let status: ProjectMDShaderTranslationStatus = diagnostics.contains(where: {
            $0.severity == .error
        }) ? .unsupported : .translated
        return ProjectMDShaderProgram(
            stage: stage,
            version: version,
            source: source,
            normalizedSource: normalized,
            metalSource: metalSource,
            resources: resources,
            diagnostics: diagnostics,
            status: status
        )
    }

    private static func makeUnsupported(
        stage: ProjectMDShaderStage,
        version: Int,
        source: String,
        diagnostics: [ProjectMDShaderDiagnostic]
    ) -> ProjectMDShaderProgram {
        ProjectMDShaderProgram(
            stage: stage,
            version: version,
            source: source,
            normalizedSource: "",
            metalSource: "",
            resources: [],
            diagnostics: diagnostics,
            status: .unsupported
        )
    }

    private static func normalizeSource(
        stage: ProjectMDShaderStage,
        preamble: String,
        body: String,
        resources: [ProjectMDShaderResource],
        diagnostics: inout [ProjectMDShaderDiagnostic]
    ) -> String {
        // Real MilkDrop shader bodies use both `ret = ...` and
        // `return float4(...)`. The generated wrapper owns the stage return
        // value (the warp stage also emits a motion-vector target), so lower
        // simple returns into the canonical RGB accumulator.
        let bodyWithCanonicalReturn = (stage == .warp || stage == .composite)
            ? lowerCanonicalReturns(body)
            : body
        let bodyWithShadowedLocalsResolved = normalizeShadowedBodyLocals(
            preamble: preamble,
            body: bodyWithCanonicalReturn
        )
        var program = removeSamplerStateOverrides(
            preamble + "\n" + shaderBodyBoundary + "\n" + bodyWithShadowedLocalsResolved
        )
        program = replacing(pattern: textureDeclarationPattern, in: program, with: "")
        program = replacing(pattern: #"\bshader_body\b"#, in: program, with: "")
        program = replacing(pattern: #"\bfloat1\b"#, in: program, with: "float")
        program = replacing(pattern: #"\bhalf([1-4])\b"#, in: program, with: "float$1")
        program = replacing(pattern: #"\bhalf\b"#, in: program, with: "float")
        // The halfN rewrite above intentionally preserves the vector width;
        // normalize its scalar half1 result after that rewrite as well.
        program = replacing(pattern: #"\bfloat1\b"#, in: program, with: "float")
        program = replacing(pattern: #"\bdouble([234])\b"#, in: program, with: "float$1")
        program = normalizeShadowedBuiltinIdentifiers(program)
        program = normalizeNumericAllCalls(program)
        program = normalizeArrayInitializers(program)
        program = replacing(pattern: #"\blerp\b"#, in: program, with: "mix")
        program = normalizeScalarBooleanMixFactors(program)
        program = replacing(pattern: #"\bfrac\b"#, in: program, with: "fract")
        program = replacing(
            pattern: #"(\bclamp\s*\([^,;\n]+,\s*)(-?[0-9]+)(\s*,\s*)(-?[0-9]+)(\s*\))"#,
            in: program,
            with: "$1$2.0$3$4.0$5"
        )
        program = replacing(
            pattern: #"(\bclamp\s*\([^,;\n]+,\s*)([+-]?[0-9]+)(\s*,)"#,
            in: program,
            with: "$1$2.0$3"
        )
        program = replacing(
            pattern: #"(\bclamp\s*\([^,;\n]+,\s*[^,;\n]+,\s*)([+-]?[0-9]+)(\s*\))"#,
            in: program,
            with: "$1$2.0$3"
        )
        // Keep integer literals in vector/function argument positions from
        // selecting Metal's integer overloads when the source context is a
        // floating-point expression (`clamp(..., .2, 1)`, `float2(0, 1)`).
        // Do not touch the literal inside an explicit scalar constructor:
        // `float(10)` must not become the invalid `float(10).0`.
        program = replacing(
            pattern: #"(?<!float)(?<!half)(?<!int)(?<!uint)(?<!bool)([,(]\s*)([+-]?[0-9]+)(?=\s*[,\)\]])"#,
            in: program,
            with: "$1$2.0"
        )
        program = replacing(
            pattern: #"(?i)\bsaturate\s*\(\s*!\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)"#,
            in: program,
            with: "saturate(1.0 - step(0.5, abs($1)))"
        )
        // HLSL accepts integer literals in scalar pow calls; Metal's overload
        // set can leave expressions such as pow(2, 0) ambiguous. Route the
        // common scalar/vector forms through explicitly typed compatibility
        // overloads emitted in the generated prelude.
        program = replacing(pattern: #"\bpow\s*\("#, in: program, with: "projectmd_pow(")
        program = replacing(
            pattern: #"(?i)\bfloat2x2\s*\(\s*(_q[a-h])\s*\)"#,
            in: program,
            with: "float2x2(float2($1.x, $1.y), float2($1.z, $1.w))"
        )
        // Some presets scale a four-component register before using it as a
        // 2x2 HLSL matrix (`float2x2(_qb*.150)`). The generic vector-width
        // pass may expose the leading `.xy`, but the matrix still needs all
        // four register components in Metal.
        program = replacing(
            pattern: #"(?i)\bfloat2x2\s*\(\s*(_q[a-h])(?:\.xy)?\s*([*/+-])\s*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+))\s*\)"#,
            in: program,
            with: "float2x2(float2($1.x$2$3, $1.y$2$3), float2($1.z$2$3, $1.w$2$3))"
        )
        program = replacing(pattern: #"\bmul\s*\("#, in: program, with: "projectmd_mul(")
        program = replacing(pattern: #"\blength\s*\("#, in: program, with: "projectmd_length(")
        program = replacing(
            pattern: #"\bframe\s*%\s*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)"#,
            in: program,
            with: "fmod(frame, float($1))"
        )
        program = replacing(
            pattern: #"\b([A-Za-z_][A-Za-z0-9_]*)\s*%\s*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)"#,
            in: program,
            with: "fmod($1, float($2))"
        )
        program = replacing(
            pattern: #"\b([A-Za-z_][A-Za-z0-9_]*)\s*%\s*([A-Za-z_][A-Za-z0-9_]*)\b"#,
            in: program,
            with: "fmod($1, $2)"
        )
        program = replacing(
            pattern: #"\bint([234])(\s+[A-Za-z_][A-Za-z0-9_]*\s*=\s*)fmod\("#,
            in: program,
            with: "float$1$2fmod("
        )
        program = replacing(
            pattern: #"\bint([234])(\s+[A-Za-z_][A-Za-z0-9_]*\s*=\s*[^;\n]*?)fmod\("#,
            in: program,
            with: "float$1$2fmod("
        )
        program = replacing(
            pattern: #"(\([A-Za-z_][A-Za-z0-9_]*\s*[+-]\s*[0-9]+\))\s*%\s*([0-9]+)"#,
            in: program,
            with: "fmod($1, float($2))"
        )
        program = replacing(
            pattern: #"\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*>=\s*0\s*\)"#,
            in: program,
            with: "(step(0.0, $1))"
        )
        for name in [
            "roam_cos", "roam_sin", "slow_roam_cos", "slow_roam_sin",
            "rand_frame", "rand_preset"
        ] {
            let escaped = NSRegularExpression.escapedPattern(for: name)
            program = replacing(
                pattern: #"(?<![A-Za-z0-9_.])"# + escaped + #"\b(?!\s*\.)"#,
                in: program,
                with: "\(name).xyz"
            )
        }
        program = replacing(
            pattern: #"(?m)(\bfloat\s+[A-Za-z_][A-Za-z0-9_]*\s*=\s*[^;\n]*?)\btexsize\.zw\b([^;\n]*)"#,
            in: program,
            with: "$1texsize.z$2"
        )
        program = replacing(
            pattern: #"(\bsam\s*\*=\s*)GetBlur1\s*\(([^()\n]*)\)\s*-\s*GetBlur3\s*\(([^()\n]*)\)"#,
            in: program,
            with: "$1(GetBlur1($2).xy - GetBlur3($3).xy)"
        )
        program = normalizeTextureLodSamples(program)
        program = replacing(pattern: #"\btex2d\b"#, in: program, with: "tex2D")
        program = replacing(pattern: #"\btex3d\b"#, in: program, with: "tex3D")
        program = replacing(pattern: #"(?i)\btex2dbias\s*\("#, in: program, with: "tex2D(")
        // HLSL permits static locals and static helper declarations. Metal
        // rejects function-scope static storage, while these presets use the
        // qualifier only as a C-style linkage hint. Drop it before helpers
        // are split out and the stage body is emitted.
        program = replacing(
            pattern: #"\bstatic\s+(?=(?:const\s+)?(?:float(?:[234](?:x[234])?)?|bool|int)\b)"#,
            in: program,
            with: ""
        )
        program = normalizeMatrixUnaryNegation(program)
        program = normalizeMatrixScalarLiterals(program)
        program = normalizeMatrixScalarUses(program)
        program = normalizeModuloExpressions(program)
        program = normalizeIntegerCastsInFloatArithmetic(program)
        // `normalizeModuloExpressions` intentionally lowers the operator
        // before the declaration-type pass. Re-run the vector declaration
        // repair after that lowering so `int2 k = fmod(...)` cannot survive
        // into Metal when a preset used integer arithmetic only as a modulo
        // convenience.
        program = replacing(
            pattern: #"\bint([234])(\s+[A-Za-z_][A-Za-z0-9_]*\s*=\s*)fmod\("#,
            in: program,
            with: "float$1$2fmod("
        )

        for resource in resources {
            let escaped = NSRegularExpression.escapedPattern(for: resource.sourceName)
            let replacement = "projectmd_sample_\(resource.textureIndex)("
            program = replacing(
                pattern: #"(?i)\btex2d\s*\(\s*"# + escaped + #"\s*,"#,
                in: program,
                with: replacement
            )
            if resource.isVolume {
                let volumeReplacement = "projectmd_sample3d_\(resource.textureIndex)("
                program = replacing(
                    pattern: #"(?i)\btex3d\s*\(\s*"# + escaped + #"\s*,"#,
                    in: program,
                    with: volumeReplacement
                )
            }
        }
        // MilkDrop presets commonly hide sampler names behind HLSL macros
        // (`#define main sampler_pw_main`, `sampler MYSAMP`). Resolve those
        // aliases at the texture-call boundary so arbitrary identifier names
        // still use the verified resource binding instead of becoming a
        // false unresolved-sampler failure.
        let aliases = samplerAliases(in: preamble + "\n" + body)
        var removableAliases = Set<String>()
        for (alias, target) in aliases {
            if let resource = resources.first(where: {
                $0.sourceName.caseInsensitiveCompare(target) == .orderedSame
                    || $0.sourceName.caseInsensitiveCompare("sampler_\(target)") == .orderedSame
            }) {
                let escapedAlias = NSRegularExpression.escapedPattern(for: alias)
                let replacement = "projectmd_sample_\(resource.textureIndex)("
                program = replacing(
                    pattern: #"(?i)\btex2d\s*\(\s*"# + escapedAlias + #"\s*,"#,
                    in: program,
                    with: replacement
                )
                if resource.isVolume {
                    program = replacing(
                        pattern: #"(?i)\btex3d\s*\(\s*"# + escapedAlias + #"\s*,"#,
                        in: program,
                        with: "projectmd_sample3d_\(resource.textureIndex)("
                    )
                }
                removableAliases.insert(alias)
            } else if target.range(
                of: #"(?i)^(?:GetPixel|GetBlur1|GetBlur2|GetBlur3)$"#,
                options: .regularExpression
            ) != nil {
                // Non-sampler helper aliases are still common in the corpus
                // (`#define MyGet GetPixel`). Resolve them before deleting
                // only the alias definition; otherwise the body retains an
                // undeclared helper identifier.
                program = replacing(
                    pattern: #"(?i)\b"# + NSRegularExpression.escapedPattern(for: alias) + #"\b"#,
                    in: program,
                    with: target
                )
                removableAliases.insert(alias)
            }
        }
        program = replacing(
            pattern: #"(?i)\b(projectmd_sample_[0-9]+\(\s*projectmd_get_(?:pixel|blur1|blur2|blur3)\s*\([^()\n]*\))\)"#,
            in: program,
            with: "$1.xy)"
        )
        // A sampler alias named `main` would otherwise rewrite the generated
        // Metal entry point, and aliases such as `MYSAMP` are not meaningful
        // after the texture calls have been lowered. Remove only the source
        // alias definitions; standard projectM ABI defines are emitted by the
        // generated prelude and remain available to the translated body.
        for alias in removableAliases {
            let escapedAlias = NSRegularExpression.escapedPattern(for: alias)
            program = replacing(
                pattern: #"(?mi)^[ \t]*#define[ \t]+"# + escapedAlias + #"[ \t]+[^\n]*(?:\n|$)"#,
                in: program,
                with: ""
            )
        }
        program = normalizeTextureSampleVectorTypes(program)
        program = normalizeDuplicateDeclarations(program)
        program = replacing(pattern: #"(?i)\bGetPixel\s*\("#, in: program, with: "projectmd_get_pixel(")
        program = replacing(pattern: #"(?i)\bGetBlur1\s*\("#, in: program, with: "projectmd_get_blur1(")
        program = replacing(pattern: #"(?i)\bGetBlur2\s*\("#, in: program, with: "projectmd_get_blur2(")
        program = replacing(pattern: #"(?i)\bGetBlur3\s*\("#, in: program, with: "projectmd_get_blur3(")
        // The helper names are now stable Metal expressions. Re-run the
        // texture pass so multiline scalar statements and helper-backed
        // coordinates can be typed with the generated ABI in view.
        program = normalizeTextureSampleVectorTypes(program)
        program = normalizeTextureSampleCoordinates(program)
        program = normalizeScalarVectorAssignments(program)
        program = normalizeProjectMScalarAssignments(program)
        program = normalizeScalarSwizzles(program)
        program = normalizeScalarCompoundProjections(program)
        program = normalizeNestedScalarFunctionProjections(program)
        program = normalizeMixArgumentWidths(program)
        program = normalizeScalarMixProjections(program)
        program = normalizeVectorAssignmentComponents(program)
        program = normalizeVectorBinaryWidths(program)
        program = normalizeComponentAssignmentVectorResults(program)
        program = normalizeVectorBooleanMasks(program)
        program = normalizeDotArgumentWidths(program)
        program = normalizeVectorConditions(program)
        // Narrowing passes can introduce scalar projections after the first
        // declaration scan. Re-run this final cleanup so HLSL-style `float
        // mod; mod.x` cannot survive into the Metal compiler.
        program = normalizeScalarSwizzles(program)

        // A tex2D call that names no declared sampler is unsafe to bind. Keep
        // it in the source for review, but make the verdict explicit.
        let programForSamplerAnalysis = stripCommentsPreservingLines(program)
        let unresolvedSamplerNames = uniqueCaptureMatches(
            pattern: #"(?i)\btex(?:2d|3d)\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)"#,
            capture: 1,
            in: programForSamplerAnalysis
        ).filter { name in
            !resources.contains { resource in
                resource.sourceName.caseInsensitiveCompare(name) == .orderedSame
                    || resource.sourceName.caseInsensitiveCompare("sampler_\(name)") == .orderedSame
            }
        }
        if !unresolvedSamplerNames.isEmpty {
            diagnostics.append(ProjectMDShaderDiagnostic(
                severity: .error,
                code: "PMD-SHADER-UNRESOLVED-SAMPLER",
                message: "unresolved sampler(s): \(unresolvedSamplerNames.joined(separator: ", "))",
                line: nil
            ))
        }
        let nonVolumeSamplerNames = uniqueCaptureMatches(
            pattern: #"(?i)\btex3d\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)"#,
            capture: 1,
            in: programForSamplerAnalysis
        ).filter { name in
            resources.contains { resource in
                (resource.sourceName.caseInsensitiveCompare(name) == .orderedSame
                    || resource.sourceName.caseInsensitiveCompare("sampler_\(name)") == .orderedSame)
                    && !resource.isVolume
            }
        }
        if !nonVolumeSamplerNames.isEmpty {
            diagnostics.append(ProjectMDShaderDiagnostic(
                severity: .error,
                code: "PMD-SHADER-TEX3D-TYPE",
                message: "tex3D sampler is not declared as a volume resource",
                line: nil
            ))
        }
        // Keep this safety net at the end of lowering. Some declaration and
        // helper rewrites rebuild source fragments after the initial type
        // normalization, and Metal has no `float1` scalar alias.
        program = normalizeNestedScalarFunctionProjections(program)
        program = normalizeScalarMixProjections(program)
        program = normalizeScalarVectorExpressionAssignments(program)
        program = normalizeDeclaredScalarBuiltInSwizzles(program)
        program = normalizeDotArgumentWidths(program)
        program = normalizeProjectMDMulScalarProjections(program)
        let scalarHelperNamesForAssignment = Set(
            helperFunctionReturnTypes(in: program)
                .compactMap { name, type in type == "float" ? name : nil }
        )
        program = normalizeScalarAssignmentVectorResults(
            program,
            scalarFunctionNames: scalarHelperNamesForAssignment
        )
        program = normalizeVectorUnaryResultsInBinary(program)
        program = normalizeMixFactorWidths(program)
        program = normalizeRedundantScalarVectorConstructors(program)
        program = normalizeScalarNormalizeCalls(program)
        let scalarHelperNames = scalarHelperNamesForAssignment
        if !scalarHelperNames.isEmpty {
            // Late scalar/vector passes can reintroduce a component after the
            // helper ABI has already established that a custom function
            // returns `float`. Remove only projections on those known scalar
            // helpers, preserving projections on vector-returning functions.
            program = removeScalarFunctionProjections(
                program,
                functionNames: scalarHelperNames
            )
        }
        // The final scalar-assignment pass can create a scalar inner
        // projection after the earlier compound-projection sweep has run.
        // Revisit only nested one-component chains so forms such as
        // `((abs(vector)).x).y` do not leave a member access on `float`, while
        // preserving required multi-component lanes such as `.xyz`.
        program = normalizeNestedScalarProjectionChains(program)
        program = normalizeProjectMDMulScalarProjections(program)
        program = replacing(pattern: #"\bfloat1\b"#, in: program, with: "float")
        return program
    }

    private static func emitMetalSource(
        stage: ProjectMDShaderStage,
        version: Int,
        normalizedSource: String,
        resources: [ProjectMDShaderResource],
        helperPreamble: String
    ) -> String {
        let textureParameters = resources.map { resource in
            let textureType = resource.isVolume ? "texture3d<float>" : "texture2d<float>"
            return "    \(textureType) projectmd_texture_\(resource.textureIndex) [[texture(\(resource.textureIndex))]]"
        }.joined(separator: ",\n")
        let sampleMacros = resources.map { resource in
            // The runtime materializes projectM's vertically flipped main
            // surface at the engine boundary. The translated shader then
            // consumes the authored OpenGL coordinates directly for both
            // stages; applying a second stage-specific flip changes the
            // feedback field rather than merely correcting presentation.
            let sample = "#define projectmd_sample_\(resource.textureIndex)(value) projectmd_texture_\(resource.textureIndex).sample(\(resource.metalSamplerName), value)"
            if resource.isVolume {
                return sample + "\n#define projectmd_sample3d_\(resource.textureIndex)(value) projectmd_texture_\(resource.textureIndex).sample(\(resource.metalSamplerName), value)"
            }
            return sample
        }.joined(separator: "\n")
        let blurResource = { (name: String) -> ProjectMDShaderResource? in
            resources.first { $0.className == name }
        }
        let mainIndex = resources.first { $0.className == "main" }?.textureIndex ?? resources.first?.textureIndex ?? 0
        let blur1Index = blurResource("blur1")?.textureIndex ?? mainIndex
        let blur2Index = blurResource("blur2")?.textureIndex ?? mainIndex
        let blur3Index = blurResource("blur3")?.textureIndex ?? mainIndex
        // The declaration is removed during normalization, but its alias is
        // still part of the source-level ABI. Include every declared sampler
        // as well as any texsize symbol referenced by the body.
        let textureSizeNames = resources.filter { $0.textureIndex < 8 }
            .map { "texsize_\($0.normalizedName)" }
        let textureSizeAliases = resources.filter { $0.textureIndex < 8 }.map { resource in
            "#define texsize_\(resource.normalizedName) projectmd_uniforms.texture_size\(resource.textureIndex)"
        }.joined(separator: "\n")
        let splitSource = splitGlobalFunctions(normalizedSource)
        let rawHelperSource = normalizeGlobalHelpers(
            global: splitSource.global,
            body: splitSource.body,
            preamble: helperPreamble,
            resources: resources
        )
        let helperSource = (
            global: normalizeProjectMDMulScalarProjections(rawHelperSource.global),
            body: normalizeProjectMDMulScalarProjections(rawHelperSource.body)
        )
        var helperGlobal = replacing(
            pattern: #"(?m)(\(\s*dist\s*/\s*projectmd_mul\s*\(\s*ts\s*,\s*screen\s*\))\s*\.[xyzwrgba]\b"#,
            in: helperSource.global,
            with: "$1"
        )
        // Keep an exact spelling repair alongside the structural rule. The
        // helper rewriter may remove the spaces that the regular expression
        // sees before it emits the final global block.
        helperGlobal = helperGlobal.replacingOccurrences(
            of: "(dist/projectmd_mul(ts,screen)).x",
            with: "(dist/projectmd_mul(ts,screen))"
        )
        let helperContext = helperContextVariables(
            in: splitGlobalFunctions(helperPreamble).body
        )
        func defaultContextInitializer(for type: String) -> String {
            if type == "float" || type == "int" { return "0" }
            if type == "bool" { return "false" }
            return "\(type)(0.0)"
        }
        let contextDeclarations = helperContext.map { variable in
            var initializer = variable.initializer ?? defaultContextInitializer(for: variable.type)
            // Context initializers come from the raw MilkDrop preamble, so
            // they do not pass through normalizeSource's normal intrinsic
            // lowering. Apply the small ABI-independent subset here before
            // emitting the entry-point-owned compatibility local.
            initializer = replacing(pattern: #"\blerp\b"#, in: initializer, with: "mix")
            initializer = replacing(pattern: #"\bfrac\b"#, in: initializer, with: "fract")
            initializer = replacing(pattern: #"\bpow\s*\("#, in: initializer, with: "projectmd_pow(")
            initializer = replacing(pattern: #"\bmul\s*\("#, in: initializer, with: "projectmd_mul(")
            initializer = replacing(pattern: #"\blength\s*\("#, in: initializer, with: "projectmd_length(")
            initializer = normalizeModuloExpressions(initializer)
            initializer = replacing(
                pattern: #"\b([A-Za-z_][A-Za-z0-9_]*)\s*%\s*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)"#,
                in: initializer,
                with: "fmod($1, float($2))"
            )
            initializer = normalizeIntegerCastsInFloatArithmetic(initializer)
            initializer = normalizeProjectMDMulScalarProjections(initializer)
            // Source globals use HLSL's implicit narrowing rules. Run the
            // generated context declaration through the same vector-width
            // adapter as shader locals so a float3 initializer such as
            // `normalize(roam_cos)` becomes an explicit float3 expression
            // instead of a Metal float4-to-float3 error.
            var declaration = normalizeVectorAssignmentComponents(
                "\(variable.type) projectmd_context_\(variable.name) = \(initializer);"
            )
            declaration = normalizeVectorBooleanMasks(declaration)
            declaration = normalizeDotArgumentWidths(declaration)
            declaration = normalizeScalarBooleanMixFactors(declaration)
            declaration = normalizeModuloExpressions(declaration)
            declaration = normalizeIntegerCastsInFloatArithmetic(declaration)
            declaration = normalizeProjectMDMulScalarProjections(declaration)
            return "            \(normalizeMatrixScalarLiterals(declaration))"
        }.joined(separator: "\n")
        var helperBody = helperSource.body.replacingOccurrences(
            of: Self.shaderBodyBoundary,
            with: "\n\(contextDeclarations)\n"
        )
        let emittedScalarHelperNames = Set(
            helperFunctionReturnTypes(in: helperGlobal)
                .compactMap { name, type in type == "float" ? name : nil }
        )
        if !emittedScalarHelperNames.isEmpty {
            helperBody = removeScalarFunctionProjections(
                helperBody,
                functionNames: emittedScalarHelperNames
            )
        }
        // `normalizeGlobalHelpers` may narrow a helper/sample expression after
        // the source-level component pass. Apply the same scalar target rule
        // to the final emitted body so Metal never sees a float3 assigned to
        // `ret.x`/`ret.y`/`ret.z`.
        helperBody = normalizeComponentAssignmentVectorResults(
            helperBody,
            scalarFunctionNames: emittedScalarHelperNames
        )
        // Custom helper ABI rewriting can expose vector-valued arithmetic in
        // a plain scalar local (`cloud = saturate(noise2(...) - .4) * ...`).
        // Run the scalar-local boundary after that rewrite as well.
        helperBody = normalizeScalarAssignmentVectorResults(
            helperBody,
            scalarFunctionNames: emittedScalarHelperNames
        )
        helperBody = normalizeProjectMDMulScalarProjections(helperBody)
        // Context initializers are inserted after source normalization. Run
        // the arithmetic lowerings over the assembled helper body too, so a
        // global such as `col = q17 % 10` cannot bypass those gates merely
        // because it was emitted as an ABI context local.
        helperBody = normalizeModuloExpressions(helperBody)
        helperBody = replacing(
            pattern: #"\b([A-Za-z_][A-Za-z0-9_]*)\s*%\s*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)"#,
            in: helperBody,
            with: "fmod($1, float($2))"
        )
        helperBody = normalizeIntegerCastsInFloatArithmetic(helperBody)
        helperBody = normalizeProjectMDMulScalarProjections(helperBody)
        helperBody = replacing(
            pattern: #"\bprojectmd_mul\s*\(\s*(?:ts|screen|projectmd_ctx_ts|projectmd_ctx_screen)\s*,\s*(?:ts|screen|projectmd_ctx_ts|projectmd_ctx_screen)\s*\)\s*\.[xyzwrgba]\b"#,
            in: helperBody,
            with: "projectmd_mul(ts, screen)"
        )
        helperBody = helperBody.replacingOccurrences(
            of: "(dist/projectmd_mul(ts,screen)).x",
            with: "(dist/projectmd_mul(ts,screen))"
        )
        let sourceMacroDefinitions = sourceMacroDefinitions(in: normalizedSource)
        let qAliases = (0..<32).map { index in
            let vector = index / 4
            let component = ["x", "y", "z", "w"][index % 4]
            return "#define q\(index + 1) projectmd_uniforms.register\(vector).\(component)"
        }.joined(separator: "\n")
        // Keep the mutable compatibility locals only for source symbols that
        // are actually assigned. Read-only aliases remain direct uniform
        // macros, reducing per-stage register pressure and eliminating a
        // large class of dead local loads in the generated MSL.
        func hasMutableAssignment(to name: String) -> Bool {
            let escaped = NSRegularExpression.escapedPattern(for: name)
            let pattern = #"(?<![A-Za-z0-9_])"# + escaped
                + #"(?:\.[xyzwrgba]+)?\s*(?:\+=|-=|\*=|/=|=(?!=)|\+\+|--)"#
            return normalizedSource.range(of: pattern, options: .regularExpression) != nil
        }
        let mutableQIndices = (0..<32).filter { hasMutableAssignment(to: "q\($0 + 1)") }
        let mutableScalarAliases = [
            "time", "fps", "frame", "progress", "bass", "mid", "treb", "vol",
            "bass_att", "mid_att", "treb_att", "vol_att"
        ].filter { hasMutableAssignment(to: $0) }
        let mutableVectorAliases = [
            "aspect", "rand_frame", "rand_preset", "roam_cos", "roam_sin",
            "slow_roam_cos", "slow_roam_sin"
        ].filter { hasMutableAssignment(to: $0) }
        let mutableTextureSize = hasMutableAssignment(to: "texsize")
            || textureSizeNames.contains(where: hasMutableAssignment)
        let localQRedefinitions = mutableQIndices.map { index in
            "#undef q\(index + 1)\n#define q\(index + 1) projectmd_local_q\(index + 1)"
        }.joined(separator: "\n")
        let localQDeclarations = mutableQIndices.map { index in
            let vector = index / 4
            let component = ["x", "y", "z", "w"][index % 4]
            return "            float projectmd_local_q\(index + 1) = projectmd_uniforms.register\(vector).\(component);"
        }.joined(separator: "\n")
        let localTextureSizeAliases = mutableTextureSize ? textureSizeNames.map { name in
            "#undef \(name)\n#define \(name) projectmd_local_texsize"
        }.joined(separator: "\n") : ""
        let mutableScalarDeclarations: [String] = mutableScalarAliases.compactMap { name in
            let component: String
            switch name {
            case "time": component = "c2.x"
            case "fps": component = "c2.y"
            case "frame": component = "c2.z"
            case "progress": component = "c2.w"
            case "bass": component = "c3.x"
            case "mid": component = "c3.y"
            case "treb": component = "c3.z"
            case "vol": component = "c3.w"
            case "bass_att": component = "c4.x"
            case "mid_att": component = "c4.y"
            case "treb_att": component = "c4.z"
            case "vol_att": component = "c4.w"
            default: return nil
            }
            return "            float projectmd_local_\(name) = projectmd_uniforms.\(component);"
        }
        let mutableScalarMacros = mutableScalarAliases.map { name in
            "#undef \(name)\n#define \(name) projectmd_local_\(name)"
        }
        let mutableVectorDeclarations: [String] = mutableVectorAliases.compactMap { name in
            let component: String
            switch name {
            case "aspect": component = "c0"
            case "rand_frame", "roam_cos": component = "c8"
            case "rand_preset", "slow_roam_cos": component = "c10"
            case "roam_sin": component = "c9"
            case "slow_roam_sin": component = "c11"
            default: return nil
            }
            return "            float4 projectmd_local_\(name) = projectmd_uniforms.\(component);"
        }
        let mutableVectorMacros = mutableVectorAliases.map { name in
            "#undef \(name)\n#define \(name) projectmd_local_\(name)"
        }
        let localQPrelude = """
            \(localQRedefinitions)
        \(localQDeclarations)
            \(mutableTextureSize ? "            float4 projectmd_local_texsize = projectmd_uniforms.c7;" : "")
            \(mutableScalarDeclarations.joined(separator: "\n"))
            \(mutableVectorDeclarations.joined(separator: "\n"))
            \(mutableTextureSize ? "#undef texsize\n#define texsize projectmd_local_texsize" : "")
            \(mutableScalarMacros.joined(separator: "\n"))
            \(mutableVectorMacros.joined(separator: "\n"))
            \(localTextureSizeAliases)
        """
        let prelude = """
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
        \(sourceMacroDefinitions)
        \(qAliases)
        \(sampleMacros)
        #define projectmd_get_pixel(value) projectmd_sample_\(mainIndex)(value).rgb
        #define projectmd_get_blur1(value) (projectmd_sample_\(blur1Index)(value).rgb * projectmd_uniforms.c5.x + projectmd_uniforms.c5.y)
        #define projectmd_get_blur2(value) (projectmd_sample_\(blur2Index)(value).rgb * projectmd_uniforms.c5.z + projectmd_uniforms.c5.w)
        #define projectmd_get_blur3(value) (projectmd_sample_\(blur3Index)(value).rgb * projectmd_uniforms.c6.x + projectmd_uniforms.c6.y)
        
        // Generated from projectM shader version \(version); runtime binding
        // is intentionally separate from source translation.
        """

        let compositeVertexFunction = """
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
        """

        let warpVertexFunction = """
        vertex ProjectMDShaderStageIn projectmd_dynamic_warp_vertex(
            const device ProjectMDShaderWarpVertex *vertices [[buffer(0)]],
            constant ProjectMDShaderUniforms &projectmd_uniforms [[buffer(1)]],
            uint vertexID [[vertex_id]]) {
            ProjectMDShaderWarpVertex inputVertex = vertices[vertexID];
            float aspectX = projectmd_uniforms.c0.x;
            float aspectY = projectmd_uniforms.c0.y;
            float inverseAspectX = projectmd_uniforms.c0.z;
            float inverseAspectY = projectmd_uniforms.c0.w;
            float radius = inputVertex.radiusAngle.x;
            float zoom = abs(inputVertex.transforms.x) >= 0.0001
                ? inputVertex.transforms.x : (inputVertex.transforms.x < 0.0 ? -0.0001 : 0.0001);
            float zoomExponent = abs(inputVertex.transforms.y) >= 0.0001
                ? inputVertex.transforms.y : (inputVertex.transforms.y < 0.0 ? -0.0001 : 0.0001);
            float zoom2 = pow(zoom, pow(zoomExponent, radius * 2.0 - 1.0));
            if (isnan(zoom2) || isinf(zoom2)) {
                zoom2 = pow(abs(zoom), pow(abs(zoomExponent), radius * 2.0 - 1.0));
            }
            float zoom2Inverse = 1.0 / (abs(zoom2) >= 0.0001
                ? zoom2 : (zoom2 < 0.0 ? -0.0001 : 0.0001));

            float2 position = inputVertex.position;
            float2 warpCenter = inputVertex.warpCenter;
            float u = position.x * aspectX * 0.5 * zoom2Inverse + 0.5;
            float v = position.y * aspectY * 0.5 * zoom2Inverse + 0.5;
            float2 uvOriginal = position * 0.5 + 0.5;
            float stretchX = abs(inputVertex.stretch.x) >= 0.0001
                ? inputVertex.stretch.x : (inputVertex.stretch.x < 0.0 ? -0.0001 : 0.0001);
            float stretchY = abs(inputVertex.stretch.y) >= 0.0001
                ? inputVertex.stretch.y : (inputVertex.stretch.y < 0.0 ? -0.0001 : 0.0001);
            u = (u - warpCenter.x) / stretchX + warpCenter.x;
            v = (v - warpCenter.y) / stretchY + warpCenter.y;

            float warpTime = projectmd_uniforms.c2.x * projectmd_uniforms.warpContext.w;
            float warpScale = abs(projectmd_uniforms.warpContext.x) >= 0.0001
                ? projectmd_uniforms.warpContext.x
                : (projectmd_uniforms.warpContext.x < 0.0 ? -0.0001 : 0.0001);
            float warpScaleInverse = 1.0 / warpScale;
            float warp = inputVertex.transforms.w;
            float4 warpFactors = projectmd_uniforms.warpFactors;
            u += warp * 0.0035 * sin(warpTime * 0.333
                + warpScaleInverse * (position.x * warpFactors.x - position.y * warpFactors.w));
            v += warp * 0.0035 * cos(warpTime * 0.375
                - warpScaleInverse * (position.x * warpFactors.z + position.y * warpFactors.y));
            u += warp * 0.0035 * cos(warpTime * 0.753
                - warpScaleInverse * (position.x * warpFactors.y - position.y * warpFactors.z));
            v += warp * 0.0035 * sin(warpTime * 0.825
                + warpScaleInverse * (position.x * warpFactors.x + position.y * warpFactors.w));

            float cosineRotation = cos(inputVertex.transforms.z);
            float sineRotation = sin(inputVertex.transforms.z);
            float2 centered = float2(u, v) - warpCenter;
            u = centered.x * cosineRotation - centered.y * sineRotation + warpCenter.x;
            v = centered.x * sineRotation + centered.y * cosineRotation + warpCenter.y;
            u -= inputVertex.warpDistance.x;
            v -= inputVertex.warpDistance.y;
            u = (u - 0.5) * inverseAspectX + 0.5;
            v = (v - 0.5) * inverseAspectY + 0.5;

            ProjectMDShaderStageIn output;
            // projectM's OpenGL path uses an orthographic projection with a
            // downward Y axis. Metal clip space is upward-Y, so preserve the
            // same raster orientation for translated MilkDrop warp passes.
            output.position = float4(position.x, -position.y, 0.0, 1.0);
            output.color = float4(projectmd_uniforms.warpContext.y);
            output.uv = float2(u, v);
            output.uvOrig = uvOriginal;
            output.radAng = inputVertex.radiusAngle;
            return output;
        }
        """

        let samplerParameters = resources.map { resource in
            "    sampler \(resource.metalSamplerName) [[sampler(\(resource.metalSamplerIndex))]]"
        }.joined(separator: ",\n")
        let resourceParameters = [samplerParameters, textureParameters]
            .filter { !$0.isEmpty }
            .joined(separator: ",\n")
        let args = resourceParameters.isEmpty ? "" : ",\n\(resourceParameters)"
        let functionName = stage == .warp ? "projectmd_dynamic_warp" : "projectmd_dynamic_composite"
        let bodyPrelude = """
            constant ProjectMDShaderUniforms &projectmd_uniforms [[buffer(0)]]\(args)
        """
        // Helper bodies can reference per-resource texsize aliases too. The
        // helper rewriter intentionally emits #undefs to restore shadowed
        // source names, so define the aliases once before helper functions
        // and once again after them for the generated entry point.
        let helperPrelude = prelude + "\n" + textureSizeAliases
        if stage == .warp {
            return helperPrelude + "\n" + helperGlobal + "\n" + textureSizeAliases + "\n" + """
            \(warpVertexFunction)
            fragment ProjectMDShaderWarpOut \(functionName)(
                ProjectMDShaderStageIn in [[stage_in]],
            \(bodyPrelude)) {
                float2 uv = in.uv;
                float2 uv_orig = in.uvOrig;
                float rad = in.radAng.x;
                float ang = in.radAng.y;
                float3 ret = float3(0.0);
            \(localQPrelude)
            \(helperBody)
                ProjectMDShaderWarpOut output;
                output.color = float4(ret * in.color.rgb, 1.0);
                output.motion = uv;
                return output;
            }
            """
        }
        return helperPrelude + "\n" + helperGlobal + "\n" + textureSizeAliases + "\n" + """
        \(compositeVertexFunction)
        fragment float4 \(functionName)(
            ProjectMDShaderStageIn in [[stage_in]],
        \(bodyPrelude)) {
            float2 uv = in.uv;
            float2 uv_orig = in.uvOrig;
            float2 rad_ang = in.radAng;
            float rad = in.radAng.x;
            float ang = in.radAng.y;
            float3 hue_shader = in.color.rgb;
            float3 ret = float3(0.0);
        \(localQPrelude)
        \(helperBody)
            return float4(ret, 1.0);
        }
        """
    }

    private static func stripCommentsPreservingLines(_ source: String) -> String {
        var result = ""
        result.reserveCapacity(source.count)
        var index = source.startIndex
        var inLineComment = false
        var inBlockComment = false
        var inString = false
        while index < source.endIndex {
            let next = source.index(after: index)
            let character = source[index]
            let nextCharacter = next < source.endIndex ? source[next] : "\0"
            if inLineComment {
                if character == "\n" {
                    inLineComment = false
                    result.append(character)
                } else {
                    result.append(" ")
                }
            } else if inBlockComment {
                if character == "*" && nextCharacter == "/" {
                    result.append(" ")
                    result.append(" ")
                    index = next
                    inBlockComment = false
                } else if character == "\n" {
                    result.append("\n")
                } else {
                    result.append(" ")
                }
            } else if inString {
                result.append(character)
                if character == "\\" && next < source.endIndex {
                    index = next
                    result.append(source[index])
                } else if character == "\"" {
                    inString = false
                }
            } else if character == "/" && nextCharacter == "/" {
                result.append(" ")
                result.append(" ")
                index = next
                inLineComment = true
            } else if character == "/" && nextCharacter == "*" {
                result.append(" ")
                result.append(" ")
                index = next
                inBlockComment = true
            } else {
                result.append(character)
                if character == "\"" { inString = true }
            }
            index = source.index(after: index)
        }
        return result
    }

    /// Metal does not permit a local to shadow a built-in operator/function
    /// name in the same way HLSL does (`float3 max = max(...)`, or a local
    /// named `or`). Rename only names that are actually declared as locals,
    /// preserving calls to the corresponding Metal built-ins.
    private static func normalizeShadowedBuiltinIdentifiers(_ source: String) -> String {
        guard let declarationExpression = try? NSRegularExpression(
            pattern: #"(?m)\b(?:const\s+)?(?:float(?:[234](?:x[234])?)?|bool|int)\s+([^;\n]+)"#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        let reserved = Set(["max", "min", "or", "and", "xor", "not", "dot"])
        var names: Set<String> = []
        for match in declarationExpression.matches(in: source, range: range) {
            guard match.numberOfRanges > 1,
                  let declarationRange = Range(match.range(at: 1), in: source) else { continue }
            for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                let candidate = String(
                    item.split(separator: "=", maxSplits: 1).first ?? Substring(item)
                ).trimmingCharacters(in: .whitespacesAndNewlines)
                if reserved.contains(candidate) {
                    names.insert(candidate)
                }
            }
        }
        var normalized = source
        for name in names.sorted() {
            let escaped = NSRegularExpression.escapedPattern(for: name)
            let callMarker = "__projectmd_builtin_\(name)__"
            normalized = replacing(
                pattern: #"\b"# + escaped + #"\s*\("#,
                in: normalized,
                with: callMarker + "("
            )
            normalized = replacing(
                pattern: #"\b"# + escaped + #"\b"#,
                in: normalized,
                with: "projectmd_local_\(name)"
            )
            normalized = replacing(
                pattern: NSRegularExpression.escapedPattern(for: callMarker) + #"\s*\("#,
                in: normalized,
                with: name + "("
            )
        }
        return normalized
    }

    /// Lower only executable stage-body returns. The masked source retains
    /// offsets while replacing comment text with spaces, preventing phrases
    /// such as `// final return value` from being mistaken for code.
    private static func lowerCanonicalReturns(_ source: String) -> String {
        let masked = stripCommentsPreservingLines(source)
        guard let expression = try? NSRegularExpression(
            pattern: #"(?m)\breturn\s+([^;{}]+);"#
        ) else { return source }
        let range = NSRange(masked.startIndex..<masked.endIndex, in: masked)
        var output = source
        for match in expression.matches(in: masked, range: range).reversed() {
            guard match.numberOfRanges > 1,
                  let wholeRange = Range(match.range, in: source),
                  let valueRange = Range(match.range(at: 1), in: source) else { continue }
            output.replaceSubrange(
                wholeRange,
                with: "ret = (\(source[valueRange])).rgb;"
            )
        }
        return output
    }

    /// Parse the numeric globals declared before `shader_body`. MilkDrop
    /// helper functions are written as if those declarations were visible in
    /// the same HLSL translation unit; Metal functions need the state passed
    /// explicitly. Keeping the original names here lets the generated entry
    /// point continue to own initialization and per-frame mutation.
    private static func helperContextVariables(in source: String) -> [HelperContextVariable] {
        guard let expression = try? NSRegularExpression(
            // MilkDrop globals are frequently formatted as a comma list
            // spread over several lines:
            //
            //   static const float zoom = q7,
            //                        res = 128,
            //                        res2 = 128;
            //
            // The previous `[^;\n]+` form only saw the first line, so
            // helper functions that referenced `res`/`res2` received no
            // context parameter and failed later in Metal compilation.
            // Keep the declaration line-oriented at its start, but allow
            // continuation lines while excluding braces so a helper body
            // cannot be swallowed by the scan.
            pattern: #"(?m)^\s*((?:(?:static|const|volatile)\s+)*)(float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?)\s+([^;{}\n]+(?:\n[ \t]*[^;{}\n]+)*);"#
        ) else { return [] }
        let masked = stripCommentsPreservingLines(source)
        let range = NSRange(masked.startIndex..<masked.endIndex, in: masked)
        var variables: [HelperContextVariable] = []
        var indices: [String: Int] = [:]
        for match in expression.matches(in: masked, range: range) {
            guard match.numberOfRanges > 3,
                  let qualifiersRange = Range(match.range(at: 1), in: masked),
                  let typeRange = Range(match.range(at: 2), in: masked),
                  let declarationRange = Range(match.range(at: 3), in: masked) else { continue }
            let qualifiers = String(masked[qualifiersRange])
            let type = String(masked[typeRange])
            let declaration = String(masked[declarationRange])
            let isConst = qualifiers.range(
                of: #"\bconst\b"#,
                options: .regularExpression
            ) != nil
            for item in splitTopLevelCommaSeparated(declaration) {
                let itemParts = item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let withoutInitializer = String(itemParts.first ?? Substring(item))
                let initializer = itemParts.count > 1
                    ? String(itemParts.dropFirst().joined(separator: "=")).trimmingCharacters(in: .whitespacesAndNewlines)
                    : nil
                let candidate = withoutInitializer.replacingOccurrences(
                    of: #"\[[^\]]*\]"#,
                    with: "",
                    options: .regularExpression
                ).trimmingCharacters(in: .whitespacesAndNewlines)
                guard candidate.range(
                    of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                    options: .regularExpression
                ) != nil else { continue }
                // `texsize` and `texsize_<sampler>` are resource-dimension
                // aliases, not mutable shader globals. They are supplied by
                // the generated texture ABI and must not become helper
                // context parameters or entry-point local macros.
                guard candidate != "texsize",
                      !candidate.lowercased().hasPrefix("texsize_") else { continue }
                if let index = indices[candidate] {
                    // A duplicate declaration is legal in a preamble/body
                    // pair only when the effective variable remains mutable.
                    if variables[index].isConst && !isConst {
                        variables[index] = HelperContextVariable(
                            type: variables[index].type,
                            name: variables[index].name,
                            isConst: false,
                            initializer: variables[index].initializer
                        )
                    }
                } else {
                    indices[candidate] = variables.count
                    variables.append(HelperContextVariable(
                        type: type,
                        name: candidate,
                        isConst: isConst,
                        initializer: initializer
                    ))
                }
            }
        }
        return variables
    }

    /// The source preamble and `shader_body` live in different HLSL scopes.
    /// The generated Metal entry point initially concatenates both regions,
    /// so a body-local declaration such as `float3 uv2` would otherwise be
    /// mistaken for a duplicate of a preamble global `float2 uv2`. Rename the
    /// body-local binding and its uses from the declaration onward. Helper
    /// calls use dedicated context arguments later, which keeps their view of
    /// the original preamble global independent from the local shadow.
    private static func normalizeShadowedBodyLocals(
        preamble: String,
        body: String
    ) -> String {
        let preambleVariables = helperContextVariables(
            in: splitGlobalFunctions(preamble).body
        )
        let globalNames = Set(preambleVariables.map(\.name))
        guard !globalNames.isEmpty,
              let declarations = try? NSRegularExpression(
                pattern: #"(?m)^\s*(?:(?:const|static|volatile)\s+)*(float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?)\s+([^;\n]+);"#
              ) else { return body }

        let range = NSRange(body.startIndex..<body.endIndex, in: body)
        var collisions: [(nameStart: String.Index, name: String, replacement: String)] = []
        var replacementNames = Set(globalNames)
        for match in declarations.matches(in: body, range: range) {
            guard match.numberOfRanges > 2,
                  let declarationRange = Range(match.range(at: 2), in: body) else { continue }
            let declaration = String(body[declarationRange])
            for item in splitTopLevelCommaSeparated(declaration) {
                let withoutInitializer = String(
                    item.split(separator: "=", maxSplits: 1).first ?? Substring(item)
                )
                let candidate = withoutInitializer.trimmingCharacters(in: .whitespacesAndNewlines)
                let declarationText = String(body[declarationRange])
                guard globalNames.contains(candidate),
                      let localName = declarationText.range(
                        of: #"\b"# + NSRegularExpression.escapedPattern(for: candidate) + #"\b"#,
                        options: .regularExpression
                      ) else { continue }
                let localOffset = declarationText.distance(
                    from: declarationText.startIndex,
                    to: localName.lowerBound
                )
                let nameStart = body.index(declarationRange.lowerBound, offsetBy: localOffset)
                var replacement = "projectmd_local_" + candidate
                var suffix = 2
                while replacementNames.contains(replacement) {
                    replacement = "projectmd_local_" + candidate + "_" + String(suffix)
                    suffix += 1
                }
                replacementNames.insert(replacement)
                collisions.append((nameStart, candidate, replacement))
            }
        }
        guard !collisions.isEmpty else { return body }

        var normalized = body
        // Work from the end so changing a suffix never invalidates an index
        // that belongs to an earlier local declaration.
        for collision in collisions.sorted(by: { $0.nameStart > $1.nameStart }) {
            guard collision.nameStart < normalized.endIndex else { continue }
            let suffixRange = collision.nameStart..<normalized.endIndex
            let suffix = String(normalized[suffixRange])
            normalized.replaceSubrange(
                suffixRange,
                with: replacing(
                    pattern: #"(?<![A-Za-z0-9_])"# + NSRegularExpression.escapedPattern(for: collision.name) + #"(?![A-Za-z0-9_])"#,
                    in: suffix,
                    with: collision.replacement
                )
            )
        }
        return normalized
    }

    /// Return custom helper names from the already isolated global-function
    /// source. The generated call suffix is applied only to these names, so
    /// Metal/HLSL built-ins and projectM compatibility helpers remain intact.
    private static func helperFunctionNames(in source: String) -> [String] {
        uniqueCaptureMatches(
            pattern: #"(?m)(?:inline\s+|static\s+)*(?:float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?|void)\s+([A-Za-z_][A-Za-z0-9_]*)\s*\("#,
            capture: 1,
            in: source
        )
    }

    private static func helperFunctionReturnTypes(in source: String) -> [String: String] {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?m)(?:inline\s+|static\s+)*(float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?|void)\s+([A-Za-z_][A-Za-z0-9_]*)\s*\("#
        ) else { return [:] }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var types: [String: String] = [:]
        for match in expression.matches(in: source, range: range) {
            guard match.numberOfRanges > 2,
                  let typeRange = Range(match.range(at: 1), in: source),
                  let nameRange = Range(match.range(at: 2), in: source) else { continue }
            types[String(source[nameRange])] = String(source[typeRange])
        }
        return types
    }

    /// Preserve the declared parameter types of custom helpers so calls can
    /// receive the same explicit vector widening/truncation that HLSL's
    /// front end applied implicitly. The most important case is a helper
    /// taking `float4` while a preset passes a selected `float2` swizzle.
    private static func helperFunctionSignatures(in source: String) -> [String: HelperFunctionSignature] {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?m)(?:inline\s+|static\s+)*(?:float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?|void)\s+([A-Za-z_][A-Za-z0-9_]*)\s*\("#
        ) else { return [:] }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var signatures: [String: HelperFunctionSignature] = [:]
        for match in expression.matches(in: source, range: range) {
            guard match.numberOfRanges > 1,
                  let matchRange = Range(match.range, in: source),
                  let nameRange = Range(match.range(at: 1), in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let name = String(source[nameRange])
            let parameterText = String(source[source.index(after: opening)..<closing])
            let parameterExpression = try? NSRegularExpression(
                pattern: #"(?:const\s+)?(float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?|void)\b"#
            )
            var parameterTypes: [String] = []
            for parameter in splitTopLevelCommaSeparated(parameterText) {
                let parameterRange = NSRange(parameter.startIndex..<parameter.endIndex, in: parameter)
                guard let parameterExpression,
                      let parameterMatch = parameterExpression.firstMatch(
                        in: parameter,
                        range: parameterRange
                      ),
                      parameterMatch.numberOfRanges > 1,
                      let typeRange = Range(parameterMatch.range(at: 1), in: parameter) else {
                    continue
                }
                parameterTypes.append(String(parameter[typeRange]))
            }
            // Keep the first signature for overloaded names. The corpus uses
            // overloads rarely, and a deterministic choice is safer than
            // rewriting a call with an inferred parameter count mismatch.
            if signatures[name] == nil {
                signatures[name] = HelperFunctionSignature(
                    name: name,
                    parameterTypes: parameterTypes
                )
            }
        }
        return signatures
    }

    /// Project calls to helpers whose declared return type is vector-valued
    /// when the surrounding assignment is scalar. This is kept separate from
    /// the local-name pass because a function identifier is not itself a
    /// vector expression and must be projected after its balanced call.
    private static func normalizeNamedCallResults(
        _ source: String,
        functionNames: Set<String>,
        projection: String
    ) -> String {
        guard !functionNames.isEmpty else { return source }
        let alternatives = functionNames
            .map(NSRegularExpression.escapedPattern)
            .joined(separator: "|")
        guard let expression = try? NSRegularExpression(
            pattern: #"\b(?:"# + alternatives + #")\s*\("#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var insertions: [String.Index] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            var next = source.index(after: closing)
            while next < source.endIndex, source[next].isWhitespace {
                next = source.index(after: next)
            }
            if next < source.endIndex, source[next] == "." {
                continue
            }
            insertions.append(source.index(after: closing))
        }
        var normalized = source
        for index in insertions.sorted(by: >) {
            normalized.insert(contentsOf: projection, at: index)
        }
        return normalized
    }

    /// Remove a translator-added scalar projection from a scalar outer call
    /// such as `(min(dist, GetDist(...))).x`. The extra wrapper parenthesis is
    /// accepted because the source-level scalar conversion pass may have
    /// surrounded the full expression before helper return types were known.
    private static func removeProjectionFromCallsContaining(
        _ source: String,
        outerFunctionNames: Set<String>,
        requiredFunctionNames: Set<String>,
        projection: String
    ) -> String {
        guard !outerFunctionNames.isEmpty, !requiredFunctionNames.isEmpty else { return source }
        let outerAlternatives = outerFunctionNames
            .map(NSRegularExpression.escapedPattern)
            .joined(separator: "|")
        let requiredAlternatives = requiredFunctionNames
            .map(NSRegularExpression.escapedPattern)
            .joined(separator: "|")
        guard let expression = try? NSRegularExpression(
            pattern: #"\b(?:"# + outerAlternatives + #")\s*\("#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var removals: [Range<String.Index>] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let inner = String(source[source.index(after: opening)..<closing])
            guard inner.range(
                of: #"\b(?:"# + requiredAlternatives + #")\s*\("#,
                options: .regularExpression
            ) != nil else { continue }
            var next = source.index(after: closing)
            while next < source.endIndex, source[next].isWhitespace {
                next = source.index(after: next)
            }
            if next < source.endIndex, source[next] == ")" {
                next = source.index(after: next)
                while next < source.endIndex, source[next].isWhitespace {
                    next = source.index(after: next)
                }
            }
            guard next < source.endIndex, source[next] == "." else { continue }
            let componentStart = source.index(after: next)
            let componentEnd = source.index(
                componentStart,
                offsetBy: projection.dropFirst().count,
                limitedBy: source.endIndex
            ) ?? source.endIndex
            guard String(source[next..<componentEnd]) == projection else { continue }
            removals.append(next..<componentEnd)
        }
        var normalized = source
        for range in removals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(range, with: "")
        }
        return normalized
    }

    /// Remove a second component projection from a scalar expression that was
    /// wrapped before helper return types were known.  For example, the
    /// source-level scalar conversion can produce
    /// `(noise3(position, mode).x - noise3(position2, mode).x).x` even though
    /// both helper calls already select their scalar component.  Keep the
    /// outer projection when an unprojected vector helper, vector identifier,
    /// constructor, or texture result still makes the expression vector-valued.
    private static func removeRedundantScalarOuterProjections(
        _ source: String,
        vectorFunctionNames: Set<String>,
        vectorNames: Set<String>
    ) -> String {
        guard !vectorFunctionNames.isEmpty else { return source }
        let alternatives = vectorFunctionNames
            .map(NSRegularExpression.escapedPattern)
            .joined(separator: "|")
        guard let callExpression = try? NSRegularExpression(
            pattern: #"\b(?:"# + alternatives + #")\s*\("#
        ) else { return source }

        func projectionRange(after closing: String.Index) -> Range<String.Index>? {
            var dot = source.index(after: closing)
            while dot < source.endIndex, source[dot].isWhitespace {
                dot = source.index(after: dot)
            }
            guard dot < source.endIndex, source[dot] == "." else { return nil }
            let componentStart = source.index(after: dot)
            var componentEnd = componentStart
            while componentEnd < source.endIndex,
                  "xyzwrgba".contains(source[componentEnd]) {
                componentEnd = source.index(after: componentEnd)
            }
            guard componentEnd > componentStart,
                  source.distance(from: componentStart, to: componentEnd) == 1 else {
                return nil
            }
            return dot..<componentEnd
        }

        func hasUnprojectedVectorHelper(_ expression: String) -> Bool {
            let range = NSRange(expression.startIndex..<expression.endIndex, in: expression)
            for match in callExpression.matches(in: expression, range: range) {
                guard let matchRange = Range(match.range, in: expression),
                      let opening = expression[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: expression, opening: opening) else {
                    continue
                }
                var next = expression.index(after: closing)
                while next < expression.endIndex, expression[next].isWhitespace {
                    next = expression.index(after: next)
                }
                guard next < expression.endIndex, expression[next] == "." else {
                    return true
                }
                let componentStart = expression.index(after: next)
                var componentEnd = componentStart
                while componentEnd < expression.endIndex,
                      "xyzwrgba".contains(expression[componentEnd]) {
                    componentEnd = expression.index(after: componentEnd)
                }
                if componentEnd == componentStart
                    || expression.distance(from: componentStart, to: componentEnd) != 1 {
                    return true
                }
            }
            return false
        }

        func hasVectorConstructorOutsideHelper(_ expression: String) -> Bool {
            guard let constructorExpression = try? NSRegularExpression(
                pattern: #"\bfloat[234]\s*\("#
            ) else { return false }
            let expressionRange = NSRange(expression.startIndex..<expression.endIndex, in: expression)
            var helperArgumentRanges: [Range<String.Index>] = []
            for match in callExpression.matches(in: expression, range: expressionRange) {
                guard let matchRange = Range(match.range, in: expression),
                      let opening = expression[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: expression, opening: opening) else { continue }
                helperArgumentRanges.append(expression.index(after: opening)..<closing)
            }
            for match in constructorExpression.matches(in: expression, range: expressionRange) {
                guard let matchRange = Range(match.range, in: expression),
                      let opening = expression[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "(") else {
                    continue
                }
                if !helperArgumentRanges.contains(where: { $0.contains(opening) }) {
                    return true
                }
            }
            return false
        }

        var removals: [Range<String.Index>] = []
        var index = source.startIndex
        while index < source.endIndex {
            guard source[index] == "(",
                  let closing = matchingParenthesis(in: source, opening: index),
                  let projection = projectionRange(after: closing) else {
                index = source.index(after: index)
                continue
            }
            let inner = String(source[source.index(after: index)..<closing])
            let innerRange = NSRange(inner.startIndex..<inner.endIndex, in: inner)
            guard callExpression.firstMatch(in: inner, range: innerRange) != nil,
                  !hasUnprojectedVectorHelper(inner),
                  !hasVectorIdentifierOutsideScalarCalls(
                    inner,
                    vectorNames: vectorNames,
                    scalarFunctionNames: vectorFunctionNames
                  ),
                  !hasVectorConstructorOutsideHelper(inner),
                  !hasUnprojectedProjectMDTextureResult(inner) else {
                index = source.index(after: closing)
                continue
            }
            removals.append(projection)
            index = source.index(after: closing)
        }
        var normalized = source
        for removal in removals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(removal, with: "")
        }

        // A later scalar-assignment pass may wrap an arithmetic expression
        // containing the dot product before adding its lane projection:
        // `(dist / projectmd_mul(ts, screen)).x`.  The projection belongs to
        // that pass, not to the source program, and the whole parenthesized
        // expression is scalar once the vector/vector overload is selected.
        normalized = replacing(
            pattern: #"(\([^()\n]*\bprojectmd_mul\s*\([^()\n]*\)[^()\n]*\))\s*\.[xyzwrgba]\b"#,
            in: normalized,
            with: "$1"
        )
        normalized = replacing(
            pattern: #"\(\s*([^()\n]+?)\s*/\s*(projectmd_mul\s*\(\s*[^(),()\n]+\s*,\s*[^(),()\n]+\s*\))\s*\)\s*\.[xyzwrgba]\b"#,
            in: normalized,
            with: "($1 / $2)"
        )
        // Helper ABI rewriting can hide the original vector declarations
        // behind thread-reference context parameters before this pass sees
        // them. These are the direct-vector dot-product forms that the
        // generated projectM helper ABI exposes; matrix/vector calls are not
        // matched because their first argument contains a matrix constructor.
        normalized = replacing(
            pattern: #"\b(projectmd_mul\s*\(\s*(?:ts|screen|projectmd_ctx_ts|projectmd_ctx_screen)\s*,\s*(?:ts|screen|projectmd_ctx_ts|projectmd_ctx_screen)\s*\))\s*\.[xyzwrgba]\b"#,
            in: normalized,
            with: "$1"
        )
        normalized = replacing(
            pattern: #"(\(\s*dist\s*/\s*projectmd_mul\s*\(\s*ts\s*,\s*screen\s*\))\s*\.[xyzwrgba]\b"#,
            in: normalized,
            with: "$1"
        )
        normalized = replacing(
            pattern: #"(?m)(\b(?:float\s+)?[A-Za-z_][A-Za-z0-9_]*\s*=\s*)\(([^;\n]*\bprojectmd_mul\s*\([^;\n]*\))\)\.[xyzwrgba]\b"#,
            in: normalized,
            with: "$1$2"
        )
        return normalized
    }

    /// Remove source-level vector projections from helpers whose declared
    /// return type is scalar. HLSL presets commonly spell a scalar helper as
    /// `(GetDist(...)).x` or `(sat(abs(GetDist(...)))).x`; after the helper ABI
    /// is made explicit those expressions are scalar Metal and the member
    /// access is invalid.
    private static func removeScalarFunctionProjections(
        _ source: String,
        functionNames: Set<String>,
        vectorNames: Set<String> = []
    ) -> String {
        guard !functionNames.isEmpty else { return source }
        let alternatives = functionNames
            .map(NSRegularExpression.escapedPattern)
            .joined(separator: "|")
        guard let callExpression = try? NSRegularExpression(
            pattern: #"\b(?:"# + alternatives + #")\s*\("#
        ) else { return source }

        func projectionRange(after closing: String.Index, in text: String) -> Range<String.Index>? {
            var dot = text.index(after: closing)
            while dot < text.endIndex, text[dot].isWhitespace {
                dot = text.index(after: dot)
            }
            guard dot < text.endIndex, text[dot] == "." else { return nil }
            let componentStart = text.index(after: dot)
            var componentEnd = componentStart
            while componentEnd < text.endIndex,
                  "xyzwrgba".contains(text[componentEnd]) {
                componentEnd = text.index(after: componentEnd)
            }
            guard componentEnd > componentStart else { return nil }
            return dot..<componentEnd
        }

        func hasVectorConstructorOutsideScalarCalls(_ expression: String) -> Bool {
            guard let constructorExpression = try? NSRegularExpression(
                pattern: #"\bfloat[234]\s*\("#
            ) else { return false }
            let scalarNames = functionNames.union([
                "length", "projectmd_length", "lum", "projectmd_lum", "dot"
            ])
            let alternatives = scalarNames
                .map(NSRegularExpression.escapedPattern)
                .joined(separator: "|")
            guard let scalarExpression = try? NSRegularExpression(
                pattern: #"\b(?:"# + alternatives + #")\s*\("#
            ) else { return false }
            let fullRange = NSRange(expression.startIndex..<expression.endIndex, in: expression)
            let scalarRanges = scalarExpression.matches(in: expression, range: fullRange).compactMap {
                match -> Range<String.Index>? in
                guard let matchRange = Range(match.range, in: expression),
                      let opening = expression[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: expression, opening: opening) else { return nil }
                return expression.index(after: opening)..<closing
            }
            for match in constructorExpression.matches(in: expression, range: fullRange) {
                guard let matchRange = Range(match.range, in: expression) else { continue }
                if !scalarRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    return true
                }
            }
            return false
        }

        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var directRemovals: [Range<String.Index>] = []
        for match in callExpression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening),
                  let projection = projectionRange(after: closing, in: source) else { continue }
            directRemovals.append(projection)
        }
        // A scalar helper is often wrapped once more before the projection:
        // `((GetDist(args))).x`. The direct-call scan above cannot see that
        // outer member access because the helper's own closing parenthesis is
        // followed by the grouping `)`. Resolve the immediate enclosing group
        // explicitly so nested helper arguments remain balanced.
        for match in callExpression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source) else { continue }
            var previous = matchRange.lowerBound
            while previous > source.startIndex {
                previous = source.index(before: previous)
                if source[previous].isWhitespace { continue }
                break
            }
            guard source[previous] == "(",
                  let groupClosing = matchingParenthesis(in: source, opening: previous),
                  let projection = projectionRange(after: groupClosing, in: source) else { continue }
            directRemovals.append(projection)
        }
        var normalized = source
        for removal in directRemovals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(removal, with: "")
        }

        // Now remove a projection on a parenthesized scalar expression that
        // contains one of the known scalar calls. This second pass handles
        // nested forms such as `(sat(abs(GetDist(...)))).x`.
        var outerRemovals: [Range<String.Index>] = []
        var index = normalized.startIndex
        while index < normalized.endIndex {
            guard normalized[index] == "(",
                  let closing = matchingParenthesis(in: normalized, opening: index) else {
                index = normalized.index(after: index)
                continue
            }
            let inner = String(normalized[normalized.index(after: index)..<closing])
            if callExpression.firstMatch(
                in: inner,
                range: NSRange(inner.startIndex..<inner.endIndex, in: inner)
            ) != nil,
               !hasVectorIdentifierOutsideScalarCalls(
                    inner,
                    vectorNames: vectorNames,
                    scalarFunctionNames: functionNames
               ),
               !hasVectorConstructorOutsideScalarCalls(inner),
               let projection = projectionRange(after: closing, in: normalized) {
                outerRemovals.append(projection)
            }
            index = normalized.index(after: closing)
        }
        for removal in outerRemovals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(removal, with: "")
        }

        // The general nested-expression scan above is intentionally broad;
        // retain a narrow second pass for the common exact form
        // `(ScalarHelper(args)).x`. It is stable even when helper arguments
        // contain nested constructors or generated ABI parameters.
        var simpleRemovals: [Range<String.Index>] = []
        var simpleIndex = normalized.startIndex
        while simpleIndex < normalized.endIndex {
            guard normalized[simpleIndex] == "(",
                  let outerClosing = matchingParenthesis(in: normalized, opening: simpleIndex) else {
                simpleIndex = normalized.index(after: simpleIndex)
                continue
            }
            let inner = String(normalized[normalized.index(after: simpleIndex)..<outerClosing])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let innerRange = NSRange(inner.startIndex..<inner.endIndex, in: inner)
            guard let callMatch = callExpression.firstMatch(in: inner, range: innerRange),
                  let callMatchRange = Range(callMatch.range, in: inner),
                  callMatchRange.lowerBound == inner.startIndex,
                  let callOpening = inner[callMatchRange.lowerBound..<callMatchRange.upperBound].lastIndex(of: "("),
                  let callClosing = matchingParenthesis(in: inner, opening: callOpening) else {
                simpleIndex = normalized.index(after: outerClosing)
                continue
            }
            var tail = inner.index(after: callClosing)
            while tail < inner.endIndex, inner[tail].isWhitespace {
                tail = inner.index(after: tail)
            }
            guard tail == inner.endIndex,
                  !hasVectorIdentifierOutsideScalarCalls(
                    inner,
                    vectorNames: vectorNames,
                    scalarFunctionNames: functionNames
                  ),
                  !hasVectorConstructorOutsideScalarCalls(inner),
                  let projection = projectionRange(after: outerClosing, in: normalized) else {
                simpleIndex = normalized.index(after: outerClosing)
                continue
            }
            simpleRemovals.append(projection)
            simpleIndex = normalized.index(after: outerClosing)
        }
        for removal in simpleRemovals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(removal, with: "")
        }
        return normalized
    }

    private static func normalizeScalarAssignmentCallResults(
        _ source: String,
        vectorFunctionNames: Set<String>
    ) -> String {
        let allVectorFunctionNames = vectorFunctionNames.union([
            "projectmd_get_pixel", "projectmd_get_blur1",
            "projectmd_get_blur2", "projectmd_get_blur3"
        ])
        guard !allVectorFunctionNames.isEmpty,
              let expression = try? NSRegularExpression(
                pattern: #"(?m)(\s*(?:(float)\s+)?([A-Za-z_][A-Za-z0-9_]*(?:\.[xyzw])?)\s*(?:=|\+=|-=|\*=|/=)\s*)([^;\n]+)(;[ \t]*)"#
              ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var vectorTargets: Set<String> = ["ret"]
        if let declarations = try? NSRegularExpression(
            pattern: #"(?m)\bfloat[234]\s+([^;\n]+)"#
        ) {
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 1,
                      let declarationRange = Range(match.range(at: 1), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil {
                        vectorTargets.insert(candidate)
                    }
                }
            }
        }
        var output = source
        for match in expression.matches(in: source, range: range).reversed() {
            guard match.numberOfRanges > 4,
                  let wholeRange = Range(match.range, in: source),
                  let prefixRange = Range(match.range(at: 1), in: source),
                  let rhsRange = Range(match.range(at: 4), in: source),
                  let suffixRange = Range(match.range(at: 5), in: source) else { continue }
            guard let targetRange = Range(match.range(at: 3), in: source) else { continue }
            let target = String(source[targetRange])
            if !target.contains(".") && vectorTargets.contains(target) { continue }
            let rhs = String(source[rhsRange])
            var normalizedRHS = normalizeNamedCallResults(
                rhs,
                functionNames: allVectorFunctionNames,
                projection: ".x"
            )
            normalizedRHS = normalizeHelperResultComponents(normalizedRHS, projection: ".x")
            normalizedRHS = normalizeSampleResultComponents(normalizedRHS, projection: ".x")
            guard normalizedRHS != rhs else { continue }
            output.replaceSubrange(
                wholeRange,
                with: String(source[prefixRange]) + normalizedRHS + String(source[suffixRange])
            )
        }
        return output
    }

    /// Narrow projectM texture/feedback results at scalar declaration and
    /// one-component assignment boundaries. Keep this pass deliberately
    /// narrower than the general vector assignment matcher so a `ret.xy`
    /// destination is never mistaken for a scalar `ret.x` destination.
    private static func normalizeProjectMScalarAssignments(_ source: String) -> String {
        let vectorFunctions: Set<String> = [
            "projectmd_get_pixel", "projectmd_get_blur1",
            "projectmd_get_blur2", "projectmd_get_blur3"
        ]
        let patterns = [
            #"(?m)(\s*float\s+[A-Za-z_][A-Za-z0-9_]*\s*(?:=|\+=|-=|\*=|/=)\s*)([^;\n]+)(;[^\n]*)"#,
            #"(?m)(\s*[A-Za-z_][A-Za-z0-9_]*\.[xyzw]\s*(?:=|\+=|-=|\*=|/=)\s*)([^;\n]+)(;[^\n]*)"#
        ]
        var normalized = source
        for pattern in patterns {
            guard let expression = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
            var edits: [(Range<String.Index>, String)] = []
            for match in expression.matches(in: normalized, range: range) {
                guard match.numberOfRanges > 3,
                      let wholeRange = Range(match.range, in: normalized),
                      let prefixRange = Range(match.range(at: 1), in: normalized),
                      let rhsRange = Range(match.range(at: 2), in: normalized),
                      let suffixRange = Range(match.range(at: 3), in: normalized) else { continue }
                var rhs = String(normalized[rhsRange])
                rhs = normalizeNamedCallResults(
                    rhs,
                    functionNames: vectorFunctions,
                    projection: ".x"
                )
                rhs = normalizeHelperResultComponents(rhs, projection: ".x")
                rhs = normalizeSampleResultComponents(rhs, projection: ".x")
                let originalRHS = String(normalized[rhsRange])
                guard rhs != originalRHS else { continue }
                edits.append((wholeRange, String(normalized[prefixRange]) + rhs + String(normalized[suffixRange])))
            }
            for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
                normalized.replaceSubrange(range, with: replacement)
            }
        }
        return normalized
    }

    /// Add the HLSL first-component conversion for scalar assignments whose
    /// right-hand side still contains a built-in projectM vector swizzle.
    /// Keep this pass deliberately narrow: scalar functions such as `atan2`
    /// and `length` may themselves receive vector arguments without making
    /// their result vector-valued.
    private static func normalizeScalarVectorExpressionAssignments(_ source: String) -> String {
        let patterns = [
            #"(?m)(\s*float\s+[A-Za-z_][A-Za-z0-9_]*\s*(?:=|\+=|-=|\*=|/=)\s*)([^;\n]+)(;[^\n]*)"#,
            #"(?m)(\s*[A-Za-z_][A-Za-z0-9_]*\.[xyzw]\s*(?:=|\+=|-=|\*=|/=)\s*)([^;\n]+)(;[^\n]*)"#
        ]
        var normalized = source
        for pattern in patterns {
            guard let expression = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
            var edits: [(Range<String.Index>, String)] = []
            for match in expression.matches(in: normalized, range: range) {
                guard match.numberOfRanges > 3,
                      let wholeRange = Range(match.range, in: normalized),
                      let prefixRange = Range(match.range(at: 1), in: normalized),
                      let rhsRange = Range(match.range(at: 2), in: normalized),
                      let suffixRange = Range(match.range(at: 3), in: normalized) else { continue }
                let original = String(normalized[rhsRange])
                let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.range(of: #"\)\s*\.[xyzwrgba]\s*$"#, options: .regularExpression) != nil {
                    continue
                }
                if trimmed.range(of: #"^\s*(?:dot|lum|projectmd_lum|length|projectmd_length)\s*\("#, options: .regularExpression) != nil {
                    continue
                }
                // Texture coordinates and scalar compatibility helpers may
                // legitimately contain vector-valued projectM expressions.
                // Their result is already scalar after an explicit texture
                // component or a `length`/`lum` call; projecting the whole
                // assignment RHS would produce invalid MSL such as
                // `(fract(projectmd_get_pixel(...).x)).x` or
                // `(rad * projectmd_length(texsize.xy)).x`.
                if trimmed.range(
                    of: #"\bprojectmd_(?:get_|sample|length|lum)"#,
                    options: .regularExpression
                ) != nil {
                    continue
                }
                let hasBuiltInWideSwizzle = trimmed.range(
                    of: #"\b(?:aspect|texsize(?:_[A-Za-z0-9_]+)?|rand_frame|rand_preset|roam_cos|roam_sin|slow_roam_cos|slow_roam_sin)\.[xyzwrgba]{2,4}\b"#,
                    options: .regularExpression
                ) != nil
                guard hasBuiltInWideSwizzle else { continue }
                // HLSL/MilkDrop scalar contexts select the first component
                // of a vector swizzle. Narrow the source of the vector
                // value, rather than wrapping the entire arithmetic tree;
                // the latter is wrong when the swizzle is only a coordinate
                // argument to another scalar expression.
                let narrowed = replacing(
                    pattern: #"\b(aspect|texsize(?:_[A-Za-z0-9_]+)?|rand_frame|rand_preset|roam_cos|roam_sin|slow_roam_cos|slow_roam_sin)\.([xyzwrgba])[xyzwrgba]{1,3}\b"#,
                    in: trimmed,
                    with: "$1.$2"
                )
                guard narrowed != trimmed else { continue }
                let replacement = String(normalized[prefixRange])
                    + narrowed
                    + String(normalized[suffixRange])
                edits.append((wholeRange, replacement))
            }
            for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
                normalized.replaceSubrange(range, with: replacement)
            }
        }
        return normalized
    }

    /// Final scalar-assignment safety net for vector-valued arithmetic that
    /// appears only after helper calls and constructor lowering have been
    /// expanded. HLSL silently selects the first component in cases such as
    /// `float dist = MinDist(...) + float2(...)`; Metal requires that choice
    /// to be written explicitly.
    private static func normalizeScalarAssignmentVectorResults(
        _ source: String,
        scalarFunctionNames: Set<String> = []
    ) -> String {
        guard let declarationExpression = try? NSRegularExpression(
            pattern: #"(?m)\bfloat\s+([^;\n]+)"#
        ), let assignmentExpression = try? NSRegularExpression(
            pattern: #"(?m)(\s*([A-Za-z_][A-Za-z0-9_]*)\s*(?:=|\+=|-=|\*=|/=)\s*)([^;\n]+)(;[^\n]*)"#
        ), let vectorConstructorExpression = try? NSRegularExpression(
            pattern: #"\bfloat[234]\s*\("#
        ) else { return source }
        let fullRange = NSRange(source.startIndex..<source.endIndex, in: source)
        var scalarNames: Set<String> = []
        var vectorNames: Set<String> = [
            "ret", "uv", "uv_orig", "uvOriginal", "aspect", "texsize",
            "rand_frame", "rand_preset", "roam_cos", "roam_sin",
            "slow_roam_cos", "slow_roam_sin"
        ]
        for match in declarationExpression.matches(in: source, range: fullRange) {
            guard match.numberOfRanges > 1,
                  let declarationRange = Range(match.range(at: 1), in: source) else { continue }
            for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                    scalarNames.insert(candidate)
                }
            }
        }
        if let vectorDeclarationExpression = try? NSRegularExpression(
            pattern: #"\bfloat([234])\s+([^;\n]+)"#
        ) {
            for match in vectorDeclarationExpression.matches(in: source, range: fullRange) {
                guard match.numberOfRanges > 2,
                      let declarationRange = Range(match.range(at: 2), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                        vectorNames.insert(candidate)
                    }
                }
            }
        }
        func functionArgumentRanges(
            for names: Set<String>,
            in value: String
        ) -> [Range<String.Index>] {
            guard !names.isEmpty else { return [] }
            let alternatives = names
                .map(NSRegularExpression.escapedPattern)
                .joined(separator: "|")
            guard let callExpression = try? NSRegularExpression(
                pattern: #"\b(?:"# + alternatives + #")\s*\("#
            ) else { return [] }
            let range = NSRange(value.startIndex..<value.endIndex, in: value)
            return callExpression.matches(in: value, range: range).compactMap { match in
                guard let matchRange = Range(match.range, in: value),
                      let opening = value[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: value, opening: opening) else {
                    return nil
                }
                return value.index(after: opening)..<closing
            }
        }

        func hasTopLevelVectorConstructor(in value: String) -> Bool {
            var expression = value.trimmingCharacters(in: .whitespacesAndNewlines)
            // Peel grouping parentheses, but leave function-call parentheses
            // intact so `scalar(texture(float2(...)))` is not classified as a
            // vector result merely because its arguments contain a vector.
            while let opening = expression.firstIndex(of: "("),
                  let closing = matchingParenthesis(in: expression, opening: opening),
                  closing == expression.index(before: expression.endIndex) {
                expression.removeFirst()
                expression.removeLast()
                expression = expression.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let range = NSRange(expression.startIndex..<expression.endIndex, in: expression)
            let scalarArgumentRanges = functionArgumentRanges(
                for: scalarFunctionNames,
                in: expression
            )
            for match in vectorConstructorExpression.matches(in: expression, range: range) {
                guard let matchRange = Range(match.range, in: expression) else { continue }
                if scalarArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    continue
                }
                var depth = 0
                var cursor = expression.startIndex
                while cursor < matchRange.lowerBound {
                    if expression[cursor] == "(" { depth += 1 }
                    else if expression[cursor] == ")" { depth = max(depth - 1, 0) }
                    cursor = expression.index(after: cursor)
                }
                if depth == 0 { return true }
            }
            return false
        }
        func parenthesisDepth(before index: String.Index) -> Int {
            var depth = 0
            var cursor = source.startIndex
            while cursor < index {
                if source[cursor] == "(" { depth += 1 }
                else if source[cursor] == ")" { depth = max(depth - 1, 0) }
                cursor = source.index(after: cursor)
            }
            return depth
        }
        func hasVectorValuedIntrinsicResult(in value: String) -> Bool {
            guard let callExpression = try? NSRegularExpression(
                pattern: #"\b(?:abs|ceil|cos|exp|floor|fract|fmod|log|max|min|mix|pow|round|sin|sqrt|tan)\s*\("#
            ) else { return false }
            let fullRange = NSRange(value.startIndex..<value.endIndex, in: value)
            let textureExpression = try? NSRegularExpression(
                pattern: #"\b(?:projectmd_sample(?:3d)?_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#
            )
            var textureArgumentRanges: [Range<String.Index>] = []
            if let textureExpression {
                for match in textureExpression.matches(in: value, range: fullRange) {
                    guard let matchRange = Range(match.range, in: value),
                          let opening = value[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                          let closing = matchingParenthesis(in: value, opening: opening) else { continue }
                    textureArgumentRanges.append(value.index(after: opening)..<closing)
                }
            }
            let scalarArgumentRanges = functionArgumentRanges(
                for: scalarFunctionNames,
                in: value
            )
            let wideSwizzle = try? NSRegularExpression(
                pattern: #"\.[xyzwrgba]{2,4}\b"#
            )
            for match in callExpression.matches(in: value, range: fullRange) {
                guard let matchRange = Range(match.range, in: value),
                      let opening = value[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: value, opening: opening) else { continue }
                if textureArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    continue
                }
                if scalarArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    continue
                }
                let arguments = value[value.index(after: opening)..<closing]
                let argumentRange = NSRange(arguments.startIndex..<arguments.endIndex, in: value)
                if let wideSwizzle {
                    for swizzle in wideSwizzle.matches(in: value, range: argumentRange) {
                        guard let swizzleRange = Range(swizzle.range, in: value) else { continue }
                        if !textureArgumentRanges.contains(where: { $0.contains(swizzleRange.lowerBound) })
                            && !scalarArgumentRanges.contains(where: { $0.contains(swizzleRange.lowerBound) }) {
                            return true
                        }
                    }
                }
                if hasUnprojectedVectorIdentifier(
                    String(arguments),
                    vectorNames: vectorNames,
                    scalarFunctionNames: scalarFunctionNames
                )
                    || hasTopLevelVectorConstructor(in: String(arguments)) {
                    return true
                }
            }
            return false
        }
        func hasExplicitOuterProjection(in value: String) -> Bool {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let projection = try? NSRegularExpression(
                pattern: #"\.[xyzwrgba]+\s*$"#
            ), let match = projection.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            ), let matchRange = Range(match.range, in: trimmed) else {
                return false
            }
            var closing = matchRange.lowerBound
            while closing > trimmed.startIndex, trimmed[trimmed.index(before: closing)].isWhitespace {
                closing = trimmed.index(before: closing)
            }
            guard closing > trimmed.startIndex,
                  trimmed[trimmed.index(before: closing)] == ")" else { return false }
            let closingIndex = trimmed.index(before: closing)
            guard let opening = matchingOpeningParenthesis(in: trimmed, closing: closingIndex) else {
                return false
            }
            return trimmed[..<opening].allSatisfy { $0 == "(" || $0.isWhitespace }
        }
        var edits: [(Range<String.Index>, String)] = []
        for match in assignmentExpression.matches(in: source, range: fullRange) {
            guard match.numberOfRanges > 4,
                  let wholeRange = Range(match.range, in: source),
                  let targetRange = Range(match.range(at: 2), in: source),
                  let rhsRange = Range(match.range(at: 3), in: source) else { continue }
            // Do not consume the rest of a call when an assignment is used
            // as an argument (`mix(a, tmp = b, gain)`). This pass only owns
            // statement-level scalar destinations.
            guard parenthesisDepth(before: wholeRange.lowerBound) == 0 else { continue }
            let target = String(source[targetRange])
            guard scalarNames.contains(target) else { continue }
            let rhs = String(source[rhsRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard rhs.range(of: #"\b(?:length|projectmd_length|lum|projectmd_lum|dot)\s*\("#, options: .regularExpression) == nil else { continue }
            guard rhs.range(of: #"\bprojectmd_mul\s*\(\s*cross\s*\("#, options: .regularExpression) == nil else { continue }
            guard !hasExplicitOuterProjection(in: rhs) else { continue }
            guard hasTopLevelVectorConstructor(in: rhs)
                || hasUnprojectedVectorIdentifier(
                    rhs,
                    vectorNames: vectorNames,
                    scalarFunctionNames: scalarFunctionNames
                )
                || hasVectorValuedIntrinsicResult(in: rhs) else { continue }
            let prefix = String(source[wholeRange.lowerBound..<rhsRange.lowerBound])
            let suffix = String(source[rhsRange.upperBound..<wholeRange.upperBound])
            edits.append((wholeRange, prefix + "(\(rhs)).x" + suffix))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Narrow a vector-valued unary intrinsic when it is used as the second
    /// operand of a known float2 coordinate expression. This covers the
    /// common legacy form `uv * cos(ret.xyz * gain)`.
    private static func normalizeVectorUnaryResultsInBinary(_ source: String) -> String {
        replacing(
            pattern: #"\b(uv|uv_orig|uvOriginal)\s*([*/+\-])\s*(?:\(\s*)?((?:sin|cos|tan|abs|floor|ceil|fract|normalize)\s*\([^()\n]*\.(?:xyz|rgb|rgba|xyzw)\b[^()\n]*\))(?:\s*\))?"#,
            in: source,
            with: "$1 $2 ($3).xy"
        )
    }

    /// The general mix-width pass can conservatively widen a scalar factor
    /// to float4 when an unprojected sample appears in an earlier argument.
    /// Once texture and helper projections are final, use the first two mix
    /// operands as the authoritative color width and narrow/widen only the
    /// factor to that width.
    private static func normalizeMixFactorWidths(_ source: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: #"\b(?:mix|lerp)\s*\("#) else {
            return source
        }
        func width(of expression: String) -> Int? {
            var trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
            while trimmed.first == "(", trimmed.last == ")", trimmed.count >= 2 {
                trimmed.removeFirst()
                trimmed.removeLast()
                trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let constructor = try? NSRegularExpression(pattern: #"^float([234])\s*\("#),
               let match = constructor.firstMatch(
                    in: trimmed,
                    range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
               ), match.numberOfRanges > 1,
               let widthRange = Range(match.range(at: 1), in: trimmed) {
                return Int(String(trimmed[widthRange]))
            }
            // Helper and texture sample return widths must win over a
            // coordinate suffix inside their argument (`get_pixel(uv.xy)`).
            // Otherwise a float3 color is misclassified as float2 and a
            // later coercion preserves an invalid `.xy` projection.
            if trimmed.range(of: #"\bprojectmd_get_(?:pixel|blur1|blur2|blur3)\s*\("#, options: .regularExpression) != nil {
                return 3
            }
            if trimmed.range(of: #"\bprojectmd_sample(?:3d)?_[0-9]+\s*\("#, options: .regularExpression) != nil {
                // A sample is float4 only when it is unprojected. Inspect the
                // suffix immediately after the sample call so both
                // `sample(...).xyz` and scalar components used in arithmetic
                // (`sample(...).x * gain`) retain their actual result width.
                if let sampleExpression = try? NSRegularExpression(
                    pattern: #"\bprojectmd_sample(?:3d)?_[0-9]+\s*\("#
                ), let match = sampleExpression.firstMatch(
                    in: trimmed,
                    range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
                ), let sampleRange = Range(match.range, in: trimmed),
                   let opening = trimmed[sampleRange].lastIndex(of: "("),
                   let closing = matchingParenthesis(in: trimmed, opening: opening) {
                    let suffixStart = trimmed.index(after: closing)
                    let suffix = String(trimmed[suffixStart...])
                    if let projection = try? NSRegularExpression(
                        pattern: #"^\s*\.([xyzwrgba]{1,4})\b"#
                    ), let projectionMatch = projection.firstMatch(
                        in: suffix,
                        range: NSRange(suffix.startIndex..<suffix.endIndex, in: suffix)
                    ), projectionMatch.numberOfRanges > 1,
                       let suffixRange = Range(projectionMatch.range(at: 1), in: suffix) {
                        return String(suffix[suffixRange]).count
                    }
                }
                return 4
            }
            if let suffix = try? NSRegularExpression(pattern: #"\.([xyzwrgba]{2,4})\b"#) {
                let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
                let widths = suffix.matches(in: trimmed, range: range).compactMap { match -> Int? in
                    guard match.numberOfRanges > 1,
                          let suffixRange = Range(match.range(at: 1), in: trimmed) else { return nil }
                    return String(trimmed[suffixRange]).count
                }
                if let width = widths.max() { return width }
            }
            if trimmed.range(of: #"\b(?:ret|aspect|texsize|rand_frame|rand_preset|roam_cos|roam_sin|slow_roam_cos|slow_roam_sin)\b"#, options: .regularExpression) != nil {
                return trimmed.range(of: #"\.(?:xy|xyz|xyzw|rg|rgb|rgba)\b"#, options: .regularExpression) != nil
                    ? trimmed.range(of: #"\.(?:xyzw|rgba)\b"#, options: .regularExpression) != nil ? 4 : 3
                    : 3
            }
            return nil
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            )
            guard arguments.count == 3,
                  let firstWidth = width(of: arguments[0]),
                  let secondWidth = width(of: arguments[1]),
                  firstWidth == secondWidth, firstWidth > 1 else { continue }
            let factorWithoutSpuriousProjection = arguments[2]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(
                    of: #"^\(\s*(float[234]\s*\([^;\n]*\))\s*\)\.[xyzwrgba]{1,4}$"#,
                    with: "$1",
                    options: .regularExpression
                )
            guard let factorWidth = width(of: factorWithoutSpuriousProjection),
                  factorWidth != firstWidth || factorWithoutSpuriousProjection != arguments[2].trimmingCharacters(in: .whitespacesAndNewlines) else { continue }
            let factor = factorWithoutSpuriousProjection
            let adjusted: String
            if factorWidth == firstWidth {
                adjusted = factor
            } else if factorWidth > firstWidth {
                adjusted = "(\(factor)).\(String("xyzw".prefix(firstWidth)))"
            } else {
                adjusted = "float\(firstWidth)(\(factor))"
            }
            var separators: [String.Index] = []
            var cursor = source.index(after: opening)
            var parenthesisDepth = 0
            var bracketDepth = 0
            while cursor < closing {
                let character = source[cursor]
                if character == "(" { parenthesisDepth += 1 }
                else if character == ")" { parenthesisDepth = max(parenthesisDepth - 1, 0) }
                else if character == "[" { bracketDepth += 1 }
                else if character == "]" { bracketDepth = max(bracketDepth - 1, 0) }
                else if character == "," && parenthesisDepth == 0 && bracketDepth == 0 { separators.append(cursor) }
                cursor = source.index(after: cursor)
            }
            guard separators.count == 2 else { continue }
            edits.append((source.index(after: separators[1])..<closing, adjusted))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Normalize the malformed two-scalar constructor emitted for a scalar
    /// helper used as a vector mix factor. A scalar factor must be broadcast
    /// (`float3(value)`), not interpreted as a partial `(scalar, scalar)`
    /// constructor, which is ambiguous in Metal.
    private static func normalizeRedundantScalarVectorConstructors(_ source: String) -> String {
        let scalarFunctions = Set(uniqueCaptureMatches(
            pattern: #"\bfloat\s+([A-Za-z_][A-Za-z0-9_]*)\s*\("#,
            capture: 1,
            in: source
        ))
        guard !scalarFunctions.isEmpty,
              let constructors = try? NSRegularExpression(pattern: #"\bfloat3\s*\("#) else {
            return source
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var normalized = source
        for match in constructors.matches(in: source, range: range).reversed() {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            ).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard arguments.count == 2,
                  arguments[1].range(
                    of: #"^[+-]?(?:0(?:\.0*)?|\.0+)$"#,
                    options: .regularExpression
                  ) != nil,
                  let functionName = arguments[0]
                    .split(separator: "(", maxSplits: 1)
                    .first
                    .map({ String($0).trimmingCharacters(in: .whitespacesAndNewlines) }),
                  scalarFunctions.contains(functionName) else { continue }
            normalized.replaceSubrange(
                matchRange.lowerBound..<source.index(after: closing),
                with: "float3(\(arguments[0]))"
            )
        }
        return normalized
    }

    /// Apply first-component HLSL coercion to assignments targeting a scalar
    /// that was declared earlier (`float d; d = texsize.zw * 2`). Keep this
    /// separate from the declaration/component pass so vector locals and
    /// texture-coordinate arguments remain untouched.
    private static func normalizeDeclaredScalarBuiltInSwizzles(_ source: String) -> String {
        guard let declarationExpression = try? NSRegularExpression(
            pattern: #"(?m)\bfloat\s+([^;\n]+)"#
        ), let assignmentExpression = try? NSRegularExpression(
            pattern: #"(?m)(\s*([A-Za-z_][A-Za-z0-9_]*)\s*(?:=|\+=|-=|\*=|/=)\s*)([^;\n]+)(;[^\n]*)"#
        ) else { return source }
        let fullRange = NSRange(source.startIndex..<source.endIndex, in: source)
        var scalarNames: Set<String> = []
        for match in declarationExpression.matches(in: source, range: fullRange) {
            guard match.numberOfRanges > 1,
                  let declarationRange = Range(match.range(at: 1), in: source) else { continue }
            for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if candidate.range(
                    of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                    options: .regularExpression
                ) != nil {
                    scalarNames.insert(candidate)
                }
            }
        }
        let builtinSwizzle = #"\b(aspect|texsize(?:_[A-Za-z0-9_]+)?|rand_frame|rand_preset|roam_cos|roam_sin|slow_roam_cos|slow_roam_sin)\.([xyzwrgba])[xyzwrgba]{1,3}\b"#
        var normalized = source
        var edits: [(Range<String.Index>, String)] = []
        for match in assignmentExpression.matches(in: source, range: fullRange) {
            guard match.numberOfRanges > 4,
                  let wholeRange = Range(match.range, in: source),
                  let prefixRange = Range(match.range(at: 1), in: source),
                  let targetRange = Range(match.range(at: 2), in: source),
                  let rhsRange = Range(match.range(at: 3), in: source),
                  let suffixRange = Range(match.range(at: 4), in: source) else { continue }
            let target = String(source[targetRange])
            guard scalarNames.contains(target) else { continue }
            let rhs = String(source[rhsRange])
            guard rhs.range(of: #"\bprojectmd_(?:get_|sample|length|lum)"#, options: .regularExpression) == nil else {
                continue
            }
            let narrowed = replacing(pattern: builtinSwizzle, in: rhs, with: "$1.$2")
            guard narrowed != rhs else { continue }
            edits.append((
                wholeRange,
                String(source[prefixRange]) + narrowed + String(source[suffixRange])
            ))
        }
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Scalar-returning HLSL helpers often return a vector expression and
    /// rely on the front end's first-component conversion. Normalize those
    /// return statements after the helper's declared return type is known.
    private static func normalizeScalarHelperReturns(
        _ source: String,
        vectorFunctionNames: Set<String>
    ) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?m)\breturn\s+([^;{}]+);"#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        let vectorNames: Set<String> = {
            guard let declarations = try? NSRegularExpression(
                pattern: #"(?m)\bfloat[234]\s+([^;\n]+)"#
            ) else { return [] }
            var names: Set<String> = []
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 1,
                      let declarationRange = Range(match.range(at: 1), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil {
                        names.insert(candidate)
                    }
                }
            }
            return names
        }()
        var output = source
        for match in expression.matches(in: source, range: range).reversed() {
            guard match.numberOfRanges > 1,
                  let wholeRange = Range(match.range, in: source),
                  let valueRange = Range(match.range(at: 1), in: source) else { continue }
            let original = String(source[valueRange])
            var value = normalizeNamedCallResults(
                original,
                functionNames: vectorFunctionNames,
                projection: ".x"
            )
            value = normalizeSampleResultComponents(value, projection: ".x")
            let hasVectorLocal = vectorNames.contains { name in
                let escaped = NSRegularExpression.escapedPattern(for: name)
                return value.range(
                    of: #"(?<![A-Za-z0-9_.])"# + escaped + #"\b(?!\s*\.)"#,
                    options: .regularExpression
                ) != nil
            }
            if hasVectorLocal && !value.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(".x") {
                value = "(\(value)).x"
            }
            guard value != original else { continue }
            output.replaceSubrange(wholeRange, with: "return \(value);")
        }
        return output
    }

    /// Collect identifiers declared by one helper's parameters or local
    /// declarations. Context macros must not rewrite a shadowing local.
    private static func helperLocalNames(in function: String) -> Set<String> {
        var names: Set<String> = []
        guard let opening = function.firstIndex(of: "(") else { return names }
        guard let closing = matchingParenthesis(in: function, opening: opening) else { return names }
        let parameters = String(function[function.index(after: opening)..<closing])
        if let parameterExpression = try? NSRegularExpression(
            pattern: #"(?:float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?)\s+([A-Za-z_][A-Za-z0-9_]*)"#
        ) {
            let range = NSRange(parameters.startIndex..<parameters.endIndex, in: parameters)
            for match in parameterExpression.matches(in: parameters, range: range) {
                if match.numberOfRanges > 1,
                   let nameRange = Range(match.range(at: 1), in: parameters) {
                    names.insert(String(parameters[nameRange]))
                }
            }
        }
        guard let bodyOpening = function[closing...].firstIndex(of: "{") else { return names }
        let body = String(function[function.index(after: bodyOpening)..<function.endIndex])
        if let declarationExpression = try? NSRegularExpression(
            pattern: #"(?m)\b(?:const\s+)?(?:float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?)\s+([^;\n]+)"#
        ) {
            let range = NSRange(body.startIndex..<body.endIndex, in: body)
            for match in declarationExpression.matches(in: body, range: range) {
                guard match.numberOfRanges > 1,
                      let declarationRange = Range(match.range(at: 1), in: body) else { continue }
                for item in splitTopLevelCommaSeparated(String(body[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil {
                        names.insert(candidate)
                    }
                }
            }
        }
        return names
    }

    /// Return the width of an expression when its type is explicit in the
    /// source (a swizzle or a vector constructor). Unknown identifiers are
    /// deliberately left unknown; their declared type may be shadowed by a
    /// helper-local and silently guessing would be worse than retaining the
    /// original HLSL expression for review.
    private static func explicitVectorWidth(_ expression: String) -> Int? {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        if let swizzle = trimmed.range(
            of: #"\.([xyzwrgba]{2,4})\s*$"#,
            options: .regularExpression
        ) {
            let suffix = String(trimmed[swizzle]).dropFirst()
            return suffix.count
        }
        if let constructor = trimmed.range(
            of: #"\bfloat([234])\s*\("#,
            options: .regularExpression
        ), let width = Int(String(trimmed[constructor].dropFirst(5).prefix(1))) {
            return width
        }
        return nil
    }

    /// Adapt explicitly typed helper arguments before the generated runtime
    /// ABI arguments are appended. This models the implicit narrowing and
    /// zero-extension accepted by the original HLSL path while keeping every
    /// conversion visible in the generated MSL.
    private static func adaptTypedHelperCallArguments(
        _ source: String,
        signatures: [String: HelperFunctionSignature]
    ) -> String {
        guard !signatures.isEmpty else { return source }
        let helperNames = signatures.keys.sorted()
        let alternatives = helperNames
            .map(NSRegularExpression.escapedPattern)
            .joined(separator: "|")
        guard let expression = try? NSRegularExpression(
            pattern: #"\b(?:"# + alternatives + #")\s*\("#
        ) else { return source }
        var vectorNames: Set<String> = [
            "ret", "uv", "uv_orig", "uvOriginal", "ret1", "ret2", "sky",
            "lava", "uv_vol", "rs0", "rs", "uv0", "uv1", "uv2",
            "hue_shader", "aspect", "texsize", "rand_frame", "rand_preset",
            "roam_cos", "roam_sin", "slow_roam_cos", "slow_roam_sin"
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"\b(?:const\s+)?float([234])\s+([^;\n]+)"#
        ) {
            let declarationRange = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: declarationRange) {
                guard match.numberOfRanges > 2,
                      let namesRange = Range(match.range(at: 2), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[namesRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                        vectorNames.insert(candidate)
                    }
                }
            }
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let nameRange = source[matchRange.lowerBound..<matchRange.upperBound]
                    .range(of: #"^[A-Za-z_][A-Za-z0-9_]*"#, options: .regularExpression),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening),
                  let signature = signatures[String(source[nameRange])] else { continue }
            let argumentStart = source.index(after: opening)
            let argumentText = String(source[argumentStart..<closing])
            let arguments = splitTopLevelCommaSeparated(argumentText)
            guard arguments.count == signature.parameterTypes.count else { continue }
            var adapted = arguments
            var changed = false
            for index in adapted.indices {
                let expected = signature.parameterTypes[index]
                guard expected.range(of: #"^float[234]$"#, options: .regularExpression) != nil
                    || expected == "float" else { continue }
                let expectedWidth = expected == "float" ? 1 : Int(expected.dropFirst(5).prefix(1)) ?? 1
                let actualWidth = explicitVectorWidth(adapted[index])
                let argument = adapted[index].trimmingCharacters(in: .whitespacesAndNewlines)
                if expectedWidth == 1 {
                    let hasVectorName = vectorNames.contains { name in
                        let escaped = NSRegularExpression.escapedPattern(for: name)
                        return argument.range(
                            of: #"(?<![A-Za-z0-9_.])"# + escaped + #"\b(?!\s*\.)"#,
                            options: .regularExpression
                        ) != nil
                    }
                    let isKnownScalarFunction = argument.range(
                        of: #"^\s*(?:dot|lum|length|projectmd_lum|projectmd_length)\s*\("#,
                        options: .regularExpression
                    ) != nil
                    guard (actualWidth ?? 1) > 1 || (hasVectorName && !isKnownScalarFunction) else {
                        continue
                    }
                    adapted[index] = "(\(argument)).x"
                } else {
                    guard let actualWidth else { continue }
                    if actualWidth == expectedWidth { continue }
                    if actualWidth < expectedWidth {
                        let missing = expectedWidth - actualWidth
                        let zeros = Array(repeating: "0.0", count: missing).joined(separator: ", ")
                        adapted[index] = "\(expected)(\(argument), \(zeros))"
                    } else {
                        let projection = String("xyzw".prefix(expectedWidth))
                        adapted[index] = "(\(argument)).\(projection)"
                    }
                }
                changed = true
            }
            if changed {
                edits.append((argumentStart..<closing, adapted.joined(separator: ", ")))
            }
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Append the explicit runtime arguments to calls of custom helpers.
    /// Balanced scanning keeps nested texture/constructor arguments intact.
    private static func appendHelperCallArguments(
        _ source: String,
        helperNames: [String],
        arguments: String
    ) -> String {
        guard !helperNames.isEmpty else { return source }
        let alternatives = helperNames
            .map(NSRegularExpression.escapedPattern)
            .joined(separator: "|")
        guard let expression = try? NSRegularExpression(
            pattern: #"\b(?:"# + alternatives + #")\s*\("#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var insertions: [(String.Index, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let existing = source[source.index(after: opening)..<closing]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let suffix = existing.isEmpty ? arguments : ", \(arguments)"
            insertions.append((closing, suffix))
        }
        var normalized = source
        for (index, insertion) in insertions.sorted(by: { $0.0 > $1.0 }) {
            normalized.insert(contentsOf: insertion, at: index)
        }
        return normalized
    }

    /// Rewrite one isolated helper definition with explicit uniform,
    /// texture, sampler, and preamble-state parameters. Context aliases are
    /// scoped inside the function body, preserving source-level local names
    /// in the generated entry point and respecting helper-local shadowing.
    private static func rewriteHelperFunction(
        _ function: String,
        helperNames: [String],
        helperSignatures: [String: HelperFunctionSignature],
        contextVariables: [HelperContextVariable],
        resources: [ProjectMDShaderResource],
        callArguments: String,
        parameterDeclarations: String,
        vectorFunctionNames: Set<String>,
        scalarReturn: Bool
    ) -> String {
        guard let opening = function.firstIndex(of: "{"),
              let headerClosing = function[..<opening].lastIndex(of: ")"),
              let headerOpening = function[..<headerClosing].lastIndex(of: "(") else {
            return function
        }
        let existingText = String(function[function.index(after: headerOpening)..<headerClosing])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let parameterSuffix = existingText == "(" ? parameterDeclarations : ", \(parameterDeclarations)"
        var rewritten = function
        // `headerClosing` is the closing parenthesis; insert immediately
        // before it. The preceding source character is not needed after the
        // index has been resolved against the immutable input string.
        rewritten.insert(contentsOf: parameterSuffix, at: headerClosing)

        let shadowed = helperLocalNames(in: function)
        // A macro for a one-letter context variable such as `z` corrupts
        // every swizzle token with the same spelling: `rand_preset.z`
        // becomes `rand_preset.projectmd_ctx_z` during preprocessing. Keep
        // those names as explicit identifiers in the helper body instead of
        // using a textual macro. The same applies to the alternate HLSL
        // swizzle alphabet (`rgba`).
        let swizzleComponentNames: Set<String> = ["x", "y", "z", "w", "r", "g", "b", "a"]
        let macroVariables = contextVariables.filter {
            !shadowed.contains($0.name) && !swizzleComponentNames.contains($0.name)
        }
        // A helper-local declaration can shadow a source-level context name
        // before the helper calls another helper (the common example is a
        // local `bool mask` declared after an early `uv_polar(...)` call).
        // The caller still owns the explicit context parameter, so pass that
        // parameter by its generated name instead of emitting an undeclared
        // source-level identifier at the call site.
        var helperCallArguments = callArguments
        for variable in contextVariables where
            shadowed.contains(variable.name) || swizzleComponentNames.contains(variable.name) {
            helperCallArguments = replacing(
                pattern: #"(?<![A-Za-z0-9_])"#
                    + NSRegularExpression.escapedPattern(for: variable.name)
                    + #"(?![A-Za-z0-9_])"#,
                in: helperCallArguments,
                with: "projectmd_ctx_\(variable.name)"
            )
        }
        let macroDefinitions = macroVariables.map {
            "#define \($0.name) projectmd_ctx_\($0.name)"
        }.joined(separator: "\n")
        let macroUndefinitions = macroVariables.reversed().map {
            "#undef \($0.name)"
        }.joined(separator: "\n")
        guard let rewrittenOpening = rewritten.firstIndex(of: "{") else { return rewritten }
        rewritten.insert(
            contentsOf: "\n\(macroDefinitions)\n",
            at: rewritten.index(after: rewrittenOpening)
        )
        guard let bodyOpening = rewritten.firstIndex(of: "{"),
              let bodyClosing = matchingBrace(in: rewritten, opening: bodyOpening) else {
            return rewritten
        }
        let bodyStart = rewritten.index(after: bodyOpening)
        let body = String(rewritten[bodyStart..<bodyClosing])
        var rewrittenBody = body
        // Rewrite only identifier uses, never member accesses. This keeps
        // `z` as the context variable while preserving `.z` as a Metal
        // vector swizzle. Locals with the same spelling are excluded above
        // through `helperLocalNames` and continue to use their source name.
        for variable in contextVariables where
            !shadowed.contains(variable.name) && swizzleComponentNames.contains(variable.name) {
            rewrittenBody = replacing(
                pattern: #"(?<![A-Za-z0-9_.])"#
                    + NSRegularExpression.escapedPattern(for: variable.name)
                    + #"(?![A-Za-z0-9_])"#,
                in: rewrittenBody,
                with: "projectmd_ctx_\(variable.name)"
            )
        }
        rewrittenBody = adaptTypedHelperCallArguments(
            rewrittenBody,
            signatures: helperSignatures
        )
        rewrittenBody = appendHelperCallArguments(
            rewrittenBody,
            helperNames: helperNames,
            arguments: helperCallArguments
        )
        rewrittenBody = normalizeScalarAssignmentCallResults(
            rewrittenBody,
            vectorFunctionNames: vectorFunctionNames
        )
        if scalarReturn {
            rewrittenBody = normalizeScalarHelperReturns(
                rewrittenBody,
                vectorFunctionNames: vectorFunctionNames
            )
        }
        rewritten.replaceSubrange(bodyStart..<bodyClosing, with: rewrittenBody)
        guard let finalOpening = rewritten.firstIndex(of: "{"),
              let finalClosing = matchingBrace(in: rewritten, opening: finalOpening) else {
            return rewritten
        }
        rewritten.insert(
            contentsOf: "\n\(macroUndefinitions)\n",
            at: finalClosing
        )
        return rewritten
    }

    /// Split the isolated global-helper block again so each definition can
    /// receive a parameter list without touching nested braces in its body.
    private static func rewriteGlobalHelperBlock(
        _ source: String,
        helperNames: [String],
        helperSignatures: [String: HelperFunctionSignature],
        contextVariables: [HelperContextVariable],
        resources: [ProjectMDShaderResource],
        callArguments: String,
        parameterDeclarations: String,
        returnTypes: [String: String],
        vectorFunctionNames: Set<String>
    ) -> String {
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return source
        }
        let masked = stripCommentsPreservingLines(source)
        guard let expression = try? NSRegularExpression(
            pattern: #"(?m)(?:^|\n)[ \t]*(?:(?:inline|static)[ \t]+)*(?:float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?|void)[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*\([^{}\n]*\)\s*\{"#
        ) else { return source }
        let range = NSRange(masked.startIndex..<masked.endIndex, in: masked)
        var blocks: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: masked, range: range) {
            guard let matchRange = Range(match.range, in: masked),
                  let opening = masked[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "{"),
                  let closing = matchingBrace(in: masked, opening: opening) else { continue }
            let start: String.Index
            if matchRange.lowerBound < source.endIndex,
               source[matchRange.lowerBound] == "\n" {
                start = source.index(after: matchRange.lowerBound)
            } else {
                start = matchRange.lowerBound
            }
            let end = source.index(after: closing)
            guard start <= end, end <= source.endIndex else { continue }
            let block = String(source[start..<end])
            let scalarReturn = helperFunctionReturnTypes(in: block).values.first == "float"
            blocks.append((start..<end, rewriteHelperFunction(
                block,
                helperNames: helperNames,
                helperSignatures: helperSignatures,
                contextVariables: contextVariables,
                resources: resources,
                callArguments: callArguments,
                parameterDeclarations: parameterDeclarations,
                vectorFunctionNames: vectorFunctionNames,
                scalarReturn: scalarReturn
            )))
        }
        var rewritten = source
        for (range, replacement) in blocks.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            rewritten.replaceSubrange(range, with: replacement)
        }
        return rewritten
    }

    /// Build the complete explicit helper ABI. Passing all declared context
    /// variables is intentionally conservative: it makes helper visibility
    /// deterministic and avoids guessing whether a source-level global is
    /// read or written through a macro or a nested helper call.
    private static func normalizeGlobalHelpers(
        global: String,
        body: String,
        preamble: String,
        resources: [ProjectMDShaderResource]
    ) -> (global: String, body: String) {
        let helperNames = helperFunctionNames(in: global)
        guard !helperNames.isEmpty else { return (global, body) }
        let returnTypes = helperFunctionReturnTypes(in: global)
        let helperSignatures = helperFunctionSignatures(in: global)
        let vectorFunctionNames = Set(
            returnTypes.compactMap { name, type in
                type == "float2" || type == "float3" || type == "float4" ? name : nil
            }
        )
        // Remove helper bodies before scanning declarations; otherwise local
        // temporaries such as `float z` inside a helper would be mistaken for
        // entry-point context and emitted as undeclared call arguments.
        let declarationSource = splitGlobalFunctions(preamble).body
        let contextVariables = helperContextVariables(in: declarationSource)
        let vectorContextNames = Set(
            contextVariables.compactMap { variable in
                variable.type.hasPrefix("float2") || variable.type.hasPrefix("float3") || variable.type.hasPrefix("float4")
                    ? variable.name
                    : nil
            }
        )
        let textureArguments = resources.map { "projectmd_texture_\($0.textureIndex)" }
        let samplerArguments = resources.map(\.metalSamplerName)
        let helperCallArguments = (["projectmd_uniforms"] + samplerArguments + textureArguments
            + contextVariables.map(\.name)).joined(separator: ", ")
        let entryCallArguments = (["projectmd_uniforms"] + samplerArguments + textureArguments
            + contextVariables.map { "projectmd_context_\($0.name)" }).joined(separator: ", ")
        let parameterParts = [
            "constant ProjectMDShaderUniforms &projectmd_uniforms"
        ] + resources.map { resource in
            "sampler \(resource.metalSamplerName)"
        } + resources.map { resource in
            let type = resource.isVolume ? "texture3d<float>" : "texture2d<float>"
            return "\(type) projectmd_texture_\(resource.textureIndex)"
        } + contextVariables.map { variable in
            let constQualifier = variable.isConst ? "const " : ""
            return "thread \(constQualifier)\(variable.type) &projectmd_ctx_\(variable.name)"
        }
        let parameterDeclarations = parameterParts.joined(separator: ", ")
        var rewrittenGlobal = rewriteGlobalHelperBlock(
            global,
            helperNames: helperNames,
            helperSignatures: helperSignatures,
            contextVariables: contextVariables,
            resources: resources,
            callArguments: helperCallArguments,
            parameterDeclarations: parameterDeclarations,
            returnTypes: returnTypes,
            vectorFunctionNames: vectorFunctionNames
        )
        var rewrittenBody = adaptTypedHelperCallArguments(
            body,
            signatures: helperSignatures
        )
        rewrittenBody = appendHelperCallArguments(
            rewrittenBody,
            helperNames: helperNames,
            arguments: entryCallArguments
        )
        rewrittenBody = normalizeScalarAssignmentCallResults(
            rewrittenBody,
            vectorFunctionNames: vectorFunctionNames
        )
        let scalarFunctionNames = Set(
            returnTypes.compactMap { name, type in type == "float" ? name : nil }
        )
        rewrittenGlobal = removeScalarFunctionProjections(
            rewrittenGlobal,
            functionNames: scalarFunctionNames,
            vectorNames: vectorContextNames
        )
        rewrittenBody = removeProjectionFromCallsContaining(
            rewrittenBody,
            outerFunctionNames: ["min"],
            requiredFunctionNames: scalarFunctionNames,
            projection: ".x"
        )
        rewrittenBody = removeScalarFunctionProjections(
            rewrittenBody,
            functionNames: scalarFunctionNames,
            vectorNames: vectorContextNames
        )
        let rewrittenBodyVectorNames = vectorContextNames.union(
            Set(uniqueCaptureMatches(
                pattern: #"\b(?:const\s+)?float[234]\s+([A-Za-z_][A-Za-z0-9_]*)\b"#,
                capture: 1,
                in: rewrittenBody
            ))
        )
        rewrittenBody = removeRedundantScalarOuterProjections(
            rewrittenBody,
            vectorFunctionNames: vectorFunctionNames,
            vectorNames: rewrittenBodyVectorNames
        )
        return (rewrittenGlobal, rewrittenBody)
    }

    /// Shader bodies may contain helper function definitions in the preamble.
    /// HLSL accepts those definitions before `shader_body`; Metal does not
    /// permit nested function definitions, so move balanced top-level helpers
    /// above the generated entry point while preserving all other source in
    /// the stage body.
    private static func splitGlobalFunctions(_ source: String) -> (global: String, body: String) {
        let masked = stripCommentsPreservingLines(source)
        let pattern = #"(?m)(?:^|\n)[ \t]*(?:(?:inline|static)[ \t]+)*(?:float(?:[234](?:x[234])?)?|bool(?:[234])?|int(?:[234])?|void)[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*\([^{}\n]*\)\s*\{"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return ("", source)
        }
        let range = NSRange(masked.startIndex..<masked.endIndex, in: masked)
        var removals: [(Range<String.Index>, String)] = []
        var globalFunctions: [String] = []
        for match in expression.matches(in: masked, range: range) {
            guard let matchRange = Range(match.range, in: masked),
                  let opening = masked[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "{"),
                  let closing = matchingBrace(in: masked, opening: opening),
                  let sourceMatchRange = Range(match.range, in: source) else { continue }
            let start: String.Index
            if sourceMatchRange.lowerBound < source.endIndex,
               source[sourceMatchRange.lowerBound] == "\n" {
                start = source.index(after: sourceMatchRange.lowerBound)
            } else {
                start = sourceMatchRange.lowerBound
            }
            let end = source.index(after: closing)
            guard start <= end, end <= source.endIndex else { continue }
            let function = String(source[start..<end])
            globalFunctions.append(function)
            let replacement = String(source[start..<end].map { character in
                character == "\n" ? "\n" : " "
            })
            removals.append((start..<end, replacement))
        }
        var body = source
        for (range, replacement) in removals.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            body.replaceSubrange(range, with: replacement)
        }
        return (globalFunctions.joined(separator: "\n"), body)
    }

    /// Remove the HLSL sampler-state assignment that projectM discards before
    /// handing a preset shader to its parser.  The search runs over a
    /// comment-masked copy so a commented example does not change the source;
    /// replacement preserves line count for source diagnostics.
    private static func removeSamplerStateOverrides(_ source: String) -> String {
        let stripped = stripCommentsPreservingLines(source)
        var output = source
        var searchStart = stripped.startIndex
        while searchStart < stripped.endIndex,
              let markerRange = stripped.range(
                of: "sampler_state",
                options: [.caseInsensitive],
                range: searchStart..<stripped.endIndex
              ) {
            var assignment = markerRange.lowerBound
            var cursor = markerRange.lowerBound
            while cursor > stripped.startIndex {
                cursor = stripped.index(before: cursor)
                let character = stripped[cursor]
                if character == "=" {
                    assignment = cursor
                    break
                }
                if character == ";" || character == "\n" {
                    break
                }
            }
            guard assignment != markerRange.lowerBound || stripped[assignment] == "=" else {
                searchStart = markerRange.upperBound
                continue
            }
            guard let opening = stripped[markerRange.upperBound..<stripped.endIndex].firstIndex(of: "{") else {
                break
            }
            guard let closing = matchingBrace(in: stripped, opening: opening),
                  let semicolon = stripped[closing..<stripped.endIndex].firstIndex(of: ";") else {
                break
            }
            // The assignment prefix includes the sampler declaration, e.g.
            // `sampler sampler_grad = sampler_state { ... };`. Remove the
            // whole statement rather than leaving an undeclared sampler type
            // in the generated Metal body.
            let replacementStart = stripped[..<assignment].lastIndex(of: "\n")
                .map { stripped.index(after: $0) } ?? stripped.startIndex
            let replacement = String(output[replacementStart...semicolon].map { character in
                character == "\n" ? "\n" : " "
            })
            output.replaceSubrange(replacementStart...semicolon, with: replacement)
            searchStart = stripped.index(after: semicolon)
        }
        return output
    }

    private static func matchingBrace(in source: String, opening: String.Index) -> String.Index? {
        var depth = 0
        var index = opening
        var inString = false
        while index < source.endIndex {
            let character = source[index]
            if character == "\"" { inString.toggle() }
            if !inString {
                if character == "{" { depth += 1 }
                if character == "}" {
                    depth -= 1
                    if depth == 0 { return index }
                }
            }
            index = source.index(after: index)
        }
        return nil
    }

    /// HLSL permits assigning a sampled float4 to a smaller vector or using
    /// it in a compound expression. Metal requires the swizzle to be written
    /// explicitly. Apply the unambiguous local-variable cases while retaining
    /// the original float4 result for explicit `.w`/`.a` accesses.
    private static func normalizeTextureSampleVectorTypes(_ source: String) -> String {
        let variableExpression = try? NSRegularExpression(
            pattern: #"\b(?:const\s+)?(float2|float3|float4|float)\s+([^;\n]+)"#
        )
        let variableRange = NSRange(source.startIndex..<source.endIndex, in: source)
        var variableTypes: [String: String] = ["ret": "float3"]
        if let variableExpression {
            for match in variableExpression.matches(in: source, range: variableRange) {
                guard match.numberOfRanges > 2,
                      let typeRange = Range(match.range(at: 1), in: source),
                      let declarationRange = Range(match.range(at: 2), in: source) else { continue }
                let type = String(source[typeRange])
                // Comma declarations are common in the MilkDrop corpus:
                // `float blur, i, j;`. The previous first-name-only scan
                // silently lost the later scalar variables and caused a
                // sampled float4 to be assigned to a scalar.
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let withoutInitializer = String(
                        item.split(separator: "=", maxSplits: 1).first ?? Substring(item)
                    )
                    let candidate = withoutInitializer.replacingOccurrences(
                        of: #"\[[^\]]*\]"#,
                        with: "",
                        options: .regularExpression
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil else { continue }
                    variableTypes[candidate] = type
                }
            }
        }

        guard let sampleExpression = try? NSRegularExpression(
            pattern: #"\bprojectmd_sample(?:3d)?_[0-9]+\s*\("#
        ) else { return source }
        let matches = sampleExpression.matches(in: source, range: variableRange)
        var edits: [(Range<String.Index>, String)] = []
        for match in matches {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            var next = source.index(after: closing)
            while next < source.endIndex, source[next].isWhitespace {
                next = source.index(after: next)
            }
            if next < source.endIndex, source[next] == "." {
                let swizzleStart = source.index(after: next)
                var swizzleEnd = swizzleStart
                while swizzleEnd < source.endIndex,
                      "xyzwrgba".contains(source[swizzleEnd]) {
                    swizzleEnd = source.index(after: swizzleEnd)
                }
                if swizzleEnd > swizzleStart {
                    // A previous pass may have selected the default RGB
                    // projection for a multiline expression before its
                    // scalar declaration was visible. Narrow that generated
                    // projection when the statement target is scalar.
                    let statementStart = source[..<matchRange.lowerBound]
                        .lastIndex(where: { $0 == ";" || $0 == "{" || $0 == "}" })
                        .map { source.index(after: $0) } ?? source.startIndex
                    let prefix = String(source[statementStart..<matchRange.lowerBound])
                    let expectedType = expectedShaderExpressionType(
                        in: prefix,
                        variableTypes: variableTypes
                    )
                    let existing = String(source[swizzleStart..<swizzleEnd])
                    let replacement: String?
                    switch expectedType {
                    case "float" where existing.count > 1:
                        replacement = ".x"
                    case "float2" where existing.count > 2:
                        replacement = ".xy"
                    default:
                        replacement = nil
                    }
                    if let replacement {
                        edits.append((next..<swizzleEnd, replacement))
                    }
                    continue
                }
            }

            let statementStart = source[..<matchRange.lowerBound]
                .lastIndex(where: { $0 == ";" || $0 == "{" || $0 == "}" })
                .map { source.index(after: $0) } ?? source.startIndex
            let prefix = String(source[statementStart..<matchRange.lowerBound])
            let expectedType = expectedShaderExpressionType(
                in: prefix,
                variableTypes: variableTypes
            )

            let swizzle: String
            switch expectedType {
            case "float": swizzle = ".x"
            case "float2": swizzle = ".xy"
            case "float3": swizzle = ".xyz"
            case "float4": swizzle = ""
            default:
                // Most untyped uses feed a color/vector expression. This
                // keeps the HLSL-compatible RGB behavior for arithmetic while
                // leaving ambiguous scalar/vector contexts reviewable.
                swizzle = ".xyz"
            }
            if !swizzle.isEmpty {
                edits.append((source.index(after: closing)..<source.index(after: closing), swizzle))
            }
        }

        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Resolve the 2D coordinate required by a `texture2d` sample. HLSL
    /// presets frequently use a float3 noise/color value in an expression
    /// whose destination is still a 2D texture coordinate. The original
    /// front end truncates that value; Metal requires the projection to be
    /// explicit. Keep this pass limited to known float3/float4 locals and
    /// projectM helper calls so ordinary float2 coordinate expressions are
    /// left byte-for-byte equivalent.
    private static func normalizeTextureSampleCoordinates(_ source: String) -> String {
        let helperNormalized = normalizeTextureCallCoordinates(
            source,
            callPattern: #"\bprojectmd_get_(?:pixel|blur1|blur2|blur3)\s*\("#
        )
        return normalizeTextureCallCoordinates(
            helperNormalized,
            callPattern: #"\bprojectmd_sample_[0-9]+\s*\("#
        )
    }

    private static func normalizeTextureCallCoordinates(
        _ source: String,
        callPattern: String
    ) -> String {
        let declarationExpression = try? NSRegularExpression(
            pattern: #"\b(?:const\s+)?(float2|float3|float4)\s+([^;\n]+)"#
        )
        let fullRange = NSRange(source.startIndex..<source.endIndex, in: source)
        var vectorNames: Set<String> = [
            "_qa", "_qb", "_qc", "_qd", "_qe", "_qf", "_qg", "_qh",
            "hue_shader", "aspect", "texsize", "rand_frame", "rand_preset",
            "roam_cos", "roam_sin", "slow_roam_cos", "slow_roam_sin"
        ]
        vectorNames.insert("ret")
        if let declarationExpression {
            for match in declarationExpression.matches(in: source, range: fullRange) {
                guard match.numberOfRanges > 2,
                      let declarationRange = Range(match.range(at: 2), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let withoutInitializer = String(
                        item.split(separator: "=", maxSplits: 1).first ?? Substring(item)
                    )
                    let candidate = withoutInitializer.replacingOccurrences(
                        of: #"\[[^\]]*\]"#,
                        with: "",
                        options: .regularExpression
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil else { continue }
                    vectorNames.insert(candidate)
                }
            }
        }
        // The declaration scan above is intentionally line-oriented and can
        // consume an entire helper signature as one comma-list. Add explicit
        // parameter matches as a second source of truth so a float3 parameter
        // such as `uvi` is still projected to `.xy` for a 2D sample.
        if let parameterExpression = try? NSRegularExpression(
            pattern: #"\bfloat[234]\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?=[,)])"#
        ) {
            for match in parameterExpression.matches(in: source, range: fullRange) {
                guard match.numberOfRanges > 1,
                      let nameRange = Range(match.range(at: 1), in: source) else { continue }
                vectorNames.insert(String(source[nameRange]))
            }
        }
        vectorNames.formUnion(uniqueMatches(
            pattern: #"\btexsize_[A-Za-z0-9_]+\b"#,
            in: source
        ))
        guard let callExpression = try? NSRegularExpression(pattern: callPattern) else { return source }
        var edits: [(Range<String.Index>, String)] = []
        let calls: [(matchRange: Range<String.Index>, opening: String.Index, closing: String.Index)] =
            callExpression.matches(in: source, range: fullRange).compactMap { match in
                guard let matchRange = Range(match.range, in: source),
                      let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: source, opening: opening) else { return nil }
                return (matchRange, opening, closing)
            }
        for call in calls {
            // A nested helper/sample is normalized as part of its enclosing
            // call argument. Applying edits for both calls against the same
            // original String creates overlapping ranges and can splice the
            // outer call suffix into the inner call (notably for
            // GetPixel(mix(... GetPixel(...))). Only visit outermost calls.
            guard !calls.contains(where: {
                $0.matchRange.lowerBound < call.matchRange.lowerBound
                    && call.closing < $0.closing
            }) else { continue }
            let opening = call.opening
            let closing = call.closing
            let argumentStart = source.index(after: opening)
            guard argumentStart <= closing else { continue }
            let argument = String(source[argumentStart..<closing])
            let trimmed = argument.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasScalarComponent = trimmed.range(
                of: #"\b[A-Za-z_][A-Za-z0-9_]*\.[xyzw]\b"#,
                options: .regularExpression
            ) != nil
            if hasScalarComponent,
               trimmed.first == "(",
               let trimmedOpening = trimmed.firstIndex(of: "("),
               let trimmedClosing = matchingParenthesis(in: trimmed, opening: trimmedOpening),
               trimmed[trimmed.index(after: trimmedClosing)...]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .range(of: #"^\.(?:xy|yx)$"#, options: .regularExpression) != nil {
                let inner = String(trimmed[trimmed.index(after: trimmedOpening)..<trimmedClosing])
                edits.append((argumentStart..<closing, "float2(\(inner))"))
                continue
            }
            if trimmed.range(of: #"\.(?:xy|yx)\s*$"#, options: .regularExpression) != nil {
                continue
            }

            let helperCall = callPattern.contains("projectmd_get_")
            let forceHelperProjection = helperCall
                && argument.range(of: #"\bprojectmd_get_"#, options: .regularExpression) == nil
                && trimmed.range(of: #"\.(?:xy|yx|rgba|rgb)\s*$"#, options: .regularExpression) == nil
            var normalizedArgument = argument
            normalizedArgument = normalizeHelperResultComponents(normalizedArgument, projection: ".xy")
            normalizedArgument = normalizeSampleResultComponents(normalizedArgument, projection: ".xy")
            normalizedArgument = replacing(
                pattern: #"(\bprojectmd_get_[A-Za-z0-9_]+\s*\([^()\n]*\))(?!\s*\.[xyzwrgba]+\b)"#,
                in: normalizedArgument,
                with: "$1.xy"
            )
            for name in vectorNames {
                let escaped = NSRegularExpression.escapedPattern(for: name)
                let pattern = #"(?<![A-Za-z0-9_.])"# + escaped + #"(?![A-Za-z0-9_])(?!\s*[.\[])"#
                normalizedArgument = replacing(
                    pattern: pattern,
                    in: normalizedArgument,
                    with: name + ".xy"
                )
            }
            normalizedArgument = replacing(
                pattern: #"\b(roam_cos|roam_sin|slow_roam_cos|slow_roam_sin|rand_frame|rand_preset)\.(?:xyz|xzy|yxz|yzx|zxy|zyx)\b"#,
                in: normalizedArgument,
                with: "$1.xy"
            )
            if normalizedArgument != argument {
                edits.append((argumentStart..<closing, normalizedArgument))
            } else if forceHelperProjection {
                let hasScalarComponent = trimmed.range(
                    of: #"\b[A-Za-z_][A-Za-z0-9_]*\.[xyzw]\b"#,
                    options: .regularExpression
                ) != nil
                let isScalarLiteral = trimmed.range(
                    of: #"^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?[fF]?$"#,
                    options: .regularExpression
                ) != nil
                edits.append((
                    argumentStart..<closing,
                    hasScalarComponent || isScalarLiteral
                        ? "float2(\(argument))"
                        : "(\(argument)).xy"
                ))
            } else if argument.range(of: #"\bfloat[34]\s*\("#, options: .regularExpression) != nil {
                edits.append((argumentStart..<closing, "(\(argument)).xy"))
            }
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    private static func expectedShaderExpressionType(
        in prefix: String,
        variableTypes: [String: String]
    ) -> String? {
        guard let assignmentExpression = try? NSRegularExpression(
            pattern: #"(?:(float2|float3|float4|float)\s+)?([A-Za-z_][A-Za-z0-9_]*(?:\.[xyzw]{1,4})?)\s*(?:\+=|-=|\*=|/=|=)"#
        ) else { return nil }
        let range = NSRange(prefix.startIndex..<prefix.endIndex, in: prefix)
        guard let match = assignmentExpression.matches(in: prefix, range: range).last,
              match.numberOfRanges > 2,
              let nameRange = Range(match.range(at: 2), in: prefix) else { return nil }
        if match.range(at: 1).location != NSNotFound,
           let typeRange = Range(match.range(at: 1), in: prefix) {
            return String(prefix[typeRange])
        }
        let name = String(prefix[nameRange])
        if let dot = name.firstIndex(of: ".") {
            switch name[name.index(after: dot)...].count {
            case 1: return "float"
            case 2: return "float2"
            case 3: return "float3"
            case 4: return "float4"
            default: return "float"
            }
        }
        return variableTypes[name]
    }

    /// HLSL treats the result of the scalar projectM helpers as a scalar even
    /// when the source spells a replicated vector access (`lum(ret).x`).
    /// Metal rejects the member access once `lum` has been lowered to the
    /// scalar `projectmd_lum` overload, so remove only the redundant suffix.
    private static func normalizeScalarFunctionSwizzles(_ source: String) -> String {
        replacing(
            pattern: #"(\b(?:lum|length|projectmd_lum|projectmd_length)\s*\([^()\n]*\))\s*\.[xyzwrgba]+\b"#,
            in: source,
            with: "$1"
        )
    }

    /// Return whether a lowered texture/helper result is still being used as
    /// a vector. The scalar assignment pass sees vector-valued texture calls
    /// even when the source has already selected a component from each call;
    /// treating the call argument (for example `uv_green`) as an unswizzled
    /// vector input would incorrectly add a second, outer `.x` projection to
    /// an otherwise scalar arithmetic expression.
    private static func hasUnprojectedProjectMDTextureResult(_ source: String) -> Bool {
        guard let expression = try? NSRegularExpression(
            pattern: #"\b(?:projectmd_sample(?:3d)?_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#
        ) else { return false }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else {
                continue
            }
            var next = source.index(after: closing)
            while next < source.endIndex, source[next].isWhitespace {
                next = source.index(after: next)
            }
            guard next < source.endIndex, source[next] == "." else {
                return true
            }
            let componentStart = source.index(after: next)
            var componentEnd = componentStart
            while componentEnd < source.endIndex,
                  "xyzwrgba".contains(source[componentEnd]) {
                componentEnd = source.index(after: componentEnd)
            }
            if componentEnd == componentStart {
                return true
            }
        }
        return false
    }

    /// Check vector identifiers without mistaking a texture-coordinate
    /// argument for a scalar source value. A scalar assignment such as
    /// `max(GetBlur1(uv).x, tex2D(main, uv).y)` must retain `uv` as a vector
    /// argument, while `saturate(noiseVal - .5)` must project `noiseVal` when
    /// the assignment target is scalar.
    private static func hasUnprojectedVectorIdentifier(
        _ source: String,
        vectorNames: Set<String>,
        scalarFunctionNames: Set<String> = []
    ) -> Bool {
        guard !vectorNames.isEmpty else { return false }
        let textureExpression = try? NSRegularExpression(
            pattern: #"\b(?:projectmd_sample(?:3d)?_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#
        )
        let fullRange = NSRange(source.startIndex..<source.endIndex, in: source)
        var textureArgumentRanges: [Range<String.Index>] = []
        if let textureExpression {
            for match in textureExpression.matches(in: source, range: fullRange) {
                guard let matchRange = Range(match.range, in: source),
                      let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: source, opening: opening) else { continue }
                textureArgumentRanges.append(source.index(after: opening)..<closing)
            }
        }
        var scalarArgumentRanges: [Range<String.Index>] = []
        if !scalarFunctionNames.isEmpty {
            let alternatives = scalarFunctionNames
                .map(NSRegularExpression.escapedPattern)
                .joined(separator: "|")
            if let scalarExpression = try? NSRegularExpression(
                pattern: #"\b(?:"# + alternatives + #")\s*\("#
            ) {
                for match in scalarExpression.matches(in: source, range: fullRange) {
                    guard let matchRange = Range(match.range, in: source),
                          let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                          let closing = matchingParenthesis(in: source, opening: opening) else { continue }
                    scalarArgumentRanges.append(source.index(after: opening)..<closing)
                }
            }
        }
        var projectedExpressionRanges: [Range<String.Index>] = []
        var cursor = source.startIndex
        while cursor < source.endIndex {
            guard source[cursor] == "(",
                  let closing = matchingParenthesis(in: source, opening: cursor) else {
                cursor = source.index(after: cursor)
                continue
            }
            var dot = source.index(after: closing)
            while dot < source.endIndex, source[dot].isWhitespace {
                dot = source.index(after: dot)
            }
            if dot < source.endIndex, source[dot] == "." {
                let componentStart = source.index(after: dot)
                var componentEnd = componentStart
                while componentEnd < source.endIndex,
                      "xyzwrgba".contains(source[componentEnd]) {
                    componentEnd = source.index(after: componentEnd)
                }
                if source.distance(from: componentStart, to: componentEnd) == 1 {
                    projectedExpressionRanges.append(source.index(after: cursor)..<closing)
                }
            }
            cursor = source.index(after: cursor)
        }
        for name in vectorNames {
            let escaped = NSRegularExpression.escapedPattern(for: name)
            guard let expression = try? NSRegularExpression(
                pattern: #"(?<![A-Za-z0-9_.])"# + escaped
                    + #"\b(?!\s*(?:[.\[]|\)\s*\.[xyzwrgba]))"#
            ) else { continue }
            for match in expression.matches(in: source, range: fullRange) {
                guard let matchRange = Range(match.range, in: source) else { continue }
                if textureArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    continue
                }
                if scalarArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    continue
                }
                if projectedExpressionRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    continue
                }
                return true
            }
        }
        return false
    }

    /// Return whether a vector identifier occurs outside the argument list of
    /// a known scalar helper. This lets `(GetDist(uv)).x` lose its redundant
    /// projection while preserving `(saturate(noise2(uv) + back)).x`, whose
    /// outer expression is vector-valued because `back` remains outside the
    /// scalar helper call.
    private static func hasVectorIdentifierOutsideScalarCalls(
        _ source: String,
        vectorNames: Set<String>,
        scalarFunctionNames: Set<String>
    ) -> Bool {
        guard !vectorNames.isEmpty else { return false }
        let scalarArgumentRanges: [Range<String.Index>] = {
            guard !scalarFunctionNames.isEmpty else { return [] }
            let alternatives = scalarFunctionNames
                .map(NSRegularExpression.escapedPattern)
                .joined(separator: "|")
            guard let expression = try? NSRegularExpression(
                pattern: #"\b(?:"# + alternatives + #")\s*\("#
            ) else { return [] }
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            return expression.matches(in: source, range: range).compactMap { match in
                guard let matchRange = Range(match.range, in: source),
                      let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: source, opening: opening) else {
                    return nil
                }
                return source.index(after: opening)..<closing
            }
        }()
        let fullRange = NSRange(source.startIndex..<source.endIndex, in: source)
        for name in vectorNames {
            let escaped = NSRegularExpression.escapedPattern(for: name)
            guard let expression = try? NSRegularExpression(
                pattern: #"(?<![A-Za-z0-9_.])"# + escaped
                    + #"\b(?!\s*(?:[.\[]|\)\s*\.[xyzwrgba]))"#
            ) else { continue }
            for match in expression.matches(in: source, range: fullRange) {
                guard let matchRange = Range(match.range, in: source) else { continue }
                if scalarArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    continue
                }
                return true
            }
        }
        return false
    }

    /// Older MilkDrop/HLSL front ends commonly take the first component when
    /// a vector expression is assigned to a scalar. Metal rejects that
    /// implicit truncation. Keep the conversion explicit for scalar
    /// declarations whose right-hand side is visibly vector-valued.
    private static func normalizeScalarVectorAssignments(_ source: String) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?m)(\s*(?:(float)\s+)?([A-Za-z_][A-Za-z0-9_]*(?:\.[xyzw])?)\s*(?:=|\+=|-=|\*=|/=)\s*)([^;\n]+)(;[ \t]*)"#
        ) else { return source }
        var scalarNames: Set<String> = []
        if let declarations = try? NSRegularExpression(
            pattern: #"(?m)\bfloat\s+([^;\n]+)"#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 1,
                      let declarationRange = Range(match.range(at: 1), in: source) else { continue }
                let declaration = String(source[declarationRange])
                for item in splitTopLevelCommaSeparated(declaration) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespaces)
                    if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                        scalarNames.insert(candidate)
                    }
                }
            }
        }
        var vectorNames: Set<String> = []
        vectorNames.insert("ret")
        if let declarations = try? NSRegularExpression(
            pattern: #"(?m)\bfloat[234]\s+([^;\n]+)"#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 1,
                      let declarationRange = Range(match.range(at: 1), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespaces)
                    if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                        vectorNames.insert(candidate)
                    }
                }
            }
        }
        let vectorHint = try? NSRegularExpression(
            pattern: #"(?i)(projectmd_(?:sample|get_)|\bGet(?:Pixel|Blur1|Blur2|Blur3)\b|\bfloat[234]\s*\(|texsize\.(?:xy|zw)|\.xy\b|\.xyz\b|\b(?:uv(?!\s*[.\[])|uv_orig(?!\s*[.\[])|ret1|ret2|deltax|deltay|sam|neu|roam_cos|roam_sin|slow_roam_cos|slow_roam_sin)\b(?!\s*\.))"#
        )
        func parenthesisDepth(before index: String.Index) -> Int {
            var depth = 0
            var cursor = source.startIndex
            while cursor < index {
                if source[cursor] == "(" { depth += 1 }
                else if source[cursor] == ")" { depth = max(depth - 1, 0) }
                cursor = source.index(after: cursor)
            }
            return depth
        }
        func leadingProjectionComponent(in value: String) -> String? {
            var opening = value.startIndex
            while opening < value.endIndex, value[opening].isWhitespace {
                opening = value.index(after: opening)
            }
            guard opening < value.endIndex, value[opening] == "(",
                  let closing = matchingParenthesis(in: value, opening: opening) else {
                return nil
            }
            var dot = value.index(after: closing)
            while dot < value.endIndex, value[dot].isWhitespace {
                dot = value.index(after: dot)
            }
            guard dot < value.endIndex, value[dot] == "." else { return nil }
            let componentStart = value.index(after: dot)
            var componentEnd = componentStart
            while componentEnd < value.endIndex,
                  "xyzwrgba".contains(value[componentEnd]) {
                componentEnd = value.index(after: componentEnd)
            }
            guard componentEnd > componentStart,
                  value[componentEnd...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            return String(value[componentStart..<componentEnd]).first.map(String.init)
        }
        func removeLeadingProjection(_ value: String) -> String {
            var opening = value.startIndex
            while opening < value.endIndex, value[opening].isWhitespace {
                opening = value.index(after: opening)
            }
            guard opening < value.endIndex, value[opening] == "(",
                  let closing = matchingParenthesis(in: value, opening: opening) else {
                return value
            }
            var dot = value.index(after: closing)
            while dot < value.endIndex, value[dot].isWhitespace {
                dot = value.index(after: dot)
            }
            guard dot < value.endIndex, value[dot] == "." else { return value }
            let componentStart = value.index(after: dot)
            var componentEnd = componentStart
            while componentEnd < value.endIndex,
                  "xyzwrgba".contains(value[componentEnd]) {
                componentEnd = value.index(after: componentEnd)
            }
            guard componentEnd > componentStart,
                  value[componentEnd...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return value
            }
            var normalized = value
            normalized.removeSubrange(dot..<componentEnd)
            return normalized
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var output = source
        let matches = expression.matches(in: source, range: range)
        for match in matches.reversed() {
            guard match.numberOfRanges > 4,
                  let wholeRange = Range(match.range, in: source),
                  let prefixRange = Range(match.range(at: 1), in: source),
                  let nameRange = Range(match.range(at: 3), in: source),
                  let rhsRange = Range(match.range(at: 4), in: source),
                  let suffixRange = Range(match.range(at: 5), in: source) else { continue }
            // Assignment expressions inside a call are typed by the call's
            // argument context. Treating them as standalone scalar stores
            // loses the local's vector type (`tmp = GetBlur1(uvi)`).
            guard parenthesisDepth(before: wholeRange.lowerBound) == 0 else { continue }
            let name = String(source[nameRange])
            let explicitScalar = match.range(at: 2).location != NSNotFound || name.contains(".")
            guard explicitScalar || scalarNames.contains(name) else { continue }
            let originalRHS = String(source[rhsRange])
            let sourceHasExplicitOuterProjection = originalRHS
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .range(of: #"\)\s*\.[xyzwrgba]+\s*$"#, options: .regularExpression) != nil
            var rhs = originalRHS
            rhs = replacing(
                pattern: #"\b(roam_cos|roam_sin|slow_roam_cos|slow_roam_sin|rand_frame|rand_preset)\.(?:xyz|xzy|yxz|yzx|zxy|zyx)\b"#,
                in: rhs,
                with: "$1.x"
            )
            rhs = normalizeScalarFunctionSwizzles(rhs)
            let scalarWrapper = rhs.range(
                of: #"^\s*(?:dot|projectmd_lum|projectmd_length|lum|length)\s*\("#,
                options: .regularExpression
            ) != nil
            if !scalarWrapper,
               !hasUnprojectedVectorIdentifier(rhs, vectorNames: vectorNames) {
                // A scalar target takes the first component of each
                // projectM feedback/sample result in an arithmetic chain,
                // not the whole float3/float4 value. This is especially
                // common in gradient probes (`gx1`, `gy1`) and direct
                // scalar texture locals.
                let compoundProjection = leadingProjectionComponent(in: rhs)
                let component = compoundProjection.map { ".\($0)" } ?? ".x"
                rhs = normalizeHelperResultComponents(rhs, projection: component)
                rhs = normalizeSampleResultComponents(rhs, projection: component)
                // Preserve the source-selected component for expressions such
                // as `(GetBlur2(a) - GetBlur2(b)).y`: distribute `.y` to the
                // vector-valued operands before narrowing them, then remove
                // the now-redundant projection from the scalar difference.
                if compoundProjection != nil {
                    rhs = removeLeadingProjection(rhs)
                }
            }
            let leadingScalarProjection = normalizeLeadingScalarProjection(rhs)
            rhs = leadingScalarProjection.source
            if leadingScalarProjection.wasProjected {
                let replacement = String(source[prefixRange])
                    + rhs
                    + String(source[suffixRange])
                output.replaceSubrange(wholeRange, with: replacement)
                continue
            }
            let scalarReturnFunction = rhs.range(
                of: #"\b(?:dot|projectmd_lum|projectmd_length)\s*\("#,
                options: .regularExpression
            ) != nil
            let lumOrLengthReturn = rhs.range(
                of: #"\b(?:lum|length)\s*\("#,
                options: .regularExpression
            ) != nil
            let trimmedRHS = rhs.trimmingCharacters(in: .whitespacesAndNewlines)
            let directCoordinateDivision = trimmedRHS.range(
                of: #"^(?:\(\s*)?(?:uv|uv_orig)\b[^;\n]*/"#,
                options: .regularExpression
            ) != nil || trimmedRHS.range(
                of: #"/\s*(?:uv|uv_orig)\s*$"#,
                options: .regularExpression
            ) != nil
            if scalarReturnFunction || (lumOrLengthReturn && !directCoordinateDivision) {
                // These projectM compatibility functions return a scalar even
                // when their argument is a vector. A component projection on
                // the whole call would turn valid scalar MSL into `float.x`.
                if rhs != originalRHS {
                    let replacement = String(source[prefixRange])
                        + rhs
                        + String(source[suffixRange])
                    output.replaceSubrange(wholeRange, with: replacement)
                }
                continue
            }
            let hasUnprojectedTextureResult = hasUnprojectedProjectMDTextureResult(rhs)
            let hasExplicitOuterProjection = (rhs.range(
                of: #"\(\s*[^;\n]*\bprojectmd_get_[A-Za-z0-9_]+\s*\([^;\n]*\)\s*\)\s*\.[xyzwrgba]+\b"#,
                options: .regularExpression
            ) != nil || rhs.range(
                of: #"\b(?:mix|abs|fract|sin|cos|lum|projectmd_lum|length|projectmd_length)\s*\([^;\n]*\)\s*\.[xyzwrgba]+\b"#,
                options: .regularExpression
            ) != nil) && !hasUnprojectedTextureResult
            if !sourceHasExplicitOuterProjection && !hasExplicitOuterProjection {
                rhs = normalizeHelperResultComponents(rhs, projection: ".x")
                rhs = normalizeSampleResultComponents(rhs, projection: ".x")
            }
            if directCoordinateDivision {
                let replacement = String(source[prefixRange])
                    + "(\(rhs)).x"
                    + String(source[suffixRange])
                output.replaceSubrange(wholeRange, with: replacement)
                continue
            }
            var projectedVectorLocal = false
            let preservesVectorInputs = rhs.range(
                of: #"\b[A-Za-z_][A-Za-z0-9_]*\s*\("#,
                options: .regularExpression
            ) != nil
            let hasUnswsizzledVectorInput = hasUnprojectedVectorIdentifier(
                rhs, vectorNames: vectorNames
            )
            let hasExplicitFunctionComponent = rhs.range(
                of: #"\b[A-Za-z_][A-Za-z0-9_]*\s*\([^;\n]*\)\s*\.[xyzwrgba]+\b"#,
                options: .regularExpression
            ) != nil
            let projectMDVectorDot = rhs.contains("projectmd_mul") && rhs.contains("cross")
            if preservesVectorInputs,
               hasUnswsizzledVectorInput,
               !projectMDVectorDot,
               !rhs.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(".x") {
                let replacement = String(source[prefixRange])
                    + "(\(rhs)).x"
                    + String(source[suffixRange])
                output.replaceSubrange(wholeRange, with: replacement)
                continue
            }
            if preservesVectorInputs,
               rhs.contains("saturate"),
               rhs.contains("projectmd_get_"),
               hasUnswsizzledVectorInput {
                let replacement = String(source[prefixRange])
                    + "(\(rhs)).x"
                    + String(source[suffixRange])
                output.replaceSubrange(wholeRange, with: replacement)
                continue
            }
            for candidate in vectorNames {
                if preservesVectorInputs { continue }
                let escaped = NSRegularExpression.escapedPattern(for: candidate)
                // A scalar target takes the first component of a source
                // vector swizzle. Preserve the source's selected component
                // (`rret.yzx` becomes `rret.y`) rather than leaving a vector
                // value for Metal to reject.
                let beforeSwizzle = rhs
                rhs = replacing(
                    pattern: #"(?<![A-Za-z0-9_.])"# + escaped + #"\.([xyzwrgba])[xyzwrgba]+\b"#,
                    in: rhs,
                    with: candidate + ".$1"
                )
                if rhs != beforeSwizzle {
                    projectedVectorLocal = true
                }
                let enclosingProjection = #"\(\s*"# + escaped + #"\s*\)\s*\.[xyzwrgba]+\b"#
                if rhs.range(of: enclosingProjection, options: .regularExpression) != nil {
                    continue
                }
                let unswizzled = #"(?<![A-Za-z0-9_.])"# + escaped + #"\b(?!\s*[.\[])"#
                if rhs.range(of: unswizzled, options: .regularExpression) != nil {
                    rhs = replacing(pattern: unswizzled, in: rhs, with: candidate + ".x")
                    projectedVectorLocal = true
                }
            }
            if projectedVectorLocal {
                let replacement = String(source[prefixRange])
                    + rhs
                    + String(source[suffixRange])
                output.replaceSubrange(wholeRange, with: replacement)
                continue
            }
            if name.contains("."),
               rhs.range(of: #"\.[xyzwrgba]+\b"#, options: .regularExpression) != nil {
                if rhs != originalRHS {
                    let replacement = String(source[prefixRange])
                        + rhs
                        + String(source[suffixRange])
                    output.replaceSubrange(wholeRange, with: replacement)
                }
                continue
            }
            let hasVectorLocal = !preservesVectorInputs && vectorNames.contains { candidate in
                let escaped = NSRegularExpression.escapedPattern(for: candidate)
                let pattern = #"(?<![A-Za-z0-9_.])"# + escaped + #"\b(?!\s*\.)"#
                return rhs.range(of: pattern, options: .regularExpression) != nil
            }
            let hasVectorHint = vectorHint?.firstMatch(
                in: rhs, range: NSRange(rhs.startIndex..<rhs.endIndex, in: rhs)
            ) != nil
            let hasVectorConstructor = rhs.range(
                of: #"\bfloat[234]\s*\("#, options: .regularExpression
            ) != nil
            guard hasVectorLocal || hasVectorConstructor || hasVectorHint else {
                if rhs != originalRHS {
                    let replacement = String(source[prefixRange])
                        + rhs
                        + String(source[suffixRange])
                    output.replaceSubrange(wholeRange, with: replacement)
                }
                continue
            }
            let hasExplicitSampleProjection = rhs.contains("projectmd_sample")
                && rhs.range(of: #"\)\.[xyzwrgba]+\b"#, options: .regularExpression) != nil
            if name != "delta",
               rhs.contains("projectmd_sample") && hasExplicitSampleProjection {
                if rhs != originalRHS {
                    output.replaceSubrange(
                        wholeRange,
                        with: String(source[prefixRange]) + rhs + String(source[suffixRange])
                    )
                }
                continue
            }
            if name != "delta",
               hasExplicitFunctionComponent,
               !hasUnswsizzledVectorInput,
               (!rhs.contains("projectmd_get_") || !hasUnprojectedTextureResult) {
                if rhs != originalRHS {
                    output.replaceSubrange(
                        wholeRange,
                        with: String(source[prefixRange]) + rhs + String(source[suffixRange])
                    )
                }
                continue
            }
            if name != "delta", hasExplicitOuterProjection {
                // The source already projects a vector-valued subexpression
                // (for example `(ret.x - GetBlur2(uv)).x`). Appending another
                // component to the whole scalar expression is invalid Metal.
                continue
            }
            if rhs.contains("projectmd_get_") {
                // `hasUnprojectedProjectMDTextureResult` uses balanced
                // parentheses, so it remains correct for nested coordinates
                // such as `GetBlur2(uv - floor(uv + d))`. A flat regex would
                // misclassify those already-componentized scalar helpers as
                // unprojected and append a redundant outer `.x`.
                if !hasUnprojectedTextureResult && !hasVectorLocal && !directCoordinateDivision {
                    if rhs != originalRHS {
                        let adjusted = String(source[wholeRange]).replacingOccurrences(
                            of: originalRHS, with: rhs
                        )
                        output.replaceSubrange(wholeRange, with: adjusted)
                    }
                    continue
                }
            }
            let replacement = String(source[prefixRange])
                + "(\(rhs)).x"
                + String(source[suffixRange])
            output.replaceSubrange(wholeRange, with: replacement)
        }
        return output
    }

    /// HLSL permits scalar values to be swizzled as if they were replicated
    /// vectors. Metal does not. Reduce those accesses after scalar locals are
    /// known; vector locals keep their original component expressions.
    private static func normalizeScalarSwizzles(_ source: String) -> String {
        guard let scalarDeclarations = try? NSRegularExpression(
            pattern: #"(?m)\bfloat\s+([^;\n]+)"#
        ), let vectorDeclarations = try? NSRegularExpression(
            pattern: #"(?m)\bfloat[234]\s+([^;\n]+)"#
        ) else { return source }
        let masked = stripCommentsPreservingLines(source)

        // Resolve declarations and uses against their nearest brace scope.
        // MilkDrop helpers frequently reuse names such as `c`, `s`, or `uv2`
        // with different widths in separate functions; a file-global name
        // set would incorrectly erase a vector swizzle in one helper because
        // another helper happened to declare a scalar with the same spelling.
        func enclosingScope(at position: String.Index) -> String.Index? {
            var stack: [String.Index] = []
            var cursor = masked.startIndex
            while cursor < position {
                switch masked[cursor] {
                case "{": stack.append(cursor)
                case "}": _ = stack.popLast()
                default: break
                }
                cursor = masked.index(after: cursor)
            }
            return stack.last
        }

        var scalarDeclarationsByScope: [String.Index?: [String: [String.Index]]] = [:]
        var vectorDeclarationsByScope: [String.Index?: [String: [String.Index]]] = [:]
        let range = NSRange(masked.startIndex..<masked.endIndex, in: masked)
        func addDeclarations(
            _ expression: NSRegularExpression,
            into table: inout [String.Index?: [String: [String.Index]]]
        ) {
            for match in expression.matches(in: masked, range: range) {
                guard match.numberOfRanges > 1,
                      let declarationRange = Range(match.range(at: 1), in: masked) else { continue }
                let scope = enclosingScope(at: declarationRange.lowerBound)
                for item in splitTopLevelCommaSeparated(String(masked[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespaces)
                    guard candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil else { continue }
                    table[scope, default: [:]][candidate, default: []].append(declarationRange.lowerBound)
                }
            }
        }
        addDeclarations(scalarDeclarations, into: &scalarDeclarationsByScope)
        addDeclarations(vectorDeclarations, into: &vectorDeclarationsByScope)

        func isScalarUse(_ name: String, at position: String.Index) -> Bool {
            var scope = enclosingScope(at: position)
            while true {
                let scalarDeclaration = scalarDeclarationsByScope[scope]?[name]?.filter {
                    $0 < position
                }.max()
                let vectorDeclaration = vectorDeclarationsByScope[scope]?[name]?.filter {
                    $0 < position
                }.max()
                if let scalarDeclaration, let vectorDeclaration {
                    return scalarDeclaration > vectorDeclaration
                }
                if scalarDeclaration != nil { return true }
                if vectorDeclaration != nil { return false }
                guard let current = scope else { return false }
                scope = enclosingScope(at: current)
            }
        }

        var edits: [(Range<String.Index>, String)] = []
        let scalarNames = Set(scalarDeclarationsByScope.values.flatMap { $0.keys })
        for name in scalarNames {
            let escaped = NSRegularExpression.escapedPattern(for: name)
            guard let expression = try? NSRegularExpression(
                pattern: #"(?<![A-Za-z0-9_.])"# + escaped + #"\.[xyzwrgba]+\b"#
            ) else { continue }
            for match in expression.matches(in: masked, range: range) {
                guard let nameRange = Range(match.range, in: source) else { continue }
                let position = nameRange.lowerBound
                guard isScalarUse(name, at: position) else { continue }
                let dot = source[nameRange].firstIndex(of: ".") ?? nameRange.upperBound
                edits.append((dot..<nameRange.upperBound, ""))
            }
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Metal's matrix operators require the scalar operand to have the same
    /// floating-point element type as the matrix. HLSL accepts integer
    /// literals in expressions such as `float2x2(...) * 4`; make the
    /// conversion explicit while retaining the source's arithmetic.
    private static func normalizeMatrixScalarLiterals(_ source: String) -> String {
        var normalized = source
        let matrixNames = uniqueCaptureMatches(
            pattern: #"\bfloat[234]x[234]\s+([A-Za-z_][A-Za-z0-9_]*)\b"#,
            capture: 1,
            in: source
        )
        let matrixOperands = matrixNames.map(NSRegularExpression.escapedPattern)
            + [#"float[234]x[234]\s*\([^;\n]*\)"#]
        guard !matrixOperands.isEmpty else { return source }
        let matrixAlternative = matrixOperands.joined(separator: "|")
        let literal = #"([+-]?[0-9]+)(?![.0-9])"#
        normalized = replacing(
            pattern: #"(?<![A-Za-z0-9_.])((?:"# + matrixAlternative + #"))\s*([*/])\s*"# + literal,
            in: normalized,
            with: "$1 $2 $3.0"
        )
        normalized = replacing(
            pattern: #"(?<![A-Za-z0-9_.])"# + literal + #"\s*([*/])\s*(?<![A-Za-z0-9_.])("# + matrixAlternative + #")"#,
            in: normalized,
            with: "float($1) $2 $3"
        )
        return normalized
    }

    /// A few legacy presets use a matrix uniform where a scalar mix component
    /// was intended. HLSL/OpenGL accepted the implicit first-element choice;
    /// Metal requires the element to be explicit.
    private static func normalizeMatrixScalarUses(_ source: String) -> String {
        replacing(
            pattern: #"(?m)(\b[A-Za-z_][A-Za-z0-9_]*\.[xyzwrgba]\s*(?:\+=|-=|\*=|/=|=)\s*)(rot_f[1-4])\b"#,
            in: source,
            with: "$1$2[0].x"
        )
    }

    /// Adapt the three arguments of `mix`/`lerp` at a known assignment
    /// boundary. HLSL broadcasts scalar colors and narrows an intermediate
    /// vector when the destination is a component swizzle; Metal requires
    /// those conversions to be written explicitly. This pass intentionally
    /// acts only when the destination or all argument widths are knowable.
    private static func normalizeMixArgumentWidths(_ source: String) -> String {
        guard let callExpression = try? NSRegularExpression(
            pattern: #"\b(?:mix|lerp)\s*\("#
        ) else { return source }

        var types: [String: String] = [
            "ret": "float3", "uv": "float2", "uv_orig": "float2",
            "uvOriginal": "float2", "aspect": "float4", "texsize": "float4",
            "rand_frame": "float4", "rand_preset": "float4",
            "roam_cos": "float4", "roam_sin": "float4",
            "slow_roam_cos": "float4", "slow_roam_sin": "float4"
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"(?m)\b(float|float2|float3|float4)\s+([^;\n]+)"#
        ) {
            let declarationRange = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: declarationRange) {
                guard match.numberOfRanges > 2,
                      let typeRange = Range(match.range(at: 1), in: source),
                      let namesRange = Range(match.range(at: 2), in: source) else { continue }
                let type = String(source[typeRange])
                for item in splitTopLevelCommaSeparated(String(source[namesRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil else { continue }
                    types[candidate] = type
                }
            }
        }

        func width(of type: String?) -> Int? {
            guard let type else { return nil }
            if type == "float" { return 1 }
            return type.hasPrefix("float") ? Int(type.dropFirst(5)) : nil
        }

        let helperReturnTypes = helperFunctionReturnTypes(in: source)
        let scalarFunctionNames: Set<String> = Set([
            "lum", "projectmd_lum", "length", "projectmd_length", "dot"
        ]).union(
            helperReturnTypes.compactMap { name, type in
                ["float", "bool", "int"].contains(type) ? name : nil
            }
        )

        func vectorConstructorWidthOutsideScalarCalls(_ expression: String) -> Int? {
            guard let constructorExpression = try? NSRegularExpression(
                pattern: #"\bfloat[234]\s*\("#
            ) else { return nil }
            guard let scalarExpression = try? NSRegularExpression(
                pattern: #"\b(?:lum|projectmd_lum|length|projectmd_length|dot)\s*\("#
            ) else { return nil }
            let range = NSRange(expression.startIndex..<expression.endIndex, in: expression)
            let scalarArgumentRanges = scalarExpression.matches(in: expression, range: range).compactMap {
                match -> Range<String.Index>? in
                guard let matchRange = Range(match.range, in: expression),
                      let opening = expression[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: expression, opening: opening) else {
                    return nil
                }
                return expression.index(after: opening)..<closing
            }
            var result: Int?
            for match in constructorExpression.matches(in: expression, range: range) {
                guard let matchRange = Range(match.range, in: expression),
                      !scalarArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }),
                      let widthRange = Range(match.range(at: 0), in: expression),
                      let width = Int(String(expression[widthRange]).dropFirst(5).prefix(1)) else {
                    continue
                }
                result = max(result ?? 0, width)
            }
            return result
        }

        func loweredHelperWidth(_ expression: String) -> Int? {
            guard let helperExpression = try? NSRegularExpression(
                pattern: #"\b(?:projectmd_sample(?:3d)?_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#
            ) else { return nil }
            let range = NSRange(expression.startIndex..<expression.endIndex, in: expression)
            var sawUnprojected = false
            var sawProjected = false
            for match in helperExpression.matches(in: expression, range: range) {
                guard let matchRange = Range(match.range, in: expression),
                      let opening = expression[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: expression, opening: opening) else { continue }
                var next = expression.index(after: closing)
                while next < expression.endIndex, expression[next].isWhitespace {
                    next = expression.index(after: next)
                }
                guard next < expression.endIndex, expression[next] == "." else {
                    sawUnprojected = true
                    continue
                }
                let componentStart = expression.index(after: next)
                var componentEnd = componentStart
                while componentEnd < expression.endIndex,
                      "xyzwrgba".contains(expression[componentEnd]) {
                    componentEnd = expression.index(after: componentEnd)
                }
                let componentCount = expression.distance(from: componentStart, to: componentEnd)
                if componentCount == 1 {
                    sawProjected = true
                } else if componentCount > 1 {
                    sawUnprojected = true
                }
            }
            if sawUnprojected {
                return expression.range(
                    of: #"\bprojectmd_sample(?:3d)?_[0-9]+\s*\("#,
                    options: .regularExpression
                ) != nil ? 4 : 3
            }
            return sawProjected ? 1 : nil
        }

        func expressionWidth(_ expression: String) -> Int? {
            let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
            if let leadingConstructor = trimmed.range(
                of: #"^float([234])\s*\("#,
                options: .regularExpression
            ), let leadingWidth = Int(String(trimmed[leadingConstructor].dropFirst(5).prefix(1))) {
                return leadingWidth
            }
            if let suffixExpression = try? NSRegularExpression(
                pattern: #"\.([xyzwrgba]{1,4})\s*$"#
            ), let suffixMatch = suffixExpression.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            ), suffixMatch.numberOfRanges > 1,
               let suffixRange = Range(suffixMatch.range(at: 1), in: trimmed) {
                return trimmed.distance(from: suffixRange.lowerBound, to: suffixRange.upperBound)
            }
            // A helper's declared return type outranks vector-looking
            // arguments inside its call. For example, `mask_circle(uv, p,
            // r)` returns bool even though its coordinate arguments are
            // float2; inferring width 2 here would create an ambiguous
            // `float3(bool, 0.0)` factor later in the mix pass.
            for (name, type) in helperReturnTypes {
                let escaped = NSRegularExpression.escapedPattern(for: name)
                guard trimmed.range(
                    of: #"^\s*"# + escaped + #"\s*\("#,
                    options: .regularExpression
                ) != nil else { continue }
                if type == "float" || type == "bool" || type == "int" { return 1 }
                if let width = Int(type.dropFirst(5)), type.hasPrefix("float") {
                    return width
                }
            }
            if let helperWidth = loweredHelperWidth(trimmed) { return helperWidth }
            if trimmed.range(
                of: #"\)\s*\.[xyzwrgba]\s*$"#,
                options: .regularExpression
            ) != nil { return 1 }
            if trimmed.range(
                of: #"^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$"#,
                options: .regularExpression
            ) != nil { return 1 }
            if trimmed.range(
                of: #"\b(?:lum|projectmd_lum|length|projectmd_length|dot)\s*\("#,
                options: .regularExpression
            ) != nil {
                let vectorNames = Set(types.compactMap { name, type in
                    (width(of: type) ?? 0) > 1 ? name : nil
                })
                if !hasVectorIdentifierOutsideScalarCalls(
                    trimmed,
                    vectorNames: vectorNames,
                    scalarFunctionNames: scalarFunctionNames
                ) && vectorConstructorWidthOutsideScalarCalls(trimmed) == nil {
                    return 1
                }
            }
            var result: Int?
            var textureArgumentRanges: [Range<String.Index>] = []
            if let textureExpression = try? NSRegularExpression(
                pattern: #"\b(?:projectmd_sample(?:3d)?_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#
            ) {
                let textureRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
                for match in textureExpression.matches(in: trimmed, range: textureRange) {
                    guard let matchRange = Range(match.range, in: trimmed),
                          let opening = trimmed[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                          let closing = matchingParenthesis(in: trimmed, opening: opening) else { continue }
                    textureArgumentRanges.append(trimmed.index(after: opening)..<closing)
                }
            }
            for (name, type) in types {
                let escaped = NSRegularExpression.escapedPattern(for: name)
                guard let nameExpression = try? NSRegularExpression(
                    pattern: #"(?<![A-Za-z0-9_.])"# + escaped + #"\b(?!\s*[.\[])"#
                ) else { continue }
                let nameRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
                for match in nameExpression.matches(in: trimmed, range: nameRange) {
                    guard let matchRange = Range(match.range, in: trimmed),
                          !textureArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) else {
                        continue
                    }
                    if let candidate = width(of: type) {
                        result = max(result ?? 0, candidate)
                    }
                }
            }
            if let candidate = vectorConstructorWidthOutsideScalarCalls(trimmed) {
                result = max(result ?? 0, candidate)
            }
            return result
        }

        func targetWidth(before call: String.Index) -> Int? {
            let lineStart = source[..<call].lastIndex(of: "\n")
                .map { source.index(after: $0) } ?? source.startIndex
            let prefix = String(source[lineStart..<call])
            if let swizzle = prefix.range(
                of: #"\.([xyzwrgba]{2,4})\s*=\s*\(?\s*$"#,
                options: .regularExpression
            ) {
                let suffix = String(prefix[swizzle]).split(separator: ".", maxSplits: 1).last
                    ?? Substring("")
                return suffix.split(separator: "=").first?.trimmingCharacters(in: .whitespaces).count
            }
            if let explicit = prefix.range(
                of: #"\bfloat([234])\s+[A-Za-z_][A-Za-z0-9_]*\s*=\s*\(?\s*$"#,
                options: .regularExpression
            ) {
                let typeText = String(prefix[explicit])
                return typeText.range(of: "float4") != nil ? 4
                    : (typeText.range(of: "float3") != nil ? 3 : 2)
            }
            if let target = prefix.range(
                of: #"\b([A-Za-z_][A-Za-z0-9_]*)\s*=\s*\(?\s*$"#,
                options: .regularExpression
            ) {
                let targetText = String(prefix[target])
                let name = targetText.split(whereSeparator: { $0 == " " || $0 == "=" || $0 == "(" })
                    .first.map(String.init) ?? ""
                return width(of: types[name])
            }
            return nil
        }

        func enclosingTextureCoordinateWidth(before call: String.Index) -> Int? {
            guard let textureExpression = try? NSRegularExpression(
                pattern: #"\b(?:projectmd_sample3d_[0-9]+|projectmd_sample_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#
            ) else { return nil }
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            var enclosing: [(String.Index, Int)] = []
            for match in textureExpression.matches(in: source, range: range) {
                guard let matchRange = Range(match.range, in: source),
                      matchRange.lowerBound < call,
                      let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: source, opening: opening),
                      opening < call, call < closing else { continue }
                let text = String(source[matchRange])
                let width = text.range(of: #"projectmd_sample3d_"#, options: .regularExpression) != nil
                    ? 3
                    : 2
                enclosing.append((opening, width))
            }
            return enclosing.max(by: { $0.0 < $1.0 })?.1
        }

        func suffix(for width: Int) -> String { String("xyzw".prefix(width)) }

        func projectedResultWidth(after closing: String.Index) -> Int? {
            var next = source.index(after: closing)
            while next < source.endIndex, source[next].isWhitespace {
                next = source.index(after: next)
            }
            guard next < source.endIndex, source[next] == "." else { return nil }
            let componentStart = source.index(after: next)
            var componentEnd = componentStart
            while componentEnd < source.endIndex,
                  "xyzwrgba".contains(source[componentEnd]) {
                componentEnd = source.index(after: componentEnd)
            }
            guard componentEnd > componentStart else { return nil }
            let width = String(source[componentStart..<componentEnd]).reduce(into: 0) { result, component in
                let index: Int
                switch component {
                case "x", "r": index = 1
                case "y", "g": index = 2
                case "z", "b": index = 3
                case "w", "a": index = 4
                default: index = 0
                }
                result = max(result, index)
            }
            return width > 0 ? width : nil
        }

        var edits: [(Range<String.Index>, String)] = []
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        for match in callExpression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            ).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            // Nested mix/lerp calls have overlapping replacement ranges.
            // Normalize only the innermost call in this pass, then rescan
            // the updated source so all subsequent ranges are current.
            let nestedCallRange = NSRange(
                source.index(after: opening)..<closing,
                in: source
            )
            guard callExpression.matches(in: source, range: nestedCallRange).isEmpty else {
                continue
            }
            guard arguments.count == 3 else { continue }
            let widths = arguments.map(expressionWidth)
            let destination = enclosingTextureCoordinateWidth(before: matchRange.lowerBound)
                ?? [
                    targetWidth(before: matchRange.lowerBound),
                    projectedResultWidth(after: closing)
                ].compactMap { $0 }.max()
            let target = destination ?? widths.compactMap { $0 }.max()
            guard let target, target > 1,
                  destination != nil || widths.allSatisfy({ $0 != nil }) else { continue }
            var adapted = arguments
            var changed = false
            for index in adapted.indices {
                guard let actual = widths[index], actual != target else { continue }
                if actual == 1 {
                    adapted[index] = "float\(target)(\(adapted[index]))"
                } else if actual > target {
                    adapted[index] = "(\(adapted[index])).\(suffix(for: target))"
                } else {
                    let zeros = Array(repeating: "0.0", count: target - actual).joined(separator: ", ")
                    adapted[index] = "float\(target)(\(adapted[index]), \(zeros))"
                }
                changed = true
            }
            if changed {
                edits.append((source.index(after: opening)..<closing, adapted.joined(separator: ", ")))
            }
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        if normalized != source {
            return normalizeMixArgumentWidths(normalized)
        }
        return normalized
    }

    /// Remove a source-level component projection from `mix` when all three
    /// arguments are scalar after texture/helper lowering. HLSL permits
    /// `(mix(scalar, scalar, scalar)).x`; Metal sees the mix result as a
    /// scalar and rejects the member access.
    private static func normalizeScalarMixProjections(_ source: String) -> String {
        guard let callExpression = try? NSRegularExpression(
            pattern: #"\bmix\s*\("#
        ) else { return source }
        var vectorNames: Set<String> = [
            "ret", "uv", "uv_orig", "aspect", "texsize", "rand_frame", "rand_preset",
            "roam_cos", "roam_sin", "slow_roam_cos", "slow_roam_sin"
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"\b(?:const\s+)?float[234]\s+([^;\n]+)"#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 1,
                      let declarationRange = Range(match.range(at: 1), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                        vectorNames.insert(candidate)
                    }
                }
            }
        }
        func scalarArgument(_ argument: String) -> Bool {
            let trimmed = argument.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.range(of: #"\b(?:cross|normalize|float[234](?:x[234])?)\s*\("#, options: .regularExpression) != nil {
                return false
            }
            if hasUnprojectedVectorIdentifier(trimmed, vectorNames: vectorNames)
                || hasUnprojectedProjectMDTextureResult(trimmed) {
                return false
            }
            return true
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var removals: [Range<String.Index>] = []
        for match in callExpression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            )
            guard arguments.count == 3,
                  arguments.allSatisfy(scalarArgument) else { continue }
            var dot = source.index(after: closing)
            while dot < source.endIndex, source[dot].isWhitespace { dot = source.index(after: dot) }
            guard dot < source.endIndex, source[dot] == "." else { continue }
            let componentStart = source.index(after: dot)
            var componentEnd = componentStart
            while componentEnd < source.endIndex,
                  "xyzwrgba".contains(source[componentEnd]) {
                componentEnd = source.index(after: componentEnd)
            }
            guard componentEnd > componentStart else { continue }
            removals.append(dot..<componentEnd)
        }
        var normalized = source
        for removal in removals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(removal, with: "")
        }
        return normalized
    }

    /// Remove a component projection from a parenthesized expression that is
    /// already scalar. HLSL front ends accept forms such as
    /// `(GetBlur1(uv).x - GetBlur3(uv).x).z`; after the helper calls are
    /// lowered, the outer `.z` is a member access on `float` and Metal
    /// rejects it. Restrict this pass to explicitly scalarized projectM
    /// texture results (plus numeric literals), and retain projections from
    /// expressions that still contain a vector local or vector constructor.
    private static func normalizeScalarCompoundProjections(_ source: String) -> String {
        let vectorNames: Set<String> = {
            var names: Set<String> = [
                "ret", "uv", "uv_orig", "rad_ang", "hue_shader", "aspect",
                "texsize", "rand_frame", "rand_preset", "roam_cos", "roam_sin",
                "slow_roam_cos", "slow_roam_sin", "ret1", "ret2", "sam", "neu",
                "deltax", "deltay"
            ]
            guard let declarations = try? NSRegularExpression(
                pattern: #"\b(?:const\s+)?(float2|float3|float4)\s+([^;\n]+)"#
            ) else { return names }
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 2,
                      let declarationRange = Range(match.range(at: 2), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = String(
                        item.split(separator: "=", maxSplits: 1).first ?? Substring(item)
                    ).replacingOccurrences(
                        of: #"\[[^\]]*\]"#,
                        with: "",
                        options: .regularExpression
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil {
                        names.insert(candidate)
                    }
                }
            }
            return names
        }()

        func projectionRange(after closing: String.Index) -> Range<String.Index>? {
            var dot = source.index(after: closing)
            while dot < source.endIndex, source[dot].isWhitespace {
                dot = source.index(after: dot)
            }
            guard dot < source.endIndex, source[dot] == "." else { return nil }
            let componentStart = source.index(after: dot)
            var componentEnd = componentStart
            while componentEnd < source.endIndex,
                  "xyzwrgba".contains(source[componentEnd]) {
                componentEnd = source.index(after: componentEnd)
            }
            guard componentEnd > componentStart else { return nil }
            return dot..<componentEnd
        }

        func hasVectorValuedTextureResult(_ expression: String) -> Bool {
            guard let callExpression = try? NSRegularExpression(
                pattern: #"\b(?:projectmd_sample(?:3d)?_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#
            ) else { return false }
            let range = NSRange(expression.startIndex..<expression.endIndex, in: expression)
            for match in callExpression.matches(in: expression, range: range) {
                guard let matchRange = Range(match.range, in: expression),
                      let opening = expression[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: expression, opening: opening) else { continue }
                var next = expression.index(after: closing)
                while next < expression.endIndex, expression[next].isWhitespace {
                    next = expression.index(after: next)
                }
                guard next < expression.endIndex, expression[next] == "." else {
                    return true
                }
                let componentStart = expression.index(after: next)
                var componentEnd = componentStart
                while componentEnd < expression.endIndex,
                      "xyzwrgba".contains(expression[componentEnd]) {
                    componentEnd = expression.index(after: componentEnd)
                }
                if componentEnd == componentStart
                    || expression.distance(from: componentStart, to: componentEnd) != 1 {
                    return true
                }
            }
            return false
        }
        func isSingleExplicitTextureProjection(_ expression: String) -> Bool {
            let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let callExpression = try? NSRegularExpression(
                pattern: #"^(?:projectmd_sample(?:3d)?_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#
            ), let match = callExpression.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            ), let matchRange = Range(match.range, in: trimmed),
                  let opening = trimmed[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: trimmed, opening: opening) else {
                return false
            }
            var dot = trimmed.index(after: closing)
            while dot < trimmed.endIndex, trimmed[dot].isWhitespace {
                dot = trimmed.index(after: dot)
            }
            guard dot < trimmed.endIndex, trimmed[dot] == "." else { return false }
            let componentStart = trimmed.index(after: dot)
            var componentEnd = componentStart
            while componentEnd < trimmed.endIndex,
                  "xyzwrgba".contains(trimmed[componentEnd]) {
                componentEnd = trimmed.index(after: componentEnd)
            }
            return trimmed.distance(from: componentStart, to: componentEnd) == 1
                && trimmed[componentEnd...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        func hasVectorSyntaxOutsideTextureArguments(_ expression: String) -> Bool {
            guard let textureExpression = try? NSRegularExpression(
                pattern: #"\b(?:projectmd_sample(?:3d)?_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#
            ) else { return false }
            let fullRange = NSRange(expression.startIndex..<expression.endIndex, in: expression)
            var argumentRanges: [Range<String.Index>] = []
            for match in textureExpression.matches(in: expression, range: fullRange) {
                guard let matchRange = Range(match.range, in: expression),
                      let opening = expression[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: expression, opening: opening) else { continue }
                argumentRanges.append(expression.index(after: opening)..<closing)
            }
            guard let vectorExpression = try? NSRegularExpression(
                pattern: #"\b(?:cross|normalize|float[234](?:x[234])?)\s*\("#
            ) else { return false }
            for match in vectorExpression.matches(in: expression, range: fullRange) {
                guard let matchRange = Range(match.range, in: expression) else { continue }
                if !argumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    return true
                }
            }
            return false
        }

        let scalarLiteral = try? NSRegularExpression(
            pattern: #"^\s*[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?\s*$"#
        )
        var removals: [Range<String.Index>] = []
        var index = source.startIndex
        while index < source.endIndex {
            guard source[index] == "(",
                  let closing = matchingParenthesis(in: source, opening: index) else {
                index = source.index(after: index)
                continue
            }
            // This parenthesis belongs to a function call when an
            // identifier immediately precedes it. Its following `.x` is a
            // projection of the call result, not an outer projection of the
            // scalar argument expression. Treating `GetPixel(uv).x` as
            // `(uv).x` would silently delete the component required by the
            // generated texture ABI.
            var previous = index
            while previous > source.startIndex {
                previous = source.index(before: previous)
                if source[previous].isWhitespace { continue }
                if source[previous].isLetter || source[previous].isNumber
                    || source[previous] == "_" || source[previous] == "]" {
                    index = source.index(after: closing)
                    previous = source.endIndex
                }
                break
            }
            if previous == source.endIndex { continue }
            guard let projection = projectionRange(after: closing) else {
                index = source.index(after: closing)
                continue
            }
            let inner = String(source[source.index(after: index)..<closing])
            let innerRange = NSRange(inner.startIndex..<inner.endIndex, in: inner)
            let isLiteral = scalarLiteral?.firstMatch(in: inner, range: innerRange) != nil
            let hasTexture = inner.range(
                of: #"\b(?:projectmd_sample(?:3d)?_[0-9]+|projectmd_get_(?:pixel|blur1|blur2|blur3))\s*\("#,
                options: .regularExpression
            ) != nil
            let hasVectorSyntax = hasVectorSyntaxOutsideTextureArguments(inner)
            let hasUnprojectedVector = hasUnprojectedVectorIdentifier(
                inner,
                vectorNames: vectorNames
            )
            let hasNonScalarFunction = inner.range(
                of: #"\b(?:mix|lerp|normalize|cross|float[234]|projectmd_sample(?:3d)?|projectmd_get_)\s*\("#,
                options: .regularExpression
            ) != nil
            let hasOnlyScalarArithmetic = !hasTexture
                && !hasVectorSyntax
                && !hasUnprojectedVector
                && !hasNonScalarFunction
            let hasScalarFunction = inner.range(
                of: #"\b(?:saturate|lum|projectmd_lum|length|projectmd_length|dot)\s*\("#,
                options: .regularExpression
            ) != nil
            if isLiteral || hasOnlyScalarArithmetic || (
                hasScalarFunction && !hasVectorSyntax && !hasUnprojectedVector
            ) || (
                hasTexture
                    && !hasVectorValuedTextureResult(inner)
                    && !isSingleExplicitTextureProjection(inner)
                    && !hasVectorSyntax
                    && !hasUnprojectedVector
            ) {
                removals.append(projection)
            }
            index = source.index(after: closing)
        }
        var normalized = source
        for removal in removals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(removal, with: "")
        }
        return normalized
    }

    /// Remove a redundant one-component projection layered on an expression
    /// that has already been scalarized by an inner one-component projection.
    /// Keep this narrower than `normalizeScalarCompoundProjections`: a vector
    /// lane projection such as `(roam_sin.wzyx).xyz` is semantically required
    /// and must not be removed during the final cleanup pass.
    private static func normalizeNestedScalarProjectionChains(_ source: String) -> String {
        var removals: [Range<String.Index>] = []
        var index = source.startIndex
        while index < source.endIndex {
            guard source[index] == "(",
                  let closing = matchingParenthesis(in: source, opening: index) else {
                index = source.index(after: index)
                continue
            }
            var dot = source.index(after: closing)
            while dot < source.endIndex, source[dot].isWhitespace {
                dot = source.index(after: dot)
            }
            guard dot < source.endIndex, source[dot] == "." else {
                index = source.index(after: index)
                continue
            }
            let componentStart = source.index(after: dot)
            var componentEnd = componentStart
            while componentEnd < source.endIndex,
                  "xyzwrgba".contains(source[componentEnd]) {
                componentEnd = source.index(after: componentEnd)
            }
            guard source.distance(from: componentStart, to: componentEnd) == 1 else {
                index = source.index(after: index)
                continue
            }
            let inner = String(source[source.index(after: index)..<closing])
            guard inner.range(
                of: #"\)\s*\.[xyzwrgba]\s*$"#,
                options: .regularExpression
            ) != nil else {
                index = source.index(after: index)
                continue
            }
            // The final operand may itself be scalarized while an earlier
            // operand remains a vector (`(GetBlur3(uv) - sample(uv).x).x`).
            // That outer lane selection is semantically required for a
            // scalar component assignment; only collapse the chain when all
            // lowered projectM texture/helper results in the inner expression
            // already have an explicit scalar component.
            guard !hasUnprojectedProjectMDTextureResult(inner) else {
                index = source.index(after: closing)
                continue
            }
            removals.append(dot..<componentEnd)
            index = source.index(after: closing)
        }
        var normalized = source
        for removal in removals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(removal, with: "")
        }
        return normalized
    }

    /// Remove a projection from a parenthesized scalar wrapper whose inner
    /// value is made scalar by a luminance/length/dot call. This covers the
    /// common `(...saturate(lum(color))...).xy` form used as a scalar mix
    /// factor while leaving `(saturate(ret)).xy` vector-valued.
    private static func normalizeNestedScalarFunctionProjections(_ source: String) -> String {
        var normalized = source
        normalized = replacing(
            pattern: #"(?<![A-Za-z0-9_.])(\(\s*saturate\s*\(\s*(?:lum|projectmd_lum|length|projectmd_length|dot)\s*\([^;\n]*\)[^;\n]*\)\s*\))\.[xyzwrgba]+\b"#,
            in: normalized,
            with: "$1"
        )
        normalized = replacing(
            pattern: #"(?<![A-Za-z0-9_.])(\(\s*(?:lum|projectmd_lum|length|projectmd_length|dot)\s*\([^;\n]*\)\s*\))\.[xyzwrgba]+\b"#,
            in: normalized,
            with: "$1"
        )
        normalized = replacing(
            pattern: #"(?<![A-Za-z0-9_.])(\(\s*saturate\s*\([^;\n]*\b(?:lum|projectmd_lum)\s*\([^;\n]*\)[^;\n]*\)\s*\))\.[xyzwrgba]+\b"#,
            in: normalized,
            with: "$1"
        )
        return normalized
    }

    /// HLSL accepts redeclaring a local that was introduced by a comma-list
    /// declaration in the same shader body. Metal diagnoses that as a second
    /// definition. Track first declarations by brace scope and remove the
    /// repeated type token from a later declaration.
    private static func normalizeDuplicateDeclarations(_ source: String) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?m)^\s*(float[234]?|bool|int)\s+([^;\n]+)"#
        ) else { return source }
        let masked = stripCommentsPreservingLines(source)
        let range = NSRange(masked.startIndex..<masked.endIndex, in: masked)
        // Brace depth alone is insufficient here: declarations in the `if`
        // and `else` arms share a depth but are separate lexical scopes. A
        // stable path of brace identities preserves both sibling scopes and
        // the intended duplicate check for declarations in one scope.
        var declared: [String: Set<String>] = [:]
        var scopePath: [Int] = []
        var nextScopeID = 0
        var scopeCursor = masked.startIndex
        var removals: [Range<String.Index>] = []
        for match in expression.matches(in: masked, range: range) {
            guard match.numberOfRanges > 2,
                  let matchRange = Range(match.range, in: masked),
                  let typeRange = Range(match.range(at: 1), in: source),
                  let declarationRange = Range(match.range(at: 2), in: masked) else { continue }
            while scopeCursor < matchRange.lowerBound {
                let character = masked[scopeCursor]
                if character == "{" {
                    nextScopeID += 1
                    scopePath.append(nextScopeID)
                } else if character == "}" {
                    _ = scopePath.popLast()
                }
                scopeCursor = masked.index(after: scopeCursor)
            }
            let scope = scopePath.map(String.init).joined(separator: "/")

            let names = splitTopLevelCommaSeparated(String(masked[declarationRange]))
                .map { item -> String? in
                    let withoutInitializer = String(
                        item.split(separator: "=", maxSplits: 1).first ?? Substring(item)
                    )
                    let withoutArray = withoutInitializer.replacingOccurrences(
                        of: #"\[[^\]]*\]"#,
                        with: "",
                        options: .regularExpression
                    )
                    let candidate = withoutArray.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil else { return nil }
                    return candidate
                }
                .compactMap { $0 }
            guard !names.isEmpty else { continue }

            var duplicateCount = 0
            for name in names {
                if declared[scope, default: []].contains(name) {
                    duplicateCount += 1
                } else {
                    declared[scope, default: []].insert(name)
                }
            }
            // A later single-name declaration can be safely reduced to an
            // untyped assignment. For a mixed comma list, retaining the type
            // is safer than producing invalid syntax for newly introduced
            // names in the same declaration.
            if names.count == 1 && duplicateCount == 1 {
                removals.append(typeRange)
            }
        }
        var output = source
        for range in removals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            output.replaceSubrange(range, with: "")
        }
        return output
    }

    /// HLSL permits flattened scalar initializers for vector arrays. Metal
    /// requires one constructor per array element, so rewrite the common
    /// `floatN values[count] = { scalar, ... }` form before type checking.
    private static func normalizeArrayInitializers(_ source: String) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?s)\b((?:const\s+)?float([234])\s+[A-Za-z_][A-Za-z0-9_]*\s*\[\s*[0-9]+\s*\]\s*=\s*)\{(.*?)\};"#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard match.numberOfRanges > 3,
                  let wholeRange = Range(match.range, in: source),
                  let prefixRange = Range(match.range(at: 1), in: source),
                  let widthRange = Range(match.range(at: 2), in: source),
                  let bodyRange = Range(match.range(at: 3), in: source),
            let width = Int(String(source[widthRange])) else { continue }
            let values = splitTopLevelCommaSeparated(String(source[bodyRange]))
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard values.count >= width, values.count % width == 0 else { continue }
            var elements: [String] = []
            for offset in stride(from: 0, to: values.count, by: width) {
                let components = values[offset..<(offset + width)].joined(separator: ", ")
                elements.append("float\(width)(\(components))")
            }
            let replacement = String(source[prefixRange])
                + "{\n    " + elements.joined(separator: ",\n    ") + "\n};"
            edits.append((wholeRange, replacement))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Metal does not accept unary negation directly on matrix expressions in
    /// every language mode. Rewrite the HLSL idiom `-rotationMatrix` into a
    /// scalar matrix multiplication after collecting matrix local names.
    private static func normalizeMatrixUnaryNegation(_ source: String) -> String {
        guard let declarations = try? NSRegularExpression(
            pattern: #"\bfloat[234]x[234]\s+([A-Za-z_][A-Za-z0-9_]*)\b"#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var normalized = source
        var names: [String] = []
        for match in declarations.matches(in: source, range: range) {
            guard match.numberOfRanges > 1,
                  let nameRange = Range(match.range(at: 1), in: source) else { continue }
            names.append(String(source[nameRange]))
        }
        names.append(contentsOf: uniqueMatches(
            pattern: #"\brot_(?:s|d|f|vf|uf|rand)[1-4]\b"#,
            in: source
        ))
        for name in names {
            let escaped = NSRegularExpression.escapedPattern(for: name)
            normalized = replacing(
                pattern: #"(?m)(^|[({\[,;=:+*/%!?&|])\s*-\s*"# + escaped + #"\b"#,
                in: normalized,
                with: "$1(-1.0 * \(name))"
            )
        }
        return normalized
    }

    /// Lower scalar modulo expressions to the floating-point `fmod` form
    /// required by Metal. The balanced scanner handles parenthesized sums
    /// such as `(abs(x)+time*200)%64` without changing unrelated `%` text.
    private static func normalizeModuloExpressions(_ source: String) -> String {
        let masked = stripCommentsPreservingLines(source)
        var edits: [(Range<String.Index>, String)] = []
        var index = masked.startIndex
        while index < masked.endIndex {
            guard masked[index] == "%" else {
                index = masked.index(after: index)
                continue
            }
            var rightStart = masked.index(after: index)
            while rightStart < masked.endIndex, masked[rightStart].isWhitespace {
                rightStart = masked.index(after: rightStart)
            }
            var rightEnd = rightStart
            if rightEnd < masked.endIndex, masked[rightEnd] == "(" {
                guard let closing = matchingParenthesis(in: masked, opening: rightEnd) else {
                    index = masked.index(after: index)
                    continue
                }
                rightEnd = masked.index(after: closing)
            } else if rightEnd < masked.endIndex,
                      masked[rightEnd] == "+" || masked[rightEnd] == "-" {
                rightEnd = masked.index(after: rightEnd)
            }
            if rightEnd < masked.endIndex,
               masked[rightEnd].isLetter || masked[rightEnd] == "_" {
                while rightEnd < masked.endIndex,
                      masked[rightEnd].isLetter || masked[rightEnd].isNumber || masked[rightEnd] == "_" {
                    rightEnd = masked.index(after: rightEnd)
                }
                var afterName = rightEnd
                while afterName < masked.endIndex, masked[afterName].isWhitespace {
                    afterName = masked.index(after: afterName)
                }
                if afterName < masked.endIndex, masked[afterName] == "(" {
                    guard let closing = matchingParenthesis(in: masked, opening: afterName) else {
                        index = masked.index(after: index)
                        continue
                    }
                    rightEnd = masked.index(after: closing)
                } else {
                    rightEnd = afterName
                    while rightEnd < masked.endIndex {
                        let character = masked[rightEnd]
                        if character.isLetter || character.isNumber || character == "_"
                            || character == "." || character == "[" || character == "]" {
                            rightEnd = masked.index(after: rightEnd)
                        } else {
                            break
                        }
                    }
                }
            } else {
                while rightEnd < masked.endIndex {
                    let character = masked[rightEnd]
                    if character.isNumber || character == "."
                        || character == "e" || character == "E"
                        || character == "+" || character == "-" {
                        rightEnd = masked.index(after: rightEnd)
                    } else {
                        break
                    }
                }
            }
            guard rightEnd > rightStart else {
                index = masked.index(after: index)
                continue
            }
            var lhsEnd = index
            while lhsEnd > masked.startIndex {
                let previous = masked.index(before: lhsEnd)
                if masked[previous].isWhitespace {
                    lhsEnd = previous
                } else {
                    break
                }
            }
            guard lhsEnd > masked.startIndex else {
                index = masked.index(after: index)
                continue
            }
            let finalOperand = masked.index(before: lhsEnd)
            let lhsStart: String.Index?
            if masked[finalOperand] == ")" {
                if let opening = matchingOpeningParenthesis(in: masked, closing: finalOperand) {
                    // Include a function name immediately before the opening
                    // parenthesis. Without this, `abs(value) % 9` becomes
                    // `absfmod(value, 9)` after the balanced replacement.
                    var start = opening
                    while start > masked.startIndex {
                        let previous = masked.index(before: start)
                        let character = masked[previous]
                        if character.isLetter || character.isNumber || character == "_" {
                            start = previous
                        } else {
                            break
                        }
                    }
                    lhsStart = start
                } else {
                    lhsStart = nil
                }
            } else {
                var start = finalOperand
                while start > masked.startIndex {
                    let previous = masked.index(before: start)
                    let character = masked[previous]
                    if character.isLetter || character.isNumber || character == "_"
                        || character == "." || character == "]" || character == "[" {
                        start = previous
                    } else {
                        break
                    }
                }
                lhsStart = start
            }
            guard let lhsStart else {
                index = masked.index(after: index)
                continue
            }
            let lhs = String(source[lhsStart..<lhsEnd])
            let rhs = String(source[rightStart..<rightEnd])
            let numericRHS = rhs.range(
                of: #"^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$"#,
                options: .regularExpression
            ) != nil
            let rhsArgument = numericRHS ? "float(\(rhs))" : rhs
            let integerLHS = lhs.range(of: #"^\s*int\s*\("#, options: .regularExpression) != nil
            let integerRHSExpression = rhs.range(
                of: #"^[0-9+\-*/()%\s]+$"#,
                options: .regularExpression
            ) != nil && rhs.range(of: #"\."#) == nil
            let normalizedLHS = integerLHS ? "float(\(lhs))" : lhs
            let normalizedRHS: String
            if numericRHS || integerRHSExpression {
                normalizedRHS = "float(\(rhs))"
            } else {
                normalizedRHS = rhsArgument
            }
            edits.append((lhsStart..<rightEnd, "fmod(\(normalizedLHS), \(normalizedRHS))"))
            index = rightEnd
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    private static func splitTopLevelCommaSeparated(_ source: String) -> [String] {
        var values: [String] = []
        var start = source.startIndex
        var index = source.startIndex
        var parenthesisDepth = 0
        var bracketDepth = 0
        var braceDepth = 0
        var inString = false
        while index < source.endIndex {
            let character = source[index]
            if character == "\"" { inString.toggle() }
            if !inString {
                switch character {
                case "(": parenthesisDepth += 1
                case ")": parenthesisDepth = max(parenthesisDepth - 1, 0)
                case "[": bracketDepth += 1
                case "]": bracketDepth = max(bracketDepth - 1, 0)
                case "{": braceDepth += 1
                case "}": braceDepth = max(braceDepth - 1, 0)
                case "," where parenthesisDepth == 0 && bracketDepth == 0 && braceDepth == 0:
                    values.append(String(source[start..<index]))
                    start = source.index(after: index)
                default: break
                }
            }
            index = source.index(after: index)
        }
        values.append(String(source[start..<source.endIndex]))
        return values
    }

    /// Add an explicit component to a projectM feedback helper when the
    /// surrounding expression expects a scalar or a two-component vector.
    /// This scanner handles nested coordinate expressions such as
    /// `GetPixel((uv).xy)` where a flat regular expression cannot find the
    /// helper's closing parenthesis reliably.
    private static func normalizeHelperResultComponents(
        _ source: String,
        projection: String
    ) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"\bprojectmd_get_(?:pixel|blur1|blur2|blur3)\s*\("#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            var next = source.index(after: closing)
            while next < source.endIndex, source[next].isWhitespace {
                next = source.index(after: next)
            }
            if next < source.endIndex, source[next] == "." {
                let componentStart = source.index(after: next)
                var componentEnd = componentStart
                while componentEnd < source.endIndex,
                      "xyzwrgba".contains(source[componentEnd]) {
                    componentEnd = source.index(after: componentEnd)
                }
                if componentEnd > componentStart {
                    let existingCount = source.distance(from: componentStart, to: componentEnd)
                    let requestedCount = projection.dropFirst().count
                    if existingCount > requestedCount {
                        edits.append((next..<componentEnd, projection))
                    }
                    continue
                }
            }
            let insertion = source.index(after: closing)
            edits.append((insertion..<insertion, projection))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Remove a previously added helper projection when the helper is an
    /// operand of a wider expression whose final swizzle needs the original
    /// `float3` result. This preserves source forms such as
    /// `mix(GetBlur2(uv), GetBlur1(uv), t).xz`.
    private static func removeHelperResultProjection(
        _ source: String,
        projection: String
    ) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"\bprojectmd_get_(?:pixel|blur1|blur2|blur3)\s*\("#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var removals: [Range<String.Index>] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            var next = source.index(after: closing)
            while next < source.endIndex, source[next].isWhitespace {
                next = source.index(after: next)
            }
            guard next < source.endIndex, source[next] == "." else { continue }
            let componentStart = source.index(after: next)
            let componentEnd = source.index(
                componentStart,
                offsetBy: projection.dropFirst().count,
                limitedBy: source.endIndex
            ) ?? source.endIndex
            guard String(source[next..<componentEnd]) == projection else { continue }
            removals.append(next..<componentEnd)
        }
        var normalized = source
        for range in removals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(range, with: "")
        }
        return normalized
    }

    /// Collapse replicated helper swizzles such as `.zzz` to their scalar
    /// source component. This makes a later context-aware vector projection
    /// possible without leaving a three-component HLSL replication behind.
    private static func normalizeRepeatedHelperSwizzles(_ source: String) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"\bprojectmd_get_(?:pixel|blur1|blur2|blur3)\s*\("#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            var next = source.index(after: closing)
            while next < source.endIndex, source[next].isWhitespace {
                next = source.index(after: next)
            }
            guard next < source.endIndex, source[next] == "." else { continue }
            let componentStart = source.index(after: next)
            var componentEnd = componentStart
            while componentEnd < source.endIndex,
                  "xyzwrgba".contains(source[componentEnd]) {
                componentEnd = source.index(after: componentEnd)
            }
            let components = String(source[componentStart..<componentEnd])
            guard components.count > 1,
                  let first = components.first,
                  components.allSatisfy({ $0 == first }) else { continue }
            edits.append((next..<componentEnd, ".\(first)"))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    private static func normalizeSampleResultComponents(
        _ source: String,
        projection: String
    ) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"\bprojectmd_sample(?:3d)?_[0-9]+\s*\("#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            var next = source.index(after: closing)
            while next < source.endIndex, source[next].isWhitespace {
                next = source.index(after: next)
            }
            if next < source.endIndex, source[next] == "." {
                let componentStart = source.index(after: next)
                var componentEnd = componentStart
                while componentEnd < source.endIndex,
                      "xyzwrgba".contains(source[componentEnd]) {
                    componentEnd = source.index(after: componentEnd)
                }
                let existing = String(source[componentStart..<componentEnd])
                if existing.count > projection.dropFirst().count {
                    edits.append((next..<componentEnd, projection))
                }
            } else {
                edits.append((source.index(after: closing)..<source.index(after: closing), projection))
            }
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    private static func normalizeLeadingScalarProjection(_ source: String) -> (source: String, wasProjected: Bool) {
        var opening = source.startIndex
        while opening < source.endIndex, source[opening].isWhitespace {
            opening = source.index(after: opening)
        }
        guard opening < source.endIndex, source[opening] == "(",
              let closing = matchingParenthesis(in: source, opening: opening) else {
            return (source, false)
        }
        var dot = source.index(after: closing)
        while dot < source.endIndex, source[dot].isWhitespace {
            dot = source.index(after: dot)
        }
        guard dot < source.endIndex, source[dot] == "." else {
            return (source, false)
        }
        let componentStart = source.index(after: dot)
        var componentEnd = componentStart
        while componentEnd < source.endIndex,
              "xyzwrgba".contains(source[componentEnd]) {
            componentEnd = source.index(after: componentEnd)
        }
        guard componentEnd > componentStart else { return (source, false) }
        let existing = String(source[componentStart..<componentEnd])
        guard existing.count > 1 else { return (source, true) }
        var normalized = source
        normalized.replaceSubrange(dot..<componentEnd, with: ".x")
        return (normalized, true)
    }

    /// Apply the corresponding component projection when a vector-valued
    /// local is assigned to a smaller vector. This covers the HLSL idiom used
    /// by older presets (`float2 uv6 = ... + float3Noise`) without changing
    /// explicit swizzles or the source-level resource ABI.
    private static func normalizeVectorAssignmentComponents(_ source: String) -> String {
        var types: [String: String] = [
            "ret": "float3", "uv": "float2", "uv_orig": "float2",
            "uvOriginal": "float2", "aspect": "float4", "texsize": "float4",
            "roam_cos": "float4", "roam_sin": "float4",
            "slow_roam_cos": "float4", "slow_roam_sin": "float4",
            "rand_frame": "float4", "rand_preset": "float4",
            "_qa": "float4", "_qb": "float4", "_qc": "float4", "_qd": "float4",
            "_qe": "float4", "_qf": "float4", "_qg": "float4", "_qh": "float4",
            "hue_shader": "float3"
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"(?m)\b(float2|float3|float4)\s+([^;\n]+)"#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 2,
                      let typeRange = Range(match.range(at: 1), in: source),
                      let declarationRange = Range(match.range(at: 2), in: source) else { continue }
                let type = String(source[typeRange])
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespaces)
                    if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                        types[candidate] = type
                    }
                }
            }
        }
        guard let assignmentExpression = try? NSRegularExpression(
            pattern: #"(\s*(?:(float2|float3|float4)\s+)?([A-Za-z_][A-Za-z0-9_]*(?:\.[xyzw]{1,4})?)\s*(?:=|\+=|-=|\*=|/=)\s*)([^;\n]+)(;[^\n]*)"#
        ) else { return source }
        let protectedFunctionNames = Set(helperFunctionNames(in: source))
        func parenthesisDepth(before index: String.Index) -> Int {
            var depth = 0
            var cursor = source.startIndex
            while cursor < index {
                if source[cursor] == "(" { depth += 1 }
                else if source[cursor] == ")" { depth = max(depth - 1, 0) }
                cursor = source.index(after: cursor)
            }
            return depth
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var output = source
        for match in assignmentExpression.matches(in: source, range: range).reversed() {
            guard match.numberOfRanges > 5,
                  let wholeRange = Range(match.range, in: source),
                  let nameRange = Range(match.range(at: 3), in: source),
                  let rhsRange = Range(match.range(at: 4), in: source) else { continue }
            // An assignment used as a function argument (`lerp(a, tmp = b,
            // gain)`) is an expression, not a declaration statement. The
            // statement-oriented rewrite below would consume the following
            // arguments through the semicolon and corrupt the call.
            guard parenthesisDepth(before: wholeRange.lowerBound) == 0 else { continue }
            let name = String(source[nameRange])
            let targetComponentWidth: Int? = {
                guard let dot = name.firstIndex(of: ".") else { return nil }
                return name[name.index(after: dot)...].count
            }()
            let baseName = name.split(separator: ".", maxSplits: 1).first.map(String.init) ?? name
            var expected: String?
            if match.range(at: 2).location != NSNotFound,
               let explicitTypeRange = Range(match.range(at: 2), in: source) {
                expected = String(source[explicitTypeRange])
            } else {
                expected = types[name] ?? types[baseName]
            }
            if targetComponentWidth == 2 {
                expected = "float2"
            } else if targetComponentWidth == 3 {
                expected = "float3"
            }
            guard let expected, expected == "float2" || expected == "float3" else { continue }
            var rhs = String(source[rhsRange])
            if expected == "float2" || expected == "float3" {
                rhs = normalizeVectorConstructors(
                    rhs,
                    targetWidth: expected == "float2" ? 2 : 3,
                    protectedFunctionNames: protectedFunctionNames
                )
            }
            if expected == "float2" {
                rhs = normalizeRepeatedHelperSwizzles(rhs)
                let preservesThreeComponentMix = rhs.range(
                    of: #"\bmix\s*\([^;\n]*\)\s*\.(?:xz|yz)\b\s*$"#,
                    options: .regularExpression
                ) != nil
                if preservesThreeComponentMix {
                    rhs = removeHelperResultProjection(rhs, projection: ".xy")
                } else {
                    rhs = normalizeHelperResultComponents(rhs, projection: ".xy")
                }
                rhs = normalizeSampleResultComponents(rhs, projection: ".xy")
                rhs = replacing(
                    pattern: #"\b(roam_cos|roam_sin|slow_roam_cos|slow_roam_sin|rand_frame|rand_preset)\.(?:xyz|xzy|yxz|yzx|zxy|zyx)\b"#,
                    in: rhs,
                    with: "$1.xy"
                )
            } else if expected == "float3" && targetComponentWidth != 1 {
                // A raw projectM sample is float4 in Metal, while HLSL
                // silently narrows it when the assignment target is RGB.
                // Apply the narrowing at the texture boundary even when
                // the sample is part of a larger arithmetic expression.
                rhs = normalizeSampleResultComponents(rhs, projection: ".xyz")
            }
            for (candidate, actual) in types {
                let projection: String?
                if expected == "float2", actual == "float3" || actual == "float4" {
                    projection = ".xy"
                } else if expected == "float3", actual == "float4" {
                    projection = ".xyz"
                } else {
                    projection = nil
                }
                guard let projection else { continue }
                let escaped = NSRegularExpression.escapedPattern(for: candidate)
                // Do not project a vector local that is already selected by
                // an enclosing component access, e.g. `(sample_color).rgb`.
                // The enclosing selection is the source-level conversion;
                // rewriting the inner name would create `(sample_color.xyz).rgb`.
                let enclosingProjection = #"\(\s*"# + escaped + #"\s*\)\s*\.[xyzwrgba]+\b"#
                if rhs.range(of: enclosingProjection, options: .regularExpression) != nil {
                    continue
                }
                if expected == "float2" {
                    rhs = replacing(
                        pattern: #"(?<![A-Za-z0-9_.])"# + escaped + #"\.(?:xyz|rgb|rgba)\b"#,
                        in: rhs,
                        with: candidate + ".xy"
                    )
                }
                rhs = replacing(
                    pattern: #"(?<![A-Za-z0-9_.])"# + escaped + #"\b(?!\s*\.)"#,
                    in: rhs,
                    with: candidate + projection
                )
            }
            let trimmedRHS = rhs.trimmingCharacters(in: .whitespacesAndNewlines)
            if expected == "float3",
               (trimmedRHS.range(of: #"^float4\s*\("#, options: .regularExpression) != nil
                    || (trimmedRHS.hasPrefix("(") && trimmedRHS.contains("float4("))),
               trimmedRHS.hasSuffix(")"),
               !trimmedRHS.contains(").xyz") {
                rhs = "(\(trimmedRHS)).xyz"
            } else if expected == "float2",
                      (trimmedRHS.range(of: #"^float[34]\s*\("#, options: .regularExpression) != nil
                            || (trimmedRHS.hasPrefix("(") && (trimmedRHS.contains("float3(") || trimmedRHS.contains("float4(")))),
                      trimmedRHS.hasSuffix(")"),
                      !trimmedRHS.contains(").xy") {
                rhs = "(\(trimmedRHS)).xy"
            }
            let replacement = String(source[wholeRange]).replacingOccurrences(
                of: String(source[rhsRange]), with: rhs
            )
            output.replaceSubrange(wholeRange, with: replacement)
        }
        return output
    }

    /// Project a vector-valued expression assigned to an explicitly selected
    /// component range (`ret.xy += sample.rgb * gain`). The local declaration
    /// pass above can type direct samples, but arithmetic around a sample is a
    /// single vector expression and needs one final projection at the target
    /// boundary.
    private static func normalizeComponentAssignmentVectorResults(
        _ source: String,
        scalarFunctionNames: Set<String> = []
    ) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?m)(?<![A-Za-z0-9_.])([A-Za-z_][A-Za-z0-9_]*)\.([xyzwrgba]{1,4})\s*([+\-*/]?=)\s*([^;\n]+)(;[^\n]*)"#
        ) else { return source }
        var vectorNames: Set<String> = [
            "ret", "uv", "uv_orig", "uvOriginal", "aspect", "texsize",
            "rand_frame", "rand_preset", "roam_cos", "roam_sin",
            "slow_roam_cos", "slow_roam_sin"
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"\bfloat([234])\s+([^;\n]+)"#
        ) {
            let declarationRange = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: declarationRange) {
                guard match.numberOfRanges > 2,
                      let nameRange = Range(match.range(at: 2), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[nameRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                        vectorNames.insert(candidate)
                    }
                }
            }
        }
        let knownScalarFunctionNames = Set([
            "length", "projectmd_length", "lum", "projectmd_lum", "dot"
        ]).union(
            helperFunctionReturnTypes(in: source)
                .compactMap { name, type in type == "float" ? name : nil }
        ).union(scalarFunctionNames)
        func scalarFunctionArgumentRanges(in value: String) -> [Range<String.Index>] {
            guard !knownScalarFunctionNames.isEmpty else { return [] }
            let alternatives = knownScalarFunctionNames
                .map(NSRegularExpression.escapedPattern)
                .joined(separator: "|")
            guard let callExpression = try? NSRegularExpression(
                pattern: #"\b(?:"# + alternatives + #")\s*\("#
            ) else { return [] }
            let valueRange = NSRange(value.startIndex..<value.endIndex, in: value)
            return callExpression.matches(in: value, range: valueRange).compactMap { match in
                guard let matchRange = Range(match.range, in: value),
                      let opening = value[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: value, opening: opening) else {
                    return nil
                }
                return value.index(after: opening)..<closing
            }
        }
        func hasVectorConstructorOutsideScalarFunctions(in value: String) -> Bool {
            guard let constructorExpression = try? NSRegularExpression(
                pattern: #"\bfloat[234]\s*\("#
            ) else { return false }
            let valueRange = NSRange(value.startIndex..<value.endIndex, in: value)
            let scalarArgumentRanges = scalarFunctionArgumentRanges(in: value)
            for match in constructorExpression.matches(in: value, range: valueRange) {
                guard let matchRange = Range(match.range, in: value) else { continue }
                if !scalarArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                    return true
                }
            }
            return false
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var output = source
        for match in expression.matches(in: source, range: range).reversed() {
            guard match.numberOfRanges > 5,
                  let wholeRange = Range(match.range, in: source),
                  let targetNameRange = Range(match.range(at: 1), in: source),
                  let componentRange = Range(match.range(at: 2), in: source),
                  let rhsRange = Range(match.range(at: 4), in: source) else { continue }
            let targetName = String(source[targetNameRange])
            let components = String(source[componentRange])
            let trimmedRHS = String(source[rhsRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let hasVectorEvidence = trimmedRHS.range(
                of: #"(?i)projectmd_(?:sample|get_)|\bfloat[234]\s*\(|\.(?:xy|xyz|xyzw|rgb|rgba)\b|\b(?:ret|uv|uv_orig|roam_cos|roam_sin|slow_roam_cos|slow_roam_sin|rand_frame|rand_preset)\b(?!\s*\.)"#,
                options: .regularExpression
            ) != nil
            guard hasVectorEvidence else { continue }
            let hasVectorIdentifierOutsideScalarFunctions = hasUnprojectedVectorIdentifier(
                trimmedRHS,
                vectorNames: vectorNames,
                scalarFunctionNames: knownScalarFunctionNames
            )
            let vectorConstructorOutsideScalarFunctions = hasVectorConstructorOutsideScalarFunctions(
                in: trimmedRHS
            )
            let hasUnprojectedTextureResult = hasUnprojectedProjectMDTextureResult(trimmedRHS)
            guard hasVectorIdentifierOutsideScalarFunctions
                || vectorConstructorOutsideScalarFunctions
                || hasUnprojectedTextureResult else {
                // Vector-looking coordinates used only as arguments to a
                // scalar helper (`GetBuf(uv + float2(...))`) do not make the
                // helper's surrounding arithmetic vector-valued.
                continue
            }
            let targetWidth = components.count
            let textureWidth: Int? = {
                guard trimmedRHS.range(
                    of: #"(?i)projectmd_(?:sample|get_)"#,
                    options: .regularExpression
                ) != nil else { return nil }
                guard let textureExpression = try? NSRegularExpression(
                    pattern: #"(?i)\bprojectmd_(?:sample(?:3d)?_[0-9]+|get_(?:pixel|blur1|blur2|blur3))\s*\("#
                ) else { return 3 }
                let textureRange = NSRange(trimmedRHS.startIndex..<trimmedRHS.endIndex, in: trimmedRHS)
                var widths: [Int] = []
                for match in textureExpression.matches(in: trimmedRHS, range: textureRange) {
                    guard let matchRange = Range(match.range, in: trimmedRHS),
                          let opening = trimmedRHS[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                          let closing = matchingParenthesis(in: trimmedRHS, opening: opening) else { continue }
                    var next = trimmedRHS.index(after: closing)
                    while next < trimmedRHS.endIndex, trimmedRHS[next].isWhitespace {
                        next = trimmedRHS.index(after: next)
                    }
                    guard next < trimmedRHS.endIndex, trimmedRHS[next] == "." else {
                        widths.append(3)
                        continue
                    }
                    let suffixStart = trimmedRHS.index(after: next)
                    var suffixEnd = suffixStart
                    while suffixEnd < trimmedRHS.endIndex,
                          "xyzwrgba".contains(trimmedRHS[suffixEnd]) {
                        suffixEnd = trimmedRHS.index(after: suffixEnd)
                    }
                    widths.append(trimmedRHS.distance(from: suffixStart, to: suffixEnd))
                }
                return widths.max() ?? 3
            }()
            let explicitWidth: Int? = {
                if let textureWidth { return textureWidth }
                if let constructorExpression = try? NSRegularExpression(
                    pattern: #"\bfloat([234])\s*\("#
                ) {
                    let constructorRange = NSRange(trimmedRHS.startIndex..<trimmedRHS.endIndex, in: trimmedRHS)
                    if let match = constructorExpression.firstMatch(
                        in: trimmedRHS, range: constructorRange
                    ), match.numberOfRanges > 1,
                       let widthRange = Range(match.range(at: 1), in: trimmedRHS),
                       let width = Int(String(trimmedRHS[widthRange])) {
                        return width
                    }
                }
                guard let componentsExpression = try? NSRegularExpression(
                    pattern: #"\.([xyzwrgba]{2,4})\b"#
                ) else { return nil }
                let componentRange = NSRange(trimmedRHS.startIndex..<trimmedRHS.endIndex, in: trimmedRHS)
                let widths: [Int] = componentsExpression.matches(in: trimmedRHS, range: componentRange).compactMap {
                    guard $0.numberOfRanges > 1,
                          let suffixRange = Range($0.range(at: 1), in: trimmedRHS) else { return nil }
                    return String(trimmedRHS[suffixRange]).count
                }
                return widths.max()
            }()
            let hasScalarResultHelper = trimmedRHS.range(
                of: #"(?i)\b(?:projectmd_length|projectmd_lum|length|lum|dot)\s*\("#,
                options: .regularExpression
            ) != nil
            let hasTextureResult = trimmedRHS.range(
                of: #"(?i)\bprojectmd_(?:sample|get_)"#,
                options: .regularExpression
            ) != nil
            // A scalar reducer remains scalar even when its argument contains
            // a vector constructor (`length(float2(...))`). Do not project
            // the reducer's result merely because that nested argument is
            // visible in the assignment text.
            if hasScalarResultHelper, !hasTextureResult { continue }
            if trimmedRHS.hasSuffix(".\(components)") { continue }
            let hasUnprojectedVectorAtBoundary = targetWidth == 1
                && hasUnprojectedVectorIdentifier(
                    trimmedRHS,
                    vectorNames: vectorNames,
                    scalarFunctionNames: scalarFunctionNames
                )
            if explicitWidth == targetWidth, !hasUnprojectedVectorAtBoundary { continue }
            if explicitWidth == 1 {
                // HLSL narrows a vector expression assigned to one component
                // by taking its first lane. A prior texture/helper pass can
                // make one operand scalar while a vector local remains in
                // the surrounding arithmetic (`ret.y += ret - blur.x`).
                // Keep the source's scalar sample projection and narrow the
                // complete expression only when a vector value is still
                // demonstrably present outside scalar-helper arguments.
                if hasUnprojectedVectorAtBoundary {
                    let projected = "(\(trimmedRHS)).x"
                    let replacement = String(source[wholeRange.lowerBound..<rhsRange.lowerBound])
                        + projected
                        + String(source[rhsRange.upperBound..<wholeRange.upperBound])
                    output.replaceSubrange(wholeRange, with: replacement)
                }
                continue
            }
            let hasExplicitFunctionComponent = trimmedRHS.range(
                of: #"\b[A-Za-z_][A-Za-z0-9_]*\s*\([^;\n]*\)\s*\.[xyzwrgba]\b"#,
                options: .regularExpression
            ) != nil
            if targetWidth == 1,
               hasExplicitFunctionComponent,
               !hasUnprojectedProjectMDTextureResult(trimmedRHS) {
                // A custom vector helper has already been narrowed at its
                // call boundary (`Get1(...).r`). Do not append a second
                // projection to the surrounding scalar arithmetic.
                continue
            }
            if targetWidth == 1,
               trimmedRHS.range(
                    of: #"(?i)\b(?:abs|ceil|cos|exp|floor|fract|log|pow|round|sin|sqrt|tan)\s*\("#,
                    options: .regularExpression
               ) != nil,
               trimmedRHS.range(
                    of: #"(?i)\bprojectmd_(?:sample|get_)"#,
                    options: .regularExpression
               ) != nil {
                let scalarProjection = targetName == "ret" ? ".\(components)" : ".x"
                var scalarized = normalizeHelperResultComponents(
                    trimmedRHS,
                    projection: scalarProjection
                )
                scalarized = normalizeSampleResultComponents(
                    scalarized,
                    projection: scalarProjection
                )
                if scalarized != trimmedRHS {
                    let replacement = String(source[wholeRange.lowerBound..<rhsRange.lowerBound])
                        + scalarized
                        + String(source[rhsRange.upperBound..<wholeRange.upperBound])
                    output.replaceSubrange(wholeRange, with: replacement)
                    continue
                }
            }
            let projected = "(\(trimmedRHS)).\(components)"
            let replacement = String(source[wholeRange.lowerBound..<rhsRange.lowerBound])
                + projected
                + String(source[rhsRange.upperBound..<wholeRange.upperBound])
            output.replaceSubrange(wholeRange, with: replacement)
        }
        return output
    }

    /// HLSL permits arithmetic between vector expressions whose widths differ
    /// after a scalar-to-vector promotion or a swizzle. Metal requires both
    /// operands to have the same vector width. Resolve only expressions whose
    /// operand types are explicit in the source, preserving the original
    /// component order at the conversion boundary.
    private static func normalizeVectorBinaryWidths(_ source: String) -> String {
        var types: [String: String] = [
            "ret": "float3", "uv": "float2", "uv_orig": "float2",
            "uvOriginal": "float2", "aspect": "float4", "texsize": "float4",
            "roam_cos": "float4", "roam_sin": "float4",
            "slow_roam_cos": "float4", "slow_roam_sin": "float4",
            "rand_frame": "float4", "rand_preset": "float4"
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"(?m)\b(float|float2|float3|float4)\s+([^;\n]+)"#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 2,
                      let typeRange = Range(match.range(at: 1), in: source),
                      let namesRange = Range(match.range(at: 2), in: source) else { continue }
                let type = String(source[typeRange])
                for item in splitTopLevelCommaSeparated(String(source[namesRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard candidate.range(
                        of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                        options: .regularExpression
                    ) != nil else { continue }
                    types[candidate] = type
                }
            }
        }

        var replicatedScalarNames: Set<String> = []
        if let declarations = try? NSRegularExpression(
            pattern: #"(?m)\bfloat[234]\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(?:lum|length|dot|projectmd_lum|projectmd_length)\s*\("#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 1,
                      let nameRange = Range(match.range(at: 1), in: source) else { continue }
                replicatedScalarNames.insert(String(source[nameRange]))
            }
        }

        func width(of type: String?) -> Int? {
            guard let type else { return nil }
            if type == "float" { return 1 }
            guard type.hasPrefix("float") else { return nil }
            return Int(type.dropFirst(5))
        }

        func operandWidth(base: String, swizzle: String?) -> Int? {
            if let swizzle { return swizzle.count }
            return width(of: types[base])
        }

        func suffix(for width: Int) -> String {
            String("xyzw".prefix(width))
        }

        func project(_ operand: String, to targetWidth: Int) -> String {
            "(\(operand.trimmingCharacters(in: .whitespacesAndNewlines))).\(suffix(for: targetWidth))"
        }

        func widen(
            _ operand: String,
            base: String,
            from sourceWidth: Int,
            to targetWidth: Int
        ) -> String {
            if replicatedScalarNames.contains(base) {
                return "float\(targetWidth)(\(base).x)"
            }
            let missing = targetWidth - sourceWidth
            let zeros = Array(repeating: "0.0", count: missing).joined(separator: ", ")
            return "float\(targetWidth)(\(operand.trimmingCharacters(in: .whitespacesAndNewlines)), \(zeros))"
        }

        let binaryExpression = try? NSRegularExpression(
            pattern: #"(?<![A-Za-z0-9_.])([A-Za-z_][A-Za-z0-9_]*)(?:\.([xyzwrgba]{1,4}))?\s*([+\-*/])\s*([A-Za-z_][A-Za-z0-9_]*)(?:\.([xyzwrgba]{1,4}))?(?![A-Za-z0-9_.])"#
        )
        var normalized = source
        if let binaryExpression {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            var edits: [(Range<String.Index>, String)] = []
            for match in binaryExpression.matches(in: source, range: range) {
                guard match.numberOfRanges > 5,
                      let wholeRange = Range(match.range, in: source),
                      let leftBaseRange = Range(match.range(at: 1), in: source),
                      let operatorRange = Range(match.range(at: 3), in: source),
                      let rightBaseRange = Range(match.range(at: 4), in: source) else { continue }
                let leftBase = String(source[leftBaseRange])
                let rightBase = String(source[rightBaseRange])
                let leftSwizzle = match.range(at: 2).location == NSNotFound
                    ? nil
                    : Range(match.range(at: 2), in: source).map { String(source[$0]) }
                let rightSwizzle = match.range(at: 5).location == NSNotFound
                    ? nil
                    : Range(match.range(at: 5), in: source).map { String(source[$0]) }
                guard let leftWidth = operandWidth(base: leftBase, swizzle: leftSwizzle),
                      let rightWidth = operandWidth(base: rightBase, swizzle: rightSwizzle),
                      leftWidth > 1, rightWidth > 1, leftWidth != rightWidth else { continue }

                let original = String(source[wholeRange])
                let leftOperand = leftSwizzle.map { "\(leftBase).\($0)" } ?? leftBase
                let rightOperand = rightSwizzle.map { "\(rightBase).\($0)" } ?? rightBase
                var adjustedLeft = leftOperand
                var adjustedRight = rightOperand
                if leftWidth > rightWidth {
                    if rightSwizzle != nil {
                        adjustedLeft = project(leftOperand, to: rightWidth)
                    } else {
                        adjustedRight = widen(
                            rightOperand,
                            base: rightBase,
                            from: rightWidth,
                            to: leftWidth
                        )
                    }
                } else if leftSwizzle != nil {
                    adjustedRight = project(rightOperand, to: leftWidth)
                } else {
                    adjustedLeft = widen(
                        leftOperand,
                        base: leftBase,
                        from: leftWidth,
                        to: rightWidth
                    )
                }
                let replacement = "\(adjustedLeft) \(source[operatorRange]) \(adjustedRight)"
                guard replacement != original else { continue }
                edits.append((wholeRange, replacement))
            }
            for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
                normalized.replaceSubrange(range, with: replacement)
            }
        }

        // HLSL truncates the wider operand in nested expressions such as
        // `(uv.xyy + float3(...)) * texsize.zxyy`. Metal requires the
        // conversion at the individual binary boundary, before the final
        // `.xyz` projection is applied. Repeat once for each adjacent wide
        // swizzle so a chain of float4 operands is narrowed consistently.
        for _ in 0..<4 {
            let before = normalized
            normalized = replacing(
                pattern: #"(?s)(\([^;]*(?:\.[xyzwrgba]{3}\b|float3\s*\()[^;]*?\)(?:\.[xyzwrgba]{1,4})?\s*)([+\-*/])\s*([A-Za-z_][A-Za-z0-9_]*)\.([xyzwrgba]{4})\b"#,
                in: normalized,
                with: "$1$2 ($3.$4).xyz"
            )
            if normalized == before { break }
        }

        // A compound assignment to a wider vector cannot accept a narrower
        // binary result. Project the assignment target to the result width;
        // this preserves the RGB component that is consumed by the preset and
        // leaves an unused alpha lane untouched rather than inventing one.
        guard let assignmentExpression = try? NSRegularExpression(
            pattern: #"(?m)(?<![A-Za-z0-9_.])([A-Za-z_][A-Za-z0-9_]*)\s*([+\-*/]?=)\s*([^;\n]+)(;[^\n]*)"#
        ) else { return normalized }
        func strippedOuterParentheses(_ value: String) -> String {
            var result = value.trimmingCharacters(in: .whitespacesAndNewlines)
            while result.first == "(",
                  let closing = matchingParenthesis(in: result, opening: result.startIndex),
                  closing == result.index(before: result.endIndex) {
                result = String(result[result.index(after: result.startIndex)..<closing])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return result
        }
        func topLevelBinaryOperands(_ value: String) -> (String, String)? {
            var parenthesisDepth = 0
            var bracketDepth = 0
            var index = value.startIndex
            while index < value.endIndex {
                let character = value[index]
                switch character {
                case "(": parenthesisDepth += 1
                case ")": parenthesisDepth = max(parenthesisDepth - 1, 0)
                case "[": bracketDepth += 1
                case "]": bracketDepth = max(bracketDepth - 1, 0)
                case "+", "-", "*", "/":
                    guard parenthesisDepth == 0, bracketDepth == 0 else {
                        index = value.index(after: index)
                        continue
                    }
                    let previous = index > value.startIndex ? value[value.index(before: index)] : nil
                    if previous == nil || "([=,+-*/".contains(previous!) {
                        index = value.index(after: index)
                        continue
                    }
                    let left = String(value[..<index]).trimmingCharacters(in: .whitespacesAndNewlines)
                    let right = String(value[value.index(after: index)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !left.isEmpty, !right.isEmpty else {
                        index = value.index(after: index)
                        continue
                    }
                    return (left, right)
                default: break
                }
                index = value.index(after: index)
            }
            return nil
        }
        func expressionWidth(_ expression: String) -> Int? {
            let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
            let core = strippedOuterParentheses(trimmed)
            if core != trimmed, let width = expressionWidth(core) { return width }
            if let (left, right) = topLevelBinaryOperands(trimmed) {
                let leftWidth = expressionWidth(left)
                let rightWidth = expressionWidth(right)
                if leftWidth == rightWidth { return leftWidth }
                if leftWidth == 1 { return rightWidth }
                if rightWidth == 1 { return leftWidth }
                if let leftWidth, let rightWidth { return max(leftWidth, rightWidth) }
            }
            let hasTexture = trimmed.range(
                of: #"(?i)projectmd_(?:sample|get_)"#,
                options: .regularExpression
            ) != nil
            if hasTexture {
                if let textureExpression = try? NSRegularExpression(
                    pattern: #"(?i)\bprojectmd_(?:sample(?:3d)?_[0-9]+|get_(?:pixel|blur1|blur2|blur3))\s*\("#
                ) {
                    let textureRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
                    var widths: [Int] = []
                    for match in textureExpression.matches(in: trimmed, range: textureRange) {
                        guard let matchRange = Range(match.range, in: trimmed),
                              let opening = trimmed[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                              let closing = matchingParenthesis(in: trimmed, opening: opening) else { continue }
                        var next = trimmed.index(after: closing)
                        while next < trimmed.endIndex, trimmed[next].isWhitespace {
                            next = trimmed.index(after: next)
                        }
                        guard next < trimmed.endIndex, trimmed[next] == "." else {
                            widths.append(3)
                            continue
                        }
                        let suffixStart = trimmed.index(after: next)
                        var suffixEnd = suffixStart
                        while suffixEnd < trimmed.endIndex,
                              "xyzwrgba".contains(trimmed[suffixEnd]) {
                            suffixEnd = trimmed.index(after: suffixEnd)
                        }
                        widths.append(trimmed.distance(from: suffixStart, to: suffixEnd))
                    }
                    if let width = widths.max() { return width }
                }
                return 3
            }
            if trimmed.range(
                of: #"(?i)\b(?:projectmd_length|projectmd_lum|length|lum|dot)\s*\("#,
                options: .regularExpression
            ) != nil {
                return 1
            }
            if let constructor = try? NSRegularExpression(
                pattern: #"\bfloat([234])\s*\("#
            ) {
                let constructorRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
                if let match = constructor.firstMatch(in: trimmed, range: constructorRange),
                   match.numberOfRanges > 1,
                   let widthRange = Range(match.range(at: 1), in: trimmed),
                   let width = Int(String(trimmed[widthRange])) {
                    return width
                }
            }
            if let dot = trimmed.lastIndex(of: "."),
               dot < trimmed.index(before: trimmed.endIndex) {
                let suffixStart = trimmed.index(after: dot)
                let suffix = String(trimmed[suffixStart...])
                let prefix = String(trimmed[..<dot]).trimmingCharacters(in: .whitespacesAndNewlines)
                if suffix.count >= 2, prefix.first == "(",
                   let closing = matchingParenthesis(in: prefix, opening: prefix.startIndex),
                   closing == prefix.index(before: prefix.endIndex) {
                    return suffix.count
                }
            }
            if let componentsExpression = try? NSRegularExpression(
                pattern: #"\.([xyzwrgba]{2,4})\b"#
            ) {
                let componentRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
                let widths: [Int] = componentsExpression.matches(in: trimmed, range: componentRange).compactMap {
                    guard $0.numberOfRanges > 1,
                          let suffixRange = Range($0.range(at: 1), in: trimmed) else { return nil }
                    return String(trimmed[suffixRange]).count
                }
                if let width = widths.max() { return width }
            }
            if let explicit = explicitVectorWidth(trimmed) { return explicit }
            if let identifier = try? NSRegularExpression(
                pattern: #"^([A-Za-z_][A-Za-z0-9_]*)(?:\.([xyzwrgba]{1,4}))?$"#
            ), let match = identifier.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            ), let baseRange = Range(match.range(at: 1), in: trimmed) {
                let base = String(trimmed[baseRange])
                let swizzle = match.range(at: 2).location == NSNotFound
                    ? nil
                    : Range(match.range(at: 2), in: trimmed).map { String(trimmed[$0]) }
                return operandWidth(base: base, swizzle: swizzle)
            }
            if let binaryExpression,
               let match = binaryExpression.firstMatch(
                    in: trimmed,
                    range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
               ), match.numberOfRanges > 5,
               let leftRange = Range(match.range(at: 1), in: trimmed),
               let rightRange = Range(match.range(at: 4), in: trimmed) {
                let leftBase = String(trimmed[leftRange])
                let rightBase = String(trimmed[rightRange])
                let leftSwizzle = match.range(at: 2).location == NSNotFound
                    ? nil
                    : Range(match.range(at: 2), in: trimmed).map { String(trimmed[$0]) }
                let rightSwizzle = match.range(at: 5).location == NSNotFound
                    ? nil
                    : Range(match.range(at: 5), in: trimmed).map { String(trimmed[$0]) }
                let leftWidth = operandWidth(base: leftBase, swizzle: leftSwizzle)
                let rightWidth = operandWidth(base: rightBase, swizzle: rightSwizzle)
                if leftWidth == rightWidth { return leftWidth }
            }
            return nil
        }
        let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
        var targetEdits: [(Range<String.Index>, String)] = []
        for match in assignmentExpression.matches(in: normalized, range: range) {
            guard match.numberOfRanges > 4,
                  let targetRange = Range(match.range(at: 1), in: normalized),
                  let operatorRange = Range(match.range(at: 2), in: normalized),
                  let rhsRange = Range(match.range(at: 3), in: normalized) else { continue }
            let target = String(normalized[targetRange])
            let targetWidth = width(of: types[target])
            let rhsWidth = expressionWidth(String(normalized[rhsRange]))
            guard let targetWidth,
                  targetWidth > 1,
                  String(normalized[operatorRange]) != "=",
                  let rhsWidth,
                  rhsWidth > 1, rhsWidth < targetWidth else { continue }
            targetEdits.append((targetRange, "\(target).\(suffix(for: rhsWidth))"))
        }
        for (range, replacement) in targetEdits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Truncate an HLSL vector constructor when its enclosing assignment has
    /// an explicitly smaller target. Metal rejects expressions such as
    /// `float2(uv - float3(a, b, c))`; the HLSL front end accepts the same
    /// source through its vector-width coercion rules.
    private static func normalizeVectorConstructors(
        _ source: String,
        targetWidth: Int,
        protectedFunctionNames: Set<String> = []
    ) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"\bfloat([34])\s*\("#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        let protectedArgumentRanges: [Range<String.Index>] = {
            guard !protectedFunctionNames.isEmpty else { return [] }
            let alternatives = protectedFunctionNames
                .map(NSRegularExpression.escapedPattern)
                .joined(separator: "|")
            guard let callExpression = try? NSRegularExpression(
                pattern: #"\b(?:"# + alternatives + #")\s*\("#
            ) else { return [] }
            return callExpression.matches(in: source, range: range).compactMap { match in
                guard let matchRange = Range(match.range, in: source),
                      let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                      let closing = matchingParenthesis(in: source, opening: opening) else {
                    return nil
                }
                return source.index(after: opening)..<closing
            }
        }()
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard match.numberOfRanges > 1,
                  let matchRange = Range(match.range, in: source),
                  let widthRange = Range(match.range(at: 1), in: source),
                  let width = Int(String(source[widthRange])),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            guard width > targetWidth else { continue }
            if protectedArgumentRanges.contains(where: { $0.contains(matchRange.lowerBound) }) {
                continue
            }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            ).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard arguments.count >= targetWidth else { continue }
            var after = source.index(after: closing)
            while after < source.endIndex, source[after].isWhitespace {
                after = source.index(after: after)
            }
            while after < source.endIndex, source[after] == ")" {
                after = source.index(after: after)
                while after < source.endIndex, source[after].isWhitespace {
                    after = source.index(after: after)
                }
            }
            // Preserve an explicitly projected constructor such as
            // `float4(uv, 0, bias).xy`; the component selection is the
            // intended coordinate-width coercion boundary.
            if after < source.endIndex, source[after] == "." {
                continue
            }
            let replacement = "float\(targetWidth)(" + arguments.prefix(targetWidth).joined(separator: ", ") + ")"
            edits.append((matchRange.lowerBound..<source.index(after: closing), replacement))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Lower explicit-LOD HLSL sampling to the projectM texture ABI. The
    /// runtime supplies the same base-level texture semantics for these
    /// legacy presets; the final two components of a `float4` LOD coordinate
    /// are not meaningful to the existing projectM sampler contract.
    private static func normalizeTextureLodSamples(_ source: String) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?i)\btex2Dlod\s*\("#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            )
            guard arguments.count == 2 else { continue }
            let sampler = arguments[0].trimmingCharacters(in: .whitespacesAndNewlines)
            var coordinate = arguments[1].trimmingCharacters(in: .whitespacesAndNewlines)
            if let coordinateOpening = coordinate.firstIndex(of: "("),
               coordinate.hasPrefix("float4"),
               let coordinateClosing = matchingParenthesis(in: coordinate, opening: coordinateOpening) {
                let constructorArguments = splitTopLevelCommaSeparated(
                    String(coordinate[coordinate.index(after: coordinateOpening)..<coordinateClosing])
                )
                if constructorArguments.count >= 3 {
                    let first = constructorArguments[0].trimmingCharacters(in: .whitespacesAndNewlines)
                    let second = constructorArguments[1].trimmingCharacters(in: .whitespacesAndNewlines)
                    let firstLooksVector = first.range(
                        of: #"(?i)\bfloat2\s*\(|\b(?:uv|uv_orig|uvOriginal|rad_ang)\b|\.[xyzwrgba]{2,4}\b"#,
                        options: .regularExpression
                    ) != nil
                    coordinate = firstLooksVector ? first : "float2(\(first), \(second))"
                } else if constructorArguments.count == 1 {
                    coordinate = constructorArguments[0].trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            guard !sampler.isEmpty, !coordinate.isEmpty else { continue }
            edits.append((matchRange.lowerBound..<source.index(after: closing), "tex2D(\(sampler), \(coordinate))"))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// Metal has no scalar `normalize` overload. A few legacy presets apply
    /// the vector intrinsic to a scalar after an HLSL scalar swizzle has been
    /// narrowed. Preserve the mathematical operation as x/|x| with a stable
    /// epsilon at zero.
    private static func normalizeScalarNormalizeCalls(_ source: String) -> String {
        var scalarNames: Set<String> = [
            "time", "fps", "frame", "progress", "bass", "mid", "treb", "vol",
            "bass_att", "mid_att", "treb_att", "vol_att", "rad", "ang", "z"
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"(?m)\bfloat\s+([^;\n]+)"#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 1,
                      let declarationRange = Range(match.range(at: 1), in: source) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                        scalarNames.insert(candidate)
                    }
                }
            }
        }
        guard let calls = try? NSRegularExpression(
            pattern: #"\bnormalize\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)"#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var normalized = source
        for match in calls.matches(in: source, range: range).reversed() {
            guard match.numberOfRanges > 1,
                  let wholeRange = Range(match.range, in: source),
                  let nameRange = Range(match.range(at: 1), in: source) else { continue }
            let name = String(source[nameRange])
            guard scalarNames.contains(name) else { continue }
            normalized.replaceSubrange(
                wholeRange,
                with: "((\(name)) / max(abs(\(name)), 0.000001))"
            )
        }
        return normalized
    }

    /// HLSL converts vector comparison masks to numeric vectors when they are
    /// multiplied into a color/noise vector. Metal keeps the comparison as a
    /// bool vector, so make the 0/1 conversion explicit with `step`.
    private static func normalizeVectorBooleanMasks(_ source: String) -> String {
        guard let declarations = try? NSRegularExpression(
            pattern: #"(?m)\b(float2|float3|float4)\s+([^;\n]+)"#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var vectorTypes: [String: String] = [
            "ret": "float3", "uv": "float2", "uv_orig": "float2",
            "aspect": "float4", "texsize": "float4",
            "rand_frame": "float4", "rand_preset": "float4",
            "roam_cos": "float4", "roam_sin": "float4",
            "slow_roam_cos": "float4", "slow_roam_sin": "float4"
        ]
        for match in declarations.matches(in: source, range: range) {
            guard match.numberOfRanges > 2,
                  let typeRange = Range(match.range(at: 1), in: source),
                  let declarationRange = Range(match.range(at: 2), in: source) else { continue }
            let type = String(source[typeRange])
            for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard candidate.range(
                    of: #"^[A-Za-z_][A-Za-z0-9_]*$"#,
                    options: .regularExpression
                ) != nil else { continue }
                vectorTypes[candidate] = type
            }
        }
        let scalarLiteral = #"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)"#
        var normalized = source
        for (name, type) in vectorTypes {
            let escaped = NSRegularExpression.escapedPattern(for: name)
            guard let expression = try? NSRegularExpression(
                pattern: #"(?<![A-Za-z0-9_.])"# + escaped
                    + #"(?:\.([xyzwrgba]{1,4}))?\s*(>=|<=|==|!=|>|<)\s*("# + scalarLiteral + #")(?![A-Za-z0-9_.])"#
            ) else { continue }
            let matchRange = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
            for match in expression.matches(in: normalized, range: matchRange).reversed() {
                guard match.numberOfRanges > 3,
                      let wholeRange = Range(match.range, in: normalized),
                      let operatorRange = Range(match.range(at: 2), in: normalized),
                      let literalRange = Range(match.range(at: 3), in: normalized) else { continue }
                let swizzle: String? = {
                    guard match.range(at: 1).location != NSNotFound,
                          let swizzleRange = Range(match.range(at: 1), in: normalized) else { return nil }
                    return String(normalized[swizzleRange])
                }()
                // A one-component swizzle is already scalar and must remain
                // a boolean comparison. Only vector operands need numeric
                // mask lowering for Metal.
                if let swizzle, swizzle.count == 1 { continue }
                let relation = String(normalized[operatorRange])
                let literal = String(normalized[literalRange])
                let operand = name + (swizzle.map { ".\($0)" } ?? "")
                let operandType = swizzle.map { "float\($0.count)" } ?? type
                let replacement: String
                switch relation {
                case ">", ">=":
                    replacement = "step(\(operandType)(\(literal)), \(operand))"
                case "<", "<=":
                    replacement = "\(operandType)(1.0) - step(\(operandType)(\(literal)), \(operand))"
                case "==":
                    replacement = "\(operandType)(1.0) - step(\(operandType)(0.000001), abs(\(operand) - \(operandType)(\(literal))))"
                case "!=":
                    replacement = "step(\(operandType)(0.000001), abs(\(operand) - \(operandType)(\(literal))))"
                default:
                    continue
                }
                normalized.replaceSubrange(wholeRange, with: replacement)
            }
        }
        return normalized
    }

    /// HLSL-era presets occasionally rely on implicit truncation at a
    /// geometric intrinsic boundary, e.g. `dot(float4Value, float3Value)`.
    /// Metal requires matching vector widths. Keep the narrower operand as
    /// the semantic target and select the corresponding leading components
    /// from the wider direct local.
    private static func normalizeDotArgumentWidths(_ source: String) -> String {
        var types: [String: Int] = [
            "ret": 3, "uv": 2, "uv_orig": 2, "aspect": 4, "texsize": 4,
            "rand_frame": 4, "rand_preset": 4, "roam_cos": 4, "roam_sin": 4,
            "slow_roam_cos": 4, "slow_roam_sin": 4
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"(?m)\b(float2|float3|float4)\s+([^;\n]+)"#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 2,
                      let typeRange = Range(match.range(at: 1), in: source),
                      let declarationRange = Range(match.range(at: 2), in: source),
                      let width = Int(String(source[typeRange]).dropFirst(5)) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil else { continue }
                    types[candidate] = width
                }
            }
        }
        func width(of expression: String) -> Int? {
            var trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
            while trimmed.first == "(", trimmed.last == ")", trimmed.count >= 2 {
                trimmed.removeFirst()
                trimmed.removeLast()
                trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let constructor = try? NSRegularExpression(pattern: #"^float([234])\s*\("#),
               let match = constructor.firstMatch(
                    in: trimmed,
                    range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
               ), match.numberOfRanges > 1,
               let range = Range(match.range(at: 1), in: trimmed) {
                return Int(String(trimmed[range]))
            }
            if let swizzle = trimmed.range(of: #"\.([xyzwrgba]{1,4})$"#, options: .regularExpression) {
                let suffix = String(trimmed[swizzle]).dropFirst()
                if suffix.count > 0 { return suffix.count }
            }
            if trimmed.range(
                of: #"\bprojectmd_get_(?:pixel|blur1|blur2|blur3)\s*\([^;\n]*\)\s*\.[xyzwrgba]\b"#,
                options: .regularExpression
            ) != nil {
                return 1
            }
            if let identifier = try? NSRegularExpression(
                pattern: #"^([A-Za-z_][A-Za-z0-9_]*)(?:\.([xyzwrgba]{1,4}))?$"#
            ), let match = identifier.firstMatch(
                in: trimmed,
                range: NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            ), match.numberOfRanges > 2,
                  let nameRange = Range(match.range(at: 1), in: trimmed),
                  let baseWidth = types[String(trimmed[nameRange])] {
                if match.range(at: 2).location != NSNotFound,
                   let suffixRange = Range(match.range(at: 2), in: trimmed) {
                    return String(trimmed[suffixRange]).count
                }
                return baseWidth
            }
            return nil
        }
        guard let calls = try? NSRegularExpression(pattern: #"\bdot\s*\("#) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in calls.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            )
            guard arguments.count == 2,
                  let leftWidth = width(of: arguments[0]),
                  let rightWidth = width(of: arguments[1]),
                  leftWidth == 1, rightWidth == 1 else { continue }
            edits.append((matchRange.lowerBound..<source.index(after: closing),
                          "(\(arguments[0].trimmingCharacters(in: .whitespacesAndNewlines))) * (\(arguments[1].trimmingCharacters(in: .whitespacesAndNewlines)))"))
        }
        // The scalar case above is intentionally handled separately. Continue
        // with vector width adaptation in a second scan so a scalar rewrite
        // cannot affect the source ranges used by the vector pass.
        for match in calls.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            )
            guard arguments.count == 2,
                  let leftWidth = width(of: arguments[0]),
                  let rightWidth = width(of: arguments[1]),
                  leftWidth != rightWidth,
                  leftWidth > 1 || rightWidth > 1 else { continue }
            let targetWidth = min(leftWidth, rightWidth)
            func project(_ argument: String, from width: Int) -> String {
                guard width > targetWidth else { return argument.trimmingCharacters(in: .whitespacesAndNewlines) }
                let components = String("xyzw".prefix(targetWidth))
                return "(\(argument.trimmingCharacters(in: .whitespacesAndNewlines))).\(components)"
            }
            let left = project(arguments[0], from: leftWidth)
            let right = project(arguments[1], from: rightWidth)
            edits.append((matchRange.lowerBound..<source.index(after: closing), "dot(\(left), \(right))"))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// HLSL's `mul(vector, vector)` is a scalar dot product.  The broad
    /// scalar-assignment passes cannot know which overload the generated
    /// Metal compatibility helpers will select, so they can conservatively
    /// leave a translator-added lane access such as
    /// `projectmd_mul(ts, screen).x`.  That is invalid once the scalar
    /// overload is selected.  Remove only the lane access when both direct
    /// operands are same-width vectors; matrix/vector overloads remain
    /// untouched because those legitimately return a vector.
    private static func normalizeProjectMDMulScalarProjections(_ source: String) -> String {
        guard let callExpression = try? NSRegularExpression(
            pattern: #"\bprojectmd_mul\s*\("#
        ) else { return source }

        var types: [String: Int] = [
            "ret": 3, "uv": 2, "uv_orig": 2, "uvOriginal": 2,
            "aspect": 4, "texsize": 4, "rand_frame": 4, "rand_preset": 4,
            "roam_cos": 4, "roam_sin": 4, "slow_roam_cos": 4, "slow_roam_sin": 4,
            // Common source-global vector names become context parameters in
            // the generated helper ABI rather than remaining declarations.
            "t": 3, "s": 3, "ts": 3, "screen": 3,
            "noise": 3, "noise1": 3, "noise2": 3, "noise3": 3, "noise4": 3,
            "projectmd_ctx_t": 3, "projectmd_ctx_s": 3,
            "projectmd_ctx_ts": 3, "projectmd_ctx_screen": 3
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"\b(?:const\s+)?float([234])\s+([^;\n]+)"#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 2,
                      let widthRange = Range(match.range(at: 1), in: source),
                      let namesRange = Range(match.range(at: 2), in: source),
                      let width = Int(String(source[widthRange])) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[namesRange])) {
                    let name = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard name.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil else {
                        continue
                    }
                    types[name] = width
                }
            }
        }

        func width(of expression: String) -> Int? {
            var value = expression.trimmingCharacters(in: .whitespacesAndNewlines)
            while value.count >= 2, value.first == "(", value.last == ")" {
                value.removeFirst()
                value.removeLast()
                value = value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let constructor = value.range(of: #"^float([234])\s*\("#, options: .regularExpression) {
                let prefix = String(value[constructor])
                return Int(prefix.filter(\.isNumber))
            }
            guard let identifier = try? NSRegularExpression(
                pattern: #"^([A-Za-z_][A-Za-z0-9_]*)(?:\.([xyzwrgba]{1,4}))?$"#
            ), let match = identifier.firstMatch(
                in: value,
                range: NSRange(value.startIndex..<value.endIndex, in: value)
            ), match.numberOfRanges > 2,
                  let nameRange = Range(match.range(at: 1), in: value),
                  let baseWidth = types[String(value[nameRange])] else {
                return nil
            }
            if let swizzleRange = Range(match.range(at: 2), in: value) {
                return value[swizzleRange].count
            }
            return baseWidth
        }

        var removals: [Range<String.Index>] = []
        func generatedContextWidth(_ expression: String) -> Int? {
            switch expression.trimmingCharacters(in: .whitespacesAndNewlines) {
            case "projectmd_ctx_t", "projectmd_ctx_s", "projectmd_ctx_ts", "projectmd_ctx_screen":
                return 3
            default:
                return nil
            }
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        for match in callExpression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            )
            guard arguments.count == 2,
                  let leftWidth = width(of: arguments[0]) ?? generatedContextWidth(arguments[0]),
                  let rightWidth = width(of: arguments[1]) ?? generatedContextWidth(arguments[1]),
                  leftWidth == rightWidth,
                  leftWidth > 1 else { continue }
            var dot = source.index(after: closing)
            while dot < source.endIndex, source[dot].isWhitespace {
                dot = source.index(after: dot)
            }
            guard dot < source.endIndex, source[dot] == "." else { continue }
            let componentStart = source.index(after: dot)
            var componentEnd = componentStart
            while componentEnd < source.endIndex,
                  "xyzwrgba".contains(source[componentEnd]) {
                componentEnd = source.index(after: componentEnd)
            }
            guard source.distance(from: componentStart, to: componentEnd) == 1 else { continue }
            removals.append(dot..<componentEnd)
        }
        var normalized = source
        for removal in removals.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalized.replaceSubrange(removal, with: "")
        }
        return normalized
    }

    /// `int(floatExpression)` is legal HLSL in a float arithmetic tree, but
    /// Metal will not combine the resulting integer with the neighboring
    /// floats.  Preserve the truncation while converting the cast result back
    /// to the source expression's scalar floating type.  This deliberately
    /// targets only an `int(...)` whose argument contains a floating operator;
    /// integer loop/control expressions remain integer expressions.
    private static func normalizeIntegerCastsInFloatArithmetic(_ source: String) -> String {
        guard let castExpression = try? NSRegularExpression(
            pattern: #"\bint\s*\(\s*([^()\n]*(?:[+\-*/%][^()\n]*)?)\)"#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var normalized = source
        for match in castExpression.matches(in: source, range: range).reversed() {
            guard match.numberOfRanges > 1,
                  let wholeRange = Range(match.range, in: source),
                  let expressionRange = Range(match.range(at: 1), in: source) else { continue }
            let prefix = source[..<wholeRange.lowerBound].suffix(6)
            guard prefix != "float(" else { continue }
            let expression = String(source[expressionRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard expression.range(of: #"[+\-*/%]"#, options: .regularExpression) != nil else { continue }
            normalized.replaceSubrange(wholeRange, with: "float(int(\(expression)))")
        }
        return normalized
    }

    /// HLSL/MilkDrop accepts a boolean comparison as the interpolation
    /// factor of `lerp`. Metal's `mix` overloads require a floating scalar or
    /// vector factor, so lower scalar comparison factors to a 0/1 step value.
    /// This is intentionally limited to the third argument of a balanced
    /// `mix` call; unrelated boolean expressions retain their source type.
    private static func normalizeScalarBooleanMixFactors(_ source: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: #"\bmix\s*\("#) else {
            return source
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let arguments = splitTopLevelCommaSeparated(
                String(source[source.index(after: opening)..<closing])
            )
            guard arguments.count == 3 else { continue }
            let originalFactor = arguments[2]
            var factor = originalFactor.trimmingCharacters(in: .whitespacesAndNewlines)
            while factor.first == "(", factor.last == ")", factor.count >= 2 {
                factor.removeFirst()
                factor.removeLast()
                factor = factor.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard let comparison = try? NSRegularExpression(
                pattern: #"^(.+?)\s*(>=|<=|==|!=|>|<)\s*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)$"#
            ), let comparisonMatch = comparison.firstMatch(
                in: factor,
                range: NSRange(factor.startIndex..<factor.endIndex, in: factor)
            ), comparisonMatch.numberOfRanges > 3,
                  let lhsRange = Range(comparisonMatch.range(at: 1), in: factor),
                  let operatorRange = Range(comparisonMatch.range(at: 2), in: factor),
                  let literalRange = Range(comparisonMatch.range(at: 3), in: factor) else { continue }
            let lhs = String(factor[lhsRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let relation = String(factor[operatorRange])
            let literal = String(factor[literalRange])
            guard !lhs.isEmpty else { continue }
            let replacement: String
            switch relation {
            case ">", ">=":
                replacement = "step(\(literal), \(lhs))"
            case "<", "<=":
                replacement = "1.0 - step(\(literal), \(lhs))"
            case "==":
                replacement = "1.0 - step(0.000001, abs(\(lhs) - (\(literal))))"
            case "!=":
                replacement = "step(0.000001, abs(\(lhs) - (\(literal))))"
            default:
                continue
            }
            var separators: [String.Index] = []
            var cursor = source.index(after: opening)
            var parenthesisDepth = 0
            var bracketDepth = 0
            var braceDepth = 0
            while cursor < closing {
                let character = source[cursor]
                if character == "(" { parenthesisDepth += 1 }
                else if character == ")" { parenthesisDepth = max(parenthesisDepth - 1, 0) }
                else if character == "[" { bracketDepth += 1 }
                else if character == "]" { bracketDepth = max(bracketDepth - 1, 0) }
                else if character == "{" { braceDepth += 1 }
                else if character == "}" { braceDepth = max(braceDepth - 1, 0) }
                else if character == "," && parenthesisDepth == 0 && bracketDepth == 0 && braceDepth == 0 {
                    separators.append(cursor)
                }
                cursor = source.index(after: cursor)
            }
            guard separators.count == 2 else { continue }
            let factorRange = source.index(after: separators[1])..<closing
            let sourceFactor = String(source[factorRange])
            guard sourceFactor.trimmingCharacters(in: .whitespacesAndNewlines) == originalFactor.trimmingCharacters(in: .whitespacesAndNewlines) else {
                continue
            }
            edits.append((factorRange, replacement))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    /// HLSL accepts `all` over numeric vectors by treating nonzero lanes as
    /// true. Metal requires a bool vector, so make that conversion explicit
    /// for declared float2/3/4 locals before the relational builtin runs.
    private static func normalizeNumericAllCalls(_ source: String) -> String {
        var vectorWidths: [String: Int] = [
            "ret": 3, "uv": 2, "uv_orig": 2, "uvOriginal": 2,
            "aspect": 4, "texsize": 4, "rand_frame": 4,
            "rand_preset": 4, "roam_cos": 4, "roam_sin": 4,
            "slow_roam_cos": 4, "slow_roam_sin": 4
        ]
        if let declarations = try? NSRegularExpression(
            pattern: #"\bfloat([234])\s+([^;\n]+)"#
        ) {
            let range = NSRange(source.startIndex..<source.endIndex, in: source)
            for match in declarations.matches(in: source, range: range) {
                guard match.numberOfRanges > 2,
                      let widthRange = Range(match.range(at: 1), in: source),
                      let declarationRange = Range(match.range(at: 2), in: source),
                      let width = Int(String(source[widthRange])) else { continue }
                for item in splitTopLevelCommaSeparated(String(source[declarationRange])) {
                    let candidate = (item.split(separator: "=", maxSplits: 1).first ?? Substring(item))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if candidate.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil {
                        vectorWidths[candidate] = width
                    }
                }
            }
        }
        guard let calls = try? NSRegularExpression(
            pattern: #"\ball\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)"#
        ) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var normalized = source
        for match in calls.matches(in: source, range: range).reversed() {
            guard match.numberOfRanges > 1,
                  let wholeRange = Range(match.range, in: source),
                  let nameRange = Range(match.range(at: 1), in: source),
                  let width = vectorWidths[String(source[nameRange])], width > 1 else { continue }
            normalized.replaceSubrange(
                wholeRange,
                with: "all(\(source[nameRange]) != float\(width)(0.0))"
            )
        }
        return normalized
    }

    /// Metal requires a scalar condition for `if`/`while`. A small number of
    /// legacy presets use a vector mask directly as the condition, commonly
    /// `if (float2(1.0) - step(float2(...), mask))`. Preserve the established
    /// HLSL compatibility convention of testing the first component while
    /// leaving ordinary scalar comparisons untouched.
    private static func normalizeVectorConditions(_ source: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: #"\b(?:if|while)\s*\("#) else {
            return source
        }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var edits: [(Range<String.Index>, String)] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source),
                  let opening = source[matchRange.lowerBound..<matchRange.upperBound].lastIndex(of: "("),
                  let closing = matchingParenthesis(in: source, opening: opening) else { continue }
            let conditionRange = source.index(after: opening)..<closing
            let condition = String(source[conditionRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard condition.range(of: #"\bfloat[234]\s*\("#, options: .regularExpression) != nil else { continue }
            // A top-level comparison or boolean connective already yields a
            // scalar condition, even if a vector constructor is nested in a
            // length/dot expression.
            guard !hasTopLevelBooleanOperator(condition) else { continue }
            let trimmed = condition.trimmingCharacters(in: .whitespacesAndNewlines)
            // Reducers such as all/any return a scalar bool even when their
            // argument is a numeric vector. Do not append a vector component
            // projection to the reducer result.
            if trimmed.range(of: #"^(?:all|any)\s*\("#, options: .regularExpression) != nil {
                continue
            }
            if trimmed.range(of: #"\)\s*\.[xyzwrgba]\s*$"#, options: .regularExpression) != nil {
                continue
            }
            edits.append((conditionRange, "(\(condition)).x != 0.0"))
        }
        var normalized = source
        for (range, replacement) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            normalized.replaceSubrange(range, with: replacement)
        }
        return normalized
    }

    private static func hasTopLevelBooleanOperator(_ source: String) -> Bool {
        var parenthesisDepth = 0
        var bracketDepth = 0
        var braceDepth = 0
        var index = source.startIndex
        while index < source.endIndex {
            let character = source[index]
            if character == "(" { parenthesisDepth += 1 }
            else if character == ")" { parenthesisDepth = max(parenthesisDepth - 1, 0) }
            else if character == "[" { bracketDepth += 1 }
            else if character == "]" { bracketDepth = max(bracketDepth - 1, 0) }
            else if character == "{" { braceDepth += 1 }
            else if character == "}" { braceDepth = max(braceDepth - 1, 0) }
            else if parenthesisDepth == 0 && bracketDepth == 0 && braceDepth == 0 {
                if character == "&" || character == "|" || character == "<" || character == ">" || character == "=" || character == "!" {
                    return true
                }
            }
            index = source.index(after: index)
        }
        return false
    }

    private static func matchingParenthesis(in source: String, opening: String.Index) -> String.Index? {
        var depth = 0
        var index = opening
        var inString = false
        while index < source.endIndex {
            let character = source[index]
            if character == "\"" { inString.toggle() }
            if !inString {
                if character == "(" { depth += 1 }
                if character == ")" {
                    depth -= 1
                    if depth == 0 { return index }
                }
            }
            index = source.index(after: index)
        }
        return nil
    }

    private static func matchingOpeningParenthesis(in source: String, closing: String.Index) -> String.Index? {
        var depth = 0
        var index = closing
        while true {
            let character = source[index]
            if character == ")" { depth += 1 }
            if character == "(" {
                depth -= 1
                if depth == 0 { return index }
            }
            if index == source.startIndex { break }
            index = source.index(before: index)
        }
        return nil
    }

    /// Return source-level sampler aliases after resolving short chains. A
    /// number of MilkDrop presets use declarations such as
    /// `#define main sampler_pw_main` or `#define base02 main`; treating those
    /// identifiers as independent resources would either fail translation or
    /// bind the wrong texture.
    private static func samplerAliases(in source: String) -> [(String, String)] {
        let masked = stripCommentsPreservingLines(source)
        let pattern = #"(?mi)^[ \t]*#define[ \t]+([A-Za-z_][A-Za-z0-9_]*)[ \t]+([A-Za-z_][A-Za-z0-9_]*)[ \t]*$"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(masked.startIndex..<masked.endIndex, in: masked)
        var definitions: [String: String] = [:]
        var caseInsensitiveKeys: [String: String] = [:]
        for match in expression.matches(in: masked, range: range) {
            guard match.numberOfRanges > 2,
                  let aliasRange = Range(match.range(at: 1), in: masked),
                  let targetRange = Range(match.range(at: 2), in: masked) else { continue }
            let alias = String(masked[aliasRange])
            let target = String(masked[targetRange])
            definitions[alias] = target
            caseInsensitiveKeys[alias.lowercased()] = alias
        }

        func resolvedTarget(for symbol: String) -> String {
            var current = symbol
            var visited: Set<String> = []
            for _ in 0..<8 {
                let key = current.lowercased()
                guard !visited.contains(key) else { break }
                visited.insert(key)
                guard let definitionKey = definitions[current] ?? caseInsensitiveKeys[key].flatMap({ definitions[$0] }) else {
                    break
                }
                current = definitionKey
            }
            return current
        }

        return definitions.keys.sorted().compactMap { alias in
            guard let target = definitions[alias] else { return nil }
            return (alias, resolvedTarget(for: target))
        }
    }

    private static func uniqueMatches(pattern: String, in source: String) -> [String] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var values: [String] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source) else { continue }
            let value = String(source[matchRange])
            if !values.contains(value) { values.append(value) }
        }
        return values
    }

    /// Preserve simple source-level macros before helper definitions are
    /// emitted. The original HLSL preprocessor sees directives before every
    /// helper body; the generated entry-point body would otherwise define an
    /// alias such as `sat` too late for a helper that uses it.
    private static func sourceMacroDefinitions(in source: String) -> String {
        guard let expression = try? NSRegularExpression(
            pattern: #"(?m)^[ \t]*#define[ \t]+[A-Za-z_][A-Za-z0-9_]*(?:\s*\([^\n]*\))?[ \t]+[^\n]*"#
        ) else { return "" }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var definitions: [String] = []
        for match in expression.matches(in: source, range: range) {
            guard let matchRange = Range(match.range, in: source) else { continue }
            let definition = String(source[matchRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !definitions.contains(definition) {
                definitions.append(definition)
            }
        }
        return definitions.joined(separator: "\n")
    }

    private static func uniqueCaptureMatches(
        pattern: String,
        capture: Int,
        in source: String
    ) -> [String] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        var values: [String] = []
        for match in expression.matches(in: source, range: range) {
            guard match.numberOfRanges > capture,
                  let matchRange = Range(match.range(at: capture), in: source) else { continue }
            let value = String(source[matchRange])
            if !values.contains(value) { values.append(value) }
        }
        return values
    }

    private static func replacing(pattern: String, in source: String, with replacement: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return source }
        let range = NSRange(source.startIndex..<source.endIndex, in: source)
        return expression.stringByReplacingMatches(in: source, range: range, withTemplate: replacement)
    }

    private static func lineNumber(in source: String, at index: String.Index) -> Int {
        source[..<index].reduce(into: 1) { count, character in
            if character == "\n" { count += 1 }
        }
    }

    private static func firstLine(in source: String, containing needle: String) -> Int? {
        guard let range = source.range(of: needle, options: .caseInsensitive) else { return nil }
        return lineNumber(in: source, at: range.lowerBound)
    }
}
