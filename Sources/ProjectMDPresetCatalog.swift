import Foundation
import simd

/// Loads the app-owned, metadata-only preset subset from bundled `.milk`
/// resources. It accepts both ProjectMD metadata and standard MilkDrop-style
/// `[preset00]` scalar fields; arbitrary equations and shaders remain a future
/// parser phase. Resource I/O never occurs in the renderer or audio callback.
enum ProjectMDPresetCatalog {
    // Focused validation rotation. The complete downloaded library remains in
    // the app bundle; this smaller set keeps manual testing actionable while
    // the imported compatibility layer is still being expanded.
    private static let focusedRelativePaths: Set<String> = [
        "! Transition/Fast transition to black - levels effect === Goody's Lightning (ps 2-0) --- Isosceles edit.milk",
        "! Transition/Slow transition to black - gas effect + zoom in + orange filter === Tripgnosis - FlameOrb --- Isosceles edit.milk",
        "! Transition/Slow transition to black - gas effect + zoom out === amandio c - magnetosphere --- Isosceles edit.milk",
        "Dancer/Aurora/$$$ Royal - Mashup (257).milk",
        "Dancer/Blobby Mirror/AdamFX 2 Geiss - Mash-Up Sphere Xibit Graffiti Warp me Oval Interprise.milk",
        "Dancer/Blobby Mirror/Bdrv et AL Aderrasi - Accelerator (Orbital Migraine) bdvr xxx2_1 - mrt sth.milk",
        "Dancer/Comet Mirror/226.milk",
        "Dancer/Comet Mirror/242 gonskin.milk",
        "Dancer/Glowsticks Mirror/209.milk",
        "Dancer/Glowsticks Mirror/258.milk",
        "Dancer/Glowsticks/EoS - glowsticks v2 06 trigger (+Krash's beat code) .milk",
        "Fractal/Core/Zylot - Crystal Ball (Magical Reaction Mix).milk",
        "! Transition/Slow transition to black - gas effect + zoom in === Tripgnosis - FlameOrb --- Isosceles edit.milk",
        "Dancer/Aurora/$$$ Royal - Mashup (259).milk",
        "Dancer/Blobby Mirror/AdamFX 2 Geiss - Mash-Up Sphere Xibit Graffiti Warp me Oval Interprise3.milk",
        "Dancer/Blobby Mirror/LuxXx - BadBallz Beta.milk",
        "Dancer/Blobby Mirror/cope - nibbler in an oil spill - once again, remote murder techniques nz+ psanquin panguin coin.milk",
        "Dancer/Comet Mirror/246.milk",
        "Dancer/Glowsticks Mirror/219.milk",
        "Dancer/Glowsticks Mirror/259.milk",
        "Dancer/Glowsticks/EoS - glowsticks v2 07 trigger arrow (+Krash's beat code) .milk",
        "Dancer/Lasers/Blendin to myself AdamFX Twist 2 martin - glassball dance with AdamFX f.milk",
        "Fractal/Core/Zylot - Crystal Ball.milk",
        "Fractal/Core/Rovastar & Zylot - Crystal Ball (Too Many Visions Mix) nz+.milk"
    ]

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
        guard let root = Bundle.main.url(forResource: "CreamOfTheCrop", withExtension: nil),
              let enumerator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]
              ) else { return [] }
        let choices: [ProjectMDPresetChoice] = enumerator.compactMap { item -> ProjectMDPresetChoice? in
            guard let url = item as? URL, url.pathExtension.lowercased() == "milk" else { return nil }
            let relativePath = url.path.replacingOccurrences(of: root.path + "/", with: "")
            return ProjectMDPresetChoice(
                id: "cream-of-the-crop/\(relativePath)",
                displayName: url.deletingPathExtension().lastPathComponent,
                url: url,
                fallback: .concentricFeedback
            )
        }.sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
        let focused = choices.filter { choice in
            let relativePath = choice.id.replacingOccurrences(of: "cream-of-the-crop/", with: "")
            return focusedRelativePaths.contains(relativePath)
        }
        return focused + [ProjectMDPresetChoice(
            id: "projectmd.depth-mesh", displayName: "Depth Mesh", fallback: .depthMesh
        )]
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
            styleMode: parsed.styleMode,
            echoAlpha: parsed.echoAlpha,
            echoZoom: parsed.echoZoom,
            frameEquations: parsed.frameEquations,
            shapeEquations: parsed.shapeEquations,
            pixelEquations: parsed.pixelEquations,
            vertexEquations: parsed.vertexEquations
        )
    }

    static let concentricFeedback = ProjectMDPresetChoice(
        id: "concentricFeedback", displayName: "Concentric Feedback", fallback: .concentricFeedback
    )
}
