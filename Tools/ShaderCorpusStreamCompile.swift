import Foundation

private struct StageCounters {
    var absent = 0
    var translated = 0
    var unsupported = 0
    var compiled = 0
    var compileFailures = 0
    var sourceBytes = 0
    var metalBytes = 0
    var externalResources = 0
    var diagnostics = 0
}

/// Keep the corpus sweep's report handle short-lived. On long iOS-simulator
/// Metal sweeps, a single Foundation FileHandle can eventually surface as a
/// stale descriptor even though the compiler subprocesses are healthy.
/// Bounded buffering also avoids retaining one large String for the entire
/// corpus while preserving a usable partial report if a later stage fails.
private final class ReportWriter {
    private let path: String
    private var pending = Data()

    init(url: URL) {
        path = url.path
    }

    func writeLine(_ line: String) {
        pending.append(Data((line + "\n").utf8))
        if line.hasPrefix("FAIL\t") || line.hasPrefix("UNSUPPORTED\t")
            || pending.count >= 256 * 1024 {
            flush()
        }
    }

    func flush() {
        guard !pending.isEmpty,
              let handle = FileHandle(forWritingAtPath: path) else { return }
        handle.seekToEndOfFile()
        handle.write(pending)
        handle.closeFile()
        pending.removeAll(keepingCapacity: true)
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
          let match = raw.range(
              of: #"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)"#,
              options: .regularExpression
          ) else {
        return nil
    }
    return Int(Float(raw[match]) ?? 0)
}

private struct StageSpec {
    let stage: ProjectMDShaderStage
    let keyPrefix: String
    let versionKey: String
}

@main
struct ShaderCorpusStreamCompile {
    static func main() throws {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard arguments.count >= 3 else {
            fputs(
                "usage: ShaderCorpusStreamCompile <corpus-root> <report> <temp-directory>\n",
                stderr
            )
            exit(2)
        }

        let root = URL(fileURLWithPath: arguments[0], isDirectory: true)
        let reportURL = URL(fileURLWithPath: arguments[1])
        let tempDirectory = URL(fileURLWithPath: arguments[2], isDirectory: true)
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: reportURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try fileManager.createDirectory(at: tempDirectory, withIntermediateDirectories: true)

        let compileStage = ProcessInfo.processInfo.environment["PROJECTMD_SHADER_COMPILE_STAGE"] ?? "all"
        let compileLimit = Int(ProcessInfo.processInfo.environment["PROJECTMD_SHADER_COMPILE_LIMIT"] ?? "0") ?? 0
        let compileOffset = Int(ProcessInfo.processInfo.environment["PROJECTMD_SHADER_COMPILE_OFFSET"] ?? "0") ?? 0
        let corpusLimit = Int(ProcessInfo.processInfo.environment["PROJECTMD_SHADER_CORPUS_LIMIT"] ?? "0") ?? 0
        let sourceURL = tempDirectory.appendingPathComponent("current.metal")
        let airURL = tempDirectory.appendingPathComponent("current.air")

        try? fileManager.removeItem(at: reportURL)
        guard fileManager.createFile(atPath: reportURL.path, contents: nil) else {
            throw NSError(domain: "ProjectMD.ShaderCorpus", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "cannot open report for writing: \(reportURL.path)"
            ])
        }
        let report = ReportWriter(url: reportURL)
        defer { report.flush() }

        func writeLine(_ line: String) {
            report.writeLine(line)
        }

        writeLine("ProjectMD shader corpus Metal compile report")
        writeLine("reference=projectM 4.1.7")
        writeLine("sdk=iphonesimulator")
        writeLine("stage=\(compileStage)")
        writeLine("limit=\(compileLimit)")
        writeLine("offset=\(compileOffset)")
        writeLine("mode=streaming-single-stage")
        writeLine("corpus_limit=\(corpusLimit)")
        writeLine("corpus_root=\(root.path)")
        writeLine("started_at=\(Self.timestamp())")

        let stages = [
            StageSpec(stage: .warp, keyPrefix: "warp_", versionKey: "PSVERSION_WARP"),
            StageSpec(stage: .composite, keyPrefix: "comp_", versionKey: "PSVERSION_COMP")
        ]
        let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        var files = 0
        var translatedStages = 0
        var unsupportedStages = 0
        var processedStages = 0
        var translatedOrdinal = 0
        var compileFailures = 0
        var warp = StageCounters()
        var composite = StageCounters()

        stageLoop: while let item = enumerator?.nextObject() as? URL {
            if corpusLimit > 0, files >= corpusLimit { break }
            guard item.pathExtension.lowercased() == "milk",
                  (try? item.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                  let text = try? String(contentsOf: item, encoding: .utf8) else {
                continue
            }
            files += 1
            let values = parseValues(text)
            let presetVersion = number(values, key: "version") ?? 0
            let defaultShaderVersion = presetVersion >= 200 ? 2 : 0

            for spec in stages {
                if compileStage != "all" && compileStage != spec.stage.rawValue {
                    continue
                }
                let source = codeBlock(values, prefix: spec.keyPrefix)
                var counters: StageCounters
                switch spec.stage {
                case .warp: counters = warp
                case .composite: counters = composite
                }
                guard !source.isEmpty else {
                    counters.absent += 1
                    switch spec.stage {
                    case .warp: warp = counters
                    case .composite: composite = counters
                    }
                    continue
                }

                let version = number(values, key: spec.versionKey)
                    ?? number(values, key: "PSVERSION")
                    ?? defaultShaderVersion
                let program = ProjectMDShaderTranslator.translate(
                    stage: spec.stage, version: version, source: source
                )
                counters.sourceBytes += program.sourceBytes
                counters.metalBytes += program.metalSource.utf8.count
                counters.externalResources += program.externalResourceCount
                counters.diagnostics += program.diagnostics.count

                switch program.status {
                case .absent:
                    counters.absent += 1
                case .unsupported:
                    counters.unsupported += 1
                    unsupportedStages += 1
                    writeLine("UNSUPPORTED\t\(spec.stage.rawValue)\t\(item.path)\t\(Self.diagnosticExcerpt(program))")
                case .translated:
                    translatedOrdinal += 1
                    counters.translated += 1
                    translatedStages += 1
                    if translatedOrdinal <= compileOffset {
                        switch spec.stage {
                        case .warp: warp = counters
                        case .composite: composite = counters
                        }
                        continue
                    }
                    if compileLimit > 0 && processedStages >= compileLimit {
                        switch spec.stage {
                        case .warp: warp = counters
                        case .composite: composite = counters
                        }
                        break stageLoop
                    }
                    processedStages += 1
                    try program.metalSource.write(to: sourceURL, atomically: false, encoding: .utf8)
                    let result = try Self.compile(sourceURL: sourceURL, airURL: airURL)
                    if result.success {
                        counters.compiled += 1
                        writeLine("PASS\t\(spec.stage.rawValue)\t\(item.path)")
                    } else {
                        counters.compileFailures += 1
                        compileFailures += 1
                        writeLine(
                            "FAIL\t\(spec.stage.rawValue)\t\(item.path)\t\(Self.sanitize(result.stderr))"
                        )
                    }
                    try? fileManager.removeItem(at: sourceURL)
                    try? fileManager.removeItem(at: airURL)
                }

                switch spec.stage {
                case .warp: warp = counters
                case .composite: composite = counters
                }
                if processedStages > 0 && processedStages % 100 == 0 {
                    print(
                        "Shader corpus stream progress: files=\(files) processed=\(processedStages) "
                            + "translated=\(translatedStages) unsupported=\(unsupportedStages) "
                            + "compile_failures=\(compileFailures)"
                    )
                }
            }
        }

        writeLine("files=\(files)")
        writeLine("translated_stages=\(translatedStages)")
        writeLine("unsupported_stages=\(unsupportedStages)")
        writeLine("processed=\(processedStages)")
        writeLine("passed=\(processedStages - compileFailures)")
        writeLine("failed=\(compileFailures)")
        writeLine("warp_absent=\(warp.absent)")
        writeLine("warp_translated=\(warp.translated)")
        writeLine("warp_unsupported=\(warp.unsupported)")
        writeLine("composite_absent=\(composite.absent)")
        writeLine("composite_translated=\(composite.translated)")
        writeLine("composite_unsupported=\(composite.unsupported)")
        writeLine("finished_at=\(Self.timestamp())")

        print(
            "Shader corpus stream compile checks passed: files=\(files) "
                + "processed=\(processedStages) passed=\(processedStages - compileFailures) "
                + "failed=\(compileFailures) unsupported=\(unsupportedStages)"
        )
        if compileFailures > 0 {
            exit(1)
        }
    }

    private static func compile(
        sourceURL: URL, airURL: URL
    ) throws -> (success: Bool, stderr: String) {
        let errorPipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = [
            "-sdk", "iphonesimulator", "metal", "-c",
            sourceURL.path, "-o", airURL.path
        ]
        process.standardError = errorPipe
        try process.run()
        // The parent does not write to the pipe. Close its write end before
        // reading so EOF is governed solely by the compiler child, and close
        // the read handle after every stage to avoid exhausting descriptors
        // during the unbounded corpus sweep.
        errorPipe.fileHandleForWriting.closeFile()
        let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
        errorPipe.fileHandleForReading.closeFile()
        process.waitUntilExit()
        return (
            process.terminationStatus == 0,
            String(data: errorData, encoding: .utf8) ?? ""
        )
    }

    private static func diagnosticExcerpt(_ program: ProjectMDShaderProgram) -> String {
        sanitize(program.diagnostics.map(\.message).joined(separator: " | "))
    }

    private static func sanitize(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .replacingOccurrences(of: "\t", with: " ")
    }

    private static func timestamp() -> String {
        ISO8601DateFormatter().string(from: Date())
    }
}
