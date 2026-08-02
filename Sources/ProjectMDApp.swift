import SwiftUI
import Foundation
import AVFoundation
import MetalKit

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
        playbackController: PlaybackController? = nil,
        visualizerController: VisualizerController? = nil,
        diagnostics: ProjectMDDiagnostics = ProjectMDDiagnostics()
    ) {
        self.diagnostics = diagnostics
        self.playbackController = playbackController ?? AppOwnedPlaybackController(diagnostics: diagnostics)
        self.visualizerController = visualizerController ?? ProjectMVisualizerController(diagnostics: diagnostics)
        self.diagnosticsEnabled = diagnostics.isEnabled
        diagnostics.record(event: "app.launch", fields: ["renderer": "placeholder"])
        refreshDiagnosticsPreview()
    }

    func startProofOfConcept() {
        diagnostics.record(event: "playback.start", fields: ["source": "generated-sine"])
        playbackController.start()
        diagnostics.record(event: "playback.state", fields: ["state": playbackController.state.rawValue])
        diagnostics.record(event: "renderer.start", fields: ["backend": "projectm"])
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
    case failed
}

enum RendererState: String {
    case placeholder
    case metalPreview
    case projectMReady
}

protocol PlaybackController {
    var state: PlaybackState { get }
    func start()
}

final class AppOwnedPlaybackController: PlaybackController {
    private let engine = AVAudioEngine()
    private let audioFormat: AVAudioFormat
    private let pcmAdapter = PCMAdapter()
    private let diagnostics: ProjectMDDiagnostics
    private(set) var state = PlaybackState.stopped
    private var sourceNode: AVAudioSourceNode?

    init(diagnostics: ProjectMDDiagnostics) {
        self.diagnostics = diagnostics
        self.audioFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    }

    func start() {
        guard state != .playing else {
            diagnostics.record(event: "playback.start.ignored", fields: ["reason": "already-playing"])
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)

            var phase = 0.0
            let phaseIncrement = 2.0 * Double.pi * 220.0 / audioFormat.sampleRate
            let node = AVAudioSourceNode(format: audioFormat) { _, _, frameCount, audioBufferList in
                let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
                for buffer in buffers {
                    guard let data = buffer.mData else { continue }
                    let sampleCount = Int(frameCount) * max(Int(buffer.mNumberChannels), 1)
                    let samples = data.assumingMemoryBound(to: Float.self)
                    for index in 0..<sampleCount {
                        samples[index] = Float(sin(phase) * 0.1)
                        phase += phaseIncrement
                        if phase >= 2.0 * Double.pi { phase -= 2.0 * Double.pi }
                    }
                }
                return noErr
            }

            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: audioFormat)
            engine.mainMixerNode.installTap(onBus: 0, bufferSize: 512, format: audioFormat) { [pcmAdapter] buffer, _ in
                pcmAdapter.receive(buffer)
            }
            engine.prepare()
            try engine.start()

            sourceNode = node
            state = .playing
            diagnostics.record(
                event: "pcm.adapter.ready",
                fields: ["sample_rate": "44100", "channels": "2", "buffer_frames": "512"]
            )
            diagnostics.record(event: "audio.engine.started", fields: ["source": "generated-sine"])
        } catch {
            state = .failed
            diagnostics.record(event: "playback.failure", fields: ["reason": String(describing: error)])
        }
    }
}

final class PCMAdapter {
    func receive(_ buffer: AVAudioPCMBuffer) {
        // The projectM bridge will consume these frames in the next phase.
        _ = buffer.frameLength
    }
}

protocol VisualizerController {
    var state: RendererState { get }
    func start()
}

protocol ProjectMBridge {
    func start() -> Bool
}

final class UnavailableProjectMBridge: ProjectMBridge {
    func start() -> Bool { false }
}

final class ProjectMVisualizerController: VisualizerController {
    private let bridge: ProjectMBridge
    private let diagnostics: ProjectMDDiagnostics
    private(set) var state = RendererState.placeholder

    init(diagnostics: ProjectMDDiagnostics, bridge: ProjectMBridge = UnavailableProjectMBridge()) {
        self.diagnostics = diagnostics
        self.bridge = bridge
    }

    func start() {
        if bridge.start() {
            state = .projectMReady
            diagnostics.record(event: "renderer.backend.ready", fields: ["backend": "projectm"])
        } else {
            state = .metalPreview
            diagnostics.record(event: "renderer.backend.unavailable", fields: ["backend": "projectm"])
            diagnostics.record(event: "renderer.metal.preview.started", fields: ["fps": "60"])
        }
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

            MetalVisualizerView(isActive: model.playbackState == .playing)
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: 18))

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

struct MetalVisualizerView: UIViewRepresentable {
    let isActive: Bool

    func makeCoordinator() -> MetalPreviewRenderer {
        MetalPreviewRenderer()
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.delegate = context.coordinator
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 60
        view.enableSetNeedsDisplay = false
        view.isPaused = !isActive
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        view.isPaused = !isActive
    }
}

final class MetalPreviewRenderer: NSObject, MTKViewDelegate {
    private var commandQueue: MTLCommandQueue?
    private var phase = 0.0

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // The clear-only preview has no size-dependent resources yet.
    }

    func draw(in view: MTKView) {
        guard let device = view.device,
              commandQueue == nil || commandQueue?.device !== device else {
            drawFrame(in: view)
            return
        }
        commandQueue = device.makeCommandQueue()
        drawFrame(in: view)
    }

    private func drawFrame(in view: MTKView) {
        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue?.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }

        phase += 0.035
        let pulse = (sin(phase) + 1.0) * 0.5
        descriptor.colorAttachments[0].clearColor = MTLClearColor(
            red: 0.04 + pulse * 0.12,
            green: 0.12 + pulse * 0.28,
            blue: 0.26 + pulse * 0.55,
            alpha: 1.0
        )
        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
