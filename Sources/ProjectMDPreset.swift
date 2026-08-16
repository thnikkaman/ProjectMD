import Foundation
import simd

// projectM exposes band values as ratios to a rolling long-term average, so
// values above 1.0 are meaningful and common.  The translated Metal stages
// use smaller coefficients than the OpenGL/projectM path, so apply a bounded
// 2x visual transfer at the shader boundary. The source ratio remains intact
// for native frame equations; the finite cap prevents runaway geometry.
func projectMDMetalAudioResponse(_ value: Float) -> Float {
    min(max(value, 0) * 2, 8)
}

private enum ProjectMDMilkdropParsing {
    private static let numericPrefixExpression = try! NSRegularExpression(
        pattern: #"^[[:space:]]*[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?"#
    )

    static func float(_ raw: String?) -> Float? {
        guard let raw else { return nil }
        let range = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        guard let match = numericPrefixExpression.firstMatch(in: raw, range: range),
              let tokenRange = Range(match.range, in: raw) else {
            return nil
        }
        return Float(String(raw[tokenRange]).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func integer(_ raw: String?) -> Int? {
        guard let value = float(raw) else { return nil }
        return Int(value)
    }

    static func codeBlock(_ values: [String: String], prefix: String) -> String {
        var lines: [String] = []
        lines.reserveCapacity(16)
        for index in 1...99_999 {
            guard let raw = values["\(prefix)\(index)"] else { break }
            var line = raw
            if line.first == "`" {
                line.removeFirst()
            }
            lines.append(line)
        }
        guard !lines.isEmpty else { return "" }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// Lossless, bounded description of one MilkDrop custom waveform slot.
struct ProjectMDWaveSlot {
    let index: Int
    var enabled: Float = 0
    var samples: Float = 512
    var separation: Float = 0
    var scaling: Float = 1
    // Matches projectM's CustomWaveform default.  This is distinct from the
    // global preset wave smoothing default (0.75).
    var smoothing: Float = 0.5
    var mode: Float = 0
    var spectrum: Float = 0
    var dots: Float = 0
    var thick: Float = 0
    var additive: Float = 0
    var color = SIMD4<Float>(1, 1, 1, 1)
    var position = SIMD2<Float>(0.5, 0.5)
    var initSource = ""
    var perFrameSource = ""
    var perPointSource = ""
}

/// Four custom-shape slots are part of the projectM contract. The first two
/// scalar vectors remain mirrored by legacy Metal uniforms; this slot model
/// drives the complete CPU geometry path.
struct ProjectMDShapeSlot {
    let index: Int
    // Defaults mirror CustomShape.cpp: a disabled four-sided shape at the
    // center, with the upstream red-to-green color gradient.
    var geometry = SIMD4<Float>(0, 4, 0.5, 0.5) // enabled, sides, x, y
    var color = SIMD4<Float>(1, 0, 0, 1)
    var color2 = SIMD4<Float>(0, 1, 0, 0)
    var border = SIMD4<Float>(1, 1, 1, 0)
    var instances: Float = 1
    var radius: Float = 0.1
    var angle: Float = 0
    var textureAngle: Float = 0
    var textureZoom: Float = 1
    var additive: Float = 0
    var textured: Float = 0
    var thick: Float = 0
    var image = ""
    var initSource = ""
    var perFrameSource = ""
}

/// Original, bundled renderer parameters. This is a Metal adaptation fixture,
/// not a third-party MilkDrop preset or a claim of projectM preset support.
struct ProjectMDPreset {
    // Imported MilkDrop files often omit both metadata fields.  Keep these
    // mutable so the importer can assign a stable source identity without
    // rebuilding the entire preset value (and accidentally dropping a
    // parsed equation or shape slot).
    var identifier: String
    var displayName: String
    var sourceURL: URL?
    let version: Int
    var zoom: Float
    var rotation: Float
    var decay: Float
    var warp: Float
    var ringFrequency: Float
    var ringSpeed: Float
    var orbitFrequency: Float
    var orbitSpeed: Float
    var centerX: Float
    var centerY: Float
    var translateX: Float
    var translateY: Float
    var tint: SIMD4<Float>
    var waveAlpha: Float
    var waveScale: Float
    var waveX: Float
    var waveY: Float
    var waveMystery: Float
    var waveAdditive: Float
    var waveDots: Float
    var waveThick: Float
    let waveSpectrum: Float
    var innerShape: SIMD4<Float>
    var innerShapeColor: SIMD4<Float>
    var outerShape: SIMD4<Float>
    var outerShapeColor: SIMD4<Float>
    var shapeCode: SIMD4<Float>
    var shapeCodeColor: SIMD4<Float>
    var shapeCodeBorder: SIMD4<Float>
    var shapeCode1: SIMD4<Float>
    var shapeCode1Color: SIMD4<Float>
    var shapeCode1Border: SIMD4<Float>
    let shapeInstances: SIMD4<Float>
    var waveCodeSlots: [ProjectMDWaveSlot]
    var shapeSlots: [ProjectMDShapeSlot]
    var perFrameInitSources: [String]
    var darkenCenter: Float
    let motionVectors: Float
    let redBlueStereo: Float
    var textureWrap: Float
    var invertColors: Float
    var solarizeColors: Float
    var blurFeedback: Float
    var brightenColors: Float
    var darkenColors: Float
    let mirrorFeedback: Float
    var echoOrientation: Float
    var waveMode: Float
    let modWaveAlphaByVolume: Float
    let modWaveScaleByVolume: Float
    let modWaveAlphaStart: Float
    let modWaveAlphaEnd: Float
    let modWaveScaleStart: Float
    let modWaveScaleEnd: Float
    var zoomExponent: Float
    let waveSmoothing: Float
    var scaleX: Float
    var scaleY: Float
    let warpScale: Float
    let warpAnimSpeed: Float
    var gammaAdjustment: Float
    let waveCodeEnabled: Float
    let waveCodeScaling: Float
    let waveCodeSmoothing: Float
    let waveCode1Enabled: Float
    let waveCode1Scaling: Float
    let waveCode1Smoothing: Float
    let waveCode2Enabled: Float
    let waveCode2Scaling: Float
    let waveCode2Smoothing: Float
    let waveCode2Additive: Float
    let waveCodeRed: Float
    let waveCodeGreen: Float
    let waveCodeBlue: Float
    let waveCodeAlpha: Float
    let waveCodeX: Float
    let waveCodeY: Float
    var maximizeWaveColor: Float
    let waveCodeMode: Float
    let waveCodeSamples: Float
    let waveCode0Separation: Float
    let waveCode1Separation: Float
    let waveCode2Separation: Float
    let compositeMode: Float
    let shaderMode: Float
    /// Raw projectM shader programs are retained losslessly at the preset
    /// boundary.  Translation/compilation is a renderer concern; reducing a
    /// program to a boolean `shaderMode` silently discards the source and made
    /// it impossible to produce a corpus verdict for arbitrary warp/comp
    /// bodies.
    var warpShaderVersion: Int = 0
    var compositeShaderVersion: Int = 0
    var warpShaderSource: String = ""
    var compositeShaderSource: String = ""
    let perPointWarp: Float
    let perPixelWarp: Float
    let styleMode: Float
    var echoAlpha: Float
    var echoZoom: Float
    var motionVectorX: Float
    var motionVectorY: Float
    var motionVectorDX: Float
    var motionVectorDY: Float
    var motionVectorLength: Float
    var motionVectorRed: Float
    var motionVectorGreen: Float
    var motionVectorBlue: Float
    var motionVectorAlpha: Float
    var meshX: Float
    var meshY: Float
    var pixelsX: Float
    var pixelsY: Float
    var aspectX: Float
    var aspectY: Float
    var blur1Min: Float
    var blur2Min: Float
    var blur3Min: Float
    var blur1Max: Float
    var blur2Max: Float
    var blur3Max: Float
    var blur1EdgeDarken: Float
    let frameEquations: [ProjectMDFrameEquation]
    // Keep the original numbered per-frame program lossless for projectM-Eval.
    // The compatibility equation list intentionally drops comments and
    // multiline control-flow fragments; using it as the native source turns
    // valid MilkDrop loops into unrelated assignments.
    var projectMPerFrameSourceOverride = ""
    let waveEquations: [ProjectMDWaveEquation]
    let shapeEquations: [ProjectMDShapeEquation]
    let shapeInitSources: [String]
    let shapePerFrameSources: [String]
    let pixelEquations: [ProjectMDPixelEquation]
    let vertexEquations: [ProjectMDPixelEquation]

    /// The projectM-Eval source assembled from parsed per-frame equations.
    /// The Swift evaluator remains available for compatibility fields, while
    /// the vendored evaluator executes this source for reference semantics.
    var projectMPerFrameSource: String {
        projectMPerFrameSourceOverride.isEmpty
            ? frameEquations.map(\.source).joined(separator: ";")
            : projectMPerFrameSourceOverride
    }

    var projectMPerFrameInitSource: String {
        perFrameInitSources.joined(separator: ";")
    }

    /// The vendored projectM-Eval per-pixel program. MilkDrop stores several
    /// `per_pixel_*` keys, each of which may contain multiple assignments;
    /// preserve their source order and let the upstream evaluator handle the
    /// assignment/evaluation semantics.
    var projectMPerPixelSource: String {
        pixelEquations.map(\.source).joined(separator: ";")
    }

    var renderFamilyName: String {
        switch styleMode {
        case 4.5..<5.5: return "particle-field"
        case 5.5..<6.5: return "depth-tunnel"
        case 6.5..<7.5: return "primitive-mesh"
        case 7.5..<8.5: return "vector-wave"
        case 8.5..<9.5: return "volumetric-depth"
        case 9.5..<10.5: return "plasma-field"
        case 10.5..<11.5: return "kaleidoscope"
        case 11.5..<12.5: return "ribbon-field"
        case 12.5..<13.5: return "starfield"
        case 13.5..<14.5: return "depth-mesh"
        case 14.5..<15.5: return "fractal-bloom"
        default: return "milkdrop-subset"
        }
    }

    var capabilitySummary: String {
        var capabilities = [renderFamilyName]
        if !frameEquations.isEmpty { capabilities.append("per-frame") }
        if !pixelEquations.isEmpty { capabilities.append("per-pixel") }
        if !vertexEquations.isEmpty { capabilities.append("per-vertex") }
        if !shapeEquations.isEmpty { capabilities.append("animated-shapes") }
        if shapeCode.x > 0.5 || shapeCode1.x > 0.5 { capabilities.append("shapes") }
        if waveCodeEnabled > 0.5 || waveCode1Enabled > 0.5 || waveCode2Enabled > 0.5 {
            capabilities.append("wavecode")
        }
        if shaderMode > 0.5 { capabilities.append("comp-shader") }
        if perPixelWarp > 0.001 { capabilities.append("pixel-warp") }
        if motionVectors > 0.5 || motionVectorAlpha > 0.001 {
            capabilities.append("motion-vectors")
        }
        if blurFeedback > 0.001 || [blur1Min, blur1Max, blur2Min, blur2Max,
                                    blur3Min, blur3Max].contains(where: { abs($0) > 0.001 }) {
            capabilities.append("blur-chain-approximation")
        }
        if innerShape.x > 0.001 || outerShape.x > 0.001 {
            capabilities.append("frame-borders")
        }
        if darkenCenter > 0.001 { capabilities.append("darken-center") }
        return capabilities.joined(separator: " · ")
    }

    init(
        identifier: String,
        displayName: String,
        sourceURL: URL? = nil,
        version: Int,
        zoom: Float,
        rotation: Float,
        decay: Float,
        warp: Float,
        ringFrequency: Float,
        ringSpeed: Float,
        orbitFrequency: Float,
        orbitSpeed: Float,
        centerX: Float = 0.5,
        centerY: Float = 0.5,
        translateX: Float = 0,
        translateY: Float = 0,
        tint: SIMD4<Float>,
        waveAlpha: Float = 0.24,
        waveScale: Float = 1.0,
        waveX: Float = 0.5,
        waveY: Float = 0.5,
        waveMystery: Float = 0,
        waveAdditive: Float = 0,
        waveDots: Float = 0,
        waveThick: Float = 0,
        waveSpectrum: Float = 0,
        innerShape: SIMD4<Float> = SIMD4<Float>(0, 0, 0, 0),
        innerShapeColor: SIMD4<Float> = SIMD4<Float>(1, 1, 1, 0),
        outerShape: SIMD4<Float> = SIMD4<Float>(0, 0, 0, 0),
        outerShapeColor: SIMD4<Float> = SIMD4<Float>(1, 1, 1, 0),
        shapeCode: SIMD4<Float> = SIMD4<Float>(0, 3, 0.5, 0.5),
        shapeCodeColor: SIMD4<Float> = SIMD4<Float>(1, 1, 1, 0),
        shapeCodeBorder: SIMD4<Float> = SIMD4<Float>(1, 1, 1, 0),
        shapeCode1: SIMD4<Float> = SIMD4<Float>(0, 3, 0.5, 0.5),
        shapeCode1Color: SIMD4<Float> = SIMD4<Float>(1, 1, 1, 0),
        shapeCode1Border: SIMD4<Float> = SIMD4<Float>(1, 1, 1, 0),
        shapeInstances: SIMD4<Float> = SIMD4<Float>(1, 1, 0.18, 0.13),
        darkenCenter: Float = 0,
        motionVectors: Float = 0,
        redBlueStereo: Float = 0,
        textureWrap: Float = 0,
        invertColors: Float = 0,
        solarizeColors: Float = 0,
        blurFeedback: Float = 0,
        brightenColors: Float = 0,
        darkenColors: Float = 0,
        mirrorFeedback: Float = 0,
        echoOrientation: Float = 0,
        waveMode: Float = 0,
        modWaveAlphaByVolume: Float = 0,
        modWaveScaleByVolume: Float = 0,
        modWaveAlphaStart: Float = 0,
        modWaveAlphaEnd: Float = 1,
        modWaveScaleStart: Float = 0,
        modWaveScaleEnd: Float = 1,
        zoomExponent: Float = 1,
        waveSmoothing: Float = 0,
        scaleX: Float = 1,
        scaleY: Float = 1,
        warpScale: Float = 1,
        warpAnimSpeed: Float = 1,
        gammaAdjustment: Float = 1,
        waveCodeEnabled: Float = 0,
        waveCodeScaling: Float = 1,
        waveCodeSmoothing: Float = 0,
        waveCode1Enabled: Float = 0,
        waveCode1Scaling: Float = 1,
        waveCode1Smoothing: Float = 0,
        waveCode2Enabled: Float = 0,
        waveCode2Scaling: Float = 1,
        waveCode2Smoothing: Float = 0,
        waveCode2Additive: Float = 0,
        waveCodeRed: Float = 1,
        waveCodeGreen: Float = 1,
        waveCodeBlue: Float = 1,
        waveCodeAlpha: Float = 1,
        waveCodeX: Float = 0.5,
        waveCodeY: Float = 0.5,
        maximizeWaveColor: Float = 0,
        waveCodeMode: Float = 0,
        waveCodeSamples: Float = 32,
        waveCode0Separation: Float = 0,
        waveCode1Separation: Float = 0,
        waveCode2Separation: Float = 0,
        compositeMode: Float = 0,
        shaderMode: Float = 0,
        warpShaderVersion: Int = 0,
        compositeShaderVersion: Int = 0,
        warpShaderSource: String = "",
        compositeShaderSource: String = "",
        perPointWarp: Float = 0,
        perPixelWarp: Float = 0,
        styleMode: Float = 0,
        echoAlpha: Float = 0.0,
        echoZoom: Float = 1.0,
        motionVectorX: Float = 0,
        motionVectorY: Float = 0,
        motionVectorDX: Float = 0,
        motionVectorDY: Float = 0,
        motionVectorLength: Float = 0,
        motionVectorRed: Float = 0,
        motionVectorGreen: Float = 0,
        motionVectorBlue: Float = 0,
        motionVectorAlpha: Float = 0,
        meshX: Float = 32,
        meshY: Float = 24,
        pixelsX: Float = 1,
        pixelsY: Float = 1,
        aspectX: Float = 1,
        aspectY: Float = 1,
        blur1Min: Float = 0,
        blur2Min: Float = 0,
        blur3Min: Float = 0,
        blur1Max: Float = 0,
        blur2Max: Float = 0,
        blur3Max: Float = 0,
        blur1EdgeDarken: Float = 0,
        frameEquations: [ProjectMDFrameEquation] = [],
        projectMPerFrameSourceOverride: String = "",
        waveEquations: [ProjectMDWaveEquation] = [],
        shapeEquations: [ProjectMDShapeEquation] = [],
        shapeInitSources: [String] = [],
        shapePerFrameSources: [String] = [],
        pixelEquations: [ProjectMDPixelEquation] = [],
        vertexEquations: [ProjectMDPixelEquation] = [],
        waveCodeSlots: [ProjectMDWaveSlot] = [],
        shapeSlots: [ProjectMDShapeSlot] = [],
        perFrameInitSources: [String] = []
    ) {
        self.identifier = identifier
        self.displayName = displayName
        self.sourceURL = sourceURL
        self.version = version
        self.zoom = zoom
        self.rotation = rotation
        self.decay = decay
        self.warp = warp
        self.ringFrequency = ringFrequency
        self.ringSpeed = ringSpeed
        self.orbitFrequency = orbitFrequency
        self.orbitSpeed = orbitSpeed
        self.centerX = centerX
        self.centerY = centerY
        self.translateX = translateX
        self.translateY = translateY
        self.tint = tint
        self.waveAlpha = waveAlpha
        self.waveScale = waveScale
        self.waveX = waveX
        self.waveY = waveY
        self.waveMystery = waveMystery
        self.waveAdditive = waveAdditive
        self.waveDots = waveDots
        self.waveThick = waveThick
        self.waveSpectrum = waveSpectrum
        self.innerShape = innerShape
        self.innerShapeColor = innerShapeColor
        self.outerShape = outerShape
        self.outerShapeColor = outerShapeColor
        self.shapeCode = shapeCode
        self.shapeCodeColor = shapeCodeColor
        self.shapeCodeBorder = shapeCodeBorder
        self.shapeCode1 = shapeCode1
        self.shapeCode1Color = shapeCode1Color
        self.shapeCode1Border = shapeCode1Border
        self.shapeInstances = shapeInstances
        self.waveCodeSlots = waveCodeSlots.isEmpty
            ? Self.makeDefaultWaveSlots(
                enabled: [waveCodeEnabled, waveCode1Enabled, waveCode2Enabled, 0],
                scaling: [waveCodeScaling, waveCode1Scaling, waveCode2Scaling, 1],
                smoothing: [waveCodeSmoothing, waveCode1Smoothing, waveCode2Smoothing, 0],
                mode: waveCodeMode,
                samples: waveCodeSamples,
                color: SIMD4<Float>(waveCodeRed, waveCodeGreen, waveCodeBlue, waveCodeAlpha),
                position: SIMD2<Float>(waveCodeX, waveCodeY),
                separation: [waveCode0Separation, waveCode1Separation, waveCode2Separation, 0]
            )
            : waveCodeSlots
        self.shapeSlots = shapeSlots.isEmpty
            ? Self.makeDefaultShapeSlots(
                shapeCode: shapeCode, shapeCodeColor: shapeCodeColor,
                shapeCodeBorder: shapeCodeBorder, shapeCode1: shapeCode1,
                shapeCode1Color: shapeCode1Color, shapeCode1Border: shapeCode1Border,
                shapeInstances: shapeInstances, initSources: shapeInitSources,
                perFrameSources: shapePerFrameSources
            )
            : shapeSlots
        self.perFrameInitSources = perFrameInitSources
        self.darkenCenter = darkenCenter
        self.motionVectors = motionVectors
        self.redBlueStereo = redBlueStereo
        self.textureWrap = textureWrap
        self.invertColors = invertColors
        self.solarizeColors = solarizeColors
        self.blurFeedback = blurFeedback
        self.brightenColors = brightenColors
        self.darkenColors = darkenColors
        self.mirrorFeedback = mirrorFeedback
        self.echoOrientation = echoOrientation
        self.waveMode = waveMode
        self.modWaveAlphaByVolume = modWaveAlphaByVolume
        self.modWaveScaleByVolume = modWaveScaleByVolume
        self.modWaveAlphaStart = modWaveAlphaStart
        self.modWaveAlphaEnd = modWaveAlphaEnd
        self.modWaveScaleStart = modWaveScaleStart
        self.modWaveScaleEnd = modWaveScaleEnd
        self.zoomExponent = zoomExponent
        self.waveSmoothing = waveSmoothing
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.warpScale = warpScale
        self.warpAnimSpeed = warpAnimSpeed
        self.gammaAdjustment = gammaAdjustment
        self.waveCodeEnabled = waveCodeEnabled
        self.waveCodeScaling = waveCodeScaling
        self.waveCodeSmoothing = waveCodeSmoothing
        self.waveCode1Enabled = waveCode1Enabled
        self.waveCode1Scaling = waveCode1Scaling
        self.waveCode1Smoothing = waveCode1Smoothing
        self.waveCode2Enabled = waveCode2Enabled
        self.waveCode2Scaling = waveCode2Scaling
        self.waveCode2Smoothing = waveCode2Smoothing
        self.waveCode2Additive = waveCode2Additive
        self.waveCodeRed = waveCodeRed
        self.waveCodeGreen = waveCodeGreen
        self.waveCodeBlue = waveCodeBlue
        self.waveCodeAlpha = waveCodeAlpha
        self.waveCodeX = waveCodeX
        self.waveCodeY = waveCodeY
        self.maximizeWaveColor = maximizeWaveColor
        self.waveCodeMode = waveCodeMode
        self.waveCodeSamples = waveCodeSamples
        self.waveCode0Separation = waveCode0Separation
        self.waveCode1Separation = waveCode1Separation
        self.waveCode2Separation = waveCode2Separation
        self.compositeMode = compositeMode
        self.shaderMode = shaderMode
        self.warpShaderVersion = warpShaderVersion
        self.compositeShaderVersion = compositeShaderVersion
        self.warpShaderSource = warpShaderSource
        self.compositeShaderSource = compositeShaderSource
        self.perPointWarp = perPointWarp
        self.perPixelWarp = perPixelWarp
        self.styleMode = styleMode
        self.echoAlpha = echoAlpha
        self.echoZoom = echoZoom
        self.motionVectorX = motionVectorX
        self.motionVectorY = motionVectorY
        self.motionVectorDX = motionVectorDX
        self.motionVectorDY = motionVectorDY
        self.motionVectorLength = motionVectorLength
        self.motionVectorRed = motionVectorRed
        self.motionVectorGreen = motionVectorGreen
        self.motionVectorBlue = motionVectorBlue
        self.motionVectorAlpha = motionVectorAlpha
        self.meshX = meshX
        self.meshY = meshY
        self.pixelsX = pixelsX
        self.pixelsY = pixelsY
        self.aspectX = aspectX
        self.aspectY = aspectY
        self.blur1Min = blur1Min
        self.blur2Min = blur2Min
        self.blur3Min = blur3Min
        self.blur1Max = blur1Max
        self.blur2Max = blur2Max
        self.blur3Max = blur3Max
        self.blur1EdgeDarken = blur1EdgeDarken
        self.frameEquations = frameEquations
        self.projectMPerFrameSourceOverride = projectMPerFrameSourceOverride
        self.waveEquations = waveEquations
        self.shapeEquations = shapeEquations
        self.shapeInitSources = shapeInitSources
        self.shapePerFrameSources = shapePerFrameSources
        self.pixelEquations = pixelEquations
        self.vertexEquations = vertexEquations
    }

    private static func makeDefaultWaveSlots(
        enabled: [Float], scaling: [Float], smoothing: [Float], mode: Float,
        samples: Float, color: SIMD4<Float>, position: SIMD2<Float>, separation: [Float]
    ) -> [ProjectMDWaveSlot] {
        (0..<4).map { index in
            var slot = ProjectMDWaveSlot(index: index)
            slot.enabled = enabled.count > index ? enabled[index] : 0
            slot.scaling = scaling.count > index ? scaling[index] : 1
            slot.smoothing = smoothing.count > index ? smoothing[index] : 0
            slot.mode = mode
            slot.samples = samples
            slot.color = color
            slot.position = position
            slot.separation = separation.count > index ? separation[index] : 0
            return slot
        }
    }

    private static func makeDefaultShapeSlots(
        shapeCode: SIMD4<Float>, shapeCodeColor: SIMD4<Float>, shapeCodeBorder: SIMD4<Float>,
        shapeCode1: SIMD4<Float>, shapeCode1Color: SIMD4<Float>, shapeCode1Border: SIMD4<Float>,
        shapeInstances: SIMD4<Float>, initSources: [String], perFrameSources: [String]
    ) -> [ProjectMDShapeSlot] {
        var slots = (0..<4).map { ProjectMDShapeSlot(index: $0) }
        slots[0].geometry = shapeCode
        slots[0].color = shapeCodeColor
        slots[0].border = shapeCodeBorder
        slots[0].instances = shapeInstances.x
        slots[0].radius = shapeInstances.z
        slots[0].initSource = initSources.count > 0 ? initSources[0] : ""
        slots[0].perFrameSource = perFrameSources.count > 0 ? perFrameSources[0] : ""
        slots[1].geometry = shapeCode1
        slots[1].color = shapeCode1Color
        slots[1].border = shapeCode1Border
        slots[1].instances = shapeInstances.y
        slots[1].radius = shapeInstances.w
        slots[1].initSource = initSources.count > 1 ? initSources[1] : ""
        slots[1].perFrameSource = perFrameSources.count > 1 ? perFrameSources[1] : ""
        return slots
    }

    init(values: [String: String], fallback: ProjectMDPreset) {
        func firstValue(_ keys: [String]) -> String? {
            keys.lazy.compactMap { values[$0] }.first
        }
        func number(_ key: String, _ defaultValue: Float) -> Float {
            ProjectMDMilkdropParsing.float(values[key]) ?? defaultValue
        }
        func aliasedNumber(_ defaultValue: Float, _ keys: String...) -> Float {
            ProjectMDMilkdropParsing.float(firstValue(keys)) ?? defaultValue
        }
        func flag(_ defaultValue: Float, _ keys: String...) -> Float {
            guard let value = ProjectMDMilkdropParsing.integer(firstValue(keys)) else {
                return defaultValue
            }
            return value > 0 ? 1 : 0
        }
        identifier = values["identifier"] ?? fallback.identifier
        displayName = values["display_name"] ?? fallback.displayName
        version = values["version"].flatMap(Int.init)
            ?? ProjectMDMilkdropParsing.integer(values["MILKDROP_PRESET_VERSION"])
            ?? 100
        // These defaults are the values initialized by projectM's
        // MilkdropPreset::PresetState, rather than the visualizer fallback
        // preset.  Keeping the two domains separate is essential when an
        // imported .milk file omits a legal scalar key.
        zoom = aliasedNumber(1.0, "zoom")
        rotation = aliasedNumber(0.0, "rotation", "rot")
        decay = aliasedNumber(0.98, "decay", "fDecay", "fdecay")
        warp = aliasedNumber(1.0, "warp")
        waveAlpha = aliasedNumber(0.8, "wave_alpha", "fWaveAlpha")
        waveScale = aliasedNumber(1.0, "wave_scale", "fWaveScale")
        waveX = aliasedNumber(0.5, "wave_x", "fWaveX")
        waveY = aliasedNumber(0.5, "wave_y", "fWaveY")
        waveMystery = aliasedNumber(0.0, "wave_mystery", "fWaveParam")
        waveAdditive = flag(0, "bAdditive", "bAdditiveWaves", "wave_additive")
        waveDots = flag(0, "bUseDots", "bWaveDots", "wave_dots")
        waveThick = flag(0, "bDrawThick", "bWaveThick", "wave_thick")
        waveSpectrum = flag(0, "bSpectrum", "wave_spectrum")
        innerShape = SIMD4<Float>(
            aliasedNumber(0.01, "ib_size", "inner_shape_size"),
            aliasedNumber(0, "ib_a", "inner_shape_alpha"),
            0, 0
        )
        innerShapeColor = SIMD4<Float>(
            aliasedNumber(0.25, "ib_r", "inner_shape_r"),
            aliasedNumber(0.25, "ib_g", "inner_shape_g"),
            aliasedNumber(0.25, "ib_b", "inner_shape_b"),
            aliasedNumber(0, "ib_a", "inner_shape_alpha")
        )
        outerShape = SIMD4<Float>(
            aliasedNumber(0.01, "ob_size", "outer_shape_size"),
            aliasedNumber(0, "ob_a", "outer_shape_alpha"),
            0, 0
        )
        outerShapeColor = SIMD4<Float>(
            aliasedNumber(0, "ob_r", "outer_shape_r"),
            aliasedNumber(0, "ob_g", "outer_shape_g"),
            aliasedNumber(0, "ob_b", "outer_shape_b"),
            aliasedNumber(0, "ob_a", "outer_shape_alpha")
        )
        shapeCode = SIMD4<Float>(
            flag(0, "shapecode_0_enabled"),
            min(max(aliasedNumber(4, "shapecode_0_sides"), 3), 100),
            min(max(aliasedNumber(0.5, "shapecode_0_x"), 0), 1),
            min(max(aliasedNumber(0.5, "shapecode_0_y"), 0), 1)
        )
        shapeCodeColor = SIMD4<Float>(
            min(max(aliasedNumber(1, "shapecode_0_r"), 0), 1),
            min(max(aliasedNumber(0, "shapecode_0_g"), 0), 1),
            min(max(aliasedNumber(0, "shapecode_0_b"), 0), 1),
            min(max(aliasedNumber(1, "shapecode_0_a"), 0), 1)
        )
        shapeCodeBorder = SIMD4<Float>(
            min(max(aliasedNumber(1, "shapecode_0_border_r"), 0), 1),
            min(max(aliasedNumber(1, "shapecode_0_border_g"), 0), 1),
            min(max(aliasedNumber(1, "shapecode_0_border_b"), 0), 1),
            min(max(aliasedNumber(0, "shapecode_0_border_a"), 0), 1)
        )
        shapeCode1 = SIMD4<Float>(
            // `num_inst` is a shape parameter, not an enable flag.  A
            // disabled slot commonly retains num_inst=1 in standard .milk
            // files; only shapecode_1_enabled controls whether it renders.
            flag(0, "shapecode_1_enabled"),
            min(max(aliasedNumber(4, "shapecode_1_sides"), 3), 100),
            min(max(aliasedNumber(0.5, "shapecode_1_x"), 0), 1),
            min(max(aliasedNumber(0.5, "shapecode_1_y"), 0), 1)
        )
        shapeCode1Color = SIMD4<Float>(
            min(max(aliasedNumber(1, "shapecode_1_r"), 0), 1),
            min(max(aliasedNumber(0, "shapecode_1_g"), 0), 1),
            min(max(aliasedNumber(0, "shapecode_1_b"), 0), 1),
            min(max(aliasedNumber(1, "shapecode_1_a"), 0), 1)
        )
        shapeCode1Border = SIMD4<Float>(
            min(max(aliasedNumber(1, "shapecode_1_border_r"), 0), 1),
            min(max(aliasedNumber(1, "shapecode_1_border_g"), 0), 1),
            min(max(aliasedNumber(1, "shapecode_1_border_b"), 0), 1),
            min(max(aliasedNumber(0, "shapecode_1_border_a"), 0), 1)
        )
        shapeInstances = SIMD4<Float>(
            min(max(aliasedNumber(1, "shapecode_0_num_inst"), 1), 4096),
            min(max(aliasedNumber(1, "shapecode_1_num_inst"), 1), 4096),
            min(max(aliasedNumber(0.1, "shapecode_0_rad"), 0.001), 4),
            min(max(aliasedNumber(0.1, "shapecode_1_rad"), 0.001), 4)
        )
        darkenCenter = flag(0, "bDarkenCenter", "darken_center")
        motionVectors = flag(0, "bMotionVectors", "motion_vectors")
        redBlueStereo = flag(0, "bRedBlueStereo", "red_blue_stereo")
        textureWrap = flag(1, "bTexWrap", "texture_wrap")
        invertColors = flag(0, "bInvert", "invert_colors")
        solarizeColors = flag(0, "bSolarize", "solarize_colors")
        blurFeedback = 0
        brightenColors = flag(0, "bBrighten", "brighten_colors")
        darkenColors = flag(0, "bDarken", "darken_colors")
        mirrorFeedback = 0
        echoOrientation = min(max(aliasedNumber(0, "nVideoEchoOrientation", "echo_orientation"), 0), 3)
        // projectM 4.1.7 exposes sixteen built-in waveform modes (0...15).
        // The old translated subset clipped imported values at 7, which made
        // every Milkdrop2077/vector waveform silently become a different
        // waveform before the renderer ever saw it.
        waveMode = min(max(aliasedNumber(0, "nWaveMode", "wave_mode"), 0), 15)
        modWaveAlphaByVolume = flag(0, "bModWaveAlphaByVolume", "mod_wave_alpha_by_volume")
        modWaveScaleByVolume = 0
        modWaveAlphaStart = min(max(aliasedNumber(0.75, "fModWaveAlphaStart", "mod_wave_alpha_start"), 0), 1)
        modWaveAlphaEnd = min(max(aliasedNumber(0.95, "fModWaveAlphaEnd", "mod_wave_alpha_end"), 0), 1)
        modWaveScaleStart = 0
        modWaveScaleEnd = 1
        zoomExponent = min(max(aliasedNumber(1, "fZoomExponent", "zoom_exponent"), 0.5), 2)
        waveSmoothing = min(max(aliasedNumber(0.75, "fWaveSmoothing", "wave_smoothing"), 0), 1)
        scaleX = min(max(aliasedNumber(1, "sx", "scale_x"), 0.5), 1.5)
        scaleY = min(max(aliasedNumber(1, "sy", "scale_y"), 0.5), 1.5)
        warpScale = min(max(aliasedNumber(1, "fWarpScale", "warp_scale"), 0.1), 3)
        warpAnimSpeed = aliasedNumber(1, "fWarpAnimSpeed", "warp_anim_speed")
        // MilkDrop's per-frame evaluator clamps gamma to [0, 8].  The old
        // narrower import clamp changed authored exposure on many presets
        // before the Metal renderer saw it.
        gammaAdjustment = min(max(aliasedNumber(2, "fGammaAdj", "gamma_adjustment"), 0), 8)
        waveCodeEnabled = flag(0, "wavecode_0_enabled", "wavecode_enabled")
        waveCodeScaling = min(max(aliasedNumber(1, "wavecode_0_scaling", "wavecode_scaling"), 0), 8)
        waveCodeSmoothing = min(max(aliasedNumber(0.5, "wavecode_0_smoothing", "wavecode_smoothing"), 0), 1)
        waveCode1Enabled = flag(0, "wavecode_1_enabled")
        waveCode1Scaling = min(max(aliasedNumber(1, "wavecode_1_scaling"), 0), 8)
        waveCode1Smoothing = min(max(aliasedNumber(0.5, "wavecode_1_smoothing"), 0), 1)
        waveCode2Enabled = flag(0, "wavecode_2_enabled")
        waveCode2Scaling = min(max(aliasedNumber(1, "wavecode_2_scaling"), 0), 8)
        waveCode2Smoothing = min(max(aliasedNumber(0.5, "wavecode_2_smoothing"), 0), 1)
        waveCode2Additive = flag(0, "wavecode_2_bAdditive")
        waveCodeRed = min(max(aliasedNumber(1, "wavecode_0_r", "wavecode_r"), 0), 1)
        waveCodeGreen = min(max(aliasedNumber(1, "wavecode_0_g", "wavecode_g"), 0), 1)
        waveCodeBlue = min(max(aliasedNumber(1, "wavecode_0_b", "wavecode_b"), 0), 1)
        waveCodeAlpha = min(max(aliasedNumber(1, "wavecode_0_a", "wavecode_a"), 0), 1)
        waveCodeX = min(max(aliasedNumber(0.5, "wavecode_0_x", "wavecode_x"), 0), 1)
        waveCodeY = min(max(aliasedNumber(0.5, "wavecode_0_y", "wavecode_y"), 0), 1)
        maximizeWaveColor = flag(1, "bMaximizeWaveColor", "maximize_wave_color")
        waveCodeMode = min(max(aliasedNumber(0, "wavecode_0_mode", "wavecode_mode"), 0), 3)
        waveCodeSamples = min(max(aliasedNumber(512, "wavecode_0_samples", "wavecode_samples"), 1), 512)
        waveCode0Separation = min(max(aliasedNumber(0, "wavecode_0_sep"), -1), 1)
        waveCode1Separation = min(max(aliasedNumber(0, "wavecode_1_sep"), -1), 1)
        waveCode2Separation = min(max(aliasedNumber(0, "wavecode_2_sep"), -1), 1)
        compositeMode = min(max(aliasedNumber(fallback.compositeMode, "comp_1", "composite_mode"), 0), 3)
        let shaderDefaultVersion = version < 200 ? 0 : 2
        if version == 200 {
            warpShaderVersion = ProjectMDMilkdropParsing.integer(values["PSVERSION"])
                ?? shaderDefaultVersion
            compositeShaderVersion = ProjectMDMilkdropParsing.integer(values["PSVERSION"])
                ?? shaderDefaultVersion
        } else {
            warpShaderVersion = ProjectMDMilkdropParsing.integer(values["PSVERSION_WARP"])
                ?? shaderDefaultVersion
            compositeShaderVersion = ProjectMDMilkdropParsing.integer(values["PSVERSION_COMP"])
                ?? shaderDefaultVersion
        }
        warpShaderSource = ProjectMDMilkdropParsing.codeBlock(values, prefix: "warp_")
        compositeShaderSource = ProjectMDMilkdropParsing.codeBlock(values, prefix: "comp_")
        shaderMode = compositeShaderVersion > 0 || warpShaderVersion > 0
            ? (compositeShaderSource.lowercased().contains("blur") ? 2 : 1)
            : 0
        perPointWarp = values.keys.contains { $0.lowercased().hasPrefix("wave_0_per_point") }
            ? 1 : fallback.perPointWarp
        perPixelWarp = values.keys.contains { $0.lowercased().hasPrefix("per_pixel_") }
            ? 1 : fallback.perPixelWarp
        let explicitStyleMode = ProjectMDMilkdropParsing.float(
            firstValue(["style_mode", "geometry_style", "render_family"])
        )
        // A standard MilkDrop preset does not have ProjectMD's optional
        // procedural-family selector. Do not infer one from its declared
        // features: those features are the content that the renderer must
        // execute, not permission to replace the preset with a different
        // Metal visualization. OpenGL/projectM renders the source equations,
        // shapes, waves, and feedback graph directly.
        styleMode = min(max(explicitStyleMode ?? fallback.styleMode, 0), 40)
        echoAlpha = aliasedNumber(0, "echo_alpha", "fVideoEchoAlpha")
        echoZoom = aliasedNumber(2, "echo_zoom", "fVideoEchoZoom")
        motionVectorX = aliasedNumber(12, "mv_x")
        motionVectorY = aliasedNumber(9, "mv_y")
        motionVectorDX = aliasedNumber(0, "mv_dx")
        motionVectorDY = aliasedNumber(0, "mv_dy")
        motionVectorLength = aliasedNumber(0.9, "mv_l")
        motionVectorRed = aliasedNumber(1, "mv_r")
        motionVectorGreen = aliasedNumber(1, "mv_g")
        motionVectorBlue = aliasedNumber(1, "mv_b")
        motionVectorAlpha = aliasedNumber(0, "mv_a")
        meshX = aliasedNumber(64, "meshx")
        meshY = aliasedNumber(48, "meshy")
        pixelsX = aliasedNumber(fallback.pixelsX, "pixelsx")
        pixelsY = aliasedNumber(fallback.pixelsY, "pixelsy")
        aspectX = aliasedNumber(1, "aspectx")
        aspectY = aliasedNumber(1, "aspecty")
        blur1Min = aliasedNumber(0, "blur1_min", "b1n")
        blur2Min = aliasedNumber(0, "blur2_min", "b2n")
        blur3Min = aliasedNumber(0, "blur3_min", "b3n")
        blur1Max = aliasedNumber(1, "blur1_max", "b1x")
        blur2Max = aliasedNumber(1, "blur2_max", "b2x")
        blur3Max = aliasedNumber(1, "blur3_max", "b3x")
        blur1EdgeDarken = aliasedNumber(0.25, "blur1_edge_darken", "b1ed")
        // Standard MilkDrop files do not have ProjectMD's ring/orbit fields.
        // Derive stable motion from their wave/echo scalars so catalog entries
        // remain visibly distinct before equation/shader execution exists.
        let derivedRingFrequency = min(max(waveScale * 28, 8), 64)
        let derivedRingSpeed = abs(rotation) > 0.001 ? rotation * 5 : 1.2 + echoAlpha * 2
        let derivedOrbitFrequency = min(max(2 + waveScale * 0.5 + (echoZoom - 1) * 2, 1), 8)
        let derivedOrbitSpeed = abs(rotation) > 0.001 ? -rotation * 3 : -1.0 - echoAlpha
        ringFrequency = number("ring_frequency", derivedRingFrequency)
        ringSpeed = number("ring_speed", derivedRingSpeed)
        orbitFrequency = number("orbit_frequency", derivedOrbitFrequency)
        orbitSpeed = number("orbit_speed", derivedOrbitSpeed)
        centerX = aliasedNumber(0.5, "cx", "center_x", "fCenterX")
        centerY = aliasedNumber(0.5, "cy", "center_y", "fCenterY")
        translateX = aliasedNumber(0, "dx", "translate_x", "fVideoEchoX")
        translateY = aliasedNumber(0, "dy", "translate_y", "fVideoEchoY")
        tint = SIMD4<Float>(
            aliasedNumber(fallback.tint.x, "tint_r", "wave_r"),
            aliasedNumber(fallback.tint.y, "tint_g", "wave_g"),
            aliasedNumber(fallback.tint.z, "tint_b", "wave_b"),
            1
        )
        let perFrameCode = ProjectMDMilkdropParsing.codeBlock(values, prefix: "per_frame_")
        frameEquations = ProjectMDFrameEquation.parseMany(source: perFrameCode)
        projectMPerFrameSourceOverride = perFrameCode
        waveEquations = values
            .filter { $0.key.lowercased().hasPrefix("wavecode_") && $0.key.range(of: "_enabled$") == nil && $0.key.range(of: "_samples$") == nil }
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .flatMap { ProjectMDWaveEquation.parseMany(source: $0.value) }
        let perPixelCode = ProjectMDMilkdropParsing.codeBlock(values, prefix: "per_pixel_")
        let perVertexCode = ProjectMDMilkdropParsing.codeBlock(values, prefix: "per_vertex_")
        pixelEquations = perPixelCode.isEmpty
            ? [] : [ProjectMDPixelEquation(key: "per_pixel", source: perPixelCode)].compactMap { $0 }
        vertexEquations = perVertexCode.isEmpty
            ? [] : [ProjectMDPixelEquation(key: "per_vertex", source: perVertexCode)].compactMap { $0 }
        func sourceFragments(prefix: String) -> String {
            ProjectMDMilkdropParsing.codeBlock(values, prefix: prefix)
        }
        let perFrameInitCode = ProjectMDMilkdropParsing.codeBlock(values, prefix: "per_frame_init_")
        perFrameInitSources = perFrameInitCode.isEmpty ? [] : [perFrameInitCode]
        shapeEquations = (0...3).flatMap { shapeIndex in
            ProjectMDShapeEquation.parseMany(
                shapeIndex: shapeIndex,
                source: sourceFragments(prefix: "shape_\(shapeIndex)_per_frame")
            )
        }
        let parsedShapeInitSources = (0...3).map { sourceFragments(prefix: "shape_\($0)_init") }
        let parsedShapePerFrameSources = (0...3).map { sourceFragments(prefix: "shape_\($0)_per_frame") }
        shapeInitSources = parsedShapeInitSources
        shapePerFrameSources = parsedShapePerFrameSources
        waveCodeSlots = (0...3).map { index in
            var slot = ProjectMDWaveSlot(index: index)
            // CustomWaveform.cpp owns these defaults; do not inherit the
            // app's procedural fixture values for an imported MilkDrop slot.
            let fallbackSlot = ProjectMDWaveSlot(index: index)
            let prefix = "wavecode_\(index)_"
            slot.enabled = flag(fallbackSlot.enabled, "\(prefix)enabled")
            slot.samples = min(max(aliasedNumber(fallbackSlot.samples, "\(prefix)samples"), 1), 512)
            slot.separation = aliasedNumber(fallbackSlot.separation, "\(prefix)sep")
            slot.scaling = min(max(aliasedNumber(fallbackSlot.scaling, "\(prefix)scaling"), 0), 8)
            slot.smoothing = min(max(aliasedNumber(fallbackSlot.smoothing, "\(prefix)smoothing"), 0), 1)
            slot.mode = min(max(aliasedNumber(fallbackSlot.mode, "\(prefix)mode"), 0), 3)
            slot.spectrum = flag(fallbackSlot.spectrum, "\(prefix)bSpectrum")
            slot.dots = flag(fallbackSlot.dots, "\(prefix)bUseDots")
            slot.thick = flag(fallbackSlot.thick, "\(prefix)bDrawThick")
            slot.additive = flag(fallbackSlot.additive, "\(prefix)bAdditive")
            slot.color = SIMD4<Float>(
                min(max(aliasedNumber(fallbackSlot.color.x, "\(prefix)r"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.color.y, "\(prefix)g"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.color.z, "\(prefix)b"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.color.w, "\(prefix)a"), 0), 1)
            )
            slot.position = SIMD2<Float>(
                min(max(aliasedNumber(fallbackSlot.position.x, "\(prefix)x"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.position.y, "\(prefix)y"), 0), 1)
            )
            slot.initSource = sourceFragments(prefix: "wave_\(index)_init")
            slot.perFrameSource = sourceFragments(prefix: "wave_\(index)_per_frame")
            slot.perPointSource = sourceFragments(prefix: "wave_\(index)_per_point")
            return slot
        }
        shapeSlots = (0...3).map { index in
            // CustomShape.cpp owns these defaults; imported files must start
            // from that state even when the UI fallback is procedural.
            let fallbackSlot = ProjectMDShapeSlot(index: index)
            var slot = ProjectMDShapeSlot(index: index)
            let prefix = "shapecode_\(index)_"
            slot.geometry = SIMD4<Float>(
                // `num_inst` is a shape parameter, not an enable flag.  The
                // standard MilkDrop files normally keep it at 1 even when
                // the corresponding shape is disabled.  Inferring enabled
                // from that value made every imported preset draw fallback
                // shape geometry and masked its real waveform/feedback.
                flag(fallbackSlot.geometry.x, "\(prefix)enabled"),
                min(max(aliasedNumber(fallbackSlot.geometry.y, "\(prefix)sides"), 3), 100),
                min(max(aliasedNumber(fallbackSlot.geometry.z, "\(prefix)x"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.geometry.w, "\(prefix)y"), 0), 1)
            )
            slot.color = SIMD4<Float>(
                min(max(aliasedNumber(fallbackSlot.color.x, "\(prefix)r"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.color.y, "\(prefix)g"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.color.z, "\(prefix)b"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.color.w, "\(prefix)a"), 0), 1)
            )
            slot.color2 = SIMD4<Float>(
                min(max(aliasedNumber(fallbackSlot.color2.x, "\(prefix)r2"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.color2.y, "\(prefix)g2"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.color2.z, "\(prefix)b2"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.color2.w, "\(prefix)a2"), 0), 1)
            )
            slot.border = SIMD4<Float>(
                min(max(aliasedNumber(fallbackSlot.border.x, "\(prefix)border_r"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.border.y, "\(prefix)border_g"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.border.z, "\(prefix)border_b"), 0), 1),
                min(max(aliasedNumber(fallbackSlot.border.w, "\(prefix)border_a"), 0), 1)
            )
            slot.instances = min(max(aliasedNumber(fallbackSlot.instances, "\(prefix)num_inst"), 1), 4096)
            slot.radius = min(max(aliasedNumber(fallbackSlot.radius, "\(prefix)rad"), 0.001), 4)
            slot.angle = aliasedNumber(fallbackSlot.angle, "\(prefix)ang")
            slot.textureAngle = aliasedNumber(fallbackSlot.textureAngle, "\(prefix)tex_ang")
            slot.textureZoom = min(max(aliasedNumber(fallbackSlot.textureZoom, "\(prefix)tex_zoom"), 0.01), 64)
            slot.additive = flag(fallbackSlot.additive, "\(prefix)additive")
            slot.textured = flag(fallbackSlot.textured, "\(prefix)textured")
            slot.thick = flag(fallbackSlot.thick, "\(prefix)thickOutline")
            slot.image = values["\(prefix)image"] ?? fallbackSlot.image
            slot.initSource = parsedShapeInitSources[index]
            slot.perFrameSource = parsedShapePerFrameSources[index]
            return slot
        }
    }

    static let concentricFeedback = ProjectMDPreset(
        identifier: "projectmd.concentric-feedback",
        displayName: "Concentric Feedback",
        version: 1,
        zoom: 1.0,
        rotation: 0.9,
        decay: 0.985,
        warp: 0.004,
        ringFrequency: 26.0,
        ringSpeed: 2.2,
        orbitFrequency: 3.0,
        orbitSpeed: 1.3,
        tint: SIMD4<Float>(0.03, 0.08, 0.18, 1.0),
        styleMode: 1.0
    )

    static let auroraPulse = ProjectMDPreset(
        identifier: "projectmd.aurora-pulse",
        displayName: "Aurora Pulse",
        version: 1,
        zoom: 1.04,
        rotation: -0.65,
        decay: 0.972,
        warp: 0.009,
        ringFrequency: 18.0,
        ringSpeed: -1.7,
        orbitFrequency: 5.0,
        orbitSpeed: 2.4,
        tint: SIMD4<Float>(0.02, 0.16, 0.13, 1.0),
        styleMode: 2.0
    )

    static let emberSpiral = ProjectMDPreset(
        identifier: "projectmd.ember-spiral",
        displayName: "Ember Spiral",
        version: 1,
        zoom: 0.98,
        rotation: 1.35,
        decay: 0.978,
        warp: 0.012,
        ringFrequency: 34.0,
        ringSpeed: 1.15,
        orbitFrequency: 2.0,
        orbitSpeed: -1.9,
        tint: SIMD4<Float>(0.20, 0.045, 0.012, 1.0),
        styleMode: 3.0
    )

    static let positionedWave = ProjectMDPreset(
        identifier: "projectmd.positioned-wave",
        displayName: "Offset Wave",
        version: 1,
        zoom: 1.02,
        rotation: 0.42,
        decay: 0.974,
        warp: 0.008,
        ringFrequency: 22.0,
        ringSpeed: 1.6,
        orbitFrequency: 4.0,
        orbitSpeed: -1.4,
        tint: SIMD4<Float>(0.045, 0.08, 0.22, 1.0),
        waveAlpha: 0.36,
        waveScale: 1.6,
        waveX: 0.22,
        waveY: 0.68,
        echoAlpha: 0.22
    )

    static let additiveWave = ProjectMDPreset(
        identifier: "projectmd.additive-wave",
        displayName: "Additive Wave",
        version: 1,
        zoom: 1.01,
        rotation: -0.58,
        decay: 0.978,
        warp: 0.007,
        ringFrequency: 30.0,
        ringSpeed: -1.4,
        orbitFrequency: 5.0,
        orbitSpeed: 1.8,
        tint: SIMD4<Float>(0.10, 0.035, 0.22, 1.0),
        waveAlpha: 0.42,
        waveScale: 1.25,
        waveX: 0.72,
        waveY: 0.34,
        waveAdditive: 1.0,
        echoAlpha: 0.30
    )

    static let dottedWave = ProjectMDPreset(
        identifier: "projectmd.dotted-wave",
        displayName: "Dotted Wave",
        version: 1,
        zoom: 0.99,
        rotation: 0.72,
        decay: 0.976,
        warp: 0.005,
        ringFrequency: 24.0,
        ringSpeed: 1.9,
        orbitFrequency: 3.0,
        orbitSpeed: -1.6,
        tint: SIMD4<Float>(0.025, 0.14, 0.18, 1.0),
        waveAlpha: 0.44,
        waveScale: 1.4,
        waveX: 0.46,
        waveY: 0.48,
        waveDots: 1.0,
        echoAlpha: 0.18
    )

    static let thickWave = ProjectMDPreset(
        identifier: "projectmd.thick-wave",
        displayName: "Thick Wave",
        version: 1,
        zoom: 1.03,
        rotation: -0.36,
        decay: 0.973,
        warp: 0.010,
        ringFrequency: 20.0,
        ringSpeed: -1.2,
        orbitFrequency: 6.0,
        orbitSpeed: 1.2,
        tint: SIMD4<Float>(0.18, 0.055, 0.025, 1.0),
        waveAlpha: 0.48,
        waveScale: 1.1,
        waveX: 0.50,
        waveY: 0.50,
        waveThick: 1.0,
        echoAlpha: 0.24
    )

    static let spectrumWave = ProjectMDPreset(
        identifier: "projectmd.spectrum-wave",
        displayName: "Spectrum Wave",
        version: 1,
        zoom: 1.00,
        rotation: 0.18,
        decay: 0.975,
        warp: 0.006,
        ringFrequency: 27.0,
        ringSpeed: 1.0,
        orbitFrequency: 4.0,
        orbitSpeed: 1.5,
        tint: SIMD4<Float>(0.03, 0.11, 0.20, 1.0),
        waveAlpha: 0.46,
        waveScale: 1.7,
        waveX: 0.50,
        waveY: 0.50,
        waveSpectrum: 1.0,
        echoAlpha: 0.20
    )

    static let boxShape = ProjectMDPreset(
        identifier: "projectmd.box-shape",
        displayName: "Box Shape",
        version: 1,
        zoom: 1.00,
        rotation: 0.28,
        decay: 0.972,
        warp: 0.004,
        ringFrequency: 25.0,
        ringSpeed: 1.3,
        orbitFrequency: 4.0,
        orbitSpeed: -1.0,
        tint: SIMD4<Float>(0.02, 0.09, 0.15, 1.0),
        waveAlpha: 0.35,
        waveScale: 1.2,
        innerShape: SIMD4<Float>(0.10, 0.78, 0, 0),
        innerShapeColor: SIMD4<Float>(1.0, 0.10, 0.02, 0),
        outerShape: SIMD4<Float>(0.22, 0.78, 0, 0),
        outerShapeColor: SIMD4<Float>(0.02, 0.75, 1.0, 0),
        darkenCenter: 0,
        echoAlpha: 0.16
    )

    static let darkenedCore = ProjectMDPreset(
        identifier: "projectmd.darkened-core",
        displayName: "Darkened Core",
        version: 1,
        zoom: 1.02,
        rotation: -0.42,
        decay: 0.978,
        warp: 0.007,
        ringFrequency: 22.0,
        ringSpeed: -1.0,
        orbitFrequency: 5.0,
        orbitSpeed: 1.7,
        tint: SIMD4<Float>(0.10, 0.025, 0.14, 1.0),
        waveAlpha: 0.40,
        waveScale: 1.35,
        darkenCenter: 1.0,
        echoAlpha: 0.22
    )

    static let motionVectors = ProjectMDPreset(
        identifier: "projectmd.motion-vectors",
        displayName: "Motion Vectors",
        version: 1,
        zoom: 1.00,
        rotation: 0.56,
        decay: 0.974,
        warp: 0.010,
        ringFrequency: 19.0,
        ringSpeed: 1.8,
        orbitFrequency: 7.0,
        orbitSpeed: -1.4,
        tint: SIMD4<Float>(0.015, 0.08, 0.18, 1.0),
        waveAlpha: 0.34,
        waveScale: 1.15,
        motionVectors: 1.0,
        echoAlpha: 0.28
    )

    static let stereoSplit = ProjectMDPreset(
        identifier: "projectmd.stereo-split",
        displayName: "Stereo Split",
        version: 1,
        zoom: 1.01,
        rotation: -0.30,
        decay: 0.976,
        warp: 0.008,
        ringFrequency: 24.0,
        ringSpeed: -1.3,
        orbitFrequency: 4.0,
        orbitSpeed: 1.8,
        tint: SIMD4<Float>(0.08, 0.025, 0.13, 1.0),
        waveAlpha: 0.38,
        waveScale: 1.25,
        redBlueStereo: 1.0,
        echoAlpha: 0.24
    )

    static let textureWrap = ProjectMDPreset(
        identifier: "projectmd.texture-wrap",
        displayName: "Texture Wrap",
        version: 1,
        zoom: 1.04,
        rotation: 0.72,
        decay: 0.970,
        warp: 0.014,
        ringFrequency: 17.0,
        ringSpeed: 1.5,
        orbitFrequency: 6.0,
        orbitSpeed: 2.0,
        tint: SIMD4<Float>(0.02, 0.12, 0.10, 1.0),
        waveAlpha: 0.36,
        waveScale: 1.30,
        textureWrap: 1.0,
        echoAlpha: 0.34,
        echoZoom: 1.08
    )

    static let invertedFeedback = ProjectMDPreset(
        identifier: "projectmd.inverted-feedback",
        displayName: "Inverted Feedback",
        version: 1,
        zoom: 0.99,
        rotation: -0.58,
        decay: 0.973,
        warp: 0.009,
        ringFrequency: 21.0,
        ringSpeed: -1.6,
        orbitFrequency: 5.0,
        orbitSpeed: 1.2,
        tint: SIMD4<Float>(0.18, 0.08, 0.025, 1.0),
        waveAlpha: 0.35,
        waveScale: 1.20,
        invertColors: 1.0,
        echoAlpha: 0.26
    )

    static let solarizedFeedback = ProjectMDPreset(
        identifier: "projectmd.solarized-feedback",
        displayName: "Solarized Feedback",
        version: 1,
        zoom: 1.02,
        rotation: 0.38,
        decay: 0.971,
        warp: 0.011,
        ringFrequency: 23.0,
        ringSpeed: 1.4,
        orbitFrequency: 4.0,
        orbitSpeed: -1.6,
        tint: SIMD4<Float>(0.04, 0.13, 0.06, 1.0),
        waveAlpha: 0.37,
        waveScale: 1.28,
        solarizeColors: 1.0,
        echoAlpha: 0.30
    )

    static let softBlur = ProjectMDPreset(
        identifier: "projectmd.soft-blur",
        displayName: "Soft Blur",
        version: 1,
        zoom: 1.03,
        rotation: -0.25,
        decay: 0.979,
        warp: 0.005,
        ringFrequency: 20.0,
        ringSpeed: 1.1,
        orbitFrequency: 3.0,
        orbitSpeed: -1.5,
        tint: SIMD4<Float>(0.025, 0.10, 0.16, 1.0),
        waveAlpha: 0.32,
        waveScale: 1.18,
        blurFeedback: 1.0,
        echoAlpha: 0.20
    )

    static let brightenedFeedback = ProjectMDPreset(
        identifier: "projectmd.brightened-feedback",
        displayName: "Brightened Feedback",
        version: 1,
        zoom: 1.00,
        rotation: 0.48,
        decay: 0.968,
        warp: 0.012,
        ringFrequency: 18.0,
        ringSpeed: 1.7,
        orbitFrequency: 6.0,
        orbitSpeed: -1.1,
        tint: SIMD4<Float>(0.10, 0.08, 0.02, 1.0),
        waveAlpha: 0.39,
        waveScale: 1.24,
        brightenColors: 1.0,
        echoAlpha: 0.25
    )

    static let darkenedFeedback = ProjectMDPreset(
        identifier: "projectmd.darkened-feedback",
        displayName: "Darkened Feedback",
        version: 1,
        zoom: 1.03,
        rotation: -0.46,
        decay: 0.982,
        warp: 0.006,
        ringFrequency: 16.0,
        ringSpeed: -1.4,
        orbitFrequency: 3.0,
        orbitSpeed: 1.5,
        tint: SIMD4<Float>(0.015, 0.025, 0.07, 1.0),
        waveAlpha: 0.30,
        waveScale: 1.10,
        darkenColors: 1.0,
        echoAlpha: 0.18
    )

    static let mirroredFeedback = ProjectMDPreset(
        identifier: "projectmd.mirrored-feedback",
        displayName: "Mirrored Feedback",
        version: 1,
        zoom: 1.01,
        rotation: 0.62,
        decay: 0.975,
        warp: 0.008,
        ringFrequency: 20.0,
        ringSpeed: 1.5,
        orbitFrequency: 5.0,
        orbitSpeed: -1.8,
        tint: SIMD4<Float>(0.03, 0.06, 0.15, 1.0),
        waveAlpha: 0.36,
        waveScale: 1.22,
        mirrorFeedback: 1.0,
        echoAlpha: 0.22
    )

    static let echoOrientation = ProjectMDPreset(
        identifier: "projectmd.echo-orientation",
        displayName: "Echo Orientation",
        version: 1,
        zoom: 1.02,
        rotation: -0.52,
        decay: 0.974,
        warp: 0.009,
        ringFrequency: 21.0,
        ringSpeed: -1.3,
        orbitFrequency: 4.0,
        orbitSpeed: 1.6,
        tint: SIMD4<Float>(0.12, 0.035, 0.08, 1.0),
        waveAlpha: 0.36,
        waveScale: 1.22,
        echoOrientation: 1.0,
        echoAlpha: 0.28,
        echoZoom: 1.04
    )

    static let waveMode = ProjectMDPreset(
        identifier: "projectmd.wave-mode",
        displayName: "Wave Mode",
        version: 1,
        zoom: 1.015,
        rotation: 0.38,
        decay: 0.978,
        warp: 0.007,
        ringFrequency: 18.0,
        ringSpeed: 1.1,
        orbitFrequency: 5.0,
        orbitSpeed: -1.4,
        tint: SIMD4<Float>(0.02, 0.13, 0.10, 1.0),
        waveAlpha: 0.44,
        waveScale: 1.18,
        waveMode: 2.0,
        echoAlpha: 0.24,
        echoZoom: 0.96
    )

    static let volumeModulatedWave = ProjectMDPreset(
        identifier: "projectmd.volume-modulated-wave",
        displayName: "Volume-Modulated Wave",
        version: 1,
        zoom: 1.01,
        rotation: -0.28,
        decay: 0.976,
        warp: 0.010,
        ringFrequency: 16.0,
        ringSpeed: 1.4,
        orbitFrequency: 3.0,
        orbitSpeed: 1.8,
        tint: SIMD4<Float>(0.14, 0.06, 0.015, 1.0),
        waveAlpha: 0.30,
        waveScale: 1.05,
        waveMode: 1.0,
        modWaveAlphaByVolume: 1.0,
        modWaveScaleByVolume: 1.0,
        echoAlpha: 0.26,
        echoZoom: 1.03
    )

    static let waveControls = ProjectMDPreset(
        identifier: "projectmd.wave-controls",
        displayName: "Wave Controls",
        version: 1,
        zoom: 1.02,
        rotation: 0.45,
        decay: 0.975,
        warp: 0.008,
        ringFrequency: 19.0,
        ringSpeed: -1.2,
        orbitFrequency: 4.0,
        orbitSpeed: 1.5,
        tint: SIMD4<Float>(0.03, 0.10, 0.15, 1.0),
        waveAlpha: 0.34,
        waveScale: 1.16,
        waveMode: 2.0,
        modWaveAlphaByVolume: 1.0,
        modWaveScaleByVolume: 1.0,
        modWaveAlphaStart: 0.12,
        modWaveAlphaEnd: 0.72,
        modWaveScaleStart: 0.08,
        modWaveScaleEnd: 0.60,
        zoomExponent: 1.22,
        waveSmoothing: 0.58,
        echoAlpha: 0.25,
        echoZoom: 1.02
    )

    static let waveGeometry = ProjectMDPreset(
        identifier: "projectmd.wave-geometry",
        displayName: "Wave Geometry",
        version: 1,
        zoom: 1.01,
        rotation: -0.34,
        decay: 0.976,
        warp: 0.010,
        ringFrequency: 17.0,
        ringSpeed: 1.3,
        orbitFrequency: 5.0,
        orbitSpeed: -1.6,
        tint: SIMD4<Float>(0.07, 0.025, 0.14, 1.0),
        waveAlpha: 0.38,
        waveScale: 1.20,
        waveMode: 1.0,
        scaleX: 0.78,
        scaleY: 1.24,
        warpScale: 1.75,
        styleMode: 4.0,
        echoAlpha: 0.27,
        echoZoom: 1.05
    )

    static let wavecodeLayer = ProjectMDPreset(
        identifier: "projectmd.wavecode-layer",
        displayName: "Wavecode Layer",
        version: 1,
        zoom: 1.015,
        rotation: 0.30,
        decay: 0.977,
        warp: 0.009,
        ringFrequency: 18.0,
        ringSpeed: -1.2,
        orbitFrequency: 4.0,
        orbitSpeed: 1.7,
        tint: SIMD4<Float>(0.13, 0.035, 0.035, 1.0),
        waveAlpha: 0.34,
        waveScale: 1.10,
        waveMode: 3.0,
        waveCodeEnabled: 1.0,
        waveCodeScaling: 1.35,
        waveCodeSmoothing: 0.42,
        styleMode: 16.0,
        echoAlpha: 0.24,
        echoZoom: 1.03
    )

    static let dualWavecode = ProjectMDPreset(
        identifier: "projectmd.dual-wavecode",
        displayName: "Dual Wavecode",
        version: 1,
        zoom: 1.02,
        rotation: -0.42,
        decay: 0.974,
        warp: 0.010,
        ringFrequency: 20.0,
        ringSpeed: 1.2,
        orbitFrequency: 5.0,
        orbitSpeed: -1.5,
        tint: SIMD4<Float>(0.025, 0.08, 0.14, 1.0),
        waveAlpha: 0.35,
        waveScale: 1.14,
        waveMode: 2.0,
        waveCodeEnabled: 1.0,
        waveCodeScaling: 1.15,
        waveCodeSmoothing: 0.30,
        waveCode1Enabled: 1.0,
        waveCode1Scaling: 0.90,
        waveCode1Smoothing: 0.68,
        styleMode: 17.0,
        echoAlpha: 0.28,
        echoZoom: 1.04
    )

    static let tripleWavecode = ProjectMDPreset(
        identifier: "projectmd.triple-wavecode",
        displayName: "Triple Wavecode",
        version: 1,
        zoom: 1.015,
        rotation: 0.36,
        decay: 0.973,
        warp: 0.011,
        ringFrequency: 22.0,
        ringSpeed: -1.4,
        orbitFrequency: 3.0,
        orbitSpeed: 1.9,
        tint: SIMD4<Float>(0.10, 0.025, 0.13, 1.0),
        waveAlpha: 0.33,
        waveScale: 1.12,
        waveMode: 3.0,
        waveCodeEnabled: 1.0,
        waveCodeScaling: 1.05,
        waveCodeSmoothing: 0.24,
        waveCode1Enabled: 1.0,
        waveCode1Scaling: 0.82,
        waveCode1Smoothing: 0.54,
        waveCode2Enabled: 1.0,
        waveCode2Scaling: 0.68,
        waveCode2Smoothing: 0.76,
        styleMode: 18.0,
        echoAlpha: 0.30,
        echoZoom: 1.05
    )

    static let colorWavecode = ProjectMDPreset(
        identifier: "projectmd.color-wavecode",
        displayName: "Color Wavecode",
        version: 1,
        zoom: 1.02,
        rotation: -0.30,
        decay: 0.975,
        warp: 0.010,
        ringFrequency: 19.0,
        ringSpeed: 1.5,
        orbitFrequency: 4.0,
        orbitSpeed: -1.7,
        tint: SIMD4<Float>(0.05, 0.07, 0.13, 1.0),
        waveAlpha: 0.36,
        waveScale: 1.15,
        waveMode: 2.0,
        waveCodeEnabled: 1.0,
        waveCodeScaling: 1.25,
        waveCodeSmoothing: 0.34,
        waveCode1Enabled: 1.0,
        waveCode1Scaling: 0.88,
        waveCode1Smoothing: 0.62,
        waveCodeRed: 0.95,
        waveCodeGreen: 0.18,
        waveCodeBlue: 0.72,
        echoAlpha: 0.27,
        echoZoom: 1.04
    )

    static let placedWavecode = ProjectMDPreset(
        identifier: "projectmd.placed-wavecode",
        displayName: "Placed Wavecode",
        version: 1,
        zoom: 1.015,
        rotation: 0.26,
        decay: 0.976,
        warp: 0.009,
        ringFrequency: 18.0,
        ringSpeed: -1.3,
        orbitFrequency: 4.0,
        orbitSpeed: 1.6,
        tint: SIMD4<Float>(0.04, 0.11, 0.06, 1.0),
        waveAlpha: 0.35,
        waveScale: 1.12,
        waveMode: 1.0,
        waveCodeEnabled: 1.0,
        waveCodeScaling: 1.3,
        waveCodeSmoothing: 0.40,
        waveCode1Enabled: 1.0,
        waveCode1Scaling: 0.82,
        waveCode1Smoothing: 0.58,
        waveCodeRed: 0.18,
        waveCodeGreen: 0.92,
        waveCodeBlue: 0.44,
        waveCodeAlpha: 0.72,
        waveCodeX: 0.68,
        waveCodeY: 0.32,
        echoAlpha: 0.26,
        echoZoom: 1.03
    )

    static let wavecodeModes = ProjectMDPreset(
        identifier: "projectmd.wavecode-modes",
        displayName: "Wavecode Modes",
        version: 1,
        zoom: 1.02,
        rotation: -0.24,
        decay: 0.974,
        warp: 0.010,
        ringFrequency: 21.0,
        ringSpeed: 1.1,
        orbitFrequency: 5.0,
        orbitSpeed: -1.8,
        tint: SIMD4<Float>(0.13, 0.08, 0.02, 1.0),
        waveAlpha: 0.34,
        waveScale: 1.18,
        waveMode: 2.0,
        waveCodeEnabled: 1.0,
        waveCodeScaling: 1.22,
        waveCodeSmoothing: 0.32,
        waveCode1Enabled: 1.0,
        waveCode1Scaling: 0.86,
        waveCode1Smoothing: 0.60,
        waveCodeRed: 0.95,
        waveCodeGreen: 0.42,
        waveCodeBlue: 0.08,
        waveCodeAlpha: 0.80,
        waveCodeX: 0.42,
        waveCodeY: 0.62,
        maximizeWaveColor: 1.0,
        waveCodeMode: 2.0,
        waveCodeSamples: 18.0,
        echoAlpha: 0.29,
        echoZoom: 1.04
    )

    static let separatedWavecode = ProjectMDPreset(
        identifier: "projectmd.separated-wavecode",
        displayName: "Separated Wavecode",
        version: 1,
        zoom: 1.02,
        rotation: 0.22,
        decay: 0.974,
        warp: 0.011,
        ringFrequency: 20.0,
        ringSpeed: -1.2,
        orbitFrequency: 4.0,
        orbitSpeed: 1.7,
        tint: SIMD4<Float>(0.03, 0.12, 0.14, 1.0),
        waveAlpha: 0.34,
        waveScale: 1.15,
        waveMode: 2.0,
        waveCodeEnabled: 1.0,
        waveCodeScaling: 1.18,
        waveCodeSmoothing: 0.28,
        waveCode1Enabled: 1.0,
        waveCode1Scaling: 0.90,
        waveCode1Smoothing: 0.52,
        waveCode2Enabled: 1.0,
        waveCode2Scaling: 0.70,
        waveCode2Smoothing: 0.72,
        waveCodeRed: 0.08,
        waveCodeGreen: 0.78,
        waveCodeBlue: 0.92,
        waveCodeAlpha: 0.84,
        waveCodeX: 0.50,
        waveCodeY: 0.50,
        waveCodeMode: 1.0,
        waveCodeSamples: 28.0,
        waveCode0Separation: -0.34,
        waveCode1Separation: 0.08,
        waveCode2Separation: 0.42,
        echoAlpha: 0.29,
        echoZoom: 1.04
    )

    static let advancedEquations = ProjectMDPreset(
        identifier: "projectmd.advanced-equations",
        displayName: "Advanced Equations",
        version: 1,
        zoom: 1.02,
        rotation: -0.32,
        decay: 0.972,
        warp: 0.012,
        ringFrequency: 23.0,
        ringSpeed: 1.3,
        orbitFrequency: 5.0,
        orbitSpeed: -1.9,
        tint: SIMD4<Float>(0.09, 0.025, 0.13, 1.0),
        waveAlpha: 0.35,
        waveScale: 1.20,
        waveMode: 3.0,
        waveCodeEnabled: 1.0,
        waveCodeScaling: 1.20,
        waveCodeSmoothing: 0.35,
        waveCode1Enabled: 1.0,
        waveCode1Scaling: 0.86,
        waveCode1Smoothing: 0.62,
        waveCodeRed: 0.82,
        waveCodeGreen: 0.12,
        waveCodeBlue: 0.94,
        waveCodeAlpha: 0.82,
        waveCodeX: 0.52,
        waveCodeY: 0.48,
        compositeMode: 3.0,
        perPointWarp: 1.0,
        perPixelWarp: 1.0,
        styleMode: 2.0,
        echoAlpha: 0.31,
        echoZoom: 1.05
    )

    static let equationMotion = ProjectMDPreset(
        identifier: "projectmd.equation-motion",
        displayName: "Equation Motion",
        version: 1,
        zoom: 1.0,
        rotation: 0.24,
        decay: 0.968,
        warp: 0.012,
        ringFrequency: 20.0,
        ringSpeed: 1.1,
        orbitFrequency: 4.0,
        orbitSpeed: -1.2,
        tint: SIMD4<Float>(0.06, 0.13, 0.20, 1),
        waveAlpha: 0.30,
        waveScale: 1.0,
        styleMode: 19.0,
        echoAlpha: 0.30,
        echoZoom: 1.02,
            frameEquations: [
            ProjectMDFrameEquation(source: "zoom = 1 + sin(time * 0.7) * 0.05 + bass * 0.08")!,
            ProjectMDFrameEquation(source: "rotation = 0.24 + sin(time * 0.31 + mid) * 0.38")!,
            ProjectMDFrameEquation(source: "warp = clamp(0.008 + bass * 0.035 + abs(sin(time)) * 0.01, 0, 0.08)")!,
            ProjectMDFrameEquation(source: "wave_scale = max(0.2, 0.8 + mid * 1.8 + sin(time * 1.3) * 0.12)")!,
            ProjectMDFrameEquation(source: "ring_frequency = 15 + floor(treble * 8) + 4 * abs(sin(time * 0.4))")!,
            ProjectMDFrameEquation(source: "orbit_speed = if(bass > 0.25, -1.8, 0.7)")!,
            ProjectMDFrameEquation(source: "translate_x = if((bass > 0.2) && (treble < 0.8), sign(mid - 0.5) * 0.02, 0)")!,
            ProjectMDFrameEquation(source: "wave_y = lerp(0.2, 0.8, clamp(mid, 0, 1))")!,
            ProjectMDFrameEquation(source: "echo_zoom = clamp(1 + 0.04 * sin(time * 0.9), 0.8, 1.2)")!
        ],
        pixelEquations: [
            ProjectMDPixelEquation(key: "per_pixel_1", source: "sin(x * 8 + time) * (0.03 + bass * 0.08)" )!,
            ProjectMDPixelEquation(key: "per_pixel_2", source: "cos(y * 7 - time * 0.7) * (0.02 + mid * 0.05)" )!
        ],
        vertexEquations: [
            ProjectMDPixelEquation(key: "per_vertex_1", source: "sin(x * 12 + time) * (0.04 + bass * 0.18)" )!,
            ProjectMDPixelEquation(key: "per_vertex_2", source: "cos(x * 5 - time * 0.4) * (0.02 + treble * 0.08)" )!
        ]
    )

    static let tunnelGeometry = ProjectMDPreset(
        identifier: "projectmd.tunnel-geometry",
        displayName: "Tunnel Geometry",
        version: 1,
        zoom: 0.96,
        rotation: 0.18,
        decay: 0.965,
        warp: 0.028,
        ringFrequency: 18.0,
        ringSpeed: 1.1,
        orbitFrequency: 2.0,
        orbitSpeed: -0.8,
        tint: SIMD4<Float>(0.02, 0.12, 0.18, 1),
        waveAlpha: 0.26,
        waveScale: 0.82,
        compositeMode: 1.0,
        perPixelWarp: 1.0,
        styleMode: 5.5,
        echoAlpha: 0.46,
        echoZoom: 1.12
    )

    static let liquidRibbon = ProjectMDPreset(
        identifier: "projectmd.liquid-ribbon",
        displayName: "Liquid Ribbon",
        version: 1,
        zoom: 1.0,
        rotation: 0.14,
        decay: 0.965,
        warp: 0.018,
        ringFrequency: 12.0,
        ringSpeed: 0.8,
        orbitFrequency: 4.0,
        orbitSpeed: -1.2,
        tint: SIMD4<Float>(0.03, 0.08, 0.16, 1.0),
        waveAlpha: 0.32,
        waveScale: 1.18,
        styleMode: 20.0,
        echoAlpha: 0.32,
        echoZoom: 1.03
    )

    private static func batchStyle(identifier: String, displayName: String,
                                   tint: SIMD4<Float>, styleMode: Float,
                                   waveScale: Float, rotation: Float) -> ProjectMDPreset {
        ProjectMDPreset(
            identifier: identifier,
            displayName: displayName,
            version: 1,
            zoom: 1.0,
            rotation: rotation,
            decay: 0.962,
            warp: 0.016,
            ringFrequency: 14.0 + styleMode,
            ringSpeed: 0.7 + styleMode * 0.03,
            orbitFrequency: 3.0 + styleMode * 0.1,
            orbitSpeed: -1.0 - styleMode * 0.04,
            tint: tint,
            waveAlpha: 0.30,
            waveScale: waveScale,
            styleMode: styleMode,
            echoAlpha: 0.30,
            echoZoom: 1.02
        )
    }

    static let orbitalBloom = batchStyle(identifier: "projectmd.orbital-bloom", displayName: "Orbital Bloom", tint: SIMD4<Float>(0.18, 0.04, 0.28, 1), styleMode: 21, waveScale: 1.10, rotation: 0.18)
    static let neonHelix = batchStyle(identifier: "projectmd.neon-helix", displayName: "Neon Helix", tint: SIMD4<Float>(0.02, 0.16, 0.30, 1), styleMode: 22, waveScale: 1.18, rotation: -0.28)
    static let liquidGrid = batchStyle(identifier: "projectmd.liquid-grid", displayName: "Liquid Grid", tint: SIMD4<Float>(0.04, 0.22, 0.16, 1), styleMode: 23, waveScale: 1.04, rotation: 0.12)
    static let spectrumComet = batchStyle(identifier: "projectmd.spectrum-comet", displayName: "Spectrum Comet", tint: SIMD4<Float>(0.24, 0.08, 0.02, 1), styleMode: 24, waveScale: 1.26, rotation: -0.20)
    static let vortexPetals = batchStyle(identifier: "projectmd.vortex-petals", displayName: "Vortex Petals", tint: SIMD4<Float>(0.20, 0.02, 0.16, 1), styleMode: 25, waveScale: 1.12, rotation: 0.34)
    static let crystalShards = batchStyle(identifier: "projectmd.crystal-shards", displayName: "Crystal Shards", tint: SIMD4<Float>(0.04, 0.14, 0.24, 1), styleMode: 26, waveScale: 0.94, rotation: -0.16)
    static let auroraThreads = batchStyle(identifier: "projectmd.aurora-threads", displayName: "Aurora Threads", tint: SIMD4<Float>(0.02, 0.20, 0.12, 1), styleMode: 27, waveScale: 1.20, rotation: 0.22)
    static let pulseRings = batchStyle(identifier: "projectmd.pulse-rings", displayName: "Pulse Rings", tint: SIMD4<Float>(0.26, 0.10, 0.03, 1), styleMode: 28, waveScale: 1.08, rotation: -0.08)
    static let inkStorm = batchStyle(identifier: "projectmd.ink-storm", displayName: "Ink Storm", tint: SIMD4<Float>(0.03, 0.03, 0.14, 1), styleMode: 29, waveScale: 1.14, rotation: 0.42)
    static let solarFlare = batchStyle(identifier: "projectmd.solar-flare", displayName: "Solar Flare", tint: SIMD4<Float>(0.28, 0.06, 0.01, 1), styleMode: 30, waveScale: 1.30, rotation: -0.36)
    static let prismCascade = batchStyle(identifier: "projectmd.prism-cascade", displayName: "Prism Cascade", tint: SIMD4<Float>(0.08, 0.12, 0.30, 1), styleMode: 31, waveScale: 1.12, rotation: 0.26)
    static let electricLace = batchStyle(identifier: "projectmd.electric-lace", displayName: "Electric Lace", tint: SIMD4<Float>(0.02, 0.24, 0.30, 1), styleMode: 32, waveScale: 1.18, rotation: -0.34)
    static let orbitGarden = batchStyle(identifier: "projectmd.orbit-garden", displayName: "Orbit Garden", tint: SIMD4<Float>(0.12, 0.20, 0.04, 1), styleMode: 33, waveScale: 1.06, rotation: 0.16)
    static let waveCathedral = batchStyle(identifier: "projectmd.wave-cathedral", displayName: "Wave Cathedral", tint: SIMD4<Float>(0.10, 0.06, 0.24, 1), styleMode: 34, waveScale: 1.24, rotation: -0.18)
    static let chromaticRain = batchStyle(identifier: "projectmd.chromatic-rain", displayName: "Chromatic Rain", tint: SIMD4<Float>(0.04, 0.16, 0.24, 1), styleMode: 35, waveScale: 1.14, rotation: 0.30)
    static let fractalFoam = batchStyle(identifier: "projectmd.fractal-foam", displayName: "Fractal Foam", tint: SIMD4<Float>(0.20, 0.10, 0.18, 1), styleMode: 36, waveScale: 1.20, rotation: -0.26)
    static let magneticHalo = batchStyle(identifier: "projectmd.magnetic-halo", displayName: "Magnetic Halo", tint: SIMD4<Float>(0.24, 0.12, 0.03, 1), styleMode: 37, waveScale: 1.08, rotation: 0.10)
    static let velvetStorm = batchStyle(identifier: "projectmd.velvet-storm", displayName: "Velvet Storm", tint: SIMD4<Float>(0.14, 0.02, 0.20, 1), styleMode: 38, waveScale: 1.16, rotation: -0.40)
    static let pixelNebula = batchStyle(identifier: "projectmd.pixel-nebula", displayName: "Pixel Nebula", tint: SIMD4<Float>(0.04, 0.08, 0.22, 1), styleMode: 39, waveScale: 1.10, rotation: 0.36)
    static let solarTides = batchStyle(identifier: "projectmd.solar-tides", displayName: "Solar Tides", tint: SIMD4<Float>(0.26, 0.08, 0.02, 1), styleMode: 40, waveScale: 1.28, rotation: -0.22)

    static let vortexGeometry = ProjectMDPreset(
        identifier: "projectmd.vortex-geometry",
        displayName: "Vortex Geometry",
        version: 1,
        zoom: 1.01,
        rotation: -0.72,
        decay: 0.978,
        warp: 0.022,
        ringFrequency: 31.0,
        ringSpeed: -1.6,
        orbitFrequency: 6.0,
        orbitSpeed: 1.8,
        tint: SIMD4<Float>(0.15, 0.04, 0.02, 1),
        waveAlpha: 0.30,
        waveScale: 1.4,
        compositeMode: 2.0,
        perPointWarp: 1.0,
        perPixelWarp: 1.0,
        styleMode: 3.0,
        echoAlpha: 0.22,
        echoZoom: 0.92
    )

    static let latticeGeometry = ProjectMDPreset(
        identifier: "projectmd.lattice-geometry",
        displayName: "Lattice Geometry",
        version: 1,
        zoom: 1.0,
        rotation: 0.08,
        decay: 0.972,
        warp: 0.01,
        ringFrequency: 12.0,
        ringSpeed: 0.55,
        orbitFrequency: 4.0,
        orbitSpeed: -0.4,
        tint: SIMD4<Float>(0.10, 0.08, 0.03, 1),
        waveAlpha: 0.22,
        waveScale: 1.1,
        compositeMode: 0.0,
        perPointWarp: 1.0,
        perPixelWarp: 1.0,
        styleMode: 4.0,
        echoAlpha: 0.38,
        echoZoom: 1.0
    )

    static let particleField = ProjectMDPreset(
        identifier: "projectmd.particle-field",
        displayName: "Particle Field",
        version: 1,
        zoom: 1.0,
        rotation: 0.0,
        decay: 0.93,
        warp: 0.0,
        ringFrequency: 1.0,
        ringSpeed: 0.0,
        orbitFrequency: 1.0,
        orbitSpeed: 0.0,
        tint: SIMD4<Float>(0.10, 0.18, 0.22, 1),
        waveAlpha: 0.0,
        waveScale: 1.0,
        styleMode: 5.0,
        echoAlpha: 0.0,
        echoZoom: 1.0
    )

    static let depthTunnel = ProjectMDPreset(
        identifier: "projectmd.depth-tunnel",
        displayName: "Depth Tunnel",
        version: 1,
        zoom: 1.0,
        rotation: 0.0,
        decay: 0.94,
        warp: 0.0,
        ringFrequency: 8.0,
        ringSpeed: 0.8,
        orbitFrequency: 5.0,
        orbitSpeed: -0.7,
        tint: SIMD4<Float>(0.08, 0.12, 0.18, 1),
        waveAlpha: 0.0,
        waveScale: 1.0,
        styleMode: 6.0,
        echoAlpha: 0.0,
        echoZoom: 1.0
    )

    static let primitiveMesh = ProjectMDPreset(
        identifier: "projectmd.primitive-mesh",
        displayName: "Primitive Mesh",
        version: 1,
        zoom: 1.0,
        rotation: 0.32,
        decay: 0.90,
        warp: 0.0,
        ringFrequency: 1.0,
        ringSpeed: 0.0,
        orbitFrequency: 1.0,
        orbitSpeed: 0.0,
        tint: SIMD4<Float>(0.12, 0.10, 0.16, 1),
        waveAlpha: 0.0,
        waveScale: 1.0,
        styleMode: 7.0,
        echoAlpha: 0.0,
        echoZoom: 1.0
    )

    static let vectorWave = ProjectMDPreset(
        identifier: "projectmd.vector-wave",
        displayName: "Vector Wave",
        version: 1,
        zoom: 1.0,
        rotation: 0.0,
        decay: 0.82,
        warp: 0.0,
        ringFrequency: 1.0,
        ringSpeed: 0.0,
        orbitFrequency: 1.0,
        orbitSpeed: 0.0,
        tint: SIMD4<Float>(0.08, 0.16, 0.22, 1),
        waveAlpha: 1.0,
        waveScale: 1.0,
        styleMode: 8.0,
        echoAlpha: 0.0,
        echoZoom: 1.0
    )

    static let volumetricDepth = ProjectMDPreset(
        identifier: "projectmd.volumetric-depth",
        displayName: "Volumetric Depth",
        version: 1,
        zoom: 1.0,
        rotation: 0.0,
        decay: 0.90,
        warp: 0.0,
        ringFrequency: 1.0,
        ringSpeed: 0.0,
        orbitFrequency: 1.0,
        orbitSpeed: 0.0,
        tint: SIMD4<Float>(0.08, 0.12, 0.20, 1),
        waveAlpha: 0.0,
        waveScale: 1.0,
        styleMode: 9.0,
        echoAlpha: 0.0,
        echoZoom: 1.0
    )

    static let plasmaField = ProjectMDPreset(
        identifier: "projectmd.plasma-field",
        displayName: "Plasma Field",
        version: 1,
        zoom: 1.0,
        rotation: 0.0,
        decay: 0.88,
        warp: 0.0,
        ringFrequency: 1.0,
        ringSpeed: 0.0,
        orbitFrequency: 1.0,
        orbitSpeed: 0.0,
        tint: SIMD4<Float>(0.14, 0.06, 0.16, 1),
        waveAlpha: 0.0,
        waveScale: 1.0,
        styleMode: 10.0,
        echoAlpha: 0.0,
        echoZoom: 1.0
    )

    static let kaleidoscope = ProjectMDPreset(
        identifier: "projectmd.kaleidoscope",
        displayName: "Kaleidoscope",
        version: 1,
        zoom: 1.0,
        rotation: 0.0,
        decay: 0.90,
        warp: 0.0,
        ringFrequency: 1.0,
        ringSpeed: 0.0,
        orbitFrequency: 1.0,
        orbitSpeed: 0.0,
        tint: SIMD4<Float>(0.10, 0.12, 0.24, 1),
        waveAlpha: 0.0,
        waveScale: 1.0,
        styleMode: 11.0,
        echoAlpha: 0.0,
        echoZoom: 1.0
    )

    static let ribbonField = ProjectMDPreset(
        identifier: "projectmd.ribbon-field",
        displayName: "Ribbon Field",
        version: 1,
        zoom: 1.0,
        rotation: 0.0,
        decay: 0.86,
        warp: 0.0,
        ringFrequency: 1.0,
        ringSpeed: 0.0,
        orbitFrequency: 1.0,
        orbitSpeed: 0.0,
        tint: SIMD4<Float>(0.08, 0.20, 0.18, 1),
        waveAlpha: 0.0,
        waveScale: 1.0,
        styleMode: 12.0,
        echoAlpha: 0.0,
        echoZoom: 1.0
    )

    static let starfield = ProjectMDPreset(
        identifier: "projectmd.starfield",
        displayName: "Starfield",
        version: 1,
        zoom: 1.0,
        rotation: 0.0,
        decay: 0.90,
        warp: 0.0,
        ringFrequency: 1.0,
        ringSpeed: 0.0,
        orbitFrequency: 1.0,
        orbitSpeed: 0.0,
        tint: SIMD4<Float>(0.08, 0.12, 0.24, 1),
        waveAlpha: 0.0,
        waveScale: 1.0,
        styleMode: 13.0,
        echoAlpha: 0.0,
        echoZoom: 1.0
    )

    static let depthMesh = ProjectMDPreset(
        identifier: "projectmd.depth-mesh",
        displayName: "Depth Mesh",
        version: 1,
        zoom: 1.0,
        rotation: 0.18,
        decay: 0.90,
        warp: 0.01,
        ringFrequency: 8.0,
        ringSpeed: 0.7,
        orbitFrequency: 3.0,
        orbitSpeed: 0.9,
        tint: SIMD4<Float>(0.08, 0.18, 0.34, 1),
        waveAlpha: 0.24,
        waveScale: 1.2,
        gammaAdjustment: 1.05,
        styleMode: 14.0,
        echoAlpha: 0.35,
        echoZoom: 1.02
    )

    static let fractalBloom = ProjectMDPreset(
        identifier: "projectmd.fractal-bloom",
        displayName: "Fractal Bloom",
        version: 1,
        zoom: 1.0,
        rotation: 0.12,
        decay: 0.90,
        warp: 0.01,
        ringFrequency: 8.0,
        ringSpeed: 0.4,
        orbitFrequency: 5.0,
        orbitSpeed: -0.8,
        tint: SIMD4<Float>(0.12, 0.025, 0.20, 1),
        waveAlpha: 0.28,
        waveScale: 1.4,
        styleMode: 15.0,
        echoAlpha: 0.24,
        echoZoom: 1.01
    )

    func frameUniforms(time: Float, pulse: Float, aspect: Float) -> ProjectMDFrameUniforms {
        ProjectMDFrameUniforms(
            timing: SIMD4<Float>(time, pulse, aspect, zoom),
            motion: SIMD4<Float>(rotation, decay, warp, ringFrequency),
            pattern: SIMD4<Float>(ringSpeed, orbitFrequency, orbitSpeed, 0),
            tint: tint,
            family: SIMD4<Float>(
                min(max(motionVectors, 0), 1),
                min(max(waveScale / 4, 0), 1),
                min(max(echoAlpha, 0), 1),
                min(max(waveMode / 15, 0), 1)
            )
        )
    }

    /// The first translated MilkDrop expression subset. These fields mirror
    /// the small set of per-frame values the Metal stage actually evaluates:
    /// time/audio, motion, center/translation, and wave color.
    func milkdropUniforms(
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float,
        bassAtt: Float,
        midAtt: Float,
        trebleAtt: Float,
        transition: Float,
        registers: [Float],
        preserveProjectMAudio: Bool = false
    ) -> ProjectMDMilkdropFrameUniforms {
        // Keep same-family presets visibly distinct even when their imported
        // equations collapse to similar normalized controls. The seed is
        // stable for a preset, so cycling away and back produces the same
        // geometry identity rather than a new random look.
        let variationHash = identifier.utf8.reduce(UInt32(2_166_136_261)) { hash, byte in
            (hash ^ UInt32(byte)) &* 16_777_619
        }
        let variation = Float(variationHash % 1000) / 999.0
        // Native ProjectMD preview families use the bounded transfer above
        // because their procedural shaders were authored around smaller
        // coefficients. Imported MilkDrop/projectM programs receive the
        // analyzer ratios directly, exactly as projectM exposes them to
        // per-frame, per-pixel, wave, and shape equations.
        let audioValue: (Float) -> Float = preserveProjectMAudio
            ? { min(max($0, 0), 8) }
            : projectMDMetalAudioResponse
        return ProjectMDMilkdropFrameUniforms(
            timeAudio: SIMD4<Float>(
                time,
                audioValue(bass),
                audioValue(mid),
                audioValue(treble)
            ),
            attenuatedAudio: SIMD4<Float>(
                audioValue(bassAtt),
                audioValue(midAtt),
                audioValue(trebleAtt),
                audioValue((bassAtt + midAtt + trebleAtt) / 3)
            ),
            motion: SIMD4<Float>(zoom, rotation, decay, warp),
            center: SIMD4<Float>(centerX, centerY, translateX, translateY),
            color: SIMD4<Float>(tint.x, tint.y, tint.z, 0.24),
            wave: SIMD4<Float>(
                min(max(waveAlpha, 0), 1),
                // MilkDrop accepts very small fWaveScale values.  The old
                // 0.1 floor changed valid presets before they reached the
                // Metal shader; clamp only the unsafe upper bound and keep
                // zero/near-zero values intact for OpenGL parity.
                min(max(waveScale, 0), 4),
                min(max(echoAlpha, 0), 1),
                // projectM clamps fVideoEchoZoom to [0.001, 1000].  Keep the
                // authored zoom range instead of forcing every preset into a
                // small centered-image range.
                min(max(echoZoom, 0.001), 1000)
            ),
            stages: SIMD4<Float>(min(max(transition, 0), 1), 1,
                min(max(waveX, 0), 1), min(max(waveY, 0), 1)),
            pattern: SIMD4<Float>(
                max(ringFrequency, 1), ringSpeed,
                max(orbitFrequency, 1), orbitSpeed
            ),
            options: SIMD4<Float>(waveAdditive, waveDots, waveThick, waveSpectrum)
            , innerShape: innerShape, innerShapeColor: innerShapeColor
            , outerShape: outerShape, outerShapeColor: outerShapeColor
            , shapeCode: shapeCode, shapeCodeColor: shapeCodeColor
            , shapeCodeBorder: shapeCodeBorder
            , shapeCode1: shapeCode1, shapeCode1Color: shapeCode1Color
            , shapeCode1Border: shapeCode1Border
            , shapeInstances: shapeInstances
            , specials: SIMD4<Float>(darkenCenter, motionVectors, redBlueStereo,
                textureWrap)
            , effects: SIMD4<Float>(invertColors, solarizeColors, blurFeedback, brightenColors)
            , effects2: SIMD4<Float>(darkenColors, mirrorFeedback, echoOrientation, waveMode)
            , modulation: SIMD4<Float>(modWaveAlphaByVolume, modWaveScaleByVolume, zoomExponent, waveSmoothing)
            , waveRanges: SIMD4<Float>(modWaveAlphaStart, modWaveAlphaEnd, modWaveScaleStart, modWaveScaleEnd)
            , geometry: SIMD4<Float>(scaleX, scaleY, warpScale, gammaAdjustment)
            , wavecode: SIMD4<Float>(waveCodeEnabled, waveCodeScaling, waveCodeSmoothing, waveCodeMode)
            , wavecode1: SIMD4<Float>(waveCode1Enabled, waveCode1Scaling, waveCode1Smoothing, waveCodeSamples)
            , wavecode2: SIMD4<Float>(waveCode2Enabled, waveCode2Scaling, waveCode2Smoothing, waveCode2Additive)
            , wavecodeColor: SIMD4<Float>(waveCodeRed, waveCodeGreen, waveCodeBlue, 1)
            , wavecodePosition: SIMD4<Float>(waveCodeAlpha, waveCodeX, waveCodeY, maximizeWaveColor)
            , wavecodeSeparation: SIMD4<Float>(waveCode0Separation, waveCode1Separation, waveCode2Separation, 0)
            , advanced: SIMD4<Float>(compositeMode, perPointWarp, perPixelWarp, shaderMode)
            , style: SIMD4<Float>(styleMode, variation, waveScale / 4, waveMode / 15)
            , family: SIMD4<Float>(
                min(max(motionVectors, 0), 1),
                min(max(waveScale / 4, 0), 1),
                min(max(echoAlpha, 0), 1),
                shapePerFrameSources.contains {
                    !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                } ? -1 : min(max(waveMode / 15, 0), 1)
            )
            , registers0: SIMD4<Float>(
                registers.count > 0 ? registers[0] : 0, registers.count > 1 ? registers[1] : 0,
                registers.count > 2 ? registers[2] : 0, registers.count > 3 ? registers[3] : 0
            )
            , registers1: SIMD4<Float>(
                registers.count > 4 ? registers[4] : 0, registers.count > 5 ? registers[5] : 0,
                registers.count > 6 ? registers[6] : 0, registers.count > 7 ? registers[7] : 0
            )
            , registers2: SIMD4<Float>(
                registers.count > 8 ? registers[8] : 0, registers.count > 9 ? registers[9] : 0,
                registers.count > 10 ? registers[10] : 0, registers.count > 11 ? registers[11] : 0
            )
            , registers3: SIMD4<Float>(
                registers.count > 12 ? registers[12] : 0, registers.count > 13 ? registers[13] : 0,
                registers.count > 14 ? registers[14] : 0, registers.count > 15 ? registers[15] : 0
            )
            , registers4: SIMD4<Float>(
                registers.count > 16 ? registers[16] : 0, registers.count > 17 ? registers[17] : 0,
                registers.count > 18 ? registers[18] : 0, registers.count > 19 ? registers[19] : 0
            )
            , registers5: SIMD4<Float>(
                registers.count > 20 ? registers[20] : 0, registers.count > 21 ? registers[21] : 0,
                registers.count > 22 ? registers[22] : 0, registers.count > 23 ? registers[23] : 0
            )
            , registers6: SIMD4<Float>(
                registers.count > 24 ? registers[24] : 0, registers.count > 25 ? registers[25] : 0,
                registers.count > 26 ? registers[26] : 0, registers.count > 27 ? registers[27] : 0
            )
            , registers7: SIMD4<Float>(
                registers.count > 28 ? registers[28] : 0, registers.count > 29 ? registers[29] : 0,
                registers.count > 30 ? registers[30] : 0, registers.count > 31 ? registers[31] : 0
            )
            , textureInput: SIMD4<Float>(repeating: 0)
            , frameExtras: SIMD4<Float>(waveMystery, waveMode, maximizeWaveColor,
                motionVectorAlpha)
            , motionVectors: SIMD4<Float>(motionVectorX, motionVectorY, motionVectorDX, motionVectorDY)
            , motionVectorColor: SIMD4<Float>(motionVectorLength, motionVectorRed,
                motionVectorGreen, motionVectorBlue)
            , blur1: SIMD4<Float>(blur1Min, blur1Max, blur1EdgeDarken, 0)
            , blur2: SIMD4<Float>(blur2Min, blur2Max, 0, 0)
            , blur3: SIMD4<Float>(blur3Min, blur3Max, 0, 0)
            , renderContext: SIMD4<Float>(1, 1, 1, 1)
            , builtInWaveformGeometry: version >= 100 && waveCodeSlots.allSatisfy { slot in
                slot.enabled <= 0.5
                    && slot.initSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && slot.perFrameSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && slot.perPointSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            } && shapeSlots.allSatisfy { slot in
                slot.geometry.x <= 0.5
                    && slot.initSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && slot.perFrameSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            } ? 1 : 0
            , warpAnimSpeed: warpAnimSpeed
        )
    }

    func applying(projectMFrame state: ProjectMDFrameEvaluation) -> ProjectMDPreset {
        var result = self
        result.zoom = state.zoom
        result.zoomExponent = state.zoomExponent
        result.rotation = state.rotation
        result.warp = state.warp
        result.centerX = state.centerX
        result.centerY = state.centerY
        result.translateX = state.translateX
        result.translateY = state.translateY
        result.scaleX = state.scaleX
        result.scaleY = state.scaleY
        result.decay = state.decay
        result.waveAlpha = state.waveAlpha
        result.tint = SIMD4<Float>(state.waveRed, state.waveGreen, state.waveBlue, tint.w)
        result.waveX = state.waveX
        result.waveY = state.waveY
        result.waveMystery = state.waveMystery
        result.waveMode = state.waveMode
        result.maximizeWaveColor = state.waveBrighten
        result.outerShape.x = state.outerBorderSize
        result.outerShapeColor = simd_clamp(
            state.outerBorderColor, SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1)
        )
        result.innerShape.x = state.innerBorderSize
        result.innerShapeColor = simd_clamp(
            state.innerBorderColor, SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1)
        )
        result.echoZoom = state.echoZoom
        result.echoAlpha = state.echoAlpha
        result.echoOrientation = state.echoOrientation
        result.waveDots = state.waveDots
        result.waveThick = state.waveThick
        result.waveAdditive = state.waveAdditive
        result.darkenCenter = state.darkenCenter
        result.gammaAdjustment = state.gamma
        result.textureWrap = state.wrap
        result.invertColors = state.invert
        result.brightenColors = state.brighten
        result.darkenColors = state.darken
        result.solarizeColors = state.solarize
        result.motionVectorX = state.motionVectorX
        result.motionVectorY = state.motionVectorY
        result.motionVectorDX = state.motionVectorDX
        result.motionVectorDY = state.motionVectorDY
        result.motionVectorLength = state.motionVectorLength
        result.motionVectorRed = state.motionVectorRed
        result.motionVectorGreen = state.motionVectorGreen
        result.motionVectorBlue = state.motionVectorBlue
        result.motionVectorAlpha = state.motionVectorAlpha
        result.meshX = state.meshX
        result.meshY = state.meshY
        result.pixelsX = state.pixelsX
        result.pixelsY = state.pixelsY
        result.aspectX = state.aspectX
        result.aspectY = state.aspectY
        result.blur1Min = state.blur1Min
        result.blur2Min = state.blur2Min
        result.blur3Min = state.blur3Min
        result.blur1Max = state.blur1Max
        result.blur2Max = state.blur2Max
        result.blur3Max = state.blur3Max
        result.blur1EdgeDarken = state.blur1EdgeDarken
        return result
    }

    func animated(
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float,
        registers: inout [Float],
        frameVariables: inout [String: Float],
        memory: ProjectMDExpressionMemory
    ) -> ProjectMDPreset {
        guard !frameEquations.isEmpty else { return self }
        var values: [ProjectMDFrameTarget: Float] = [
            .zoom: zoom, .rotation: rotation, .warp: warp, .decay: decay,
            .centerX: centerX, .centerY: centerY,
            .translateX: translateX, .translateY: translateY,
            .waveRed: tint.x, .waveGreen: tint.y, .waveBlue: tint.z,
            .waveAlpha: waveAlpha, .waveScale: waveScale,
            .waveX: waveX, .waveY: waveY, .waveMystery: waveMystery,
            .waveMode: waveMode, .waveBrighten: maximizeWaveColor,
            .ringFrequency: ringFrequency, .ringSpeed: ringSpeed,
            .orbitFrequency: orbitFrequency, .orbitSpeed: orbitSpeed,
            .echoAlpha: echoAlpha, .echoZoom: echoZoom,
            .motionVectorX: motionVectorX, .motionVectorY: motionVectorY,
            .motionVectorDX: motionVectorDX, .motionVectorDY: motionVectorDY,
            .motionVectorLength: motionVectorLength,
            .motionVectorRed: motionVectorRed, .motionVectorGreen: motionVectorGreen,
            .motionVectorBlue: motionVectorBlue, .motionVectorAlpha: motionVectorAlpha,
            .meshX: meshX, .meshY: meshY, .pixelsX: pixelsX, .pixelsY: pixelsY,
            .aspectX: aspectX, .aspectY: aspectY,
            .blur1Min: blur1Min, .blur2Min: blur2Min, .blur3Min: blur3Min,
            .blur1Max: blur1Max, .blur2Max: blur2Max, .blur3Max: blur3Max,
            .blur1EdgeDarken: blur1EdgeDarken
        ]
        for (name, value) in frameVariables {
            values[.variable(name)] = value
        }
        for index in 0..<min(registers.count, 8) {
            values[.register(index)] = registers[index]
        }
        let variables: [String: Float] = [
            "time": time, "bass": bass, "mid": mid, "treb": treble,
            "treble": treble, "frame": time * 60,
            // Keep these projectM relative values unflattened for the Swift
            // compatibility evaluator as well as for the native bridge.
            "vol": min(max((bass + mid + treble) / 3, 0), 8),
            "volume": min(max((bass + mid + treble) / 3, 0), 8),
            "beat": min(max(bass * 0.6 + mid * 0.3 + treble * 0.1, 0), 8),
            // Common MilkDrop environment values. Geometry dimensions are
            // intentionally bounded compatibility defaults for this 2D
            // renderer rather than claims about the source preset mesh.
            "fps": 60,
            "aspect": 1,
            "meshx": 32,
            "meshy": 24,
            "pixelsx": 1,
            "pixelsy": 1,
            "progress": 0
        ]
        for equation in frameEquations {
            let result = equation.expression.evaluate(variables: variables, fields: values, memory: memory)
            if let assignment = equation.memoryAssignment {
                let index = assignment.index.evaluate(variables: variables, fields: values, memory: memory)
                memory.write(global: assignment.isGlobal, index: index, value: result)
            } else {
                values[equation.target] = min(max(result, -8), 8)
            }
        }
        if registers.count < 8 {
            registers = Array(repeating: 0, count: 8)
        }
        for index in 0..<8 {
            registers[index] = values[.register(index)] ?? registers[index]
        }
        for equation in frameEquations {
            if case .variable(let name) = equation.target, equation.memoryAssignment == nil {
                frameVariables[name] = values[equation.target] ?? frameVariables[name] ?? 0
            }
        }
        var shapeValues: [ProjectMDShapeTarget: Float] = [:]
        func seedShape(_ index: Int, code: SIMD4<Float>, color: SIMD4<Float>, border: SIMD4<Float>) {
            let fields: [(ProjectMDShapeField, Float)] = [
                (.x, code.z), (.y, code.w), (.sides, code.y), (.alpha, color.w),
                (.red, color.x), (.green, color.y), (.blue, color.z),
                (.borderAlpha, border.w), (.borderRed, border.x),
                (.borderGreen, border.y), (.borderBlue, border.z)
            ]
            for (field, value) in fields {
                shapeValues[ProjectMDShapeTarget(shapeIndex: index, field: field)] = value
            }
        }
        seedShape(0, code: shapeCode, color: shapeCodeColor, border: shapeCodeBorder)
        seedShape(1, code: shapeCode1, color: shapeCode1Color, border: shapeCode1Border)
        for slot in shapeSlots where slot.index >= 2 {
            seedShape(slot.index, code: slot.geometry, color: slot.color, border: slot.border)
        }
        for equation in shapeEquations {
            let result = equation.expression.evaluate(variables: variables, fields: values, memory: memory)
            if let assignment = equation.memoryAssignment {
                let index = assignment.index.evaluate(variables: variables, fields: values, memory: memory)
                memory.write(global: assignment.isGlobal, index: index, value: result)
            } else if let target = equation.target {
                shapeValues[target] = min(max(result, -8), 8)
            }
        }
        var animatedPreset = self
        animatedPreset.zoom = values[.zoom] ?? zoom
        animatedPreset.rotation = values[.rotation] ?? rotation
        animatedPreset.decay = values[.decay] ?? decay
        animatedPreset.warp = values[.warp] ?? warp
        animatedPreset.ringFrequency = values[.ringFrequency] ?? ringFrequency
        animatedPreset.ringSpeed = values[.ringSpeed] ?? ringSpeed
        animatedPreset.orbitFrequency = values[.orbitFrequency] ?? orbitFrequency
        animatedPreset.orbitSpeed = values[.orbitSpeed] ?? orbitSpeed
        animatedPreset.centerX = values[.centerX] ?? centerX
        animatedPreset.centerY = values[.centerY] ?? centerY
        animatedPreset.translateX = values[.translateX] ?? translateX
        animatedPreset.translateY = values[.translateY] ?? translateY
        animatedPreset.tint = SIMD4<Float>(
            values[.waveRed] ?? tint.x, values[.waveGreen] ?? tint.y,
            values[.waveBlue] ?? tint.z, tint.w
        )
        animatedPreset.waveAlpha = values[.waveAlpha] ?? waveAlpha
        animatedPreset.waveScale = values[.waveScale] ?? waveScale
        animatedPreset.waveX = values[.waveX] ?? waveX
        animatedPreset.waveY = values[.waveY] ?? waveY
        animatedPreset.waveMystery = values[.waveMystery] ?? waveMystery
        animatedPreset.waveMode = values[.waveMode] ?? waveMode
        animatedPreset.maximizeWaveColor = values[.waveBrighten] ?? maximizeWaveColor
        animatedPreset.motionVectorX = values[.motionVectorX] ?? motionVectorX
        animatedPreset.motionVectorY = values[.motionVectorY] ?? motionVectorY
        animatedPreset.motionVectorDX = values[.motionVectorDX] ?? motionVectorDX
        animatedPreset.motionVectorDY = values[.motionVectorDY] ?? motionVectorDY
        animatedPreset.motionVectorLength = values[.motionVectorLength] ?? motionVectorLength
        animatedPreset.motionVectorRed = values[.motionVectorRed] ?? motionVectorRed
        animatedPreset.motionVectorGreen = values[.motionVectorGreen] ?? motionVectorGreen
        animatedPreset.motionVectorBlue = values[.motionVectorBlue] ?? motionVectorBlue
        animatedPreset.motionVectorAlpha = values[.motionVectorAlpha] ?? motionVectorAlpha
        animatedPreset.meshX = values[.meshX] ?? meshX
        animatedPreset.meshY = values[.meshY] ?? meshY
        animatedPreset.pixelsX = values[.pixelsX] ?? pixelsX
        animatedPreset.pixelsY = values[.pixelsY] ?? pixelsY
        animatedPreset.aspectX = values[.aspectX] ?? aspectX
        animatedPreset.aspectY = values[.aspectY] ?? aspectY
        animatedPreset.blur1Min = values[.blur1Min] ?? blur1Min
        animatedPreset.blur2Min = values[.blur2Min] ?? blur2Min
        animatedPreset.blur3Min = values[.blur3Min] ?? blur3Min
        animatedPreset.blur1Max = values[.blur1Max] ?? blur1Max
        animatedPreset.blur2Max = values[.blur2Max] ?? blur2Max
        animatedPreset.blur3Max = values[.blur3Max] ?? blur3Max
        animatedPreset.blur1EdgeDarken = values[.blur1EdgeDarken] ?? blur1EdgeDarken
        animatedPreset.echoAlpha = values[.echoAlpha] ?? echoAlpha
        animatedPreset.echoZoom = values[.echoZoom] ?? echoZoom
        func shapeValue(_ index: Int, _ field: ProjectMDShapeField, _ fallback: Float) -> Float {
            shapeValues[ProjectMDShapeTarget(shapeIndex: index, field: field)] ?? fallback
        }
        let shape0Color = SIMD4<Float>(
            shapeValue(0, .red, shapeCodeColor.x), shapeValue(0, .green, shapeCodeColor.y),
            shapeValue(0, .blue, shapeCodeColor.z), shapeValue(0, .alpha, shapeCodeColor.w)
        )
        let shape0Border = SIMD4<Float>(
            shapeValue(0, .borderRed, shapeCodeBorder.x), shapeValue(0, .borderGreen, shapeCodeBorder.y),
            shapeValue(0, .borderBlue, shapeCodeBorder.z), shapeValue(0, .borderAlpha, shapeCodeBorder.w)
        )
        animatedPreset.shapeCode = SIMD4<Float>(
            shapeCode.x, min(max(shapeValue(0, .sides, shapeCode.y), 3), 100),
            min(max(shapeValue(0, .x, shapeCode.z), 0), 1), min(max(shapeValue(0, .y, shapeCode.w), 0), 1)
        )
        animatedPreset.shapeCodeColor = simd_clamp(shape0Color, SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1))
        animatedPreset.shapeCodeBorder = simd_clamp(shape0Border, SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1))
        let shape1Color = SIMD4<Float>(
            shapeValue(1, .red, shapeCode1Color.x), shapeValue(1, .green, shapeCode1Color.y),
            shapeValue(1, .blue, shapeCode1Color.z), shapeValue(1, .alpha, shapeCode1Color.w)
        )
        let shape1Border = SIMD4<Float>(
            shapeValue(1, .borderRed, shapeCode1Border.x), shapeValue(1, .borderGreen, shapeCode1Border.y),
            shapeValue(1, .borderBlue, shapeCode1Border.z), shapeValue(1, .borderAlpha, shapeCode1Border.w)
        )
        animatedPreset.shapeCode1 = SIMD4<Float>(
            shapeCode1.x, min(max(shapeValue(1, .sides, shapeCode1.y), 3), 100),
            min(max(shapeValue(1, .x, shapeCode1.z), 0), 1), min(max(shapeValue(1, .y, shapeCode1.w), 0), 1)
        )
        animatedPreset.shapeCode1Color = simd_clamp(shape1Color, SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1))
        animatedPreset.shapeCode1Border = simd_clamp(shape1Border, SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1))
        if animatedPreset.shapeSlots.count < 4 {
            animatedPreset.shapeSlots = (0..<4).map { ProjectMDShapeSlot(index: $0) }
        }
        animatedPreset.shapeSlots[0].geometry = animatedPreset.shapeCode
        animatedPreset.shapeSlots[0].color = animatedPreset.shapeCodeColor
        animatedPreset.shapeSlots[0].border = animatedPreset.shapeCodeBorder
        animatedPreset.shapeSlots[1].geometry = animatedPreset.shapeCode1
        animatedPreset.shapeSlots[1].color = animatedPreset.shapeCode1Color
        animatedPreset.shapeSlots[1].border = animatedPreset.shapeCode1Border
        for index in 2..<4 {
            let base = shapeSlots.count > index ? shapeSlots[index] : ProjectMDShapeSlot(index: index)
            var slot = animatedPreset.shapeSlots[index]
            slot.geometry = SIMD4<Float>(
                base.geometry.x,
                min(max(shapeValue(index, .sides, base.geometry.y), 3), 100),
                min(max(shapeValue(index, .x, base.geometry.z), 0), 1),
                min(max(shapeValue(index, .y, base.geometry.w), 0), 1)
            )
            slot.color = simd_clamp(SIMD4<Float>(
                shapeValue(index, .red, base.color.x), shapeValue(index, .green, base.color.y),
                shapeValue(index, .blue, base.color.z), shapeValue(index, .alpha, base.color.w)
            ), SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1))
            slot.border = simd_clamp(SIMD4<Float>(
                shapeValue(index, .borderRed, base.border.x), shapeValue(index, .borderGreen, base.border.y),
                shapeValue(index, .borderBlue, base.border.z), shapeValue(index, .borderAlpha, base.border.w)
            ), SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1))
            animatedPreset.shapeSlots[index] = slot
        }
        return animatedPreset
    }
}

struct ProjectMDFrameUniforms {
    var timing: SIMD4<Float>
    var motion: SIMD4<Float>
    var pattern: SIMD4<Float>
    var tint: SIMD4<Float>
    var family: SIMD4<Float>
}

struct ProjectMDMilkdropFrameUniforms {
    var timeAudio: SIMD4<Float>
    var attenuatedAudio: SIMD4<Float>
    var motion: SIMD4<Float>
    var center: SIMD4<Float>
    var color: SIMD4<Float>
    var wave: SIMD4<Float>
    var stages: SIMD4<Float>
    var pattern: SIMD4<Float>
    var options: SIMD4<Float>
    var innerShape: SIMD4<Float>
    var innerShapeColor: SIMD4<Float>
    var outerShape: SIMD4<Float>
    var outerShapeColor: SIMD4<Float>
    var shapeCode: SIMD4<Float>
    var shapeCodeColor: SIMD4<Float>
    var shapeCodeBorder: SIMD4<Float>
    var shapeCode1: SIMD4<Float>
    var shapeCode1Color: SIMD4<Float>
    var shapeCode1Border: SIMD4<Float>
    var shapeInstances: SIMD4<Float>
    var specials: SIMD4<Float>
    var effects: SIMD4<Float>
    var effects2: SIMD4<Float>
    var modulation: SIMD4<Float>
    var waveRanges: SIMD4<Float>
    var geometry: SIMD4<Float>
    var wavecode: SIMD4<Float>
    var wavecode1: SIMD4<Float>
    var wavecode2: SIMD4<Float>
    var wavecodeColor: SIMD4<Float>
    var wavecodePosition: SIMD4<Float>
    var wavecodeSeparation: SIMD4<Float>
    var advanced: SIMD4<Float>
    var style: SIMD4<Float>
    var family: SIMD4<Float>
    var registers0: SIMD4<Float>
    var registers1: SIMD4<Float>
    var registers2: SIMD4<Float>
    var registers3: SIMD4<Float>
    var registers4: SIMD4<Float>
    var registers5: SIMD4<Float>
    var registers6: SIMD4<Float>
    var registers7: SIMD4<Float>
    var textureInput: SIMD4<Float>
    var frameExtras: SIMD4<Float>
    var motionVectors: SIMD4<Float>
    var motionVectorColor: SIMD4<Float>
    var blur1: SIMD4<Float>
    var blur2: SIMD4<Float>
    var blur3: SIMD4<Float>
    // x/y are direct aspect; z/w are their inverses.  Keeping this at the
    // end preserves the ABI of the existing translated stages while allowing
    // the semantic Metal warp vertex stage to consume the live RenderContext.
    var renderContext: SIMD4<Float>
    // When set, the CPU emits projectM's exact built-in waveform geometry and
    // the fullscreen waveform shader suppresses its procedural approximation.
    var builtInWaveformGeometry: Float
    var warpAnimSpeed: Float
}

enum ProjectMDFrameTarget: Hashable {
    case zoom, rotation, warp, decay, centerX, centerY, translateX, translateY
    case waveRed, waveGreen, waveBlue, waveAlpha, waveScale, waveX, waveY, waveMystery
    case waveMode, waveBrighten
    case ringFrequency, ringSpeed, orbitFrequency, orbitSpeed, echoAlpha, echoZoom
    case motionVectorX, motionVectorY, motionVectorDX, motionVectorDY, motionVectorLength
    case motionVectorRed, motionVectorGreen, motionVectorBlue, motionVectorAlpha
    case meshX, meshY, pixelsX, pixelsY, aspectX, aspectY
    case blur1Min, blur2Min, blur3Min, blur1Max, blur2Max, blur3Max, blur1EdgeDarken
    case register(Int)
    case variable(String)

    init?(name: String) {
        switch name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "zoom", "fzoom": self = .zoom
        case "rot", "rotation", "frotation": self = .rotation
        case "warp": self = .warp
        case "fdecay", "decay": self = .decay
        case "cx", "center_x", "fcenterx": self = .centerX
        case "cy", "center_y", "fcentery": self = .centerY
        case "dx", "translate_x", "fvideoechox": self = .translateX
        case "dy", "translate_y", "fvideoechoy": self = .translateY
        case "wave_r": self = .waveRed
        case "wave_g": self = .waveGreen
        case "wave_b": self = .waveBlue
        case "wave_a", "wave_alpha", "fwavealpha": self = .waveAlpha
        case "wave_scale", "fwave_scale": self = .waveScale
        case "wave_x", "fwavex": self = .waveX
        case "wave_y", "fwavey": self = .waveY
        case "wave_mystery", "fwaveparam": self = .waveMystery
        case "wave_mode": self = .waveMode
        case "wave_brighten": self = .waveBrighten
        case "ring_frequency": self = .ringFrequency
        case "ring_speed": self = .ringSpeed
        case "orbit_frequency": self = .orbitFrequency
        case "orbit_speed": self = .orbitSpeed
        case "echo_alpha", "fvideoechoalpha": self = .echoAlpha
        case "echo_zoom", "fvideoechozoom": self = .echoZoom
        case "mv_x": self = .motionVectorX
        case "mv_y": self = .motionVectorY
        case "mv_dx": self = .motionVectorDX
        case "mv_dy": self = .motionVectorDY
        case "mv_l": self = .motionVectorLength
        case "mv_r": self = .motionVectorRed
        case "mv_g": self = .motionVectorGreen
        case "mv_b": self = .motionVectorBlue
        case "mv_a": self = .motionVectorAlpha
        case "meshx": self = .meshX
        case "meshy": self = .meshY
        case "pixelsx": self = .pixelsX
        case "pixelsy": self = .pixelsY
        case "aspectx": self = .aspectX
        case "aspecty": self = .aspectY
        case "blur1_min": self = .blur1Min
        case "blur2_min": self = .blur2Min
        case "blur3_min": self = .blur3Min
        case "blur1_max": self = .blur1Max
        case "blur2_max": self = .blur2Max
        case "blur3_max": self = .blur3Max
        case "blur1_edge_darken": self = .blur1EdgeDarken
        case "q1": self = .register(0)
        case "q2": self = .register(1)
        case "q3": self = .register(2)
        case "q4": self = .register(3)
        case "q5": self = .register(4)
        case "q6": self = .register(5)
        case "q7": self = .register(6)
        case "q8": self = .register(7)
        default: self = .variable(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        }
    }
}

struct ProjectMDFrameEquation {
    let source: String
    let target: ProjectMDFrameTarget
    let expression: ProjectMDExpression
    let memoryAssignment: ProjectMDMemoryAssignment?

    init?(source: String) {
        let parts = source.split(separator: "=", maxSplits: 1).map(String.init)
        guard parts.count == 2, let target = ProjectMDFrameTarget(name: parts[0]),
              let expression = ProjectMDExpression(source: parts[1]) else { return nil }
        self.source = source
        self.target = target
        self.expression = expression
        self.memoryAssignment = ProjectMDMemoryAssignment(source: parts[0])
    }

    static func parseMany(source: String) -> [ProjectMDFrameEquation] {
        source.split(omittingEmptySubsequences: true, whereSeparator: { $0 == ";" || $0.isNewline })
            .compactMap { ProjectMDFrameEquation(source: String($0)) }
    }
}

struct ProjectMDWaveEquation {
    let target: String
    let expression: ProjectMDExpression

    init?(source: String) {
        let parts = source.split(separator: "=", maxSplits: 1).map(String.init)
        guard parts.count == 2,
              !parts[0].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let expression = ProjectMDExpression(source: parts[1]) else { return nil }
        target = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.expression = expression
    }

    static func parseMany(source: String) -> [ProjectMDWaveEquation] {
        source.split(omittingEmptySubsequences: true, whereSeparator: { $0 == ";" || $0.isNewline })
            .compactMap { ProjectMDWaveEquation(source: String($0)) }
    }
}

enum ProjectMDShapeField: Hashable {
    case x, y, sides, alpha, red, green, blue, borderAlpha, borderRed, borderGreen, borderBlue
}

struct ProjectMDMemoryAssignment {
    let isGlobal: Bool
    let index: ProjectMDExpression

    init?(source: String) {
        let normalized = source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let functionName: String
        if normalized.hasPrefix("megabuf(") {
            functionName = "megabuf"
        } else if normalized.hasPrefix("gmegabuf(") {
            functionName = "gmegabuf"
        } else {
            return nil
        }
        guard normalized.hasSuffix(")"),
              normalized.count > functionName.count + 2 else { return nil }
        let start = normalized.index(normalized.startIndex, offsetBy: functionName.count + 1)
        let end = normalized.index(before: normalized.endIndex)
        guard start < end,
              let index = ProjectMDExpression(source: String(normalized[start..<end])) else { return nil }
        self.isGlobal = functionName == "gmegabuf"
        self.index = index
    }
}

struct ProjectMDShapeTarget: Hashable {
    let shapeIndex: Int
    let field: ProjectMDShapeField

    init(shapeIndex: Int, field: ProjectMDShapeField) {
        self.shapeIndex = shapeIndex
        self.field = field
    }

    init?(shapeIndex: Int, name: String) {
        self.shapeIndex = shapeIndex
        switch name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "x": field = .x
        case "y": field = .y
        case "sides", "num_sides": field = .sides
        case "a", "alpha": field = .alpha
        case "r": field = .red
        case "g": field = .green
        case "b": field = .blue
        case "border_a", "border_alpha": field = .borderAlpha
        case "border_r": field = .borderRed
        case "border_g": field = .borderGreen
        case "border_b": field = .borderBlue
        default: return nil
        }
    }
}

struct ProjectMDShapeEquation {
    let target: ProjectMDShapeTarget?
    let expression: ProjectMDExpression
    let memoryAssignment: ProjectMDMemoryAssignment?

    init?(shapeIndex: Int, source: String) {
        let parts = source.split(separator: "=", maxSplits: 1).map(String.init)
        guard parts.count == 2,
              let expression = ProjectMDExpression(source: parts[1]) else { return nil }
        let memoryAssignment = ProjectMDMemoryAssignment(source: parts[0])
        guard memoryAssignment != nil || ProjectMDShapeTarget(shapeIndex: shapeIndex, name: parts[0]) != nil else { return nil }
        self.target = ProjectMDShapeTarget(shapeIndex: shapeIndex, name: parts[0])
        self.memoryAssignment = memoryAssignment
        self.expression = expression
    }

    static func parseMany(shapeIndex: Int, source: String) -> [ProjectMDShapeEquation] {
        source.split(omittingEmptySubsequences: true, whereSeparator: { $0 == ";" || $0.isNewline })
            .compactMap { ProjectMDShapeEquation(shapeIndex: shapeIndex, source: String($0)) }
    }
}

struct ProjectMDPixelEquation {
    let key: String
    let source: String
    let expression: ProjectMDExpression?

    init?(key: String, source: String) {
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.key = key
        self.source = source
        // Legacy fixtures sometimes store a single scalar expression. Keep
        // that parsed form as a fallback, while multi-assignment MilkDrop
        // blocks are owned by projectM-Eval through projectMPerPixelSource.
        self.expression = ProjectMDExpression(source: source)
    }
}

struct ProjectMDExpression {
    private let root: ProjectMDExpressionNode

    init?(source: String) {
        var parser = ProjectMDExpressionParser(source: source)
        guard let root = parser.parse(), parser.isAtEnd else { return nil }
        self.root = root
    }

    func evaluate(
        variables: [String: Float],
        fields: [ProjectMDFrameTarget: Float],
        memory: ProjectMDExpressionMemory? = nil
    ) -> Float {
        root.evaluate(variables: variables, fields: fields, memory: memory)
    }
}

/// Bounded persistent storage for MilkDrop's megabuf/gmegabuf functions.
/// The renderer currently needs only a small compatibility window; keeping it
/// finite prevents malformed presets from turning equation evaluation into an
/// unbounded allocation or an unsafe memory access.
final class ProjectMDExpressionMemory {
    private static let capacity = 4096
    private var local = Array(repeating: Float(0), count: capacity)
    private var global = Array(repeating: Float(0), count: capacity)

    func reset() {
        local = Array(repeating: 0, count: Self.capacity)
        global = Array(repeating: 0, count: Self.capacity)
    }

    func read(global: Bool, index: Float) -> Float {
        let offset = min(max(Int(index.rounded()), 0), Self.capacity - 1)
        return (global ? self.global : local)[offset]
    }

    func write(global: Bool, index: Float, value: Float) {
        let offset = min(max(Int(index.rounded()), 0), Self.capacity - 1)
        if global {
            self.global[offset] = min(max(value, -8), 8)
        } else {
            local[offset] = min(max(value, -8), 8)
        }
    }
}

private indirect enum ProjectMDExpressionNode {
    case number(Float)
    case variable(String)
    case unary(String, ProjectMDExpressionNode)
    case binary(String, ProjectMDExpressionNode, ProjectMDExpressionNode)
    case function(String, [ProjectMDExpressionNode])

    func evaluate(
        variables: [String: Float],
        fields: [ProjectMDFrameTarget: Float],
        memory: ProjectMDExpressionMemory?
    ) -> Float {
        switch self {
        case .number(let value): return value
        case .variable(let name):
            if let value = variables[name] { return value }
            if let target = ProjectMDFrameTarget(name: name) { return fields[target] ?? 0 }
            if name == "pi" { return .pi }
            if name == "e" { return exp(1) }
            return 0
        case .unary(let op, let value):
            let result = value.evaluate(variables: variables, fields: fields, memory: memory)
            switch op {
            case "-": return -result
            case "!": return result == 0 ? 1 : 0
            default: return result
            }
        case .binary(let op, let left, let right):
            let lhs = left.evaluate(variables: variables, fields: fields, memory: memory)
            let rhs = right.evaluate(variables: variables, fields: fields, memory: memory)
            switch op {
            case "+": return lhs + rhs
            case "-": return lhs - rhs
            case "*": return lhs * rhs
            case "/": return abs(rhs) < 0.00001 ? lhs : lhs / rhs
            case "%": return abs(rhs) < 0.00001 ? 0 : lhs.truncatingRemainder(dividingBy: rhs)
            case "^": return pow(lhs, rhs)
            case "<": return lhs < rhs ? 1 : 0
            case ">": return lhs > rhs ? 1 : 0
            case "=": return abs(lhs - rhs) < 0.00001 ? 1 : 0
            case "!=": return abs(lhs - rhs) >= 0.00001 ? 1 : 0
            case "<=": return lhs <= rhs ? 1 : 0
            case ">=": return lhs >= rhs ? 1 : 0
            case "&&": return lhs != 0 && rhs != 0 ? 1 : 0
            case "||": return lhs != 0 || rhs != 0 ? 1 : 0
            default: return lhs
            }
        case .function(let name, let values):
            let arguments = values.map { $0.evaluate(variables: variables, fields: fields, memory: memory) }
            let argument = arguments.first ?? 0
            switch name {
            case "megabuf": return memory?.read(global: false, index: argument) ?? 0
            case "gmegabuf": return memory?.read(global: true, index: argument) ?? 0
            case "sin": return sin(argument)
            case "cos": return cos(argument)
            case "abs": return abs(argument)
            case "tan": return tan(argument)
            case "asin": return asin(argument)
            case "acos": return acos(argument)
            case "atan": return atan(argument)
            case "sqrt": return sqrt(max(argument, 0))
            case "floor": return floor(argument)
            case "ceil": return ceil(argument)
            case "exp": return exp(argument)
            case "log": return argument > 0 ? log(argument) : 0
            case "min": return arguments.min() ?? 0
            case "max": return arguments.max() ?? 0
            case "pow": return arguments.count > 1 ? pow(arguments[0], arguments[1]) : argument
            case "atan2": return arguments.count > 1 ? atan2(arguments[0], arguments[1]) : atan(argument)
            case "clamp": return arguments.count > 2 ? min(max(arguments[0], arguments[1]), arguments[2]) : argument
            case "if": return arguments.count > 2 ? (arguments[0] != 0 ? arguments[1] : arguments[2]) : argument
            case "sign": return argument < 0 ? -1 : (argument > 0 ? 1 : 0)
            case "mod": return arguments.count > 1 && abs(arguments[1]) >= 0.00001
                ? arguments[0].truncatingRemainder(dividingBy: arguments[1]) : 0
            case "lerp": return arguments.count > 2
                ? arguments[0] + (arguments[1] - arguments[0]) * arguments[2] : argument
            case "step": return arguments.count > 1 ? (arguments[1] >= arguments[0] ? 1 : 0) : argument
            case "above": return arguments.count > 1 && arguments[0] > arguments[1] ? 1 : 0
            case "below": return arguments.count > 1 && arguments[0] < arguments[1] ? 1 : 0
            case "equal": return arguments.count > 1 && abs(arguments[0] - arguments[1]) < 0.00001 ? 1 : 0
            default: return argument
            }
        }
    }
}

private struct ProjectMDExpressionParser {
    private enum Token { case number(Float), identifier(String), op(String), left, right, comma }
    private let tokens: [Token]
    private var index = 0

    var isAtEnd: Bool { index == tokens.count }

    init(source: String) {
        var output: [Token] = []
        let chars = Array(source.lowercased())
        var position = 0
        while position < chars.count {
            let character = chars[position]
            if character.isWhitespace { position += 1; continue }
            if character.isNumber || character == "." {
                let start = position
                position += 1
                while position < chars.count && (chars[position].isNumber || chars[position] == ".") { position += 1 }
                if let value = Float(String(chars[start..<position])) { output.append(.number(value)) }
                continue
            }
            if character.isLetter || character == "_" {
                let start = position
                position += 1
                while position < chars.count && (chars[position].isLetter || chars[position].isNumber || chars[position] == "_") { position += 1 }
                output.append(.identifier(String(chars[start..<position])))
                continue
            }
            if position + 1 < chars.count {
                let pair = String([character, chars[position + 1]])
                if ["&&", "||", "!=", "<=", ">="].contains(pair) {
                    output.append(.op(pair))
                    position += 2
                    continue
                }
            }
            if "+-*/%^<>=!".contains(character) { output.append(.op(String(character))) }
            else if character == "(" { output.append(.left) }
            else if character == ")" { output.append(.right) }
            else if character == "," { output.append(.comma) }
            position += 1
        }
        tokens = output
    }

    mutating func parse() -> ProjectMDExpressionNode? { parseLogicalOr() }

    private mutating func parseLogicalOr() -> ProjectMDExpressionNode? {
        guard var node = parseLogicalAnd() else { return nil }
        while let op = matchOperator(["||"]) {
            guard let rhs = parseLogicalAnd() else { return nil }
            node = .binary(op, node, rhs)
        }
        return node
    }

    private mutating func parseLogicalAnd() -> ProjectMDExpressionNode? {
        guard var node = parseComparison() else { return nil }
        while let op = matchOperator(["&&"]) {
            guard let rhs = parseComparison() else { return nil }
            node = .binary(op, node, rhs)
        }
        return node
    }

    private mutating func parseComparison() -> ProjectMDExpressionNode? {
        guard var node = parseAdditive() else { return nil }
        while let op = matchOperator(["<", ">", "=", "!=", "<=", ">="]) {
            guard let rhs = parseAdditive() else { return nil }
            node = .binary(op, node, rhs)
        }
        return node
    }

    private mutating func parseAdditive() -> ProjectMDExpressionNode? {
        guard var node = parseMultiplicative() else { return nil }
        while let op = matchOperator(["+", "-"]) {
            guard let rhs = parseMultiplicative() else { return nil }
            node = .binary(op, node, rhs)
        }
        return node
    }

    private mutating func parseMultiplicative() -> ProjectMDExpressionNode? {
        guard var node = parseUnary() else { return nil }
        while let op = matchOperator(["*", "/", "%", "^"]) {
            guard let rhs = parseUnary() else { return nil }
            node = .binary(op, node, rhs)
        }
        return node
    }

    private mutating func parseUnary() -> ProjectMDExpressionNode? {
        if let op = matchOperator(["+", "-", "!"]) {
            guard let value = parseUnary() else { return nil }
            return .unary(op, value)
        }
        return parsePrimary()
    }

    private mutating func parsePrimary() -> ProjectMDExpressionNode? {
        guard index < tokens.count else { return nil }
        let token = tokens[index]
        index += 1
        switch token {
        case .number(let value): return .number(value)
        case .identifier(let name):
            if index < tokens.count, case .left = tokens[index] {
                index += 1
                var arguments: [ProjectMDExpressionNode] = []
                if index < tokens.count, case .right = tokens[index] {
                    index += 1
                    return .function(name, arguments)
                }
                while let value = parseLogicalOr() {
                    arguments.append(value)
                    if index < tokens.count, case .comma = tokens[index] {
                        index += 1
                        continue
                    }
                    guard index < tokens.count, case .right = tokens[index] else { return nil }
                    index += 1
                    return .function(name, arguments)
                }
                return nil
            }
            return .variable(name)
        case .left:
            guard let value = parseLogicalOr(), index < tokens.count, case .right = tokens[index] else { return nil }
            index += 1
            return value
        default: return nil
        }
    }

    private mutating func matchOperator(_ expected: [String]) -> String? {
        guard index < tokens.count, case .op(let op) = tokens[index], expected.contains(op) else { return nil }
        index += 1
        return op
    }
}
