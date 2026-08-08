import Foundation
import simd

/// Original, bundled renderer parameters. This is a Metal adaptation fixture,
/// not a third-party MilkDrop preset or a claim of projectM preset support.
struct ProjectMDPreset {
    let identifier: String
    let displayName: String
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
    let waveAdditive: Float
    let waveDots: Float
    let waveThick: Float
    let waveSpectrum: Float
    let innerShape: SIMD4<Float>
    let innerShapeColor: SIMD4<Float>
    let outerShape: SIMD4<Float>
    let outerShapeColor: SIMD4<Float>
    var shapeCode: SIMD4<Float>
    var shapeCodeColor: SIMD4<Float>
    var shapeCodeBorder: SIMD4<Float>
    var shapeCode1: SIMD4<Float>
    var shapeCode1Color: SIMD4<Float>
    var shapeCode1Border: SIMD4<Float>
    let shapeInstances: SIMD4<Float>
    let darkenCenter: Float
    let motionVectors: Float
    let redBlueStereo: Float
    let textureWrap: Float
    let invertColors: Float
    let solarizeColors: Float
    let blurFeedback: Float
    let brightenColors: Float
    let darkenColors: Float
    let mirrorFeedback: Float
    let echoOrientation: Float
    let waveMode: Float
    let modWaveAlphaByVolume: Float
    let modWaveScaleByVolume: Float
    let modWaveAlphaStart: Float
    let modWaveAlphaEnd: Float
    let modWaveScaleStart: Float
    let modWaveScaleEnd: Float
    let zoomExponent: Float
    let waveSmoothing: Float
    let scaleX: Float
    let scaleY: Float
    let warpScale: Float
    let gammaAdjustment: Float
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
    let maximizeWaveColor: Float
    let waveCodeMode: Float
    let waveCodeSamples: Float
    let waveCode0Separation: Float
    let waveCode1Separation: Float
    let waveCode2Separation: Float
    let compositeMode: Float
    let shaderMode: Float
    let perPointWarp: Float
    let perPixelWarp: Float
    let styleMode: Float
    var echoAlpha: Float
    var echoZoom: Float
    let frameEquations: [ProjectMDFrameEquation]
    let waveEquations: [ProjectMDWaveEquation]
    let shapeEquations: [ProjectMDShapeEquation]
    let shapeInitSources: [String]
    let shapePerFrameSources: [String]
    let pixelEquations: [ProjectMDPixelEquation]
    let vertexEquations: [ProjectMDPixelEquation]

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
        perPointWarp: Float = 0,
        perPixelWarp: Float = 0,
        styleMode: Float = 0,
        echoAlpha: Float = 0.0,
        echoZoom: Float = 1.0,
        frameEquations: [ProjectMDFrameEquation] = [],
        waveEquations: [ProjectMDWaveEquation] = [],
        shapeEquations: [ProjectMDShapeEquation] = [],
        shapeInitSources: [String] = [],
        shapePerFrameSources: [String] = [],
        pixelEquations: [ProjectMDPixelEquation] = [],
        vertexEquations: [ProjectMDPixelEquation] = []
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
        self.perPointWarp = perPointWarp
        self.perPixelWarp = perPixelWarp
        self.styleMode = styleMode
        self.echoAlpha = echoAlpha
        self.echoZoom = echoZoom
        self.frameEquations = frameEquations
        self.waveEquations = waveEquations
        self.shapeEquations = shapeEquations
        self.shapeInitSources = shapeInitSources
        self.shapePerFrameSources = shapePerFrameSources
        self.pixelEquations = pixelEquations
        self.vertexEquations = vertexEquations
    }

    init(values: [String: String], fallback: ProjectMDPreset) {
        func firstValue(_ keys: [String]) -> String? {
            keys.lazy.compactMap { values[$0] }.first
        }
        func number(_ key: String, _ defaultValue: Float) -> Float {
            values[key].flatMap(Float.init) ?? defaultValue
        }
        func aliasedNumber(_ defaultValue: Float, _ keys: String...) -> Float {
            firstValue(keys).flatMap(Float.init) ?? defaultValue
        }
        func flag(_ defaultValue: Float, _ keys: String...) -> Float {
            guard let raw = firstValue(keys)?.lowercased() else { return defaultValue }
            return ["1", "true", "yes", "on"].contains(raw) ? 1 : 0
        }
        identifier = values["identifier"] ?? fallback.identifier
        displayName = values["display_name"] ?? fallback.displayName
        version = values["version"].flatMap(Int.init) ?? fallback.version
        zoom = aliasedNumber(fallback.zoom, "zoom")
        rotation = aliasedNumber(fallback.rotation, "rotation", "rot")
        decay = aliasedNumber(fallback.decay, "decay", "fDecay", "fdecay")
        warp = aliasedNumber(fallback.warp, "warp")
        waveAlpha = aliasedNumber(fallback.waveAlpha, "wave_alpha", "fWaveAlpha")
        waveScale = aliasedNumber(fallback.waveScale, "wave_scale", "fWaveScale")
        waveX = aliasedNumber(fallback.waveX, "wave_x", "fWaveX")
        waveY = aliasedNumber(fallback.waveY, "wave_y", "fWaveY")
        waveAdditive = flag(fallback.waveAdditive, "bAdditive", "bAdditiveWaves", "wave_additive")
        waveDots = flag(fallback.waveDots, "bUseDots", "bWaveDots", "wave_dots")
        waveThick = flag(fallback.waveThick, "bDrawThick", "bWaveThick", "wave_thick")
        waveSpectrum = flag(fallback.waveSpectrum, "bSpectrum", "wave_spectrum")
        innerShape = SIMD4<Float>(
            aliasedNumber(fallback.innerShape.x, "ib_size", "inner_shape_size"),
            aliasedNumber(fallback.innerShape.y, "ib_a", "inner_shape_alpha"),
            0, 0
        )
        innerShapeColor = SIMD4<Float>(
            aliasedNumber(fallback.innerShapeColor.x, "ib_r", "inner_shape_r"),
            aliasedNumber(fallback.innerShapeColor.y, "ib_g", "inner_shape_g"),
            aliasedNumber(fallback.innerShapeColor.z, "ib_b", "inner_shape_b"),
            0
        )
        outerShape = SIMD4<Float>(
            aliasedNumber(fallback.outerShape.x, "ob_size", "outer_shape_size"),
            aliasedNumber(fallback.outerShape.y, "ob_a", "outer_shape_alpha"),
            0, 0
        )
        outerShapeColor = SIMD4<Float>(
            aliasedNumber(fallback.outerShapeColor.x, "ob_r", "outer_shape_r"),
            aliasedNumber(fallback.outerShapeColor.y, "ob_g", "outer_shape_g"),
            aliasedNumber(fallback.outerShapeColor.z, "ob_b", "outer_shape_b"),
            0
        )
        shapeCode = SIMD4<Float>(
            flag(fallback.shapeCode.x, "shapecode_0_enabled"),
            min(max(aliasedNumber(fallback.shapeCode.y, "shapecode_0_sides"), 3), 100),
            min(max(aliasedNumber(fallback.shapeCode.z, "shapecode_0_x"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCode.w, "shapecode_0_y"), 0), 1)
        )
        shapeCodeColor = SIMD4<Float>(
            min(max(aliasedNumber(fallback.shapeCodeColor.x, "shapecode_0_r"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCodeColor.y, "shapecode_0_g"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCodeColor.z, "shapecode_0_b"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCodeColor.w, "shapecode_0_a"), 0), 1)
        )
        shapeCodeBorder = SIMD4<Float>(
            min(max(aliasedNumber(fallback.shapeCodeBorder.x, "shapecode_0_border_r"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCodeBorder.y, "shapecode_0_border_g"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCodeBorder.z, "shapecode_0_border_b"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCodeBorder.w, "shapecode_0_border_a"), 0), 1)
        )
        shapeCode1 = SIMD4<Float>(
            max(flag(fallback.shapeCode1.x, "shapecode_1_enabled"),
                aliasedNumber(0, "shapecode_1_num_inst") > 0 ? 1 : 0),
            min(max(aliasedNumber(fallback.shapeCode1.y, "shapecode_1_sides"), 3), 100),
            min(max(aliasedNumber(fallback.shapeCode1.z, "shapecode_1_x"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCode1.w, "shapecode_1_y"), 0), 1)
        )
        shapeCode1Color = SIMD4<Float>(
            min(max(aliasedNumber(fallback.shapeCode1Color.x, "shapecode_1_r"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCode1Color.y, "shapecode_1_g"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCode1Color.z, "shapecode_1_b"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCode1Color.w, "shapecode_1_a"), 0), 1)
        )
        shapeCode1Border = SIMD4<Float>(
            min(max(aliasedNumber(fallback.shapeCode1Border.x, "shapecode_1_border_r"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCode1Border.y, "shapecode_1_border_g"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCode1Border.z, "shapecode_1_border_b"), 0), 1),
            min(max(aliasedNumber(fallback.shapeCode1Border.w, "shapecode_1_border_a"), 0), 1)
        )
        shapeInstances = SIMD4<Float>(
            min(max(aliasedNumber(fallback.shapeInstances.x, "shapecode_0_num_inst"), 1), 4096),
            min(max(aliasedNumber(fallback.shapeInstances.y, "shapecode_1_num_inst"), 1), 4096),
            min(max(aliasedNumber(fallback.shapeInstances.z, "shapecode_0_rad"), 0.01), 0.4),
            min(max(aliasedNumber(fallback.shapeInstances.w, "shapecode_1_rad"), 0.01), 0.5)
        )
        darkenCenter = flag(fallback.darkenCenter, "bDarkenCenter", "darken_center")
        let importedMotionVectorStrength = values["nMotionVectorsX"].flatMap(Float.init)
            .map { min(max($0 / 64, 0), 1) }
        motionVectors = max(
            flag(fallback.motionVectors, "bMotionVectors", "motion_vectors"),
            importedMotionVectorStrength ?? 0
        )
        redBlueStereo = flag(fallback.redBlueStereo, "bRedBlueStereo", "red_blue_stereo")
        textureWrap = flag(fallback.textureWrap, "bTexWrap", "texture_wrap")
        invertColors = flag(fallback.invertColors, "bInvert", "invert_colors")
        solarizeColors = flag(fallback.solarizeColors, "bSolarize", "solarize_colors")
        blurFeedback = flag(fallback.blurFeedback, "bBlur", "blur_feedback")
        brightenColors = flag(fallback.brightenColors, "bBrighten", "brighten_colors")
        darkenColors = flag(fallback.darkenColors, "bDarken", "darken_colors")
        mirrorFeedback = flag(fallback.mirrorFeedback, "bMirror", "mirror_feedback")
        echoOrientation = min(max(aliasedNumber(fallback.echoOrientation, "nVideoEchoOrientation", "echo_orientation"), 0), 3)
        waveMode = min(max(aliasedNumber(fallback.waveMode, "nWaveMode", "wave_mode"), 0), 7)
        modWaveAlphaByVolume = flag(fallback.modWaveAlphaByVolume, "bModWaveAlphaByVolume", "mod_wave_alpha_by_volume")
        modWaveScaleByVolume = flag(fallback.modWaveScaleByVolume, "bModWaveScaleByVolume", "mod_wave_scale_by_volume")
        modWaveAlphaStart = min(max(aliasedNumber(fallback.modWaveAlphaStart, "fModWaveAlphaStart", "mod_wave_alpha_start"), 0), 1)
        modWaveAlphaEnd = min(max(aliasedNumber(fallback.modWaveAlphaEnd, "fModWaveAlphaEnd", "mod_wave_alpha_end"), 0), 1)
        modWaveScaleStart = min(max(aliasedNumber(fallback.modWaveScaleStart, "fModWaveScaleStart", "mod_wave_scale_start"), 0), 1)
        modWaveScaleEnd = min(max(aliasedNumber(fallback.modWaveScaleEnd, "fModWaveScaleEnd", "mod_wave_scale_end"), 0), 1)
        zoomExponent = min(max(aliasedNumber(fallback.zoomExponent, "fZoomExponent", "zoom_exponent"), 0.5), 2)
        waveSmoothing = min(max(aliasedNumber(fallback.waveSmoothing, "fWaveSmoothing", "wave_smoothing"), 0), 1)
        scaleX = min(max(aliasedNumber(fallback.scaleX, "sx", "scale_x"), 0.5), 1.5)
        scaleY = min(max(aliasedNumber(fallback.scaleY, "sy", "scale_y"), 0.5), 1.5)
        warpScale = min(max(aliasedNumber(fallback.warpScale, "fWarpScale", "warp_scale"), 0.1), 3)
        gammaAdjustment = min(max(aliasedNumber(fallback.gammaAdjustment, "fGammaAdj", "gamma_adjustment"), 0.5), 2.5)
        waveCodeEnabled = flag(fallback.waveCodeEnabled, "wavecode_0_enabled", "wavecode_enabled")
        waveCodeScaling = min(max(aliasedNumber(fallback.waveCodeScaling, "wavecode_0_scaling", "wavecode_scaling"), 0), 4)
        waveCodeSmoothing = min(max(aliasedNumber(fallback.waveCodeSmoothing, "wavecode_0_smoothing", "wavecode_smoothing"), 0), 1)
        waveCode1Enabled = flag(fallback.waveCode1Enabled, "wavecode_1_enabled")
        waveCode1Scaling = min(max(aliasedNumber(fallback.waveCode1Scaling, "wavecode_1_scaling"), 0), 4)
        waveCode1Smoothing = min(max(aliasedNumber(fallback.waveCode1Smoothing, "wavecode_1_smoothing"), 0), 1)
        waveCode2Enabled = flag(fallback.waveCode2Enabled, "wavecode_2_enabled")
        waveCode2Scaling = min(max(aliasedNumber(fallback.waveCode2Scaling, "wavecode_2_scaling"), 0), 4)
        waveCode2Smoothing = min(max(aliasedNumber(fallback.waveCode2Smoothing, "wavecode_2_smoothing"), 0), 1)
        waveCode2Additive = flag(fallback.waveCode2Additive, "wavecode_2_bAdditive")
        waveCodeRed = min(max(aliasedNumber(fallback.waveCodeRed, "wavecode_0_r", "wavecode_r"), 0), 1)
        waveCodeGreen = min(max(aliasedNumber(fallback.waveCodeGreen, "wavecode_0_g", "wavecode_g"), 0), 1)
        waveCodeBlue = min(max(aliasedNumber(fallback.waveCodeBlue, "wavecode_0_b", "wavecode_b"), 0), 1)
        waveCodeAlpha = min(max(aliasedNumber(fallback.waveCodeAlpha, "wavecode_0_a", "wavecode_a"), 0), 1)
        waveCodeX = min(max(aliasedNumber(fallback.waveCodeX, "wavecode_0_x", "wavecode_x"), 0), 1)
        waveCodeY = min(max(aliasedNumber(fallback.waveCodeY, "wavecode_0_y", "wavecode_y"), 0), 1)
        maximizeWaveColor = flag(fallback.maximizeWaveColor, "bMaximizeWaveColor", "maximize_wave_color")
        waveCodeMode = min(max(aliasedNumber(fallback.waveCodeMode, "wavecode_0_mode", "wavecode_mode"), 0), 3)
        waveCodeSamples = min(max(aliasedNumber(fallback.waveCodeSamples, "wavecode_0_samples", "wavecode_samples"), 8), 96)
        waveCode0Separation = min(max(aliasedNumber(fallback.waveCode0Separation, "wavecode_0_sep"), -1), 1)
        waveCode1Separation = min(max(aliasedNumber(fallback.waveCode1Separation, "wavecode_1_sep"), -1), 1)
        waveCode2Separation = min(max(aliasedNumber(fallback.waveCode2Separation, "wavecode_2_sep"), -1), 1)
        compositeMode = min(max(aliasedNumber(fallback.compositeMode, "comp_1", "composite_mode"), 0), 3)
        let compositeSource = values["comp_1"]?.lowercased() ?? ""
        shaderMode = compositeSource.contains("sampler") || compositeSource.contains("tex2d")
            || compositeSource.contains("shader") ? 1 : (compositeSource.contains("blur") ? 2 : 0)
        perPointWarp = values.keys.contains { $0.lowercased().hasPrefix("wave_0_per_point") }
            ? 1 : fallback.perPointWarp
        perPixelWarp = values.keys.contains { $0.lowercased().hasPrefix("per_pixel_") }
            ? 1 : fallback.perPixelWarp
        let explicitStyleMode = firstValue(["style_mode", "geometry_style", "render_family"])
            .flatMap(Float.init)
        if explicitStyleMode != nil {
            styleMode = min(max(explicitStyleMode ?? fallback.styleMode, 0), 14)
        } else {
            // Standard MilkDrop files do not carry ProjectMD's render-family
            // selector. Route them from the features they actually declare so
            // the downloaded catalog exercises the independent pipelines while
            // preserving explicit ProjectMD fixtures and imported metadata.
            let lowercasedKeys = values.keys.map { $0.lowercased() }
            let pixelEquationCount = lowercasedKeys.filter { $0.hasPrefix("per_pixel_") }.count
            let hasNonZeroShape = [
                "ib_size", "ib_a", "ob_size", "ob_a"
            ].contains { key in
                values[key].flatMap(Float.init).map { abs($0) > 0.001 } ?? false
            }
            let motionVectorCount = values["nMotionVectorsX"].flatMap(Float.init) ?? 0
            let importedWaveMode = values["nWaveMode"].flatMap(Float.init) ?? 0
            let importedEchoAlpha = values["fVideoEchoAlpha"].flatMap(Float.init) ?? 0
            let importedEchoOrientation = values["nVideoEchoOrientation"].flatMap(Float.init) ?? 0
            let wavecodeEnabled = values["wavecode_0_enabled"].flatMap(Float.init) ?? 0

            if motionVectorCount >= 80 {
                styleMode = 14 // Depth Mesh: high-density perspective geometry.
            } else if motionVectorCount >= 48 {
                styleMode = 13 // Starfield: high-density depth-oriented motion.
            } else if pixelEquationCount >= 24 {
                styleMode = 10 // Plasma Field: dense per-pixel field equations.
            } else if pixelEquationCount > 0 {
                styleMode = 9 // Volumetric Depth: sampled per-pixel deformation.
            } else if motionVectorCount >= 24 {
                styleMode = 5 // Particle Field: explicit motion-vector density.
            } else if hasNonZeroShape {
                styleMode = 7 // Primitive Mesh: inner/outer shape geometry.
            } else if importedWaveMode >= 4 {
                styleMode = 8 // Vector Wave: radial/spectrum waveform modes.
            } else if importedEchoOrientation >= 2 {
                styleMode = 11 // Kaleidoscope: mirrored video-echo sectors.
            } else if wavecodeEnabled > 0.5 {
                styleMode = 12 // Ribbon Field: layered wavecode bands.
            } else if importedEchoAlpha > 0.12 || importedEchoOrientation > 0 {
                styleMode = 6 // Depth Tunnel: video-echo depth and orientation.
            } else {
                styleMode = fallback.styleMode
            }
        }
        echoAlpha = aliasedNumber(fallback.echoAlpha, "echo_alpha", "fVideoEchoAlpha")
        echoZoom = aliasedNumber(fallback.echoZoom, "echo_zoom", "fVideoEchoZoom")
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
        centerX = aliasedNumber(fallback.centerX, "cx", "center_x", "fCenterX")
        centerY = aliasedNumber(fallback.centerY, "cy", "center_y", "fCenterY")
        translateX = aliasedNumber(fallback.translateX, "dx", "translate_x", "fVideoEchoX")
        translateY = aliasedNumber(fallback.translateY, "dy", "translate_y", "fVideoEchoY")
        tint = SIMD4<Float>(
            aliasedNumber(fallback.tint.x, "tint_r", "wave_r"),
            aliasedNumber(fallback.tint.y, "tint_g", "wave_g"),
            aliasedNumber(fallback.tint.z, "tint_b", "wave_b"),
            fallback.tint.w
        )
        frameEquations = values
            .filter {
                let key = $0.key.lowercased()
                return key.hasPrefix("per_frame_")
            }
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .flatMap { ProjectMDFrameEquation.parseMany(source: $0.value) }
        waveEquations = values
            .filter { $0.key.lowercased().hasPrefix("wavecode_") && $0.key.range(of: "_enabled$") == nil && $0.key.range(of: "_samples$") == nil }
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .flatMap { ProjectMDWaveEquation.parseMany(source: $0.value) }
        pixelEquations = values
            .filter { $0.key.lowercased().hasPrefix("per_pixel_") }
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .compactMap { ProjectMDPixelEquation(key: $0.key, source: $0.value) }
        vertexEquations = values
            .filter { $0.key.lowercased().hasPrefix("per_vertex_") }
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .compactMap { ProjectMDPixelEquation(key: $0.key, source: $0.value) }
        shapeEquations = (0...1).flatMap { shapeIndex in
            values
                .filter { $0.key.lowercased().hasPrefix("shape_\(shapeIndex)_per_frame") }
                .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
                .flatMap { ProjectMDShapeEquation.parseMany(shapeIndex: shapeIndex, source: $0.value) }
        }
        shapeInitSources = (0...1).map { shapeIndex in
            let fragments = values
                .filter { $0.key.lowercased().hasPrefix("shape_\(shapeIndex)_init") }
                .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
                .map { $0.value.replacingOccurrences(of: "\r", with: "") }
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return fragments.reduce(into: "") { result, fragment in
                if !result.isEmpty && !result.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(",") {
                    result.append(";")
                }
                result.append(fragment)
            }
        }
        shapePerFrameSources = (0...1).map { shapeIndex in
            let fragments = values
                .filter { $0.key.lowercased().hasPrefix("shape_\(shapeIndex)_per_frame") }
                .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
                .map { $0.value.replacingOccurrences(of: "\r", with: "") }
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return fragments.reduce(into: "") { result, fragment in
                if !result.isEmpty && !result.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix(",") {
                    result.append(";")
                }
                result.append(fragment)
            }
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
                min(max(waveMode / 7, 0), 1)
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
        transition: Float,
        registers: [Float]
    ) -> ProjectMDMilkdropFrameUniforms {
        // Keep same-family presets visibly distinct even when their imported
        // equations collapse to similar normalized controls. The seed is
        // stable for a preset, so cycling away and back produces the same
        // geometry identity rather than a new random look.
        let variationHash = identifier.utf8.reduce(UInt32(2_166_136_261)) { hash, byte in
            (hash ^ UInt32(byte)) &* 16_777_619
        }
        let variation = Float(variationHash % 1000) / 999.0
        return ProjectMDMilkdropFrameUniforms(
            timeAudio: SIMD4<Float>(time, min(max(bass, 0), 1), min(max(mid, 0), 1), min(max(treble, 0), 1)),
            motion: SIMD4<Float>(zoom, rotation, decay, warp),
            center: SIMD4<Float>(centerX, centerY, translateX, translateY),
            color: SIMD4<Float>(tint.x, tint.y, tint.z, 0.24),
            wave: SIMD4<Float>(
                min(max(waveAlpha, 0), 1),
                min(max(waveScale, 0.1), 4),
                min(max(echoAlpha, 0), 1),
                min(max(echoZoom, 0.5), 2)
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
            , style: SIMD4<Float>(styleMode, variation, waveScale / 4, waveMode / 7)
            , family: SIMD4<Float>(
                min(max(motionVectors, 0), 1),
                min(max(waveScale / 4, 0), 1),
                min(max(echoAlpha, 0), 1),
                shapePerFrameSources.contains {
                    !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                } ? -1 : min(max(waveMode / 7, 0), 1)
            )
            , registers0: SIMD4<Float>(
                registers.count > 0 ? registers[0] : 0, registers.count > 1 ? registers[1] : 0,
                registers.count > 2 ? registers[2] : 0, registers.count > 3 ? registers[3] : 0
            )
            , registers1: SIMD4<Float>(
                registers.count > 4 ? registers[4] : 0, registers.count > 5 ? registers[5] : 0,
                registers.count > 6 ? registers[6] : 0, registers.count > 7 ? registers[7] : 0
            )
            , textureInput: SIMD4<Float>(repeating: 0)
        )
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
            .waveX: waveX, .waveY: waveY,
            .ringFrequency: ringFrequency, .ringSpeed: ringSpeed,
            .orbitFrequency: orbitFrequency, .orbitSpeed: orbitSpeed,
            .echoAlpha: echoAlpha, .echoZoom: echoZoom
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
            "vol": min(max((bass + mid + treble) / 3, 0), 1),
            "volume": min(max((bass + mid + treble) / 3, 0), 1),
            "beat": min(max(bass * 0.6 + mid * 0.3 + treble * 0.1, 0), 1),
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
    var textureInput: SIMD4<Float>
}

enum ProjectMDFrameTarget: Hashable {
    case zoom, rotation, warp, decay, centerX, centerY, translateX, translateY
    case waveRed, waveGreen, waveBlue, waveAlpha, waveScale, waveX, waveY
    case ringFrequency, ringSpeed, orbitFrequency, orbitSpeed, echoAlpha, echoZoom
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
        case "ring_frequency": self = .ringFrequency
        case "ring_speed": self = .ringSpeed
        case "orbit_frequency": self = .orbitFrequency
        case "orbit_speed": self = .orbitSpeed
        case "echo_alpha", "fvideoechoalpha": self = .echoAlpha
        case "echo_zoom", "fvideoechozoom": self = .echoZoom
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
    let target: ProjectMDFrameTarget
    let expression: ProjectMDExpression
    let memoryAssignment: ProjectMDMemoryAssignment?

    init?(source: String) {
        let parts = source.split(separator: "=", maxSplits: 1).map(String.init)
        guard parts.count == 2, let target = ProjectMDFrameTarget(name: parts[0]),
              let expression = ProjectMDExpression(source: parts[1]) else { return nil }
        self.target = target
        self.expression = expression
        self.memoryAssignment = ProjectMDMemoryAssignment(source: parts[0])
    }

    static func parseMany(source: String) -> [ProjectMDFrameEquation] {
        source.split(separator: ";", omittingEmptySubsequences: true)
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
        source.split(separator: ";", omittingEmptySubsequences: true)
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
        source.split(separator: ";", omittingEmptySubsequences: true)
            .compactMap { ProjectMDShapeEquation(shapeIndex: shapeIndex, source: String($0)) }
    }
}

struct ProjectMDPixelEquation {
    let key: String
    let source: String
    let expression: ProjectMDExpression

    init?(key: String, source: String) {
        guard let expression = ProjectMDExpression(source: source) else { return nil }
        self.key = key
        self.source = source
        self.expression = expression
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
