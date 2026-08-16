import Foundation
import simd

/// Loads the app-owned, metadata-only preset subset from bundled `.milk`
/// resources. It accepts both ProjectMD metadata and standard MilkDrop-style
/// `[preset00]` scalar fields plus the bounded projectM-Eval frame, wave, and
/// shape programs used by the Metal runtime. Full custom composite-shader
/// translation and resource-semantic closure remain explicit parity work.
/// Resource I/O never occurs in the renderer or audio callback.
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
        // Keep the built-in experience usable even when the optional
        // MilkDrop3 review archive has not been staged into the app bundle.
        // These entries are the deterministic Metal smoke-test set and also
        // provide a safe fallback for a fresh install with no imported file.
        let builtInChoices = [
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
            ProjectMDPresetChoice(id: "projectmd.fractal-bloom", displayName: "Fractal Bloom", fallback: .fractalBloom)
        ]
        let humanFixtures: [(String, String)] = [
            ("MilkDrop2077.034 The Escargot 006f", "Escargot 006f · wavecode + shapes"),
            ("MilkDrop2077.040 Sand Rose 3", "Sand Rose 3 · sprite"),
            ("MilkDrop2077.040 Sand Rose 7 BLACK", "Sand Rose 7 BLACK · sprite + shader"),
            ("martin - the early universe - Milkdrop2077 ring5", "Early Universe Ring5 · sprite"),
            ("MilkDrop2077 + bdrv + flexi - the glass bead game 004", "Glass Bead Game 004 · sprite"),
            ("martin - harmony of colours MilkDrop2077 rmx3", "Harmony of Colours rmx3 · sprite"),
            ("martin - space debris", "Space Debris · textured shapes"),
            ("MilkDrop2077.026 My Little Forest 001 Green", "My Little Forest · textured shapes"),
            ("MilkDrop2077 vs martin + Stahlregen + Sprite", "Stahlregen Sprite · sprite"),
            ("MilkDrop2077.R194", "R194 · shape equations")
        ]
        // This is a focused, asset-backed review batch generated from
        // Downloads/milkdrop3.zip. The archive's dependent textures, sprites,
        // shapes, waves, and data files are bundled beside these presets.
        let bundledFixtures: [ProjectMDPresetChoice] = humanFixtures.compactMap { entry in
            let (resourceName, displayName) = entry
            guard let url = Bundle.main.url(
                forResource: resourceName,
                withExtension: "milk",
                subdirectory: "MilkDrop3Test/presets"
            ) else {
                return nil
            }
            return ProjectMDPresetChoice(
                id: "projectmd.milkdrop3.\(resourceName)",
                displayName: displayName,
                url: url,
                fallback: .concentricFeedback
            )
        }
        return builtInChoices + bundledFixtures + creamOfTheCropChoices()
    }

    /// Enumerate the bundled Cream of the Crop files without opening or
    /// parsing them. Catalog discovery runs off the main actor; only the
    /// active choice is parsed and cached by `ProjectMDPresetChoice.preset`.
    private static func creamOfTheCropChoices() -> [ProjectMDPresetChoice] {
        guard let root = Bundle.main.url(forResource: "CreamOfTheCrop", withExtension: nil) else {
            return []
        }
        let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
        let urls = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )?.compactMap { $0 as? URL }
            .filter { url in
                guard url.pathExtension.lowercased() == "milk" else { return false }
                return (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending } ?? []

        return urls.map { url in
            let relativePath = String(url.path.dropFirst(rootPath.count))
            let relativeComponents = relativePath.split(separator: "/").map(String.init)
            let filename = url.deletingPathExtension().lastPathComponent
            let category = relativeComponents.dropLast().joined(separator: " / ")
            let displayName = category.isEmpty ? filename : "\(category) · \(filename)"
            return ProjectMDPresetChoice(
                id: "projectmd.cream-of-the-crop.\(relativePath)",
                displayName: displayName,
                url: url,
                fallback: .concentricFeedback
            )
        }
    }

    static func preset(named resourceName: String, fallback: ProjectMDPreset) -> ProjectMDPreset {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "milk"),
              let preset = preset(url: url, fallback: fallback) else {
            return fallback
        }
        return preset
    }

    /// projectM renders this exact idle preset before handing a newly loaded
    /// MilkDrop preset the outgoing framebuffer. Keeping the source bundled
    /// makes the Metal transition begin with the same authored feedback field
    /// as the OpenGL reference instead of a procedural substitute.
    static func projectMIdlePreset() -> ProjectMDPreset? {
        guard let url = Bundle.main.url(forResource: "ProjectMIdle", withExtension: "milk"),
              let parsed = preset(url: url, fallback: .concentricFeedback) else {
            return nil
        }
        var idle = parsed
        idle.identifier = "projectm.idle"
        idle.displayName = "projectM Idle"
        idle.sourceURL = nil
        return idle
    }

    static func preset(url: URL, fallback: ProjectMDPreset) -> ProjectMDPreset? {
        guard let text = try? String(contentsOf: url, encoding: .utf8),
              let values = parse(text) else {
            return nil
        }
        var parsed = ProjectMDPreset(values: values, fallback: fallback)
        parsed.sourceURL = url.standardizedFileURL
        // A raw .milk file commonly has no ProjectMD identifier or display
        // name, so ProjectMDPreset(values:fallback:) necessarily inherits
        // the fallback's identity.  That makes an imported file look like
        // the built-in preset to renderer state, temporal seeds, and UI.
        // Give source-only imports an identity derived from the canonical
        // copied path while preserving explicit metadata when present.
        if values["identifier"] == nil {
            let hash = url.standardizedFileURL.path.utf8.reduce(UInt32(2_166_136_261)) { value, byte in
                (value ^ UInt32(byte)) &* 16_777_619
            }
            parsed.identifier = String(format: "projectmd.imported.%08x", hash)
        }
        if values["display_name"] == nil {
            parsed.displayName = url.deletingPathExtension().lastPathComponent
        }
        return parsed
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
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            guard let separator = line.firstIndex(where: { $0 == " " || $0 == "=" }),
                  separator != line.startIndex else {
                continue
            }
            let key = String(line[..<separator])
            let value = String(line[line.index(after: separator)...])
            // Upstream PresetFileParser keeps the first occurrence, which is
            // observable for duplicate MilkDrop keys and code fragments.
            if values[key] == nil {
                values[key] = value
            }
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
            sourceURL: url,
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
            waveMystery: parsed.waveMystery,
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
            shapeInstances: parsed.shapeInstances,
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
            warpShaderVersion: parsed.warpShaderVersion,
            compositeShaderVersion: parsed.compositeShaderVersion,
            warpShaderSource: parsed.warpShaderSource,
            compositeShaderSource: parsed.compositeShaderSource,
            perPointWarp: parsed.perPointWarp,
            perPixelWarp: parsed.perPixelWarp,
            styleMode: parsed.styleMode,
            echoAlpha: parsed.echoAlpha,
            echoZoom: parsed.echoZoom,
            motionVectorX: parsed.motionVectorX,
            motionVectorY: parsed.motionVectorY,
            motionVectorDX: parsed.motionVectorDX,
            motionVectorDY: parsed.motionVectorDY,
            motionVectorLength: parsed.motionVectorLength,
            motionVectorRed: parsed.motionVectorRed,
            motionVectorGreen: parsed.motionVectorGreen,
            motionVectorBlue: parsed.motionVectorBlue,
            motionVectorAlpha: parsed.motionVectorAlpha,
            meshX: parsed.meshX,
            meshY: parsed.meshY,
            pixelsX: parsed.pixelsX,
            pixelsY: parsed.pixelsY,
            aspectX: parsed.aspectX,
            aspectY: parsed.aspectY,
            blur1Min: parsed.blur1Min,
            blur2Min: parsed.blur2Min,
            blur3Min: parsed.blur3Min,
            blur1Max: parsed.blur1Max,
            blur2Max: parsed.blur2Max,
            blur3Max: parsed.blur3Max,
            blur1EdgeDarken: parsed.blur1EdgeDarken,
            frameEquations: parsed.frameEquations,
            projectMPerFrameSourceOverride: parsed.projectMPerFrameSourceOverride,
            waveEquations: parsed.waveEquations,
            shapeEquations: parsed.shapeEquations,
            shapeInitSources: parsed.shapeInitSources,
            shapePerFrameSources: parsed.shapePerFrameSources,
            pixelEquations: parsed.pixelEquations,
            vertexEquations: parsed.vertexEquations,
            waveCodeSlots: parsed.waveCodeSlots,
            shapeSlots: parsed.shapeSlots,
            perFrameInitSources: parsed.perFrameInitSources
        )
    }

    /// Resolve the first image asset named by a bundled MilkDrop preset.
    /// A manually imported texture still takes precedence in the view layer.
    var assetTextureURL: URL? {
        guard let url else { return nil }
        return ProjectMDPresetChoice.assetTextureURL(for: url)
    }

    static func assetTextureURL(for preset: ProjectMDPreset) -> URL? {
        guard let url = preset.sourceURL else { return nil }
        return assetTextureURL(for: url)
    }

    private static func assetTextureURL(for url: URL) -> URL? {
        guard url.path.contains("/MilkDrop3Test/") else { return nil }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        // MilkDrop3 presets commonly use a separate warp sampler for the
        // feedback background and a SpriteName for custom shapes. The native
        // renderer feeds the warp sampler into the main frame; using the
        // sprite for both paths loses the reference preset's textured field.
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        if let warpLine = lines.first(where: {
            let lower = $0.lowercased()
            return lower.hasPrefix("warp_1=") && lower.contains("sampler_")
        }), let samplerRange = warpLine.range(of: "sampler_", options: .caseInsensitive) {
            let samplerName = warpLine[samplerRange.upperBound...]
                .split(whereSeparator: { $0 == ";" || $0 == "`" || $0 == " " })
                .first.map(String.init) ?? ""
            if !samplerName.isEmpty {
                let filename = samplerName + ".jpg"
                if let bundled = Bundle.main.url(
                    forResource: samplerName,
                    withExtension: "jpg",
                    subdirectory: "MilkDrop3Test/textures"
                ) {
                    return bundled
                }
                let candidate = url.deletingLastPathComponent()
                    .deletingLastPathComponent()
                    .appendingPathComponent("textures")
                    .appendingPathComponent(filename)
                if FileManager.default.fileExists(atPath: candidate.path) {
                    return candidate
                }
            }
        }
        let raw = lines.compactMap { line -> String? in
            let value = String(line)
            let lower = value.lowercased()
            guard lower.contains("spr itename".replacingOccurrences(of: " ", with: ""))
                    || lower.contains("texname=") || lower.contains("imagename=") else { return nil }
            return value.split(separator: "=", maxSplits: 1).last.map(String.init)
        }.first?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/")
            .trimmingCharacters(in: CharacterSet(charactersIn: "`\""))
        guard let raw, !raw.isEmpty else { return nil }
        let components = raw.split(separator: "/", maxSplits: 1).map(String.init)
        if components.count == 2 {
            let folder = components[0]
            let filename = components[1]
            let stem = URL(fileURLWithPath: filename).deletingPathExtension().lastPathComponent
            let ext = URL(fileURLWithPath: filename).pathExtension
            if let bundled = Bundle.main.url(
                forResource: stem,
                withExtension: ext,
                subdirectory: "MilkDrop3Test/\(folder)"
            ) {
                return bundled
            }
        }
        let root = url.deletingLastPathComponent().deletingLastPathComponent()
        let candidate = root.appendingPathComponent(raw)
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }

    static let concentricFeedback = ProjectMDPresetChoice(
        id: "concentricFeedback", displayName: "Concentric Feedback", fallback: .concentricFeedback
    )
}
