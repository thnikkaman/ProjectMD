import Foundation

private struct StageSummary {
    var absent = 0
    var translated = 0
    var unsupported = 0
    var sourceBytes = 0
    var metalBytes = 0
    var externalResources = 0
    var diagnostics = 0
    var errors = 0
    var codes: [String: Int] = [:]
    var examples: [String: [String]] = [:]

    mutating func add(_ program: ProjectMDShaderProgram, label: String) {
        switch program.status {
        case .absent: absent += 1
        case .translated: translated += 1
        case .unsupported: unsupported += 1
        }
        sourceBytes += program.sourceBytes
        metalBytes += program.metalSource.utf8.count
        externalResources += program.externalResourceCount
        diagnostics += program.diagnostics.count
        errors += program.errorCount
        for diagnostic in program.diagnostics {
            codes[diagnostic.code, default: 0] += 1
            if examples[diagnostic.code, default: []].count < 5 {
                examples[diagnostic.code, default: []].append(
                    "\(label): \(diagnostic.message)"
                )
            }
        }
    }
}

private struct CorpusSummary: Encodable {
    let schema = "projectmd.shader-corpus.v1"
    let reference = "projectM 4.1.7"
    let files: Int
    let filesWithWarp: Int
    let filesWithComposite: Int
    let warp: StageSummary
    let composite: StageSummary
}

extension StageSummary: Encodable {
    enum CodingKeys: String, CodingKey {
        case absent, translated, unsupported, sourceBytes, metalBytes
        case externalResources, diagnostics, errors, codes, examples
    }
}

private func parseValues(_ text: String) -> [String: String] {
    var values: [String: String] = [:]
    for rawLine in text.split(whereSeparator: \.isNewline) {
        let line = String(rawLine)
        guard let separator = line.firstIndex(of: "=") else { continue }
        let rawKey = line[..<separator].trimmingCharacters(in: .whitespaces)
        guard !rawKey.isEmpty else { continue }
        let key = String(rawKey)
        if values[key] == nil {
            values[key] = String(line[line.index(after: separator)...])
        }
    }
    return values
}

private func codeBlock(_ values: [String: String], prefix: String) -> String {
    var lines: [String] = []
    for index in 1...99_999 {
        guard let raw = values["\(prefix)\(index)"] else { break }
        var line = raw
        if line.first == "`" { line.removeFirst() }
        lines.append(line)
    }
    guard !lines.isEmpty else { return "" }
    return lines.joined(separator: "\n") + "\n"
}

private func number(_ values: [String: String], key: String) -> Int? {
    guard let raw = values[key],
          let match = raw.range(of: #"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)"#, options: .regularExpression) else {
        return nil
    }
    return Int(Float(raw[match]) ?? 0)
}

@main
struct ShaderCorpusChecks {
    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments.count >= 2 else {
            fputs("usage: ShaderCorpusChecks <corpus-root> <output-json> [output-md]\n", stderr)
            exit(2)
        }
        let root = URL(fileURLWithPath: arguments[0], isDirectory: true)
        let outputJSON = URL(fileURLWithPath: arguments[1])
        let outputMarkdown = arguments.count > 2 ? URL(fileURLWithPath: arguments[2]) : nil
        let emitDirectory = arguments.count > 3
            ? URL(fileURLWithPath: arguments[3], isDirectory: true)
            : nil
        let fileManager = FileManager.default
        if let emitDirectory {
            try fileManager.createDirectory(at: emitDirectory, withIntermediateDirectories: true)
        }
        let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        var files = 0
        var filesWithWarp = 0
        var filesWithComposite = 0
        var warp = StageSummary()
        var composite = StageSummary()
        var warpEmissionIndex = 0
        var compositeEmissionIndex = 0
        var emittedManifest: [String] = []
        let corpusLimit = ProcessInfo.processInfo.environment["PROJECTMD_SHADER_CORPUS_LIMIT"]
            .flatMap(Int.init)
        let stageLimit = ProcessInfo.processInfo.environment["PROJECTMD_SHADER_STAGE_LIMIT"]
            .flatMap(Int.init)
        let debugCorpus = ProcessInfo.processInfo.environment["PROJECTMD_SHADER_CORPUS_DEBUG"] == "1"
        var enumeratedItems = 0
        while let item = enumerator?.nextObject() as? URL {
            enumeratedItems += 1
            if debugCorpus {
                let line = "Shader corpus item: index=\(enumeratedItems) files=\(files) path=\(item.path)\n"
                FileHandle.standardOutput.write(Data(line.utf8))
            }
            if let corpusLimit, files >= corpusLimit { break }
            if let stageLimit, stageLimit > 0, emittedManifest.count >= stageLimit { break }
            guard item.pathExtension.lowercased() == "milk",
                  (try? item.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                  let text = try? String(contentsOf: item, encoding: .utf8) else { continue }
            files += 1
            if debugCorpus {
                let line = "Shader corpus processing: file=\(files) path=\(item.path)\n"
                FileHandle.standardOutput.write(Data(line.utf8))
            }
            let values = parseValues(text)
            let presetVersion = number(values, key: "version") ?? 0
            let defaultShaderVersion = presetVersion >= 200 ? 2 : 0
            let warpVersion = number(values, key: "PSVERSION_WARP")
                ?? number(values, key: "PSVERSION") ?? defaultShaderVersion
            let compositeVersion = number(values, key: "PSVERSION_COMP")
                ?? number(values, key: "PSVERSION") ?? defaultShaderVersion
            let warpSource = codeBlock(values, prefix: "warp_")
            let compositeSource = codeBlock(values, prefix: "comp_")
            if !warpSource.isEmpty { filesWithWarp += 1 }
            if !compositeSource.isEmpty { filesWithComposite += 1 }
            let warpProgram = ProjectMDShaderTranslator.translate(
                stage: .warp, version: warpVersion, source: warpSource
            )
            warp.add(warpProgram, label: item.path)
            if let emitDirectory, warpProgram.status == .translated {
                let filename = String(format: "warp-%06d.metal", warpEmissionIndex)
                try warpProgram.metalSource.write(
                    to: emitDirectory.appendingPathComponent(filename),
                    atomically: true,
                    encoding: .utf8
                )
                emittedManifest.append("\(filename)\twarp\t\(item.path)")
                warpEmissionIndex += 1
            }

            let compositeProgram = ProjectMDShaderTranslator.translate(
                stage: .composite, version: compositeVersion, source: compositeSource
            )
            composite.add(compositeProgram, label: item.path)
            if let emitDirectory, compositeProgram.status == .translated {
                let filename = String(format: "composite-%06d.metal", compositeEmissionIndex)
                try compositeProgram.metalSource.write(
                    to: emitDirectory.appendingPathComponent(filename),
                    atomically: true,
                    encoding: .utf8
                )
                emittedManifest.append("\(filename)\tcomposite\t\(item.path)")
                compositeEmissionIndex += 1
            }
        }

        if let emitDirectory {
            try emittedManifest.joined(separator: "\n").appending("\n").write(
                to: emitDirectory.appendingPathComponent("manifest.tsv"),
                atomically: true,
                encoding: .utf8
            )
        }

        let summary = CorpusSummary(
            files: files,
            filesWithWarp: filesWithWarp,
            filesWithComposite: filesWithComposite,
            warp: warp,
            composite: composite
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(summary).write(to: outputJSON, options: .atomic)
        if let outputMarkdown {
            let totalStages = warp.translated + warp.unsupported + composite.translated + composite.unsupported
            let md = """
            # ProjectMD shader translation corpus inventory

            - **Reference:** projectM 4.1.7
            - **Schema:** projectmd.shader-corpus.v1
            - **Preset files:** \(files)
            - **Warp-bearing files:** \(filesWithWarp)
            - **Composite-bearing files:** \(filesWithComposite)
            - **Shader stages with source:** \(totalStages)

            | Stage | Absent | Translated | Unsupported | Errors | External resources | Source bytes | Generated Metal bytes |
            |---|---:|---:|---:|---:|---:|---:|---:|
            | Warp | \(warp.absent) | \(warp.translated) | \(warp.unsupported) | \(warp.errors) | \(warp.externalResources) | \(warp.sourceBytes) | \(warp.metalBytes) |
            | Composite | \(composite.absent) | \(composite.translated) | \(composite.unsupported) | \(composite.errors) | \(composite.externalResources) | \(composite.sourceBytes) | \(composite.metalBytes) |

            ## Diagnostic codes

            | Code | Count |
            |---|---:|
            \(diagnosticRows(warp: warp, composite: composite))

            ## Sample diagnostics

            \(diagnosticExamples(warp: warp, composite: composite))

            This is translation inventory evidence, not a visual-parity or physical-qualification result. Metal compilation, binding reflection, reference differential output, and accepted-corpus policy remain separate gates.
            """
            try md.write(to: outputMarkdown, atomically: true, encoding: .utf8)
        }
        print("Shader corpus checks passed: files=\(files) warp=\(warp.translated)/\(warp.unsupported) composite=\(composite.translated)/\(composite.unsupported) emitted=\(emittedManifest.count)")
    }

    private static func diagnosticRows(warp: StageSummary, composite: StageSummary) -> String {
        var counts: [String: Int] = [:]
        for (code, count) in warp.codes { counts[code, default: 0] += count }
        for (code, count) in composite.codes { counts[code, default: 0] += count }
        return counts.keys.sorted().map { "| `\($0)` | \(counts[$0] ?? 0) |" }.joined(separator: "\n")
    }

    private static func diagnosticExamples(warp: StageSummary, composite: StageSummary) -> String {
        var examples: [String: [String]] = [:]
        for (code, values) in warp.examples { examples[code, default: []].append(contentsOf: values) }
        for (code, values) in composite.examples { examples[code, default: []].append(contentsOf: values) }
        return examples.keys.sorted().map { code in
            let values = examples[code, default: []].prefix(5)
            return "### `\(code)`\n" + values.map { "- `\($0.replacingOccurrences(of: "`", with: "'"))`" }.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }
}
