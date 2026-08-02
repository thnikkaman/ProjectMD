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
        // Keep the built-in experience curated: one representative style per
        // major procedural family. The full Cream of the Crop catalog remains
        // bundled for direct .milk importing without making Previous/Next
        // cycle through thousands of near-duplicate entries.
        return [
            ProjectMDPresetChoice(id: "concentricFeedback", displayName: "Concentric Feedback", fallback: .concentricFeedback),
            ProjectMDPresetChoice(id: "auroraPulse", displayName: "Aurora Pulse", fallback: .auroraPulse),
            ProjectMDPresetChoice(id: "emberSpiral", displayName: "Ember Spiral", fallback: .emberSpiral),
            ProjectMDPresetChoice(id: "positionedWave", displayName: "Offset Wave", fallback: .positionedWave),
            ProjectMDPresetChoice(
                id: "projectm-test-100-square",
                displayName: "100 Square (projectM test)",
                url: Bundle.main.url(forResource: "100-square", withExtension: "milk"),
                fallback: .concentricFeedback
            ),
            ProjectMDPresetChoice(id: "additiveWave", displayName: "Additive Wave", fallback: .additiveWave),
            ProjectMDPresetChoice(id: "dottedWave", displayName: "Dotted Wave", fallback: .dottedWave),
            ProjectMDPresetChoice(id: "thickWave", displayName: "Thick Wave", fallback: .thickWave),
            ProjectMDPresetChoice(id: "spectrumWave", displayName: "Spectrum Wave", fallback: .spectrumWave),
            ProjectMDPresetChoice(id: "boxShape", displayName: "Box Shape", fallback: .boxShape),
            ProjectMDPresetChoice(id: "darkenedCore", displayName: "Darkened Core", fallback: .darkenedCore),
            ProjectMDPresetChoice(id: "motionVectors", displayName: "Motion Vectors", fallback: .motionVectors),
            ProjectMDPresetChoice(id: "stereoSplit", displayName: "Stereo Split", fallback: .stereoSplit),
            ProjectMDPresetChoice(id: "textureWrap", displayName: "Texture Wrap", fallback: .textureWrap),
            ProjectMDPresetChoice(id: "invertedFeedback", displayName: "Inverted Feedback", fallback: .invertedFeedback),
            ProjectMDPresetChoice(id: "solarizedFeedback", displayName: "Solarized Feedback", fallback: .solarizedFeedback),
            ProjectMDPresetChoice(id: "softBlur", displayName: "Soft Blur", fallback: .softBlur),
            ProjectMDPresetChoice(id: "brightenedFeedback", displayName: "Brightened Feedback", fallback: .brightenedFeedback),
            ProjectMDPresetChoice(id: "darkenedFeedback", displayName: "Darkened Feedback", fallback: .darkenedFeedback),
            ProjectMDPresetChoice(id: "mirroredFeedback", displayName: "Mirrored Feedback", fallback: .mirroredFeedback),
            ProjectMDPresetChoice(id: "echoOrientation", displayName: "Echo Orientation", fallback: .echoOrientation),
            ProjectMDPresetChoice(id: "waveMode", displayName: "Wave Mode", fallback: .waveMode),
            ProjectMDPresetChoice(id: "volumeModulatedWave", displayName: "Volume-Modulated Wave", fallback: .volumeModulatedWave),
            ProjectMDPresetChoice(id: "waveControls", displayName: "Wave Controls", fallback: .waveControls),
            ProjectMDPresetChoice(id: "waveGeometry", displayName: "Wave Geometry", fallback: .waveGeometry),
            ProjectMDPresetChoice(id: "wavecodeLayer", displayName: "Wavecode Layer", fallback: .wavecodeLayer),
            ProjectMDPresetChoice(id: "dualWavecode", displayName: "Dual Wavecode", fallback: .dualWavecode),
            ProjectMDPresetChoice(id: "tripleWavecode", displayName: "Triple Wavecode", fallback: .tripleWavecode),
            ProjectMDPresetChoice(id: "colorWavecode", displayName: "Color Wavecode", fallback: .colorWavecode),
            ProjectMDPresetChoice(id: "placedWavecode", displayName: "Placed Wavecode", fallback: .placedWavecode),
            ProjectMDPresetChoice(id: "wavecodeModes", displayName: "Wavecode Modes", fallback: .wavecodeModes),
            ProjectMDPresetChoice(id: "separatedWavecode", displayName: "Separated Wavecode", fallback: .separatedWavecode),
            ProjectMDPresetChoice(id: "advancedEquations", displayName: "Advanced Equations", fallback: .advancedEquations),
            ProjectMDPresetChoice(id: "equationMotion", displayName: "Equation Motion", fallback: .equationMotion),
            ProjectMDPresetChoice(id: "tunnelGeometry", displayName: "Tunnel Geometry", fallback: .tunnelGeometry),
            ProjectMDPresetChoice(id: "vortexGeometry", displayName: "Vortex Geometry", fallback: .vortexGeometry),
            ProjectMDPresetChoice(id: "latticeGeometry", displayName: "Lattice Geometry", fallback: .latticeGeometry),
            ProjectMDPresetChoice(id: "particleField", displayName: "Particle Field", fallback: .particleField),
            ProjectMDPresetChoice(id: "depthTunnel", displayName: "Depth Tunnel", fallback: .depthTunnel),
            ProjectMDPresetChoice(id: "primitiveMesh", displayName: "Primitive Mesh", fallback: .primitiveMesh),
            ProjectMDPresetChoice(id: "vectorWave", displayName: "Vector Wave", fallback: .vectorWave),
            ProjectMDPresetChoice(id: "volumetricDepth", displayName: "Volumetric Depth", fallback: .volumetricDepth),
            ProjectMDPresetChoice(id: "plasmaField", displayName: "Plasma Field", fallback: .plasmaField)
        ]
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
            perPointWarp: parsed.perPointWarp,
            perPixelWarp: parsed.perPixelWarp,
            styleMode: parsed.styleMode,
            echoAlpha: parsed.echoAlpha,
            echoZoom: parsed.echoZoom,
            frameEquations: parsed.frameEquations,
            pixelEquations: parsed.pixelEquations,
            vertexEquations: parsed.vertexEquations
        )
    }

    static let concentricFeedback = ProjectMDPresetChoice(
        id: "concentricFeedback", displayName: "Concentric Feedback", fallback: .concentricFeedback
    )
}
