import Foundation

private func parseValues(_ text: String) -> [String: String] {
    var values: [String: String] = [:]
    for rawLine in text.split(whereSeparator: \.isNewline) {
        let line = String(rawLine)
        guard let separator = line.firstIndex(of: "=") else { continue }
        let key = line[..<separator].trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty, values[String(key)] == nil else { continue }
        values[String(key)] = String(line[line.index(after: separator)...])
    }
    return values
}

private func number(_ values: [String: String], key: String) -> Int? {
    guard let raw = values[key],
          let match = raw.range(
              of: #"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)"#,
              options: .regularExpression
          ) else { return nil }
    return Int(Float(raw[match]) ?? 0)
}

private func codeBlock(_ values: [String: String], prefix: String) -> String {
    var lines: [String] = []
    for index in 1...99_999 {
        guard let raw = values["\(prefix)\(index)"] else { break }
        var line = raw
        if line.first == "`" { line.removeFirst() }
        lines.append(line)
    }
    return lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
}

@main
struct ShaderPresetDump {
    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments.count == 3,
              let stage = ProjectMDShaderStage(rawValue: arguments[1]) else {
            fputs("usage: ShaderPresetDump <preset.milk> <warp|composite> <output.metal>\n", stderr)
            exit(2)
        }
        let preset = URL(fileURLWithPath: arguments[0])
        let text = try String(contentsOf: preset, encoding: .utf8)
        let values = parseValues(text)
        let presetVersion = number(values, key: "version") ?? 0
        let defaultShaderVersion = presetVersion >= 200 ? 2 : 0
        let version = stage == .warp
            ? number(values, key: "PSVERSION_WARP") ?? number(values, key: "PSVERSION") ?? defaultShaderVersion
            : number(values, key: "PSVERSION_COMP") ?? number(values, key: "PSVERSION") ?? defaultShaderVersion
        let source = codeBlock(values, prefix: stage == .warp ? "warp_" : "comp_")
        let program = ProjectMDShaderTranslator.translate(stage: stage, version: version, source: source)
        try program.metalSource.write(
            to: URL(fileURLWithPath: arguments[2]), atomically: true, encoding: .utf8
        )
        print("status=\(program.status.rawValue) version=\(version) resources=\(program.resources.count) diagnostics=\(program.diagnostics.count)")
        for diagnostic in program.diagnostics {
            print("\(diagnostic.severity.rawValue) \(diagnostic.code): \(diagnostic.message)")
        }
        if ProcessInfo.processInfo.environment["PROJECTMD_SHADER_DUMP_NORMALIZED"] == "1" {
            print("NORMALIZED_SOURCE_BEGIN")
            print(program.normalizedSource)
            print("NORMALIZED_SOURCE_END")
        }
    }
}
