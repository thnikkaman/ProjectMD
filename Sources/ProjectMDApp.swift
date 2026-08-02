import SwiftUI
import Foundation

@main
struct ProjectMDApp: App {
    @StateObject private var model = ProjectMDAppModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
    }
}

@MainActor
final class ProjectMDAppModel: ObservableObject {
    @Published private(set) var playbackState = PlaybackState.stopped
    @Published private(set) var rendererState = RendererState.placeholder
    @Published private(set) var diagnosticsEnabled: Bool
    @Published private(set) var diagnosticsPreview = "No diagnostic events yet."

    private let playbackController: PlaybackController
    private let visualizerController: VisualizerController
    private let diagnostics: ProjectMDDiagnostics

    init(
        playbackController: PlaybackController = AppOwnedPlaybackController(),
        visualizerController: VisualizerController = ProjectMVisualizerController(),
        diagnostics: ProjectMDDiagnostics = ProjectMDDiagnostics()
    ) {
        self.playbackController = playbackController
        self.visualizerController = visualizerController
        self.diagnostics = diagnostics
        self.diagnosticsEnabled = diagnostics.isEnabled
        diagnostics.record(event: "app.launch", fields: ["renderer": "placeholder"])
        refreshDiagnosticsPreview()
    }

    func startProofOfConcept() {
        diagnostics.record(event: "playback.start", fields: ["source": "app-owned-placeholder"])
        playbackController.start()
        diagnostics.record(event: "playback.state", fields: ["state": playbackController.state.rawValue])

        diagnostics.record(
            event: "pcm.adapter.ready",
            fields: ["sample_rate": "not-configured", "channels": "not-configured"]
        )

        diagnostics.record(event: "renderer.start", fields: ["backend": "placeholder"])
        visualizerController.start()
        diagnostics.record(event: "renderer.state", fields: ["state": visualizerController.state.rawValue])

        playbackState = playbackController.state
        rendererState = visualizerController.state
        refreshDiagnosticsPreview()
    }

    func setDiagnosticsEnabled(_ enabled: Bool) {
        diagnostics.setEnabled(enabled)
        diagnosticsEnabled = diagnostics.isEnabled
        if enabled {
            diagnostics.record(event: "diagnostics.enabled", fields: ["destination": "app-documents"])
        }
        refreshDiagnosticsPreview()
    }

    func refreshDiagnosticsPreview() {
        diagnosticsPreview = diagnostics.recentText()
    }
}

/// A small, local-only structured log. It uses a serial queue so file I/O
/// never runs on the SwiftUI main actor or a future real-time audio callback.
final class ProjectMDDiagnostics {
    private let queue = DispatchQueue(label: "com.thnikkaman.ProjectMD.diagnostics")
    private let fileURL: URL
    private let maxBytes = 512 * 1024
    private var enabled: Bool

    init(fileURL: URL? = nil) {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.fileURL = fileURL ?? documentsURL.appendingPathComponent("ProjectMD-Diagnostics.log")
        self.enabled = UserDefaults.standard.object(forKey: "diagnosticsLoggingEnabled") as? Bool ?? false
    }

    var isEnabled: Bool {
        queue.sync { enabled }
    }

    func setEnabled(_ enabled: Bool) {
        queue.sync {
            self.enabled = enabled
            UserDefaults.standard.set(enabled, forKey: "diagnosticsLoggingEnabled")
        }
    }

    func record(event: String, fields: [String: String] = [:]) {
        queue.async {
            guard self.enabled else { return }

            let timestamp = ISO8601DateFormatter().string(from: Date())
            let safeFields = fields.keys.sorted().compactMap { key -> String? in
                guard let value = fields[key] else { return nil }
                let sanitizedValue = value.replacingOccurrences(of: "\n", with: " ")
                return "\(key)=\(sanitizedValue)"
            }
            let line = ([timestamp, "event=\(event)"] + safeFields).joined(separator: " ") + "\n"
            self.append(line)
        }
    }

    func recentText() -> String {
        queue.sync {
            guard let data = try? Data(contentsOf: fileURL),
                  let text = String(data: data, encoding: .utf8),
                  !text.isEmpty else {
                return "No diagnostic events yet."
            }
            return text.split(separator: "\n").suffix(12).joined(separator: "\n")
        }
    }

    private func append(_ line: String) {
        guard let data = line.data(using: .utf8) else { return }
        do {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                let handle = try FileHandle(forWritingTo: fileURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } else {
                try data.write(to: fileURL, options: .atomic)
            }
            trimIfNeeded()
        } catch {
            // Diagnostics must never affect playback or app startup.
        }
    }

    private func trimIfNeeded() {
        guard let data = try? Data(contentsOf: fileURL), data.count > maxBytes else { return }
        let tail = data.suffix(maxBytes / 2)
        try? tail.write(to: fileURL, options: .atomic)
    }
}

enum PlaybackState: String {
    case stopped
    case playing
}

enum RendererState: String {
    case placeholder
    case ready
}

protocol PlaybackController {
    var state: PlaybackState { get }
    func start()
}

final class AppOwnedPlaybackController: PlaybackController {
    private(set) var state = PlaybackState.stopped

    func start() {
        // The first implementation will schedule an app-owned audio file here.
        state = .playing
    }
}

protocol VisualizerController {
    var state: RendererState { get }
    func start()
}

final class ProjectMVisualizerController: VisualizerController {
    private(set) var state = RendererState.placeholder

    func start() {
        // projectM and its renderer bridge are added after the shell builds.
        state = .ready
    }
}

struct ContentView: View {
    @ObservedObject var model: ProjectMDAppModel

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "waveform")
                .font(.system(size: 56))
                .foregroundStyle(.tint)

            Text("ProjectMD")
                .font(.largeTitle.bold())

            Text("Visualizer shell ready")
                .foregroundStyle(.secondary)

            Text("Playback: \(model.playbackState.rawValue) · Renderer: \(model.rendererState.rawValue)")
                .font(.footnote.monospaced())

            Button("Start proof of concept") {
                model.startProofOfConcept()
            }
            .buttonStyle(.borderedProminent)

            Divider()

            Toggle(
                "Enable diagnostic logging",
                isOn: Binding(
                    get: { model.diagnosticsEnabled },
                    set: { model.setDiagnosticsEnabled($0) }
                )
            )

            Text("Logs stay in the app's Documents folder and contain no audio data or credentials.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView {
                Text(model.diagnosticsPreview)
                    .font(.caption2.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 160)

            Button("Refresh log preview") {
                model.refreshDiagnosticsPreview()
            }
            .font(.footnote)
        }
        .padding()
    }
}
