import Foundation
import simd

/// Loads the app-owned, metadata-only preset subset from bundled `.milk`
/// resources. It accepts both ProjectMD metadata and standard MilkDrop-style
/// `[preset00]` scalar fields; arbitrary equations and shaders remain a future
/// parser phase. Resource I/O never occurs in the renderer or audio callback.
enum ProjectMDPresetCatalog {
    static func preset(named resourceName: String, fallback: ProjectMDPreset) -> ProjectMDPreset {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "milk"),
              let text = try? String(contentsOf: url, encoding: .utf8),
              let values = parse(text) else {
            return fallback
        }
        return ProjectMDPreset(values: values, fallback: fallback)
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
