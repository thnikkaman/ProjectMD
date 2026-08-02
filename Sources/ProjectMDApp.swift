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
    let diagnostics: ProjectMDDiagnostics
    let pcmAdapter: PCMAdapter

    init(
        playbackController: PlaybackController? = nil,
        visualizerController: VisualizerController? = nil,
        diagnostics: ProjectMDDiagnostics = ProjectMDDiagnostics()
    ) {
        self.diagnostics = diagnostics
        self.pcmAdapter = PCMAdapter()
        self.playbackController = playbackController ?? AppOwnedPlaybackController(
            diagnostics: diagnostics,
            pcmAdapter: pcmAdapter
        )
        self.visualizerController = visualizerController ?? ProjectMVisualizerController(
            diagnostics: diagnostics,
            pcmLevelProvider: pcmAdapter
        )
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
    private let pcmAdapter: PCMAdapter
    private let diagnostics: ProjectMDDiagnostics
    private(set) var state = PlaybackState.stopped
    private var sourceNode: AVAudioSourceNode?

    init(diagnostics: ProjectMDDiagnostics, pcmAdapter: PCMAdapter) {
        self.diagnostics = diagnostics
        self.pcmAdapter = pcmAdapter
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
                fields: [
                    "sample_rate": "44100",
                    "channels": "2",
                    "buffer_frames": "512",
                    "transport": "lock-free-atomic-level"
                ]
            )
            diagnostics.record(event: "audio.engine.started", fields: ["source": "generated-sine"])
        } catch {
            state = .failed
            diagnostics.record(event: "playback.failure", fields: ["reason": String(describing: error)])
        }
    }
}

protocol PCMLevelProvider: AnyObject {
    var currentLevel: Float { get }
}

final class PCMAdapter: PCMLevelProvider {
    private let levelStore: OpaquePointer

    init() {
        levelStore = projectmd_pcm_level_create()
    }

    deinit {
        projectmd_pcm_level_destroy(levelStore)
    }

    var currentLevel: Float {
        projectmd_pcm_level_read(levelStore)
    }

    func receive(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData else { return }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return }

        let samples = channelData[0]
        var sumOfSquares: Float = 0
        for frame in 0..<frameCount {
            let sample = samples[frame]
            sumOfSquares += sample * sample
        }
        let rms = sqrt(sumOfSquares / Float(frameCount))
        projectmd_pcm_level_write(levelStore, rms)
    }
}

protocol VisualizerController {
    var state: RendererState { get }
    func start()
}

protocol ProjectMBridge {
    var failureReason: String { get }
    func start() -> Bool
}

final class UnavailableProjectMBridge: ProjectMBridge {
    let failureReason = "metal-adaptation-not-linked"
    func start() -> Bool { false }
}

final class CProjectMBridge: ProjectMBridge {
    private let handle: OpaquePointer

    init?() {
        guard let handle = projectmd_projectm_bridge_create() else {
            return nil
        }
        self.handle = handle
    }

    deinit {
        projectmd_projectm_bridge_destroy(handle)
    }

    var failureReason: String {
        String(cString: projectmd_projectm_bridge_status_message(handle))
    }

    func start() -> Bool {
        projectmd_projectm_bridge_start(handle) != 0
    }
}

final class ProjectMVisualizerController: VisualizerController {
    private let bridge: ProjectMBridge
    private let diagnostics: ProjectMDDiagnostics
    let pcmLevelProvider: PCMLevelProvider
    private(set) var state = RendererState.placeholder

    init(
        diagnostics: ProjectMDDiagnostics,
        pcmLevelProvider: PCMLevelProvider,
        bridge: ProjectMBridge? = nil
    ) {
        self.diagnostics = diagnostics
        self.pcmLevelProvider = pcmLevelProvider
        self.bridge = bridge ?? CProjectMBridge() ?? UnavailableProjectMBridge()
    }

    func start() {
        if bridge.start() {
            state = .projectMReady
            diagnostics.record(event: "renderer.backend.ready", fields: ["backend": "projectm"])
        } else {
            state = .metalPreview
            diagnostics.record(
                event: "renderer.backend.unavailable",
                fields: ["backend": "projectm", "reason": bridge.failureReason]
            )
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

            MetalVisualizerView(
                isActive: true,
                levelProvider: model.pcmAdapter,
                diagnostics: model.diagnostics
            )
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: 18))

            Text("Playback: \(model.playbackState.rawValue) · Renderer: \(model.rendererState.rawValue)")
                .font(.footnote.monospaced())

            Text("Preset: Concentric Feedback · Metal subset v1")
                .font(.footnote)
                .foregroundStyle(.secondary)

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
    let levelProvider: PCMLevelProvider
    let diagnostics: ProjectMDDiagnostics

    func makeCoordinator() -> MetalPreviewRenderer {
        MetalPreviewRenderer(levelProvider: levelProvider, diagnostics: diagnostics)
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
    private let levelProvider: PCMLevelProvider
    private let diagnostics: ProjectMDDiagnostics
    private let preset: ProjectMDPreset
    private var commandQueue: MTLCommandQueue?
    private var feedbackPipeline: MTLRenderPipelineState?
    private var presentPipeline: MTLRenderPipelineState?
    private var samplerState: MTLSamplerState?
    private var feedbackTextures: [MTLTexture] = []
    private var readTextureIndex = 0
    private var textureSize = CGSize.zero
    private var phase = 0.0
    private var frameCount = 0

    init(
        levelProvider: PCMLevelProvider,
        diagnostics: ProjectMDDiagnostics,
        preset: ProjectMDPreset = .concentricFeedback
    ) {
        self.levelProvider = levelProvider
        self.diagnostics = diagnostics
        self.preset = preset
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        textureSize = .zero
        diagnostics.record(event: "renderer.metal.resize", fields: [
            "width": String(Int(size.width)),
            "height": String(Int(size.height))
        ])
    }

    func draw(in view: MTKView) {
        guard let device = view.device else { return }
        if commandQueue == nil {
            commandQueue = device.makeCommandQueue()
        }
        if feedbackPipeline == nil || presentPipeline == nil || samplerState == nil {
            makePipelines(device: device, pixelFormat: view.colorPixelFormat)
        }
        makeFeedbackTexturesIfNeeded(device: device, size: view.drawableSize)
        guard feedbackPipeline != nil, presentPipeline != nil, samplerState != nil else {
            diagnostics.record(event: "renderer.metal.pipeline.failed")
            return
        }
        guard feedbackTextures.count == 2 else {
            diagnostics.record(event: "renderer.metal.textures.failed", fields: [
                "expected": "2",
                "actual": String(feedbackTextures.count)
            ])
            return
        }
        drawFrame(in: view)
    }

    private func drawFrame(in view: MTKView) {
        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue?.makeCommandBuffer(),
              feedbackTextures.count == 2,
              let feedbackPipeline,
              let presentPipeline,
              let samplerState else {
            return
        }

        phase += 0.035
        let animatedPulse = (sin(phase) + 1.0) * 0.5
        let audioPulse = min(max(Double(levelProvider.currentLevel) * 8.0, 0.0), 1.0)
        let pulse = max(animatedPulse, audioPulse)
        let readTexture = feedbackTextures[readTextureIndex]
        let writeTexture = feedbackTextures[1 - readTextureIndex]
        var uniforms = preset.frameUniforms(
            time: Float(phase),
            pulse: Float(pulse),
            aspect: Float(view.drawableSize.width / max(view.drawableSize.height, 1))
        )

        let feedbackDescriptor = MTLRenderPassDescriptor()
        feedbackDescriptor.colorAttachments[0].texture = writeTexture
        feedbackDescriptor.colorAttachments[0].loadAction = .clear
        feedbackDescriptor.colorAttachments[0].storeAction = .store
        feedbackDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.02, green: 0.04, blue: 0.10, alpha: 1)
        guard let feedbackEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: feedbackDescriptor) else {
            return
        }
        feedbackEncoder.setRenderPipelineState(feedbackPipeline)
        feedbackEncoder.setFragmentTexture(readTexture, index: 0)
        feedbackEncoder.setFragmentSamplerState(samplerState, index: 0)
        feedbackEncoder.setFragmentBytes(
            &uniforms,
            length: MemoryLayout<ProjectMDFrameUniforms>.stride,
            index: 0
        )
        feedbackEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        feedbackEncoder.endEncoding()

        descriptor.colorAttachments[0].loadAction = .dontCare
        descriptor.colorAttachments[0].storeAction = .store
        guard let presentEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }
        presentEncoder.setRenderPipelineState(presentPipeline)
        presentEncoder.setFragmentTexture(writeTexture, index: 0)
        presentEncoder.setFragmentSamplerState(samplerState, index: 0)
        presentEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        presentEncoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
        readTextureIndex = 1 - readTextureIndex
        frameCount += 1
        if frameCount == 1 {
            diagnostics.record(event: "renderer.metal.resources.ready", fields: [
                "textures": "2",
                "width": String(Int(view.drawableSize.width)),
                "height": String(Int(view.drawableSize.height)),
                "preset": preset.identifier,
                "preset_version": String(preset.version)
            ])
        } else if frameCount % 60 == 0 {
            diagnostics.record(event: "renderer.metal.frame", fields: [
                "count": String(frameCount),
                "fps_target": "60"
            ])
        }
    }

    private func makePipelines(device: MTLDevice, pixelFormat: MTLPixelFormat) {
        guard let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name: "projectmd_fullscreen_vertex"),
              let feedback = library.makeFunction(name: "projectmd_feedback_fragment"),
              let present = library.makeFunction(name: "projectmd_present_fragment") else {
            return
        }

        let feedbackDescriptor = MTLRenderPipelineDescriptor()
        feedbackDescriptor.vertexFunction = vertex
        feedbackDescriptor.fragmentFunction = feedback
        feedbackDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        feedbackPipeline = try? device.makeRenderPipelineState(descriptor: feedbackDescriptor)

        let presentDescriptor = MTLRenderPipelineDescriptor()
        presentDescriptor.vertexFunction = vertex
        presentDescriptor.fragmentFunction = present
        presentDescriptor.colorAttachments[0].pixelFormat = pixelFormat
        presentPipeline = try? device.makeRenderPipelineState(descriptor: presentDescriptor)

        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.minFilter = .linear
        samplerDescriptor.magFilter = .linear
        samplerDescriptor.sAddressMode = .repeat
        samplerDescriptor.tAddressMode = .repeat
        samplerState = device.makeSamplerState(descriptor: samplerDescriptor)
    }

    private func makeFeedbackTexturesIfNeeded(device: MTLDevice, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        guard feedbackTextures.count != 2 || textureSize != size else { return }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: Int(size.width),
            height: Int(size.height),
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        feedbackTextures = [
            device.makeTexture(descriptor: descriptor),
            device.makeTexture(descriptor: descriptor)
        ].compactMap { $0 }
        readTextureIndex = 0
        textureSize = size
    }
}
