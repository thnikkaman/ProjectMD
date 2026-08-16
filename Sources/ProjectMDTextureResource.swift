import Foundation

/// The result of resolving one shader sampler without touching the renderer's
/// frame loop.  Internal projectM surfaces are represented explicitly rather
/// than as fake files; external resources must have a verified file or an
/// explicitly selected user texture before a translated shader can run.
enum ProjectMDTextureResourceStatus: String {
    case internalFeedback
    case internalBlur
    case internalNoise
    case resolved
    case missing
    case rejected
}

struct ProjectMDTextureResourceResolution {
    let sourceName: String
    let normalizedName: String
    let className: String
    let status: ProjectMDTextureResourceStatus
    let url: URL?
    let message: String

    var isExternallyBindable: Bool {
        status == .resolved && url != nil
    }
}

/// Resolves preset-relative resources with a bounded, root-contained search.
/// This is deliberately a pure Foundation layer: decoding/upload belongs to
/// MTKTextureLoader on the render resource queue, while this resolver can be
/// exercised in parser/conformance tests on a host without Metal.
enum ProjectMDTextureResourceResolver {
    private static let supportedExtensions = ["png", "jpg", "jpeg", "tga", "bmp", "gif"]

    static func resolve(
        resource: ProjectMDShaderResource,
        presetURL: URL?,
        explicitURL: URL?,
        bundle: Bundle = .main,
        maximumBytes: Int = 64 * 1024 * 1024
    ) -> ProjectMDTextureResourceResolution {
        switch resource.className {
        case "main":
            return ProjectMDTextureResourceResolution(
                sourceName: resource.sourceName,
                normalizedName: resource.normalizedName,
                className: resource.className,
                status: .internalFeedback,
                url: nil,
                message: "projectM feedback surface"
            )
        case "blur1", "blur2", "blur3":
            return ProjectMDTextureResourceResolution(
                sourceName: resource.sourceName,
                normalizedName: resource.normalizedName,
                className: resource.className,
                status: .internalBlur,
                url: nil,
                message: "projectM \(resource.className) surface"
            )
        default:
            break
        }

        // projectM's two-letter sampler qualifier is addressing state, not
        // part of the asset filename.  Keep this normalization in the
        // resolver as well as the translator so resources assembled by an
        // older cached program cannot accidentally search for `fw_clouds`.
        let builtinName = unqualifiedSamplerName(resource.normalizedName)
        if ["noise_lq", "noise_lq_lite", "noise_mq", "noise_hq",
            "noisevol_lq", "noisevol_hq"].contains(builtinName)
            || builtinName.range(of: #"^rand(?:0[0-9]|1[0-5])$"#, options: .regularExpression) != nil {
            return ProjectMDTextureResourceResolution(
                sourceName: resource.sourceName,
                normalizedName: resource.normalizedName,
                className: resource.className,
                status: .internalNoise,
                url: nil,
                message: "projectM generated noise/random resource"
            )
        }

        let resourceStem = unqualifiedSamplerName(resource.normalizedName)
        guard isSafeResourceStem(resourceStem) else {
            return ProjectMDTextureResourceResolution(
                sourceName: resource.sourceName,
                normalizedName: resource.normalizedName,
                className: resource.className,
                status: .rejected,
                url: nil,
                message: "resource name is not a simple sampler stem"
            )
        }

        var candidates: [URL] = []
        if let explicitURL {
            candidates.append(explicitURL)
        }
        if let presetURL {
            let presetDirectory = presetURL.deletingLastPathComponent()
            let presetRoot = presetDirectory.deletingLastPathComponent()
            candidates.append(contentsOf: candidateURLs(
                stem: resourceStem,
                directories: [
                    presetDirectory,
                    presetDirectory.appendingPathComponent("textures", isDirectory: true),
                    presetRoot.appendingPathComponent("textures", isDirectory: true),
                    presetRoot.appendingPathComponent("Sprites", isDirectory: true),
                    presetRoot.appendingPathComponent("sprites", isDirectory: true)
                ]
            ))
        }
        candidates.append(contentsOf: bundleURLs(stem: resourceStem, bundle: bundle))

        var sawOversized = false
        for candidate in uniqueURLs(candidates) {
            guard isRegularFile(candidate) else { continue }
            let bytes = fileSize(candidate)
            guard bytes <= maximumBytes else {
                sawOversized = true
                continue
            }
            return ProjectMDTextureResourceResolution(
                sourceName: resource.sourceName,
                normalizedName: resource.normalizedName,
                className: resource.className,
                status: .resolved,
                url: candidate.standardizedFileURL,
                message: "resolved \(bytes) bytes"
            )
        }

        let message = sawOversized
            ? "resource exceeds the \(maximumBytes)-byte decode budget"
            : "no verified preset or bundle resource matched the sampler stem"
        return ProjectMDTextureResourceResolution(
            sourceName: resource.sourceName,
            normalizedName: resource.normalizedName,
            className: resource.className,
            status: .missing,
            url: nil,
            message: message
        )
    }

    private static func isSafeResourceStem(_ stem: String) -> Bool {
        guard !stem.isEmpty, stem.count <= 128 else { return false }
        return stem.unicodeScalars.allSatisfy { scalar in
            let value = scalar.value
            return value == 0x5F || value == 0x2D
                || (value >= 0x30 && value <= 0x39)
                || (value >= 0x41 && value <= 0x5A)
                || (value >= 0x61 && value <= 0x7A)
        }
    }

    private static func unqualifiedSamplerName(_ name: String) -> String {
        let lower = name.lowercased()
        let prefixes = ["fc_", "cf_", "fw_", "wf_", "pc_", "cp_", "pw_", "wp_"]
        for prefix in prefixes where lower.hasPrefix(prefix) {
            return String(name.dropFirst(prefix.count))
        }
        return name
    }

    private static func candidateURLs(stem: String, directories: [URL]) -> [URL] {
        directories.flatMap { directory in
            supportedExtensions.map { directory.appendingPathComponent(stem).appendingPathExtension($0) }
        }
    }

    private static func bundleURLs(stem: String, bundle: Bundle) -> [URL] {
        // The OpenGL reference gives projectM a stable texture-root list. The
        // iOS bundle keeps the same roots under MilkDrop3Test, so a sampler
        // such as `sampler_cells` must not be limited to the bundle's top
        // level. Keep the search bounded to the packaged roots rather than
        // walking the full preset catalog for every translated program.
        let subdirectories = [
            "MilkDrop3Test/textures",
            "MilkDrop3Test/sprites",
            "MilkDrop3Test",
            "textures",
            "sprites"
        ]
        var urls = supportedExtensions.compactMap {
            bundle.url(forResource: stem, withExtension: $0)
        }
        for subdirectory in subdirectories {
            urls.append(contentsOf: supportedExtensions.compactMap {
                bundle.url(forResource: stem, withExtension: $0, subdirectory: subdirectory)
            })
        }
        return urls
    }

    private static func uniqueURLs(_ urls: [URL]) -> [URL] {
        var seen = Set<String>()
        return urls.filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    private static func isRegularFile(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey]) else {
            return false
        }
        return values.isRegularFile == true
    }

    private static func fileSize(_ url: URL) -> Int {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
              let size = values.fileSize else { return 0 }
        return size
    }
}
