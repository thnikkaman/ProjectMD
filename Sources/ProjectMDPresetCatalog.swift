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
        let focusedChoices: [ProjectMDPresetChoice] = humanFixtures.compactMap { entry in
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
                fallback: .fractalBloom
            )
        }
        // Keep the live rotation on the small, asset-backed review batch. The
        // full Cream of the Crop archive contains 9,795 additional presets;
        // native projectM evaluates their equations, textures, and feedback
        // passes on every frame, and several of them are too expensive for a
        // smooth iPhone display cadence. The archive remains bundled and can
        // still be tested one file at a time through the preset importer.
        return focusedChoices
    }

    private static func creamOfTheCropChoices() -> [ProjectMDPresetChoice] {
        guard let root = Bundle.main.url(forResource: "CreamOfTheCrop", withExtension: nil) else {
            return []
        }
        let rootPath = root.path.hasSuffix("/") ? root.path : root.path + "/"
        let urls = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )?.compactMap { $0 as? URL }.filter { url in
            guard url.pathExtension.lowercased() == "milk" else { return false }
            return (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending } ?? []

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
                fallback: .fractalBloom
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
            perPointWarp: parsed.perPointWarp,
            perPixelWarp: parsed.perPixelWarp,
            styleMode: catalogStyleMode,
            echoAlpha: parsed.echoAlpha,
            echoZoom: parsed.echoZoom,
            frameEquations: parsed.frameEquations,
            waveEquations: parsed.waveEquations,
            shapeEquations: parsed.shapeEquations,
            shapeInitSources: parsed.shapeInitSources,
            shapePerFrameSources: parsed.shapePerFrameSources,
            pixelEquations: parsed.pixelEquations,
            vertexEquations: parsed.vertexEquations
        )
    }

    /// Resolve the first image asset named by a bundled MilkDrop preset.
    /// A manually imported texture still takes precedence in the view layer.
    var assetTextureURL: URL? {
        guard let url, url.path.contains("/MilkDrop3Test/") else { return nil }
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
