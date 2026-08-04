import Foundation
import simd

/// Loads the app-owned, metadata-only preset subset from bundled `.milk`
/// resources. It accepts both ProjectMD metadata and standard MilkDrop-style
/// `[preset00]` scalar fields; arbitrary equations and shaders remain a future
/// parser phase. Resource I/O never occurs in the renderer or audio callback.
enum ProjectMDPresetCatalog {
    private final class PresetBox: NSObject {
        let value: ProjectMDPreset

        init(_ value: ProjectMDPreset) {
            self.value = value
        }
    }

    // SwiftUI can request the active preset during frequent renderer-stat
    // invalidations. Cache catalog parsing after the first use so disk I/O
    // never repeats on that hot path.
    private static let parsedPresetCache = NSCache<NSURL, PresetBox>()

    static func choices() -> [ProjectMDPresetChoice] {
        let featureFixtures = [
            ProjectMDPresetChoice(id: "projectmd.concentric-feedback", displayName: "Concentric Feedback", fallback: .concentricFeedback),
            ProjectMDPresetChoice(id: "projectmd.aurora-pulse", displayName: "Aurora Pulse", fallback: .auroraPulse),
            ProjectMDPresetChoice(id: "projectmd.ember-spiral", displayName: "Ember Spiral", fallback: .emberSpiral),
            ProjectMDPresetChoice(id: "projectmd.wave-geometry", displayName: "Wave Geometry", fallback: .waveGeometry),
            ProjectMDPresetChoice(id: "projectmd.wavecode-layer", displayName: "Wavecode Layer", fallback: .wavecodeLayer),
            ProjectMDPresetChoice(id: "projectmd.dual-wavecode", displayName: "Dual Wavecode", fallback: .dualWavecode),
            ProjectMDPresetChoice(id: "projectmd.triple-wavecode", displayName: "Triple Wavecode", fallback: .tripleWavecode),
            ProjectMDPresetChoice(id: "projectmd.equation-motion", displayName: "Equation Motion", fallback: .equationMotion),
            ProjectMDPresetChoice(id: "projectmd.tunnel-geometry", displayName: "Tunnel Geometry", fallback: .tunnelGeometry),
            ProjectMDPresetChoice(id: "projectmd.liquid-ribbon", displayName: "Liquid Ribbon", fallback: .liquidRibbon),
            ProjectMDPresetChoice(id: "projectmd.particle-field", displayName: "Particle Field", fallback: .particleField),
            ProjectMDPresetChoice(id: "projectmd.primitive-mesh", displayName: "Primitive Mesh", fallback: .primitiveMesh),
            ProjectMDPresetChoice(id: "projectmd.vector-wave", displayName: "Vector Wave", fallback: .vectorWave),
            ProjectMDPresetChoice(id: "projectmd.volumetric-depth", displayName: "Volumetric Depth", fallback: .volumetricDepth),
            ProjectMDPresetChoice(id: "projectmd.plasma-field", displayName: "Plasma Field", fallback: .plasmaField),
            ProjectMDPresetChoice(id: "projectmd.kaleidoscope", displayName: "Kaleidoscope", fallback: .kaleidoscope),
            ProjectMDPresetChoice(id: "projectmd.ribbon-field", displayName: "Ribbon Field", fallback: .ribbonField),
            ProjectMDPresetChoice(id: "projectmd.starfield", displayName: "Starfield", fallback: .starfield),
            ProjectMDPresetChoice(id: "projectmd.depth-mesh", displayName: "Depth Mesh", fallback: .depthMesh),
            ProjectMDPresetChoice(id: "projectmd.fractal-bloom", displayName: "Fractal Bloom", fallback: .fractalBloom),
            ProjectMDPresetChoice(id: "projectmd.orbital-bloom", displayName: "Orbital Bloom", fallback: .orbitalBloom),
            ProjectMDPresetChoice(id: "projectmd.neon-helix", displayName: "Neon Helix", fallback: .neonHelix),
            ProjectMDPresetChoice(id: "projectmd.liquid-grid", displayName: "Liquid Grid", fallback: .liquidGrid),
            ProjectMDPresetChoice(id: "projectmd.spectrum-comet", displayName: "Spectrum Comet", fallback: .spectrumComet),
            ProjectMDPresetChoice(id: "projectmd.vortex-petals", displayName: "Vortex Petals", fallback: .vortexPetals),
            ProjectMDPresetChoice(id: "projectmd.crystal-shards", displayName: "Crystal Shards", fallback: .crystalShards),
            ProjectMDPresetChoice(id: "projectmd.aurora-threads", displayName: "Aurora Threads", fallback: .auroraThreads),
            ProjectMDPresetChoice(id: "projectmd.pulse-rings", displayName: "Pulse Rings", fallback: .pulseRings),
            ProjectMDPresetChoice(id: "projectmd.ink-storm", displayName: "Ink Storm", fallback: .inkStorm),
            ProjectMDPresetChoice(id: "projectmd.solar-flare", displayName: "Solar Flare", fallback: .solarFlare),
            ProjectMDPresetChoice(id: "projectmd.prism-cascade", displayName: "Prism Cascade", fallback: .prismCascade),
            ProjectMDPresetChoice(id: "projectmd.electric-lace", displayName: "Electric Lace", fallback: .electricLace),
            ProjectMDPresetChoice(id: "projectmd.orbit-garden", displayName: "Orbit Garden", fallback: .orbitGarden),
            ProjectMDPresetChoice(id: "projectmd.wave-cathedral", displayName: "Wave Cathedral", fallback: .waveCathedral),
            ProjectMDPresetChoice(id: "projectmd.chromatic-rain", displayName: "Chromatic Rain", fallback: .chromaticRain),
            ProjectMDPresetChoice(id: "projectmd.fractal-foam", displayName: "Fractal Foam", fallback: .fractalFoam),
            ProjectMDPresetChoice(id: "projectmd.magnetic-halo", displayName: "Magnetic Halo", fallback: .magneticHalo),
            ProjectMDPresetChoice(id: "projectmd.velvet-storm", displayName: "Velvet Storm", fallback: .velvetStorm),
            ProjectMDPresetChoice(id: "projectmd.pixel-nebula", displayName: "Pixel Nebula", fallback: .pixelNebula),
            ProjectMDPresetChoice(id: "projectmd.solar-tides", displayName: "Solar Tides", fallback: .solarTides)
        ]
        // Keep test builds focused on the features currently under review.
        // The complete bundled human catalog remains parsed/importable through
        // `preset(url:fallback:)`, but must not flood the visual test picker.
        return featureFixtures
    }

    static func preset(named resourceName: String, fallback: ProjectMDPreset) -> ProjectMDPreset {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "milk"),
              let preset = preset(url: url, fallback: fallback) else {
            return fallback
        }
        return preset
    }

    static func preset(url: URL, fallback: ProjectMDPreset) -> ProjectMDPreset? {
        guard let text = try? String(contentsOf: url, encoding: .utf8),
              let values = parse(text) else {
            return nil
        }
        return ProjectMDPreset(values: values, fallback: fallback)
    }

    static func cachedPreset(url: URL, fallback: ProjectMDPreset) -> ProjectMDPreset? {
        let key = url as NSURL
        if let cached = parsedPresetCache.object(forKey: key) {
            return cached.value
        }
        guard let parsed = preset(url: url, fallback: fallback) else {
            return nil
        }
        parsedPresetCache.setObject(PresetBox(parsed), forKey: key)
        return parsed
    }

    private static func parse(_ text: String) -> [String: String]? {
        var values: [String: String] = [:]
        var inPresetSection = false
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("[") {
                let section = line.lowercased()
                inPresetSection = section == "[projectmd]" || section.hasPrefix("[preset")
                continue
            }
            guard inPresetSection, !line.isEmpty, !line.hasPrefix("#"), !line.hasPrefix("//"), let separator = line.firstIndex(of: "=") else {
                continue
            }
            let key = String(line[..<separator]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: separator)...])
                .components(separatedBy: "//").first?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: ";")) ?? ""
            values[key] = value
        }
        return values.isEmpty ? nil : values
    }
}

struct ProjectMDPresetChoice: Identifiable {
    let id: String
    let displayName: String
    let url: URL?
    let fallback: ProjectMDPreset

    init(id: String, displayName: String, url: URL? = nil, fallback: ProjectMDPreset) {
        self.id = id
        self.displayName = displayName
        self.url = url
        self.fallback = fallback
    }

    var preset: ProjectMDPreset {
        guard let url, let parsed = ProjectMDPresetCatalog.cachedPreset(url: url, fallback: fallback) else {
            return fallback
        }
        // Standard MilkDrop files do not carry ProjectMD's render-family
        // selector. Their scalar features often infer the same family even
        // when the catalog section represents a genuinely different visual
        // style. Use the official catalog taxonomy as a deterministic family
        // hint so the bundled library exercises distinct geometry pipelines;
        // ProjectMD-native presets still use their explicit style directly.
        let catalogPath = url.path
        let catalogStyleMode: Float
        if catalogPath.contains("/Particles/") {
            catalogStyleMode = 5
        } else if catalogPath.contains("/Reaction/Maze/") {
            catalogStyleMode = 6
        } else if catalogPath.contains("/Geometric/") {
            catalogStyleMode = 7
        } else if catalogPath.contains("/Waveform/") {
            catalogStyleMode = 8
        } else if catalogPath.contains("/Reaction/Automata/") {
            catalogStyleMode = 9
        } else if catalogPath.contains("/Fractal/") || catalogPath.contains("/Reaction/Cloudy/") {
            catalogStyleMode = 10
        } else if catalogPath.contains("/Dancer/") {
            catalogStyleMode = 12
        } else if catalogPath.contains("/Sparkle/") {
            catalogStyleMode = 13
        } else if catalogPath.contains("/Reaction/Rorschach/") {
            catalogStyleMode = 14
        } else {
            catalogStyleMode = parsed.styleMode
        }
        // Give every catalog entry a stable identity even when the source file
        // omits ProjectMD metadata and the parser falls back to its defaults.
        // This makes boundary transitions observable to the Metal surface.
        return ProjectMDPreset(
            identifier: id,
            displayName: displayName,
            version: parsed.version,
            zoom: parsed.zoom,
            rotation: parsed.rotation,
            decay: parsed.decay,
            warp: parsed.warp,
            ringFrequency: parsed.ringFrequency,
            ringSpeed: parsed.ringSpeed,
            orbitFrequency: parsed.orbitFrequency,
            orbitSpeed: parsed.orbitSpeed,
            centerX: parsed.centerX,
            centerY: parsed.centerY,
            translateX: parsed.translateX,
            translateY: parsed.translateY,
            tint: parsed.tint,
            waveAlpha: parsed.waveAlpha,
            waveScale: parsed.waveScale,
            waveX: parsed.waveX,
            waveY: parsed.waveY,
            waveAdditive: parsed.waveAdditive,
            waveDots: parsed.waveDots,
            waveThick: parsed.waveThick,
            waveSpectrum: parsed.waveSpectrum,
            innerShape: parsed.innerShape,
            innerShapeColor: parsed.innerShapeColor,
            outerShape: parsed.outerShape,
            outerShapeColor: parsed.outerShapeColor,
            shapeCode: parsed.shapeCode,
            shapeCodeColor: parsed.shapeCodeColor,
            shapeCodeBorder: parsed.shapeCodeBorder,
            shapeCode1: parsed.shapeCode1,
            shapeCode1Color: parsed.shapeCode1Color,
            shapeCode1Border: parsed.shapeCode1Border,
            darkenCenter: parsed.darkenCenter,
            motionVectors: parsed.motionVectors,
            redBlueStereo: parsed.redBlueStereo,
            textureWrap: parsed.textureWrap,
            invertColors: parsed.invertColors,
            solarizeColors: parsed.solarizeColors,
            blurFeedback: parsed.blurFeedback,
            brightenColors: parsed.brightenColors,
            darkenColors: parsed.darkenColors,
            mirrorFeedback: parsed.mirrorFeedback,
            echoOrientation: parsed.echoOrientation,
            waveMode: parsed.waveMode,
            modWaveAlphaByVolume: parsed.modWaveAlphaByVolume,
            modWaveScaleByVolume: parsed.modWaveScaleByVolume,
            modWaveAlphaStart: parsed.modWaveAlphaStart,
            modWaveAlphaEnd: parsed.modWaveAlphaEnd,
            modWaveScaleStart: parsed.modWaveScaleStart,
            modWaveScaleEnd: parsed.modWaveScaleEnd,
            zoomExponent: parsed.zoomExponent,
            waveSmoothing: parsed.waveSmoothing,
            scaleX: parsed.scaleX,
            scaleY: parsed.scaleY,
            warpScale: parsed.warpScale,
            gammaAdjustment: parsed.gammaAdjustment,
            waveCodeEnabled: parsed.waveCodeEnabled,
            waveCodeScaling: parsed.waveCodeScaling,
            waveCodeSmoothing: parsed.waveCodeSmoothing,
            waveCode1Enabled: parsed.waveCode1Enabled,
            waveCode1Scaling: parsed.waveCode1Scaling,
            waveCode1Smoothing: parsed.waveCode1Smoothing,
            waveCode2Enabled: parsed.waveCode2Enabled,
            waveCode2Scaling: parsed.waveCode2Scaling,
            waveCode2Smoothing: parsed.waveCode2Smoothing,
            waveCodeRed: parsed.waveCodeRed,
            waveCodeGreen: parsed.waveCodeGreen,
            waveCodeBlue: parsed.waveCodeBlue,
            waveCodeAlpha: parsed.waveCodeAlpha,
            waveCodeX: parsed.waveCodeX,
            waveCodeY: parsed.waveCodeY,
            maximizeWaveColor: parsed.maximizeWaveColor,
            waveCodeMode: parsed.waveCodeMode,
            waveCodeSamples: parsed.waveCodeSamples,
            waveCode0Separation: parsed.waveCode0Separation,
            waveCode1Separation: parsed.waveCode1Separation,
            waveCode2Separation: parsed.waveCode2Separation,
            compositeMode: parsed.compositeMode,
            shaderMode: parsed.shaderMode,
            perPointWarp: parsed.perPointWarp,
            perPixelWarp: parsed.perPixelWarp,
            styleMode: catalogStyleMode,
            echoAlpha: parsed.echoAlpha,
            echoZoom: parsed.echoZoom,
            frameEquations: parsed.frameEquations,
            waveEquations: parsed.waveEquations,
            shapeEquations: parsed.shapeEquations,
            pixelEquations: parsed.pixelEquations,
            vertexEquations: parsed.vertexEquations
        )
    }

    static let concentricFeedback = ProjectMDPresetChoice(
        id: "concentricFeedback", displayName: "Concentric Feedback", fallback: .concentricFeedback
    )
}
