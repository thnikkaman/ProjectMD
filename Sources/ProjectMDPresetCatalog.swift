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
        var choices = [
            ProjectMDPresetChoice(id: "concentricFeedback", displayName: "Concentric Feedback", fallback: .concentricFeedback),
            ProjectMDPresetChoice(id: "auroraPulse", displayName: "Aurora Pulse", fallback: .auroraPulse),
            ProjectMDPresetChoice(id: "emberSpiral", displayName: "Ember Spiral", fallback: .emberSpiral)
        ]
        guard let root = Bundle.main.url(forResource: "CreamOfTheCrop", withExtension: nil),
              let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
              ) else {
            return choices
        }
        let urls = enumerator.compactMap { $0 as? URL }
            .filter { $0.pathExtension.lowercased() == "milk" }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        choices.append(contentsOf: urls.map { url in
            let relative = url.path.replacingOccurrences(of: root.path + "/", with: "")
            let name = url.deletingPathExtension().lastPathComponent
            return ProjectMDPresetChoice(
                id: "cream-of-the-crop/\(relative)",
                displayName: name,
                url: url,
                fallback: .concentricFeedback
            )
        })
        return choices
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
            tint: parsed.tint,
            waveAlpha: parsed.waveAlpha,
            waveScale: parsed.waveScale,
            echoAlpha: parsed.echoAlpha,
            echoZoom: parsed.echoZoom,
            frameEquations: parsed.frameEquations
        )
    }

    static let concentricFeedback = ProjectMDPresetChoice(
        id: "concentricFeedback", displayName: "Concentric Feedback", fallback: .concentricFeedback
    )
}
