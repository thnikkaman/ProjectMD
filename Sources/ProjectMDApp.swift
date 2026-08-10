import SwiftUI
import UIKit
import Foundation
import AVFoundation
import MetalKit
import UniformTypeIdentifiers
import Combine
import QuartzCore

@main
struct ProjectMDApp: App {
    @UIApplicationDelegateAdaptor(ProjectMDAppDelegate.self) private var appDelegate
    @StateObject private var model = ProjectMDAppModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
    }
}

final class ProjectMDAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        ProjectMDOrientationPolicy.supportedOrientations
    }
}

@MainActor
final class ProjectMDOrientationPolicy {
    private static var fullscreenEnabled = false

    static var supportedOrientations: UIInterfaceOrientationMask {
        fullscreenEnabled ? [.portrait, .landscapeLeft, .landscapeRight] : .portrait
    }

    static func setFullscreen(_ fullscreen: Bool) {
        fullscreenEnabled = fullscreen
        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState != .unattached }),
              let window = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first else {
            return
        }
        window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        let orientations: UIInterfaceOrientationMask = fullscreen
            ? [.portrait, .landscapeLeft, .landscapeRight]
            : .portrait
        windowScene.requestGeometryUpdate(
            UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: orientations)
        ) { error in
            NSLog("ProjectMD orientation update failed: %@", error.localizedDescription)
        }
    }
}

@MainActor
final class ProjectMDAppModel: ObservableObject {
    @Published private(set) var playbackState = PlaybackState.stopped
    @Published private(set) var rendererState = RendererState.placeholder
    @Published private(set) var diagnosticsEnabled: Bool
    @Published private(set) var diagnosticsPreview = "No diagnostic events yet."

    private var playbackController: PlaybackController
    private let visualizerController: VisualizerController
    let diagnostics: ProjectMDDiagnostics
    let pcmAdapter: PCMAdapter

    var playbackProgress: Double? {
        playbackController.progress
    }

    var playbackElapsed: TimeInterval? {
        playbackController.elapsed
    }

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
        self.playbackController.onPlaybackEnded = { [weak self] in
            DispatchQueue.main.async {
                self?.handlePlaybackEnded()
            }
        }
        diagnostics.record(event: "app.launch", fields: ["renderer": "placeholder"])
        refreshDiagnosticsPreview()
    }

    func startProofOfConcept(tone: ProjectMDTestTone, fileURL: URL? = nil, loopFile: Bool = false) {
        diagnostics.record(event: "playback.start", fields: [
            "source": fileURL == nil
                ? (tone.isSweep ? "generated-sweep" : "generated-sine")
                : "app-owned-audio-file",
            "frequency_hz": String(Int(tone.frequency))
        ])
        playbackController.start(
            frequency: tone.frequency,
            sweep: tone.isSweep,
            fileURL: fileURL,
            loopFile: loopFile
        )
        diagnostics.record(event: "playback.state", fields: ["state": playbackController.state.rawValue])
        diagnostics.record(event: "renderer.start", fields: ["backend": "metal-milkdrop-subset"])
        visualizerController.start()
        diagnostics.record(event: "renderer.state", fields: ["state": visualizerController.state.rawValue])

        playbackState = playbackController.state
        rendererState = visualizerController.state
        refreshDiagnosticsPreview()
    }

    func stopProofOfConcept() {
        playbackController.stop()
        pcmAdapter.reset()
        diagnostics.record(event: "playback.stop")
        playbackState = playbackController.state
        refreshDiagnosticsPreview()
    }

    func pauseProofOfConcept() {
        playbackController.pause()
        diagnostics.record(event: "playback.pause")
        playbackState = playbackController.state
        refreshDiagnosticsPreview()
    }

    func resumeProofOfConcept() {
        playbackController.resume()
        diagnostics.record(event: "playback.resume")
        playbackState = playbackController.state
        refreshDiagnosticsPreview()
    }

    func restartGeneratedTone(_ tone: ProjectMDTestTone) {
        guard playbackState == .playing || playbackState == .paused else { return }
        stopProofOfConcept()
        startProofOfConcept(tone: tone)
    }

    func evaluateProjectMExpression(time: Float, bass: Float, mid: Float, treble: Float) -> Float {
        visualizerController.evaluateExpression(time: time, bass: bass, mid: mid, treble: treble)
    }

    func prepareProjectMShapeRuntime(_ preset: ProjectMDPreset) {
        visualizerController.prepareShapeRuntime(preset)
    }

    func evaluateProjectMShape(
        shapeIndex: Int,
        instance: Int,
        count: Int,
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float,
        bassAtt: Float,
        midAtt: Float,
        trebleAtt: Float,
        reg32: Float
    ) -> SIMD4<Float> {
        visualizerController.evaluateShape(
            shapeIndex: shapeIndex, instance: instance, count: count, time: time, bass: bass, mid: mid,
            treble: treble, bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt, reg32: reg32
        )
    }

    private func handlePlaybackEnded() {
        guard playbackState == .playing else { return }
        playbackController.stop()
        pcmAdapter.reset()
        diagnostics.record(event: "playback.completed")
        playbackState = playbackController.state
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

enum ProjectMDTestTone: String, CaseIterable, Identifiable {
    case low
    case mid
    case high
    case sweep

    var id: String { rawValue }

    var frequency: Double {
        switch self {
        case .low: return 220
        case .mid: return 880
        case .high: return 3520
        case .sweep: return 220
        }
    }

    var isSweep: Bool { self == .sweep }

    var label: String {
        switch self {
        case .low: return "Low · 220 Hz"
        case .mid: return "Mid · 880 Hz"
        case .high: return "High · 3520 Hz"
        case .sweep: return "Sweep · 220–3520 Hz"
        }
    }
}

enum ProjectMDFrameRate: Int, CaseIterable, Identifiable {
    case thirty = 30
    case sixty = 60

    var id: Int { rawValue }
    var label: String { "\(rawValue) FPS" }
}

enum ProjectMDRenderQuality: String, CaseIterable, Identifiable {
    case reduced
    case native

    var id: String { rawValue }
    var label: String {
        switch self {
        case .reduced: return "Reduced"
        case .native: return "Native"
        }
    }

    var scale: CGFloat {
        self == .reduced ? 0.75 : 1.0
    }
}

final class ProjectMDRenderStats: ObservableObject {
    @Published private(set) var framesPerSecond: Double = 0
    @Published private(set) var frameTimeMilliseconds: Double = 0
    @Published private(set) var frameCount = 0
    @Published private(set) var droppedFrames = 0

    func update(fps: Double, frameTimeMilliseconds: Double, frameCount: Int, droppedFrames: Int) {
        self.framesPerSecond = fps
        self.frameTimeMilliseconds = frameTimeMilliseconds
        self.frameCount = frameCount
        self.droppedFrames = droppedFrames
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
    case paused
    case playing
    case failed
}

enum RendererState: String {
    case placeholder
    case metalPreview
    case metalMilkdropSubset
}

protocol PlaybackController {
    var state: PlaybackState { get }
    var progress: Double? { get }
    var elapsed: TimeInterval? { get }
    var onPlaybackEnded: (() -> Void)? { get set }
    func start(frequency: Double, sweep: Bool, fileURL: URL?, loopFile: Bool)
    func pause()
    func resume()
    func stop()
}

final class AppOwnedPlaybackController: NSObject, PlaybackController {
    private let engine = AVAudioEngine()
    private let audioFormat: AVAudioFormat
    private let pcmAdapter: PCMAdapter
    private let diagnostics: ProjectMDDiagnostics
    private(set) var state = PlaybackState.stopped
    var progress: Double? {
        fileStartTime == nil ? nil : currentFileProgress()
    }
    var elapsed: TimeInterval? {
        guard let fileStartTime else { return nil }
        let now = pauseStartTime ?? ProcessInfo.processInfo.systemUptime
        return max(now - fileStartTime - accumulatedPause, 0)
    }
    var onPlaybackEnded: (() -> Void)?
    private var sourceNode: AVAudioSourceNode?
    private var playerNode: AVAudioPlayerNode?
    private var fileAccessURL: URL?
    private var scheduledFile: AVAudioFile?
    private var loopFile = false
    private var fileStartTime: TimeInterval?
    private var accumulatedPause: TimeInterval = 0
    private var pauseStartTime: TimeInterval?

    init(diagnostics: ProjectMDDiagnostics, pcmAdapter: PCMAdapter) {
        self.diagnostics = diagnostics
        self.pcmAdapter = pcmAdapter
        self.audioFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        super.init()
    }

    func start(frequency: Double, sweep: Bool, fileURL: URL?, loopFile: Bool) {
        guard state == .stopped else {
            diagnostics.record(event: "playback.start.ignored", fields: ["reason": state.rawValue])
            return
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            self.loopFile = loopFile

            if let fileURL {
                guard fileURL.startAccessingSecurityScopedResource() else {
                    throw NSError(domain: "ProjectMDPlayback", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "Audio file access was denied."])
                }
                fileAccessURL = fileURL
                let file = try AVAudioFile(forReading: fileURL)
                let node = AVAudioPlayerNode()
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: file.processingFormat)
                scheduledFile = file
                playerNode = node
                fileStartTime = ProcessInfo.processInfo.systemUptime
                accumulatedPause = 0
                pauseStartTime = nil
                scheduleFile(file, on: node)
            } else {
                let node = AVAudioPlayerNode()
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: audioFormat)
                let generatedBuffer = makeGeneratedBuffer(frequency: frequency, sweep: sweep)
                node.scheduleBuffer(generatedBuffer, at: nil, options: .loops)
                playerNode = node
            }
            engine.mainMixerNode.installTap(onBus: 0, bufferSize: 512, format: nil) { [pcmAdapter] buffer, _ in
                pcmAdapter.receive(buffer)
            }
            engine.prepare()
            try engine.start()
            playerNode?.play()

            state = .playing
            diagnostics.record(
                event: "pcm.adapter.ready",
                fields: [
                    "sample_rate": "44100",
                    "channels": "2",
                    "buffer_frames": "512",
                    "transport": "lock-free-atomic-levels",
                    "analysis": "rms-transient-envelope-no-allocation",
                    "test_tone": "pulsed-0.12-to-0.48-peak"
                ]
            )
            diagnostics.record(event: "audio.engine.started", fields: [
                "source": fileURL == nil
                    ? (sweep ? "generated-sweep" : "generated-sine")
                    : "app-owned-audio-file",
                "frequency_hz": String(Int(frequency))
            ])
        } catch {
            fileAccessURL?.stopAccessingSecurityScopedResource()
            fileAccessURL = nil
            state = .failed
            diagnostics.record(event: "playback.failure", fields: ["reason": String(describing: error)])
        }
    }

    private func scheduleFile(_ file: AVAudioFile, on node: AVAudioPlayerNode) {
        node.scheduleFile(file, at: nil) { [weak self, weak node] in
            guard let self else { return }
            if self.loopFile, self.state == .playing, let node {
                self.fileStartTime = ProcessInfo.processInfo.systemUptime
                self.accumulatedPause = 0
                self.pauseStartTime = nil
                self.scheduleFile(file, on: node)
                node.play()
            } else {
                self.onPlaybackEnded?()
            }
        }
    }

    private func makeGeneratedBuffer(frequency: Double, sweep: Bool) -> AVAudioPCMBuffer {
        let sampleRate = audioFormat.sampleRate
        let duration: Double = sweep ? 8.0 : 1.0
        let frameCapacity = AVAudioFrameCount(sampleRate * duration)
        let buffer = AVAudioPCMBuffer(pcmFormat: audioFormat, frameCapacity: frameCapacity)!
        buffer.frameLength = frameCapacity

        let channelCount = Int(audioFormat.channelCount)
        for frame in 0..<Int(frameCapacity) {
            let time = Double(frame) / sampleRate
            let sweepProgress = sweep ? time / duration : 0
            let currentFrequency = sweep
                ? 220.0 + (3520.0 - 220.0) * sweepProgress
                : frequency
            let phase = 2.0 * Double.pi * currentFrequency * time
            let pulse = 0.5 + 0.5 * sin(2.0 * Double.pi * 1.25 * time)
            let amplitude = 0.12 + 0.36 * pulse
            let sample = Float(sin(phase) * amplitude)
            for channel in 0..<channelCount {
                buffer.floatChannelData![channel][frame] = sample
            }
        }
        return buffer
    }

    func pause() {
        guard state == .playing else { return }
        if fileStartTime != nil {
            pauseStartTime = ProcessInfo.processInfo.systemUptime
        }
        engine.pause()
        state = .paused
    }

    func resume() {
        guard state == .paused else { return }
        do {
            if let pauseStartTime {
                accumulatedPause += ProcessInfo.processInfo.systemUptime - pauseStartTime
            }
            self.pauseStartTime = nil
            try engine.start()
            playerNode?.play()
            state = .playing
        } catch {
            state = .failed
            diagnostics.record(event: "playback.resume.failure", fields: ["reason": String(describing: error)])
        }
    }

    func stop() {
        guard state == .playing || state == .paused else { return }
        engine.stop()
        engine.mainMixerNode.removeTap(onBus: 0)
        if let sourceNode {
            engine.detach(sourceNode)
        }
        if let playerNode {
            playerNode.stop()
            engine.detach(playerNode)
        }
        sourceNode = nil
        playerNode = nil
        scheduledFile = nil
        loopFile = false
        fileStartTime = nil
        accumulatedPause = 0
        pauseStartTime = nil
        fileAccessURL?.stopAccessingSecurityScopedResource()
        fileAccessURL = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        state = .stopped
    }

    private func currentFileProgress() -> Double {
        guard let file = scheduledFile,
              let fileStartTime,
              file.processingFormat.sampleRate > 0 else { return 0 }
        let duration = Double(file.length) / file.processingFormat.sampleRate
        guard duration > 0 else { return 0 }
        let now = pauseStartTime ?? ProcessInfo.processInfo.systemUptime
        let elapsed = max(now - fileStartTime - accumulatedPause, 0)
        return min(max(elapsed / duration, 0), 1)
    }
}

protocol PCMLevelProvider: AnyObject {
    var currentLevel: Float { get }
    var bassLevel: Float { get }
    var midLevel: Float { get }
    var trebleLevel: Float { get }
    var waveformSamples: [Float] { get }
    var stereoWaveformSamples: [Float] { get }
    var spectrumSamples: [Float] { get }
    func readNativePCM(into samples: inout [Float]) -> Int
    func reset()
}

final class PCMAdapter: PCMLevelProvider {
    private let levelStore: OpaquePointer
    private let waveformLock = NSLock()
    private let stereoWaveformLock = NSLock()
    private let spectrumLock = NSLock()
    private var waveform: [Float] = Array(repeating: 0, count: 128)
    private var stereoWaveform: [Float] = Array(repeating: 0, count: 256)
    private var spectrum: [Float] = Array(repeating: 0, count: 64)

    init() {
        levelStore = projectmd_pcm_level_create()
    }

    deinit {
        projectmd_pcm_level_destroy(levelStore)
    }

    var currentLevel: Float {
        projectmd_pcm_level_read(levelStore)
    }

    var bassLevel: Float { projectmd_pcm_level_read_bass(levelStore) }
    var midLevel: Float { projectmd_pcm_level_read_mid(levelStore) }
    var trebleLevel: Float { projectmd_pcm_level_read_treble(levelStore) }
    var waveformSamples: [Float] {
        waveformLock.lock()
        defer { waveformLock.unlock() }
        return waveform
    }
    var spectrumSamples: [Float] {
        spectrumLock.lock()
        defer { spectrumLock.unlock() }
        return spectrum
    }
    var stereoWaveformSamples: [Float] {
        stereoWaveformLock.lock()
        defer { stereoWaveformLock.unlock() }
        return stereoWaveform
    }

    func reset() {
        projectmd_pcm_level_reset(levelStore)
    }

    func readNativePCM(into samples: inout [Float]) -> Int {
        samples.withUnsafeMutableBufferPointer { buffer in
            projectmd_pcm_level_read_stereo(levelStore, buffer.baseAddress, buffer.count / 2)
        }
    }

    func receive(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData, buffer.format.channelCount > 0 else { return }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return }
        let channelCount = max(1, Int(buffer.format.channelCount))
        if buffer.format.isInterleaved {
            projectmd_pcm_level_write_stereo_interleaved(levelStore, channelData[0], frameCount, channelCount)
        } else {
            let right = channelCount > 1 ? channelData[1] : channelData[0]
            projectmd_pcm_level_write_stereo_planar(levelStore, channelData[0], right, frameCount)
        }
        let bufferCount = buffer.format.isInterleaved ? 1 : channelCount
        let samplesPerBuffer = buffer.format.isInterleaved ? frameCount * channelCount : frameCount
        var sumOfSquares: Float = 0
        var transientEnergy: Float = 0
        var previousSample: Float = 0
        for frame in 0..<frameCount {
            var monoSample: Float = 0
            for channel in 0..<bufferCount {
                let samples = channelData[channel]
                let sampleIndex = buffer.format.isInterleaved
                    ? frame * channelCount + channel
                    : frame
                let sample = samples[sampleIndex]
                sumOfSquares += sample * sample
                monoSample += sample
            }
            monoSample /= Float(channelCount)
            transientEnergy += abs(monoSample - previousSample)
            previousSample = monoSample
        }
        let divisor = Float(max(1, samplesPerBuffer * bufferCount))
        let rms = sqrt(sumOfSquares / divisor)
        // Keep the mixer tap allocation-free and non-blocking. The previous
        // implementation built waveform/spectrum arrays, took three locks,
        // sorted 64 values, and evaluated logarithmic frequency bands for
        // every 512-frame callback. That work is not safe competition for the
        // simulator's audio and Metal services. Use RMS plus a bounded
        // transient envelope until analysis is moved to a non-audio queue.
        projectmd_pcm_level_write(levelStore, rms)
        let normalizedTransient = transientEnergy / Float(max(1, frameCount))
        let mid = min(max(rms * 2.4, 0), 1)
        let treble = min(max(normalizedTransient * 3.0, 0), 1)
        let bass = min(max(rms * 1.8 - treble * 0.25, 0), 1)
        projectmd_pcm_level_write_bands(
            levelStore,
            bass,
            mid,
            treble
        )
    }
}

protocol VisualizerController {
    var state: RendererState { get }
    func start()
    func evaluateExpression(time: Float, bass: Float, mid: Float, treble: Float) -> Float
    func prepareShapeRuntime(_ preset: ProjectMDPreset)
    func evaluateShape(
        shapeIndex: Int, instance: Int, count: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, reg32: Float
    ) -> SIMD4<Float>
}

protocol ProjectMBridge {
    var statusMessage: String { get }
    func start() -> Bool
    func evaluate(time: Float, bass: Float, mid: Float, treble: Float) -> Float
}

final class UnavailableProjectMBridge: ProjectMBridge {
    let statusMessage = "metal-adaptation-not-linked"
    func start() -> Bool { false }
    func evaluate(time: Float, bass: Float, mid: Float, treble: Float) -> Float { 0 }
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

    var statusMessage: String {
        String(cString: projectmd_projectm_bridge_status_message(handle))
    }

    func start() -> Bool {
        projectmd_projectm_bridge_start(handle) != 0
    }

    func evaluate(time: Float, bass: Float, mid: Float, treble: Float) -> Float {
        projectmd_projectm_bridge_evaluate(handle, time, bass, mid, treble)
    }

    func prepareShape(index: Int, initSource: String, perFrameSource: String) -> Bool {
        initSource.withCString { initCString in
            perFrameSource.withCString { frameCString in
                projectmd_projectm_bridge_prepare_shape(handle, Int32(index), initCString, frameCString)
            }
        }
        return projectmd_projectm_bridge_shape_ready(handle, Int32(index)) != 0
    }

    func shapeError(index: Int) -> String {
        String(cString: projectmd_projectm_bridge_shape_error(handle, Int32(index)))
    }

    func evaluateShape(
        index: Int, instance: Int, count: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, reg32: Float
    ) -> SIMD4<Float> {
        var x: Float = 0.5
        var y: Float = 0.5
        var radius: Float = 0.02
        var alpha: Float = 1
        _ = projectmd_projectm_bridge_evaluate_shape(
            handle, Int32(index), Int32(instance), Int32(count), time, bass, mid, treble,
            bassAtt, midAtt, trebleAtt, reg32, &x, &y, &radius, &alpha
        )
        return SIMD4<Float>(x, y, radius, alpha)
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
            state = .metalMilkdropSubset
            diagnostics.record(event: "renderer.backend.ready", fields: [
                "backend": "metal-milkdrop-subset",
                "bridge": bridge.statusMessage
            ])
        } else {
            state = .metalPreview
            diagnostics.record(
                event: "renderer.backend.unavailable",
                fields: ["backend": "projectm", "reason": bridge.statusMessage]
            )
            diagnostics.record(event: "renderer.metal.preview.started", fields: ["fps": "60"])
        }
    }

    func evaluateExpression(time: Float, bass: Float, mid: Float, treble: Float) -> Float {
        bridge.evaluate(time: time, bass: bass, mid: mid, treble: treble)
    }

    func prepareShapeRuntime(_ preset: ProjectMDPreset) {
        guard let bridge = bridge as? CProjectMBridge else { return }
        for index in 0..<2 {
            let ready = bridge.prepareShape(
                index: index,
                initSource: preset.shapeInitSources[safe: index] ?? "",
                perFrameSource: preset.shapePerFrameSources[safe: index] ?? ""
            )
            diagnostics.record(event: "renderer.shape.runtime", fields: [
                "shape": String(index), "ready": ready ? "true" : "false",
                "init": preset.shapeInitSources[safe: index]?.isEmpty == false ? "present" : "absent",
                "per_frame": preset.shapePerFrameSources[safe: index]?.isEmpty == false ? "present" : "absent",
                "error": bridge.shapeError(index: index)
            ])
        }
    }

    func evaluateShape(
        shapeIndex: Int, instance: Int, count: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, reg32: Float
    ) -> SIMD4<Float> {
        guard let bridge = bridge as? CProjectMBridge else { return SIMD4<Float>(0.5, 0.5, 0.02, 1) }
        return bridge.evaluateShape(
            index: shapeIndex, instance: instance, count: count, time: time, bass: bass, mid: mid,
            treble: treble, bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt, reg32: reg32
        )
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

private struct FullscreenControlButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.black.opacity(0.72), in: Capsule())
                .overlay {
                    Capsule()
                        .stroke(Color.black, lineWidth: 3)
                }
                .shadow(color: .black.opacity(0.85), radius: 3, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

private struct ProjectMDPlaybackControl: View {
    @ObservedObject var model: ProjectMDAppModel

    var body: some View {
        Button {
            if model.playbackState == .playing {
                model.pauseProofOfConcept()
            } else if model.playbackState == .paused {
                model.resumeProofOfConcept()
            }
        } label: {
            Label(
                model.playbackState == .playing ? "Pause" : "Play",
                systemImage: model.playbackState == .playing ? "pause.fill" : "play.fill"
            )
            .font(.headline.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.black.opacity(0.72), in: Capsule())
            .overlay { Capsule().stroke(Color.black, lineWidth: 3) }
            .shadow(color: .black.opacity(0.85), radius: 3, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(model.playbackState != .playing && model.playbackState != .paused)
        .opacity(model.playbackState == .playing || model.playbackState == .paused ? 1 : 0.5)
        .accessibilityLabel(model.playbackState == .playing ? "Pause audio" : "Resume audio")
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    private enum ImporterRoute {
        case audio
        case preset
        case texture
    }

    @ObservedObject var model: ProjectMDAppModel
    @StateObject private var renderStats = ProjectMDRenderStats()
    @State private var audioDiagnosticMode = false
    @State private var selectedTestTone = ProjectMDTestTone.low
    @State private var selectedAudioURL: URL?
    @State private var selectedTextureURL: URL?
    @State private var showingFileImporter = false
    @State private var importerRoute: ImporterRoute = .audio
    @State private var importedPreset: ProjectMDPreset?
    @State private var importedPresetName: String?
    @State private var presetChoices: [ProjectMDPresetChoice] = []
    @State private var loopSelectedFile = false
    @State private var isVisualizerFullscreen = false
    @State private var fullscreenControlsVisible = false
    @State private var nativeVisualizerActive = false
    @State private var lowPerformanceSince: Date?
    @State private var performanceGuardPresetID: String?
    @StateObject private var fullscreenLyricsFeed = ProjectMDLyricsFeed()
    @AppStorage("projectmd.fullscreenLyricsEnabled") private var fullscreenLyricsEnabled = true
    @AppStorage("projectmd.selectedPreset") private var selectedPresetRawValue = "projectmd.fractal-bloom"
    @AppStorage("projectmd.importedPresetPath") private var importedPresetStoredPath = ""
    @AppStorage("projectmd.importedTexturePath") private var importedTextureStoredPath = ""
    @AppStorage("projectmd.textureIntensity") private var textureIntensity = 1.0
    @AppStorage("projectmd.advancedFeaturesEnabled") private var advancedFeaturesEnabled = true
    @AppStorage("projectmd.favoritePresetIDs") private var favoritePresetIDsRawValue = ""
    @AppStorage("projectmd.banishedPresetIDs") private var banishedPresetIDsRawValue = ""
    @AppStorage("projectmd.shufflePresets") private var shufflePresets = false
    @AppStorage("projectmd.autoCyclePresets") private var autoCyclePresets = false
    @AppStorage("projectmd.frameRate") private var frameRateRawValue = ProjectMDFrameRate.sixty.rawValue
    @AppStorage("projectmd.renderQuality") private var renderQualityRawValue = ProjectMDRenderQuality.native.rawValue
    private let presetCycleTimer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()
    private let performanceGuardTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private var selectedPreset: ProjectMDPresetChoice {
        presetChoices.first(where: { $0.id == selectedPresetRawValue }) ?? ProjectMDPresetChoice(
            id: "projectmd.fractal-bloom", displayName: "Fractal Bloom", fallback: .fractalBloom
        )
    }

    private var activePreset: ProjectMDPreset {
        importedPreset ?? selectedPreset.preset
    }

    private var activePresetTextureURL: URL? {
        selectedTextureURL ?? (importedPreset == nil ? selectedPreset.assetTextureURL : nil)
    }

    private var activeTextureLabel: String {
        activePresetTextureURL?.lastPathComponent ?? "Procedural fallback"
    }

    private var activePresetPosition: String {
        guard let index = presetChoices.firstIndex(where: { $0.id == selectedPresetRawValue }) else {
            return ""
        }
        return "\(index + 1) of \(presetChoices.count)"
    }

    private var frameRate: ProjectMDFrameRate {
        ProjectMDFrameRate(rawValue: frameRateRawValue) ?? .sixty
    }

    private var renderQuality: ProjectMDRenderQuality {
        ProjectMDRenderQuality(rawValue: renderQualityRawValue) ?? .native
    }

    private var favoritePresetIDs: Set<String> {
        Set(favoritePresetIDsRawValue.split(separator: ",").map(String.init))
    }

    private var banishedPresetIDs: Set<String> {
        Set(banishedPresetIDsRawValue.split(separator: ",").map(String.init))
    }

    private var rotationChoices: [ProjectMDPresetChoice] {
        presetChoices.filter { !banishedPresetIDs.contains($0.id) }
    }

    private var selectedPresetIsFavorite: Bool {
        favoritePresetIDs.contains(selectedPreset.id)
    }

    private func toggleSelectedPresetFavorite() {
        var updated = favoritePresetIDs
        if selectedPresetIsFavorite {
            updated.remove(selectedPreset.id)
        } else {
            updated.insert(selectedPreset.id)
        }
        favoritePresetIDsRawValue = updated.sorted().joined(separator: ",")
    }

    private func banishSelectedPreset() {
        guard importedPreset == nil else { return }
        let nextPreset = wrappedPreset(in: rotationChoices, from: selectedPresetRawValue, offset: 1)
        var updated = banishedPresetIDs
        updated.insert(selectedPreset.id)
        let remaining = presetChoices.filter { !updated.contains($0.id) }
        // Keep one visualization available so the renderer never has to fall
        // back to an empty catalog.
        guard !remaining.isEmpty else { return }
        banishedPresetIDsRawValue = updated.sorted().joined(separator: ",")
        selectedPresetRawValue = nextPreset?.id ?? remaining.first?.id ?? selectedPresetRawValue
        lowPerformanceSince = nil
        performanceGuardPresetID = selectedPresetRawValue
        fullscreenControlsVisible = false
    }

    private func evaluatePerformanceGuard(at now: Date) {
        guard importedPreset == nil, !rotationChoices.isEmpty else {
            lowPerformanceSince = nil
            performanceGuardPresetID = nil
            return
        }
        let currentID = selectedPresetRawValue
        if performanceGuardPresetID != currentID {
            performanceGuardPresetID = currentID
            lowPerformanceSince = nil
            return
        }
        let measuredFPS = renderStats.framesPerSecond
        guard measuredFPS > 0 else { return }
        guard measuredFPS < 30 else {
            lowPerformanceSince = nil
            return
        }
        if lowPerformanceSince == nil {
            lowPerformanceSince = now
            return
        }
        guard let lowPerformanceSince,
              now.timeIntervalSince(lowPerformanceSince) >= 5 else { return }
        let failedPreset = selectedPreset
        model.diagnostics.record(event: "renderer.preset.auto_banished", fields: [
            "preset": failedPreset.id,
            "fps": String(format: "%.1f", measuredFPS),
            "duration_seconds": "5"
        ])
        banishSelectedPreset()
    }

    private func randomPreset(from choices: [ProjectMDPresetChoice]) {
        let candidates = choices.count > 1
            ? choices.filter { $0.id != selectedPresetRawValue }
            : choices
        guard !candidates.isEmpty else { return }
        // Favorites remain mixed into the full catalog so selecting one never
        // traps navigation. A favorite receives ten tickets while every
        // ordinary preset receives one, producing the requested 10x weight.
        var weightedChoices: [ProjectMDPresetChoice] = []
        weightedChoices.reserveCapacity(candidates.count * 2)
        for choice in candidates {
            weightedChoices.append(contentsOf: Array(
                repeating: choice,
                count: favoritePresetIDs.contains(choice.id) ? 10 : 1
            ))
        }
        guard let choice = weightedChoices.randomElement() else { return }
        selectedPresetRawValue = choice.id
    }

    private func wrappedPreset(in choices: [ProjectMDPresetChoice], from id: String, offset: Int) -> ProjectMDPresetChoice? {
        guard !choices.isEmpty else { return nil }
        guard let currentIndex = choices.firstIndex(where: { $0.id == id }) else {
            return offset < 0 ? choices.last : choices.first
        }
        let nextIndex = (currentIndex + offset + choices.count) % choices.count
        return choices[nextIndex]
    }

    private func advancePreset() {
        guard importedPreset == nil else { return }
        if shufflePresets {
            randomPreset(from: rotationChoices)
            return
        }
        guard let next = wrappedPreset(in: rotationChoices, from: selectedPresetRawValue, offset: 1) else { return }
        selectedPresetRawValue = next.id
    }

    private func movePreset(by offset: Int) {
        guard importedPreset == nil else { return }
        if shufflePresets, offset > 0 {
            randomPreset(from: rotationChoices)
            return
        }
        guard let next = wrappedPreset(in: rotationChoices, from: selectedPresetRawValue, offset: offset) else { return }
        selectedPresetRawValue = next.id
    }

    private func restoreImportedPreset() {
        guard importedPreset == nil, !importedPresetStoredPath.isEmpty else { return }
        let url = URL(fileURLWithPath: importedPresetStoredPath)
        guard let parsed = ProjectMDPresetCatalog.preset(url: url, fallback: selectedPreset.preset) else {
            importedPresetStoredPath = ""
            return
        }
        importedPreset = parsed
        importedPresetName = url.lastPathComponent
        autoCyclePresets = false
    }

    private func saveImportedPreset(from sourceURL: URL, parsed: ProjectMDPreset) {
        let fileManager = FileManager.default
        guard let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            importedPreset = parsed
            importedPresetName = sourceURL.lastPathComponent
            return
        }
        let directory = applicationSupport.appendingPathComponent("ImportedPresets", isDirectory: true)
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent(sourceURL.lastPathComponent)
            if destination.standardizedFileURL != sourceURL.standardizedFileURL {
                try? fileManager.removeItem(at: destination)
                try fileManager.copyItem(at: sourceURL, to: destination)
            }
            importedPresetStoredPath = destination.path
        } catch {
            importedPresetStoredPath = ""
        }
        importedPreset = parsed
        importedPresetName = sourceURL.lastPathComponent
    }

    @ViewBuilder
    private var fullscreenControlsOverlay: some View {
        ZStack {
            VStack {
                HStack {
                    ProjectMDPlaybackControl(model: model)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    Spacer()
                    FullscreenControlButton(
                        title: fullscreenLyricsEnabled ? "Lyrics On" : "Lyrics Off",
                        systemImage: "text.quote"
                    ) {
                        fullscreenLyricsEnabled.toggle()
                        model.diagnostics.record(event: "renderer.fullscreen.lyrics.toggle", fields: [
                            "enabled": fullscreenLyricsEnabled ? "true" : "false"
                        ])
                    }
                    .transition(.move(edge: .leading).combined(with: .opacity))
                    Spacer()
                    FullscreenControlButton(
                        title: shufflePresets ? "Shuffle On" : "Shuffle Off",
                        systemImage: "shuffle"
                    ) {
                        shufflePresets.toggle()
                        model.diagnostics.record(event: "renderer.shuffle.toggle", fields: [
                            "enabled": shufflePresets ? "true" : "false",
                            "surface": "fullscreen"
                        ])
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                    FullscreenControlButton(
                        title: selectedPresetIsFavorite ? "Favorited" : "Favorite",
                        systemImage: selectedPresetIsFavorite ? "star.fill" : "star"
                    ) {
                        toggleSelectedPresetFavorite()
                    }
                    .disabled(importedPreset != nil)
                    .opacity(importedPreset == nil ? 1 : 0.5)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                Spacer()
                HStack {
                    Spacer()
                    FullscreenControlButton(title: "Banish", systemImage: "nosign") {
                        banishSelectedPreset()
                    }
                    .disabled(importedPreset != nil || rotationChoices.count <= 1)
                    .opacity(importedPreset == nil && rotationChoices.count > 1 ? 1 : 0.5)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 30)
        }
        .animation(.easeOut(duration: 0.22), value: fullscreenControlsVisible)
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 12) {
            ZStack(alignment: .topLeading) {
                ProjectMDNativeVisualizerView(
                    isActive: !isVisualizerFullscreen,
                    levelProvider: model.pcmAdapter,
                    diagnostics: model.diagnostics,
                    renderStats: renderStats,
                    preset: activePreset,
                    textureURL: activePresetTextureURL,
                    frameRate: frameRate
                )
                    .equatable()
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        isVisualizerFullscreen = true
                    }
                    .accessibilityLabel("Visualization")
                    .accessibilityHint("Tap to fill the screen")

                if !isVisualizerFullscreen {
                    ProjectMDLiveRendererOverlay(
                        renderStats: renderStats,
                        levelProvider: model.pcmAdapter
                    )
                }

            }
            .accessibilityIdentifier("projectmd.visualizerWithDiagnostics")
            .fullScreenCover(isPresented: $isVisualizerFullscreen) {
                ZStack {
                    Color.black
                        .ignoresSafeArea()

                    ProjectMDLyricsFeedHost(
                        model: model,
                        feed: fullscreenLyricsFeed,
                        enabled: fullscreenLyricsEnabled,
                        fileURL: selectedAudioURL
                    )

                    ProjectMDNativeVisualizerView(
                        isActive: nativeVisualizerActive,
                        levelProvider: model.pcmAdapter,
                        diagnostics: model.diagnostics,
                        renderStats: renderStats,
                        preset: activePreset,
                        textureURL: activePresetTextureURL,
                        frameRate: frameRate,
                        publishesRenderStats: false,
                        lyricsEnabled: fullscreenLyricsEnabled,
                        lyricsFeed: fullscreenLyricsFeed
                    )
                    .equatable()
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.easeOut(duration: 0.22)) {
                            fullscreenControlsVisible.toggle()
                        }
                    }
                    .onTapGesture(count: 2) {
                        isVisualizerFullscreen = false
                        fullscreenControlsVisible = false
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 30)
                            .onEnded { value in
                                let horizontalDistance = value.translation.width
                                let verticalDistance = abs(value.translation.height)
                                guard abs(horizontalDistance) >= 60,
                                      abs(horizontalDistance) > verticalDistance else { return }
                                movePreset(by: horizontalDistance < 0 ? 1 : -1)
                                model.diagnostics.record(event: "renderer.fullscreen.swipe", fields: [
                                    "direction": horizontalDistance < 0 ? "next" : "previous"
                                ])
                            }
                    )
                    .overlay {
                        if fullscreenControlsVisible {
                            fullscreenControlsOverlay
                        }
                    }
                    .accessibilityLabel("Fullscreen visualization")
                    .accessibilityHint("Tap once for controls; double tap to return to the regular page")
                }
                .background(Color.black)
                .interactiveDismissDisabled()
            }

            Toggle("Latest MilkDrop features", isOn: $advancedFeaturesEnabled)
                .accessibilityHint("Turn off to compare the current test preset against its baseline rendering")
            Text(advancedFeaturesEnabled ? "A/B mode: latest feature set enabled" : "A/B mode: baseline rendering")
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                Button {
                    movePreset(by: -1)
                } label: {
                    Label("Previous", systemImage: "chevron.left")
                }
                .disabled(importedPreset != nil || presetChoices.isEmpty)

                Text(activePresetPosition.isEmpty ? "Active: \(activePreset.displayName)" : "Active: \(activePresetPosition) · \(activePreset.displayName)")
                    .font(.caption)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)

                Button {
                    movePreset(by: 1)
                } label: {
                    Label("Next", systemImage: "chevron.right")
                }
                .disabled(importedPreset != nil || presetChoices.isEmpty)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            HStack(spacing: 6) {
                Button {
                    importerRoute = .preset
                    showingFileImporter = true
            } label: {
                    Label(importedPresetName == nil ? "Choose .milk preset" : "Replace .milk preset", systemImage: "doc.badge.plus")
                }
                .buttonStyle(.bordered)

                if importedPreset != nil {
                    Button("Use built-in") {
                        importedPreset = nil
                        importedPresetName = nil
                        if !importedPresetStoredPath.isEmpty {
                            try? FileManager.default.removeItem(at: URL(fileURLWithPath: importedPresetStoredPath))
                        }
                        importedPresetStoredPath = ""
                    }
                    .buttonStyle(.bordered)
                }
            }
            .controlSize(.small)

            if let importedPresetName {
                Text("Imported: \(importedPresetName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Imported preset: \(importedPresetName)")
            }

            HStack(spacing: 6) {
                Button {
                    importerRoute = .texture
                    showingFileImporter = true
                } label: {
                    Label("Choose texture", systemImage: "photo.badge.plus")
                }
                .buttonStyle(.bordered)

                Button {
                    removeImportedTexture()
                } label: {
                    Label("Remove texture", systemImage: "trash")
                }
                .buttonStyle(.bordered)
                .disabled(selectedTextureURL == nil)

                Text(activeTextureLabel)
                    .font(.caption)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }
            .controlSize(.small)

            HStack(spacing: 8) {
                Text("Texture intensity")
                    .font(.caption)
                Slider(value: $textureIntensity, in: 0...1)
                    .accessibilityLabel("Texture intensity")
                Text(String(format: "%.0f%%", textureIntensity * 100))
                    .font(.caption.monospacedDigit())
                    .frame(width: 42, alignment: .trailing)
            }

            HStack(spacing: 6) {
                Button {
                    toggleSelectedPresetFavorite()
                } label: {
                    Label(
                        selectedPresetIsFavorite ? "Favorited" : "Favorite",
                        systemImage: selectedPresetIsFavorite ? "star.fill" : "star"
                    )
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(selectedPresetIsFavorite ? "Remove preset from favorites" : "Add preset to favorites")

                Button {
                    shufflePresets.toggle()
                } label: {
                    Label(shufflePresets ? "Shuffle On" : "Shuffle Off", systemImage: "shuffle")
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(shufflePresets ? "Disable shuffle mode" : "Enable shuffle mode")
                .accessibilityHint("When enabled, Next and auto-cycle choose a different random visualization")
            }
            .controlSize(.small)

            Toggle("Auto-cycle visualizations", isOn: $autoCyclePresets)
                .accessibilityHint("Changes the visualization every 20 seconds and never changes playback")

            HStack(spacing: 6) {
                Picker("Frame rate", selection: $frameRateRawValue) {
                    ForEach(ProjectMDFrameRate.allCases) { rate in
                        Text(rate.label).tag(rate.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Render quality", selection: $renderQualityRawValue) {
                    ForEach(ProjectMDRenderQuality.allCases) { quality in
                        Text(quality.label).tag(quality.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }
            .controlSize(.small)

            Picker("Test tone", selection: $selectedTestTone) {
                ForEach(ProjectMDTestTone.allCases) { tone in
                    Text(tone.label).tag(tone)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 6) {
                Button("Choose audio file") {
                    importerRoute = .audio
                    showingFileImporter = true
                }
                .buttonStyle(.bordered)

                Text(selectedAudioURL?.lastPathComponent ?? "Generated source")
                    .font(.caption)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }
            .controlSize(.small)

            Toggle("Loop selected audio file", isOn: $loopSelectedFile)
                .disabled(selectedAudioURL == nil)

            Button("Start proof of concept") {
                model.startProofOfConcept(
                    tone: selectedTestTone,
                    fileURL: selectedAudioURL,
                    loopFile: loopSelectedFile
                )
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.playbackState == .playing || model.playbackState == .paused)

            HStack {
                Button(model.playbackState == .paused ? "Resume audio" : "Pause audio") {
                    if model.playbackState == .paused {
                        model.resumeProofOfConcept()
                    } else {
                        model.pauseProofOfConcept()
                    }
                }
                .buttonStyle(.bordered)
                .disabled(model.playbackState != .playing && model.playbackState != .paused)

                Button("Stop and reset audio") {
                    model.stopProofOfConcept()
                }
                .buttonStyle(.bordered)
                .disabled(model.playbackState != .playing && model.playbackState != .paused)
            }

            Toggle("Audio Diagnostic Mode", isOn: $audioDiagnosticMode)

            TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                VStack(spacing: 8) {
                    HStack(spacing: 14) {
                        AudioBandMeter(label: "Bass", level: model.pcmAdapter.bassLevel, color: .blue)
                        AudioBandMeter(label: "Mid", level: model.pcmAdapter.midLevel, color: .green)
                        AudioBandMeter(label: "Treble", level: model.pcmAdapter.trebleLevel, color: .orange)
                    }
                    .frame(height: 84)

                    Text(String(
                        format: "PCM RMS %.3f · Bass %.3f · Mid %.3f · Treble %.3f",
                        model.pcmAdapter.currentLevel,
                        model.pcmAdapter.bassLevel,
                        model.pcmAdapter.midLevel,
                        model.pcmAdapter.trebleLevel
                    ))
                    .font(.caption2.monospaced())
                    .foregroundStyle(audioDiagnosticMode ? .primary : .secondary)

                    if let progress = model.playbackProgress {
                        ProgressView(value: progress)
                        Text(String(format: "Track progress %.0f%%", progress * 100))
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Text(audioDiagnosticMode
                ? "Animation is frozen; changes here come from the PCM tap."
                : "Enable Audio Diagnostic Mode to separate audio response from animation.")
                .font(.caption)
                .foregroundStyle(.secondary)

            DisclosureGroup("Renderer diagnostics") {
                ProjectMDRendererDiagnosticsPanel(
                    renderStats: renderStats,
                    frameRate: frameRate,
                    renderQuality: renderQuality
                )
            }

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
            .frame(maxWidth: .infinity)
            .padding()
        }
        .scrollIndicators(.visible)
        .accessibilityIdentifier("projectmd.mainScrollView")
        .task {
            if presetChoices.isEmpty {
                let choices = await Task.detached(priority: .utility) {
                    ProjectMDPresetCatalog.choices()
                }.value
                guard !Task.isCancelled else { return }
                presetChoices = choices
                if !choices.contains(where: { $0.id == selectedPresetRawValue }) {
                    selectedPresetRawValue = choices.first?.id ?? selectedPresetRawValue
                }
            }
            if !importedTextureStoredPath.isEmpty {
                let textureURL = URL(fileURLWithPath: importedTextureStoredPath)
                if FileManager.default.fileExists(atPath: textureURL.path) {
                    selectedTextureURL = textureURL
                } else {
                    // The app container can change after an install or restore,
                    // so recover imported textures by their stable filename.
                    let importedTextureDirectory = FileManager.default.urls(
                        for: .applicationSupportDirectory,
                        in: .userDomainMask
                    ).first?.appendingPathComponent("ImportedTextures", isDirectory: true)
                    let recoveredURL = importedTextureDirectory?.appendingPathComponent(
                        textureURL.lastPathComponent
                    )
                    if let recoveredURL,
                       FileManager.default.fileExists(atPath: recoveredURL.path) {
                        selectedTextureURL = recoveredURL
                        importedTextureStoredPath = recoveredURL.path
                    } else {
                        importedTextureStoredPath = ""
                    }
                }
            }
            if selectedAudioURL == nil {
                restoreDefaultAudioSelection()
            }
            restoreImportedPreset()
        }
        .onReceive(presetCycleTimer) { _ in
            guard autoCyclePresets else { return }
            advancePreset()
        }
        .onReceive(performanceGuardTimer) { now in
            evaluatePerformanceGuard(at: now)
        }
        .onChange(of: selectedTestTone) { _, tone in
            guard selectedAudioURL == nil else { return }
            model.restartGeneratedTone(tone)
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.audio, .image, UTType(filenameExtension: "milk") ?? .data],
            allowsMultipleSelection: false
        ) { result in
            let route = importerRoute
            showingFileImporter = false
            guard case .success(let urls) = result, let url = urls.first else { return }
            if route == .preset {
                if let parsed = ProjectMDPresetCatalog.preset(url: url, fallback: selectedPreset.preset) {
                    saveImportedPreset(from: url, parsed: parsed)
                    autoCyclePresets = false
                }
            } else if route == .texture {
                saveImportedTexture(from: url)
            } else {
                selectedAudioURL = url
            }
        }
        .onAppear {
            ProjectMDOrientationPolicy.setFullscreen(isVisualizerFullscreen)
            nativeVisualizerActive = isVisualizerFullscreen && scenePhase == .active
        }
        .onChange(of: isVisualizerFullscreen) { _, isFullscreen in
            ProjectMDOrientationPolicy.setFullscreen(isFullscreen)
            nativeVisualizerActive = isFullscreen && scenePhase == .active
        }
        .onChange(of: scenePhase) { _, phase in
            nativeVisualizerActive = isVisualizerFullscreen && phase == .active
        }
    }

    private func saveImportedTexture(from sourceURL: URL) {
        guard let applicationSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            selectedTextureURL = sourceURL
            return
        }
        let directory = applicationSupport.appendingPathComponent("ImportedTextures", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent(sourceURL.lastPathComponent)
            if destination.standardizedFileURL != sourceURL.standardizedFileURL {
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.copyItem(at: sourceURL, to: destination)
            }
            importedTextureStoredPath = destination.path
            selectedTextureURL = destination
        } catch {
            selectedTextureURL = nil
            importedTextureStoredPath = ""
        }
    }

    private func removeImportedTexture() {
        if let textureURL = selectedTextureURL,
           let applicationSupport = FileManager.default.urls(
               for: .applicationSupportDirectory,
               in: .userDomainMask
           ).first {
            let importedDirectory = applicationSupport
                .appendingPathComponent("ImportedTextures", isDirectory: true)
                .standardizedFileURL
            let texturePath = textureURL.standardizedFileURL.path
            let directoryPath = importedDirectory.path.hasSuffix("/")
                ? importedDirectory.path
                : importedDirectory.path + "/"
            if texturePath.hasPrefix(directoryPath) {
                try? FileManager.default.removeItem(at: textureURL)
            }
        }
        selectedTextureURL = nil
        importedTextureStoredPath = ""
    }

    private func restoreDefaultAudioSelection() {
        guard let documents = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first else { return }
        let defaultURL = documents
            .appendingPathComponent("Resonance Beta", isDirectory: true)
            .appendingPathComponent("Resonance Music", isDirectory: true)
            .appendingPathComponent("Globular", isDirectory: true)
            .appendingPathComponent("Holobiont", isDirectory: true)
            .appendingPathComponent("02 - Emergent Resurgence.flac")
        if FileManager.default.fileExists(atPath: defaultURL.path) {
            selectedAudioURL = defaultURL
        }
    }
}

private struct ProjectMDLiveRendererOverlay: View {
    @ObservedObject var renderStats: ProjectMDRenderStats
    let levelProvider: PCMLevelProvider

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(String(format: "%.1f FPS · %.2f ms", renderStats.framesPerSecond, renderStats.frameTimeMilliseconds))
            Text("Estimated misses: \(renderStats.droppedFrames)")
            TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                Text(String(
                    format: "Bass %.3f · Mid %.3f · Treble %.3f",
                    levelProvider.bassLevel,
                    levelProvider.midLevel,
                    levelProvider.trebleLevel
                ))
            }
        }
        .font(.caption2.monospaced())
        .foregroundStyle(.white)
        .padding(7)
        .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 8))
        .padding(8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Live renderer diagnostics: \(String(format: "%.1f frames per second, %.2f milliseconds, %d estimated misses", renderStats.framesPerSecond, renderStats.frameTimeMilliseconds, renderStats.droppedFrames))")
    }
}

private struct ProjectMDRendererDiagnosticsPanel: View {
    @ObservedObject var renderStats: ProjectMDRenderStats
    let frameRate: ProjectMDFrameRate
    let renderQuality: ProjectMDRenderQuality

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(String(format: "Measured %.1f FPS · %.2f ms CPU encode", renderStats.framesPerSecond, renderStats.frameTimeMilliseconds))
            Text("Frames \(renderStats.frameCount) · Estimated misses \(renderStats.droppedFrames)")
            Text("Target \(frameRate.rawValue) FPS · \(renderQuality.label) drawable")
        }
        .font(.caption2.monospaced())
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct AudioBandMeter: View {
    let label: String
    let level: Float
    let color: Color

    var body: some View {
        VStack(spacing: 3) {
            GeometryReader { proxy in
                VStack {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(color.gradient)
                        .frame(height: proxy.size.height * CGFloat(min(max(level, 0), 1)))
                }
                .frame(maxWidth: .infinity)
                .background(Color.secondary.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

struct MetalVisualizerView: UIViewRepresentable {
    let isActive: Bool
    let levelProvider: PCMLevelProvider
    let diagnostics: ProjectMDDiagnostics
    let useMilkdropSubset: Bool
    let audioOnly: Bool
    let preset: ProjectMDPreset
    let frameRate: ProjectMDFrameRate
    let renderQuality: ProjectMDRenderQuality
    let textureURL: URL?
    let textureIntensity: Float
    let advancedFeaturesEnabled: Bool
    let expressionEvaluator: (Float, Float, Float, Float) -> Float
    let prepareShapeRuntime: (ProjectMDPreset) -> Void
    let shapeEvaluator: (Int, Int, Int, Float, Float, Float, Float, Float, Float, Float, Float) -> SIMD4<Float>
    let renderStats: ProjectMDRenderStats

    func makeCoordinator() -> MetalPreviewRenderer {
        let renderer = MetalPreviewRenderer(
            levelProvider: levelProvider,
            diagnostics: diagnostics,
            preset: preset,
            renderStats: renderStats
        )
        renderer.expressionEvaluator = expressionEvaluator
        renderer.prepareShapeRuntime = prepareShapeRuntime
        renderer.shapeEvaluator = shapeEvaluator
        prepareShapeRuntime(preset)
        renderer.audioOnly = audioOnly
        renderer.frameRate = frameRate.rawValue
        renderer.updateTextureURL(textureURL)
        renderer.textureIntensity = textureIntensity
        renderer.advancedFeaturesEnabled = advancedFeaturesEnabled
        return renderer
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.delegate = context.coordinator
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = frameRate.rawValue
        view.enableSetNeedsDisplay = false
        view.isPaused = !isActive
        updateDrawableSize(view, quality: renderQuality)
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        view.isPaused = !isActive
        context.coordinator.updatePreset(preset)
        context.coordinator.updateTextureURL(textureURL)
        context.coordinator.textureIntensity = textureIntensity
        context.coordinator.advancedFeaturesEnabled = advancedFeaturesEnabled
        context.coordinator.useMilkdropSubset = useMilkdropSubset
        context.coordinator.audioOnly = audioOnly
        context.coordinator.frameRate = frameRate.rawValue
        view.preferredFramesPerSecond = frameRate.rawValue
        updateDrawableSize(view, quality: renderQuality)
    }

    private func updateDrawableSize(_ view: MTKView, quality: ProjectMDRenderQuality) {
        guard view.bounds.width > 1, view.bounds.height > 1 else { return }
        let scale = view.window?.screen.scale ?? UIScreen.main.scale
        let target = CGSize(
            width: view.bounds.width * scale * quality.scale,
            height: view.bounds.height * scale * quality.scale
        )
        if abs(view.drawableSize.width - target.width) > 1 || abs(view.drawableSize.height - target.height) > 1 {
            view.drawableSize = target
        }
    }
}

private struct ProjectMDShapeGeometryVertex {
    var position: SIMD2<Float>
    var color: SIMD4<Float>
    var uv: SIMD2<Float>
}

final class MetalPreviewRenderer: NSObject, MTKViewDelegate {
    private static let shapeInstanceBudget = 4096
    private let levelProvider: PCMLevelProvider
    private let diagnostics: ProjectMDDiagnostics
    private var preset: ProjectMDPreset
    private let renderStats: ProjectMDRenderStats
    var expressionEvaluator: (Float, Float, Float, Float) -> Float = { _, _, _, _ in 0 }
    var prepareShapeRuntime: (ProjectMDPreset) -> Void = { _ in }
    var shapeEvaluator: (Int, Int, Int, Float, Float, Float, Float, Float, Float, Float, Float) -> SIMD4<Float> = {
        _, _, _, _, _, _, _, _, _, _, _ in SIMD4<Float>(0.5, 0.5, 0.02, 1)
    }
    private var commandQueue: MTLCommandQueue?
    private var feedbackPipeline: MTLRenderPipelineState?
    private var milkdropPipeline: MTLRenderPipelineState?
    private var particlePipeline: MTLRenderPipelineState?
    private var tunnelPipeline: MTLRenderPipelineState?
    private var primitivePipeline: MTLRenderPipelineState?
    private var vectorPipeline: MTLRenderPipelineState?
    private var volumetricPipeline: MTLRenderPipelineState?
    private var plasmaPipeline: MTLRenderPipelineState?
    private var kaleidoscopePipeline: MTLRenderPipelineState?
    private var ribbonPipeline: MTLRenderPipelineState?
    private var starfieldPipeline: MTLRenderPipelineState?
    private var fractalPipeline: MTLRenderPipelineState?
    private var depthMeshPipeline: MTLRenderPipelineState?
    private var wavecodeFeaturePipeline: MTLRenderPipelineState?
    private var liquidRibbonPipeline: MTLRenderPipelineState?
    private var batchStylesPipeline: MTLRenderPipelineState?
    private var waveformPipeline: MTLRenderPipelineState?
    private var shapePipeline: MTLRenderPipelineState?
    private var shapeAdditivePipeline: MTLRenderPipelineState?
    private var presentPipeline: MTLRenderPipelineState?
    private var samplerState: MTLSamplerState?
    private var feedbackTextures: [MTLTexture] = []
    private var transitionTexture: MTLTexture?
    private var transitionPending = false
    private var transitionProgress: Float = 1
    private var transitionCompletionLogged = true
    private var waveformTexture: MTLTexture?
    private var shapeInstanceTexture: MTLTexture?
    private var shapeVertexBuffer: MTLBuffer?
    private var shapeVertexCapacity = 0
    private var pixelEquationTexture: MTLTexture?
    private var waveformSamplesTexture: MTLTexture?
    private var spectrumTexture: MTLTexture?
    private var spectrumHistoryTexture: MTLTexture?
    private var spectrumHistory = [Float](repeating: 0, count: 64 * 24)
    private var waveformHistoryTexture: MTLTexture?
    private var stereoWaveformTexture: MTLTexture?
    private var waveformHistory = [Float](repeating: 0, count: 128 * 12)
    private var textureURL: URL?
    private var userTexture: MTLTexture?
    private var attemptedTexturePath: String?
    private var readTextureIndex = 0
    private var textureSize = CGSize.zero
    private var phase = 0.0
    private var frameRegisters = [Float](repeating: 0, count: 8)
    private var frameVariables = [String: Float]()
    private let expressionMemory = ProjectMDExpressionMemory()
    private var frameCount = 0
    private var loggedShapeSample = false
    private var loggedShapeGeometrySummary = false
    private var loggedShapeRoute = false
    var useMilkdropSubset = false
    var audioOnly = false
    var frameRate = 60
    var textureIntensity: Float = 1
    var advancedFeaturesEnabled = true
    private var subsetTransition: Float = 0
    private var lastFrameTime = CACurrentMediaTime()
    private var estimatedDroppedFrames = 0
    private var activeRenderSeconds = 0.0
    private var visibilityGapCount = 0
    private let frameCadenceTolerance = 0.98

    init(
        levelProvider: PCMLevelProvider,
        diagnostics: ProjectMDDiagnostics,
        preset: ProjectMDPreset = .concentricFeedback,
        renderStats: ProjectMDRenderStats = ProjectMDRenderStats()
    ) {
        self.levelProvider = levelProvider
        self.diagnostics = diagnostics
        self.preset = preset
        self.renderStats = renderStats
    }

    func updateTextureURL(_ url: URL?) {
        let oldPath = textureURL?.standardizedFileURL.path
        let newPath = url?.standardizedFileURL.path
        guard oldPath != newPath else { return }
        textureURL = url
        userTexture = nil
        attemptedTexturePath = nil
    }

    func updatePreset(_ preset: ProjectMDPreset) {
        guard self.preset.identifier != preset.identifier
                || self.preset.displayName != preset.displayName
                || self.preset.zoom != preset.zoom
                || self.preset.rotation != preset.rotation
                || self.preset.decay != preset.decay
                || self.preset.warp != preset.warp
                || self.preset.ringFrequency != preset.ringFrequency
                || self.preset.ringSpeed != preset.ringSpeed
                || self.preset.orbitFrequency != preset.orbitFrequency
                || self.preset.orbitSpeed != preset.orbitSpeed
                || self.preset.centerX != preset.centerX
                || self.preset.centerY != preset.centerY
                || self.preset.translateX != preset.translateX
                || self.preset.translateY != preset.translateY
                || self.preset.tint != preset.tint
                || self.preset.waveAlpha != preset.waveAlpha
                || self.preset.waveScale != preset.waveScale
                || self.preset.waveX != preset.waveX
                || self.preset.waveY != preset.waveY
                || self.preset.waveAdditive != preset.waveAdditive
                || self.preset.waveDots != preset.waveDots
                || self.preset.waveThick != preset.waveThick
                || self.preset.waveSpectrum != preset.waveSpectrum
                || self.preset.shapeCode != preset.shapeCode
                || self.preset.shapeCodeColor != preset.shapeCodeColor
                || self.preset.shapeCodeBorder != preset.shapeCodeBorder
                || self.preset.shapeCode1 != preset.shapeCode1
                || self.preset.shapeCode1Color != preset.shapeCode1Color
                || self.preset.shapeCode1Border != preset.shapeCode1Border
                || self.preset.innerShape != preset.innerShape
                || self.preset.innerShapeColor != preset.innerShapeColor
                || self.preset.outerShape != preset.outerShape
                || self.preset.outerShapeColor != preset.outerShapeColor
                || self.preset.darkenCenter != preset.darkenCenter
                || self.preset.motionVectors != preset.motionVectors
                || self.preset.redBlueStereo != preset.redBlueStereo
                || self.preset.textureWrap != preset.textureWrap
                || self.preset.invertColors != preset.invertColors
                || self.preset.solarizeColors != preset.solarizeColors
                || self.preset.blurFeedback != preset.blurFeedback
                || self.preset.brightenColors != preset.brightenColors
                || self.preset.darkenColors != preset.darkenColors
                || self.preset.mirrorFeedback != preset.mirrorFeedback
                || self.preset.echoOrientation != preset.echoOrientation
                || self.preset.waveMode != preset.waveMode
                || self.preset.modWaveAlphaByVolume != preset.modWaveAlphaByVolume
                || self.preset.modWaveScaleByVolume != preset.modWaveScaleByVolume
                || self.preset.modWaveAlphaStart != preset.modWaveAlphaStart
                || self.preset.modWaveAlphaEnd != preset.modWaveAlphaEnd
                || self.preset.modWaveScaleStart != preset.modWaveScaleStart
                || self.preset.modWaveScaleEnd != preset.modWaveScaleEnd
                || self.preset.zoomExponent != preset.zoomExponent
                || self.preset.waveSmoothing != preset.waveSmoothing
                || self.preset.scaleX != preset.scaleX
                || self.preset.scaleY != preset.scaleY
                || self.preset.warpScale != preset.warpScale
                || self.preset.gammaAdjustment != preset.gammaAdjustment
                || self.preset.waveCodeEnabled != preset.waveCodeEnabled
                || self.preset.waveCodeScaling != preset.waveCodeScaling
                || self.preset.waveCodeSmoothing != preset.waveCodeSmoothing
                || self.preset.waveCode1Enabled != preset.waveCode1Enabled
                || self.preset.waveCode1Scaling != preset.waveCode1Scaling
                || self.preset.waveCode1Smoothing != preset.waveCode1Smoothing
                || self.preset.waveCode2Enabled != preset.waveCode2Enabled
                || self.preset.waveCode2Scaling != preset.waveCode2Scaling
                || self.preset.waveCode2Smoothing != preset.waveCode2Smoothing
                || self.preset.waveCodeRed != preset.waveCodeRed
                || self.preset.waveCodeGreen != preset.waveCodeGreen
                || self.preset.waveCodeBlue != preset.waveCodeBlue
                || self.preset.waveCodeAlpha != preset.waveCodeAlpha
                || self.preset.waveCodeX != preset.waveCodeX
                || self.preset.waveCodeY != preset.waveCodeY
                || self.preset.maximizeWaveColor != preset.maximizeWaveColor
                || self.preset.waveCodeMode != preset.waveCodeMode
                || self.preset.waveCodeSamples != preset.waveCodeSamples
                || self.preset.waveCode0Separation != preset.waveCode0Separation
                || self.preset.waveCode1Separation != preset.waveCode1Separation
                || self.preset.waveCode2Separation != preset.waveCode2Separation
                || self.preset.compositeMode != preset.compositeMode
                || self.preset.shaderMode != preset.shaderMode
                || self.preset.perPointWarp != preset.perPointWarp
                || self.preset.perPixelWarp != preset.perPixelWarp
                || self.preset.styleMode != preset.styleMode
                || self.preset.echoAlpha != preset.echoAlpha
                || self.preset.echoZoom != preset.echoZoom
                || self.preset.pixelEquations.map({ $0.source }) != preset.pixelEquations.map({ $0.source }) else {
            return
        }
        self.preset = preset
        frameRegisters = Array(repeating: 0, count: 8)
        frameVariables = [:]
        expressionMemory.reset()
        prepareShapeRuntime(preset)
        subsetTransition = 0
        transitionPending = true
        transitionProgress = 0
        transitionCompletionLogged = false
        diagnostics.record(event: "renderer.preset.updated", fields: [
            "preset": preset.identifier,
            "preset_version": String(preset.version),
            "render_family": preset.renderFamilyName
        ])
        diagnostics.record(event: "renderer.transition.begin", fields: [
            "preset": preset.identifier,
            "duration_frames": String(Int(1.0 * Float(max(frameRate, 1)))),
            "duration_seconds": "1.0"
        ])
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
        if let textureURL, attemptedTexturePath != textureURL.standardizedFileURL.path {
            attemptedTexturePath = textureURL.standardizedFileURL.path
            do {
                let loader = MTKTextureLoader(device: device)
                userTexture = try loader.newTexture(URL: textureURL, options: [
                    MTKTextureLoader.Option.SRGB: false,
                    MTKTextureLoader.Option.textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)
                ])
                diagnostics.record(event: "renderer.texture.ready")
            } catch {
                diagnostics.record(event: "renderer.texture.failed")
            }
        }
        if commandQueue == nil {
            commandQueue = device.makeCommandQueue()
        }
        if feedbackPipeline == nil || milkdropPipeline == nil || particlePipeline == nil || tunnelPipeline == nil || primitivePipeline == nil || vectorPipeline == nil || volumetricPipeline == nil || plasmaPipeline == nil || kaleidoscopePipeline == nil || ribbonPipeline == nil || starfieldPipeline == nil || fractalPipeline == nil || depthMeshPipeline == nil || wavecodeFeaturePipeline == nil || liquidRibbonPipeline == nil || batchStylesPipeline == nil || waveformPipeline == nil || shapePipeline == nil || shapeAdditivePipeline == nil || presentPipeline == nil || samplerState == nil {
            makePipelines(device: device, pixelFormat: view.colorPixelFormat)
        }
        makeFeedbackTexturesIfNeeded(device: device, size: view.drawableSize)
        guard feedbackPipeline != nil, milkdropPipeline != nil, particlePipeline != nil, tunnelPipeline != nil, primitivePipeline != nil, vectorPipeline != nil, volumetricPipeline != nil, plasmaPipeline != nil, kaleidoscopePipeline != nil, ribbonPipeline != nil, starfieldPipeline != nil, fractalPipeline != nil, depthMeshPipeline != nil, wavecodeFeaturePipeline != nil, liquidRibbonPipeline != nil, batchStylesPipeline != nil, waveformPipeline != nil, shapePipeline != nil, shapeAdditivePipeline != nil, presentPipeline != nil, samplerState != nil else {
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
        if useMilkdropSubset {
            subsetTransition = min(subsetTransition + (1.0 / Float(max(frameRate, 1))), 1.0)
        } else {
            subsetTransition = 0
        }
        drawFrame(in: view)
    }

    private func drawFrame(in view: MTKView) {
        let frameStart = CACurrentMediaTime()
        let frameInterval = frameStart - lastFrameTime
        lastFrameTime = frameStart
        // A ScrollView can stop delivering draw callbacks while this view is
        // off-screen. Treat that as a visibility gap, not as dropped frames.
        if frameInterval >= 0.5 {
            visibilityGapCount += 1
        } else {
            // Accumulate fractional cadence deficit instead of rounding every
            // late callback up to a whole dropped frame. Simulator callback
            // jitter commonly produces 25–35 ms intervals while the measured
            // renderer remains near its requested frame rate.
            activeRenderSeconds += frameInterval
        }
        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue?.makeCommandBuffer(),
              feedbackTextures.count == 2,
              let waveformTexture,
              let feedbackPipeline,
              let milkdropPipeline,
              let particlePipeline,
              let tunnelPipeline,
              let primitivePipeline,
              let vectorPipeline,
              let volumetricPipeline,
              let plasmaPipeline,
              let kaleidoscopePipeline,
              let ribbonPipeline,
              let starfieldPipeline,
              let fractalPipeline,
              let depthMeshPipeline,
              let wavecodeFeaturePipeline,
              let liquidRibbonPipeline,
              let batchStylesPipeline,
              let waveformPipeline,
              let shapePipeline,
              let shapeAdditivePipeline,
              let presentPipeline,
              let samplerState else {
            return
        }
        if transitionPending, let transitionTexture,
           let blitEncoder = commandBuffer.makeBlitCommandEncoder() {
            blitEncoder.copy(from: feedbackTextures[readTextureIndex], to: transitionTexture)
            blitEncoder.endEncoding()
            transitionPending = false
        }

        if !audioOnly {
            phase += 0.035
        }
        let animatedPulse = audioOnly ? 0 : (sin(phase) + 1.0) * 0.5
        let audioPulse = min(max(Double(levelProvider.currentLevel) * 8.0, 0.0), 1.0)
        let bandVisualScale: Float = 6.0
        let bassLevel = min(max(levelProvider.bassLevel * bandVisualScale, 0), 1)
        let midLevel = min(max(levelProvider.midLevel * bandVisualScale, 0), 1)
        let trebleLevel = min(max(levelProvider.trebleLevel * bandVisualScale, 0), 1)
        let pulse = max(animatedPulse, audioPulse)
        let expressionPulse = expressionEvaluator(
            Float(phase), bassLevel, midLevel, trebleLevel
        )
        let readTexture = feedbackTextures[readTextureIndex]
        let writeTexture = feedbackTextures[1 - readTextureIndex]
        let animatedPreset = advancedFeaturesEnabled
            ? preset.animated(
                time: Float(phase), bass: bassLevel, mid: midLevel, treble: trebleLevel,
                registers: &frameRegisters, frameVariables: &frameVariables,
                memory: expressionMemory
            )
            : preset
        var fallbackUniforms = animatedPreset.frameUniforms(
            time: Float(phase), pulse: Float(pulse),
            aspect: Float(view.drawableSize.width / max(view.drawableSize.height, 1))
        )
        var milkdropUniforms = animatedPreset.milkdropUniforms(
            time: Float(phase), bass: bassLevel, mid: midLevel,
            treble: trebleLevel, transition: subsetTransition, registers: frameRegisters
        )
        let pixelTexture = updatePixelEquationTexture(
            device: view.device!, preset: animatedPreset, time: Float(phase),
            bass: bassLevel, mid: midLevel, treble: trebleLevel
        )
        let waveformSamplesTexture = updateWaveformSamplesTexture(
            device: view.device!, preset: animatedPreset, time: Float(phase),
            bass: bassLevel, mid: midLevel, treble: trebleLevel,
            advancedFeaturesEnabled: advancedFeaturesEnabled
        )
        let stereoWaveformTexture = updateStereoWaveformTexture(device: view.device!)
        let waveformHistoryTexture = updateWaveformHistoryTexture(device: view.device!)
        let spectrumTexture = updateSpectrumTexture(device: view.device!)
        let spectrumHistoryTexture = updateSpectrumHistoryTexture(device: view.device!)
        milkdropUniforms.textureInput = SIMD4<Float>(
            userTexture == nil ? 0 : 1,
            min(max(textureIntensity, 0), 1),
            advancedFeaturesEnabled ? 1 : 0,
            min(max(expressionPulse, 0), 1)
        )
        let usesParticleFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 4.5 && animatedPreset.styleMode < 5.5
        let usesTunnelFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 5.5
            && animatedPreset.styleMode < 6.5
        let usesPrimitiveFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 6.5
            && animatedPreset.styleMode < 7.5
        let usesVectorFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 7.5
            && animatedPreset.styleMode < 8.5
        let usesVolumetricFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 8.5
            && animatedPreset.styleMode < 9.5
        let usesPlasmaFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 9.5
            && animatedPreset.styleMode < 10.5
        let usesKaleidoscopeFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 10.5
            && animatedPreset.styleMode < 11.5
        let usesRibbonFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 11.5
            && animatedPreset.styleMode < 12.5
        let usesStarfieldFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 12.5
            && animatedPreset.styleMode < 13.5
        let usesFractalFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 14.5
            && animatedPreset.styleMode < 15.5
        let usesDepthMeshFamily = useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 13.5
            && animatedPreset.styleMode < 14.5
        let usesWavecodeFeatureFamily = useMilkdropSubset && advancedFeaturesEnabled
            && animatedPreset.styleMode >= 15.5 && animatedPreset.styleMode < 19.5
        let usesLiquidRibbonFamily = useMilkdropSubset && advancedFeaturesEnabled
            && animatedPreset.styleMode >= 19.5 && animatedPreset.styleMode < 20.5
        let usesBatchStylesFamily = useMilkdropSubset && advancedFeaturesEnabled
            && animatedPreset.styleMode >= 20.5 && animatedPreset.styleMode < 40.5
        let usesDedicatedFamily = usesParticleFamily || usesTunnelFamily
            || usesPrimitiveFamily || usesVectorFamily || usesVolumetricFamily
            || usesPlasmaFamily || usesKaleidoscopeFamily || usesRibbonFamily
            || usesStarfieldFamily || usesFractalFamily || usesDepthMeshFamily
            || usesWavecodeFeatureFamily || usesLiquidRibbonFamily || usesBatchStylesFamily
        let hasEvaluatedShapes = animatedPreset.shapePerFrameSources.contains {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if !loggedShapeRoute && hasEvaluatedShapes {
            loggedShapeRoute = true
            diagnostics.record(event: "renderer.shape.route", fields: [
                "style": String(format: "%.2f", animatedPreset.styleMode),
                "dedicated": usesDedicatedFamily ? "true" : "false",
                "shape_pass": (!usesDedicatedFamily || hasEvaluatedShapes) ? "true" : "false",
                "shape0_enabled": String(format: "%.1f", animatedPreset.shapeCode.x),
                "shape0_instances": String(Int(animatedPreset.shapeInstances.x.rounded())),
                "shape1_enabled": String(format: "%.1f", animatedPreset.shapeCode1.x),
                "shape1_instances": String(Int(animatedPreset.shapeInstances.y.rounded()))
            ])
        }

        let feedbackDescriptor = MTLRenderPassDescriptor()
        feedbackDescriptor.colorAttachments[0].texture = writeTexture
        feedbackDescriptor.colorAttachments[0].loadAction = .clear
        feedbackDescriptor.colorAttachments[0].storeAction = .store
        feedbackDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.02, green: 0.04, blue: 0.10, alpha: 1)
        guard let feedbackEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: feedbackDescriptor) else {
            return
        }
        let selectedPipeline: MTLRenderPipelineState?
        if usesBatchStylesFamily {
            selectedPipeline = batchStylesPipeline
        } else if usesLiquidRibbonFamily {
            selectedPipeline = liquidRibbonPipeline
        } else if usesWavecodeFeatureFamily {
            selectedPipeline = wavecodeFeaturePipeline
        } else if usesDepthMeshFamily {
            selectedPipeline = depthMeshPipeline
        } else if usesFractalFamily {
            selectedPipeline = fractalPipeline
        } else if usesStarfieldFamily {
            selectedPipeline = starfieldPipeline
        } else if usesRibbonFamily {
            selectedPipeline = ribbonPipeline
        } else if usesKaleidoscopeFamily {
            selectedPipeline = kaleidoscopePipeline
        } else if usesPlasmaFamily {
            selectedPipeline = plasmaPipeline
        } else if usesVolumetricFamily {
            selectedPipeline = volumetricPipeline
        } else if usesVectorFamily {
            selectedPipeline = vectorPipeline
        } else if usesPrimitiveFamily {
            selectedPipeline = primitivePipeline
        } else if usesTunnelFamily {
            selectedPipeline = tunnelPipeline
        } else if usesParticleFamily {
            selectedPipeline = particlePipeline
        } else if useMilkdropSubset {
            selectedPipeline = milkdropPipeline
        } else {
            selectedPipeline = feedbackPipeline
        }
        guard let selectedPipeline else { return }
        feedbackEncoder.setRenderPipelineState(selectedPipeline)
        feedbackEncoder.setFragmentTexture(readTexture, index: 0)
        feedbackEncoder.setFragmentTexture(pixelTexture, index: 1)
        feedbackEncoder.setFragmentTexture(spectrumTexture, index: 2)
        feedbackEncoder.setFragmentTexture(spectrumHistoryTexture, index: 3)
        feedbackEncoder.setFragmentTexture(stereoWaveformTexture, index: 5)
        if useMilkdropSubset {
            feedbackEncoder.setFragmentTexture(userTexture ?? pixelTexture, index: 6)
        }
        feedbackEncoder.setFragmentSamplerState(samplerState, index: 0)
        if useMilkdropSubset {
            feedbackEncoder.setFragmentBytes(&milkdropUniforms,
                length: MemoryLayout<ProjectMDMilkdropFrameUniforms>.stride, index: 0)
        } else {
            feedbackEncoder.setFragmentBytes(&fallbackUniforms,
                length: MemoryLayout<ProjectMDFrameUniforms>.stride, index: 0)
        }
        feedbackEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        feedbackEncoder.endEncoding()

        if useMilkdropSubset && (!usesDedicatedFamily || hasEvaluatedShapes) {
            let waveformDescriptor = MTLRenderPassDescriptor()
            waveformDescriptor.colorAttachments[0].texture = waveformTexture
            waveformDescriptor.colorAttachments[0].loadAction = .clear
            waveformDescriptor.colorAttachments[0].storeAction = .store
            waveformDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            guard let waveformEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: waveformDescriptor) else {
                return
            }
            waveformEncoder.setRenderPipelineState(waveformPipeline)
            waveformEncoder.setFragmentTexture(writeTexture, index: 0)
            waveformEncoder.setFragmentTexture(waveformSamplesTexture, index: 1)
            waveformEncoder.setFragmentTexture(spectrumTexture, index: 2)
            waveformEncoder.setFragmentTexture(pixelTexture, index: 3)
            waveformEncoder.setFragmentTexture(waveformHistoryTexture, index: 4)
            waveformEncoder.setFragmentTexture(stereoWaveformTexture, index: 5)
            waveformEncoder.setFragmentTexture(userTexture ?? pixelTexture, index: 6)
            waveformEncoder.setFragmentSamplerState(samplerState, index: 0)
            waveformEncoder.setFragmentBytes(&milkdropUniforms,
                length: MemoryLayout<ProjectMDMilkdropFrameUniforms>.stride, index: 0)
            waveformEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            waveformEncoder.endEncoding()
        }

        if useMilkdropSubset && hasEvaluatedShapes {
            drawShapeGeometry(
                commandBuffer: commandBuffer,
                target: waveformTexture,
                device: view.device!,
                preset: animatedPreset,
                time: Float(phase),
                bass: bassLevel,
                mid: midLevel,
                treble: trebleLevel,
                userTexture: userTexture ?? pixelTexture,
                textureEnabled: userTexture != nil,
                sampler: samplerState,
                shapePipeline: shapePipeline,
                additivePipeline: shapeAdditivePipeline
            )
        }

        descriptor.colorAttachments[0].loadAction = .dontCare
        descriptor.colorAttachments[0].storeAction = .store
        guard let presentEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }
        presentEncoder.setRenderPipelineState(presentPipeline)
        presentEncoder.setFragmentTexture(useMilkdropSubset && (!usesDedicatedFamily || hasEvaluatedShapes)
            ? waveformTexture : writeTexture, index: 0)
        presentEncoder.setFragmentTexture(transitionTexture ?? writeTexture, index: 1)
        var currentTransitionProgress = transitionProgress
        presentEncoder.setFragmentBytes(&currentTransitionProgress,
            length: MemoryLayout<Float>.stride, index: 0)
        presentEncoder.setFragmentSamplerState(samplerState, index: 0)
        presentEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        presentEncoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
        if transitionTexture != nil {
            transitionProgress = min(transitionProgress
                    + 1.0 / Float(max(frameRate, 1)) / 1.0, 1.0)
            if transitionProgress >= 1 {
                if !transitionCompletionLogged {
                    transitionCompletionLogged = true
                    diagnostics.record(event: "renderer.transition.complete", fields: [
                        "preset": preset.identifier
                    ])
                }
                transitionTexture = nil
            }
        }
        readTextureIndex = 1 - readTextureIndex
        frameCount += 1
        if activeRenderSeconds > 0 {
            // MetalKit's simulator callback cadence is not a perfect wall
            // clock. Allow a small, explicit scheduling tolerance so a stable
            // 59–60 FPS stream is not reported as a renderer failure.
            let expectedFrames = activeRenderSeconds
                * Double(max(frameRate, 1))
                * frameCadenceTolerance
            estimatedDroppedFrames = max(0, Int((expectedFrames - Double(frameCount)).rounded()))
        }
        if frameCount % 15 == 0 {
            let measuredFPS = frameInterval > 0 ? 1.0 / frameInterval : 0
            let encodeMilliseconds = (CACurrentMediaTime() - frameStart) * 1000.0
            let totalFrames = frameCount
            let dropped = estimatedDroppedFrames
            DispatchQueue.main.async { [renderStats] in
                renderStats.update(
                    fps: measuredFPS,
                    frameTimeMilliseconds: encodeMilliseconds,
                    frameCount: totalFrames,
                    droppedFrames: dropped
                )
            }
        }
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
                "fps_target": String(frameRate),
                "fps_measured": String(format: "%.1f", frameInterval > 0 ? 1.0 / frameInterval : 0),
                "frame_ms": String(format: "%.1f", (CACurrentMediaTime() - frameStart) * 1000.0)
            ])
        }
    }

    private func drawShapeGeometry(
        commandBuffer: MTLCommandBuffer,
        target: MTLTexture,
        device: MTLDevice,
        preset: ProjectMDPreset,
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float,
        userTexture: MTLTexture,
        textureEnabled: Bool,
        sampler: MTLSamplerState,
        shapePipeline: MTLRenderPipelineState,
        additivePipeline: MTLRenderPipelineState
    ) {
        var alphaVertices = [ProjectMDShapeGeometryVertex]()
        var additiveVertices = [ProjectMDShapeGeometryVertex]()
        let aspectX = Float(target.height) / max(Float(target.width), 1)
        var evaluatedInstances = 0
        var acceptedInstances = 0
        var minimumRadius = Float.greatestFiniteMagnitude
        var maximumRadius: Float = 0
        var minimumX = Float.greatestFiniteMagnitude
        var maximumX = -Float.greatestFiniteMagnitude
        var minimumY = Float.greatestFiniteMagnitude
        var maximumY = -Float.greatestFiniteMagnitude

        func appendShape(
            index: Int,
            enabled: Float,
            sidesValue: Float,
            baseX: Float,
            baseY: Float,
            baseRadius: Float,
            color: SIMD4<Float>,
            additive: Bool
        ) {
            guard enabled > 0.5 else { return }
            let sides = min(max(Int(sidesValue.rounded()), 3), 100)
            let authoredCount = index == 0
                ? Int(preset.shapeInstances.x.rounded())
                : Int(preset.shapeInstances.y.rounded())
            let count = min(max(authoredCount, 1), Self.shapeInstanceBudget)
            let sourcePresent = preset.shapePerFrameSources[safe: index]?.isEmpty == false
            let radius = max(baseRadius, 0.001)
            for instance in 0..<count {
                evaluatedInstances += 1
                let evaluated = sourcePresent
                    ? shapeEvaluator(
                        index, instance, count, time, bass, mid, treble,
                        bass, mid, treble, 1
                    )
                    : SIMD4<Float>(baseX, baseY, radius, 1)
                // The native custom-shape renderer skips instances outside
                // normalized view coordinates. Clamping those values onto
                // the edge turns expired depth particles into streaks.
                guard evaluated.x >= 0, evaluated.x <= 1,
                      evaluated.y >= 0, evaluated.y <= 1,
                      evaluated.w > 0.001 else { continue }
                acceptedInstances += 1
                minimumRadius = min(minimumRadius, abs(evaluated.z))
                maximumRadius = max(maximumRadius, abs(evaluated.z))
                minimumX = min(minimumX, evaluated.x)
                maximumX = max(maximumX, evaluated.x)
                minimumY = min(minimumY, evaluated.y)
                maximumY = max(maximumY, evaluated.y)
                let centerX = evaluated.x
                let centerY = evaluated.y
                // MilkDrop's shape-1 radius is authored in a larger logical
                // coordinate space than the rasterized custom-shape mesh.
                // Match the native renderer's centered glow scale while
                // leaving the evaluated depth field at its authored size.
                let radiusScale: Float = index == 1 ? 0.5 : 1.0
                let instanceRadius = min(max(abs(evaluated.z) * radiusScale, 0.001), 2)
                let instanceAlpha = min(max(evaluated.w, 0), 1)
                let center = SIMD2<Float>(centerX * 2 - 1, 1 - centerY * 2)
                // MilkDrop custom shapes are authored in normalized screen
                // space. Preserve the landscape aspect correction for each
                // evaluated shape slot rather than forcing every shape to a
                // circle.
                let radiusX = index == 0 ? instanceRadius * 2 : instanceRadius * 2 * aspectX
                let radiusY = index == 0 ? instanceRadius * 2 * aspectX : instanceRadius * 2
                let centerColor = SIMD4<Float>(color.x, color.y, color.z, color.w * instanceAlpha)
                let rimColor = centerColor

                for side in 0..<sides {
                    let startAngle = Float(side) / Float(sides) * 2 * Float.pi
                    let endAngle = Float(side + 1) / Float(sides) * 2 * Float.pi
                    let p0 = center + SIMD2<Float>(cos(startAngle) * radiusX, sin(startAngle) * radiusY)
                    let p1 = center + SIMD2<Float>(cos(endAngle) * radiusX, sin(endAngle) * radiusY)
                    let triangle = [
                        ProjectMDShapeGeometryVertex(position: center, color: centerColor, uv: SIMD2<Float>(0.5, 0.5)),
                        ProjectMDShapeGeometryVertex(position: p0, color: rimColor, uv: SIMD2<Float>(0.5 + 0.5 * cos(startAngle), 0.5 + 0.5 * sin(startAngle))),
                        ProjectMDShapeGeometryVertex(position: p1, color: rimColor, uv: SIMD2<Float>(0.5 + 0.5 * cos(endAngle), 0.5 + 0.5 * sin(endAngle)))
                    ]
                    if additive {
                        additiveVertices.append(contentsOf: triangle)
                    } else {
                        alphaVertices.append(contentsOf: triangle)
                    }
                }
            }
        }

        appendShape(
            index: 0,
            enabled: preset.shapeCode.x,
            sidesValue: preset.shapeCode.y,
            baseX: preset.shapeCode.z,
            baseY: preset.shapeCode.w,
            baseRadius: preset.shapeInstances.z,
            color: preset.shapeCodeColor,
            additive: true
        )
        appendShape(
            index: 1,
            enabled: preset.shapeCode1.x,
            sidesValue: preset.shapeCode1.y,
            baseX: preset.shapeCode1.z,
            baseY: preset.shapeCode1.w,
            baseRadius: preset.shapeInstances.w,
            color: preset.shapeCode1Color,
            additive: false
        )

        if !loggedShapeGeometrySummary && evaluatedInstances > 0 {
            loggedShapeGeometrySummary = true
            diagnostics.record(event: "renderer.shape.geometry.summary", fields: [
                "evaluated": String(evaluatedInstances),
                "accepted": String(acceptedInstances),
                "min_x": String(format: "%.3f", minimumX.isFinite ? minimumX : 0),
                "max_x": String(format: "%.3f", maximumX.isFinite ? maximumX : 0),
                "min_y": String(format: "%.3f", minimumY.isFinite ? minimumY : 0),
                "max_y": String(format: "%.3f", maximumY.isFinite ? maximumY : 0),
                "min_radius": String(format: "%.4f", minimumRadius.isFinite ? minimumRadius : 0),
                "max_radius": String(format: "%.4f", maximumRadius)
            ])
        }

        let vertices = alphaVertices + additiveVertices
        guard !vertices.isEmpty else { return }
        let byteCount = vertices.count * MemoryLayout<ProjectMDShapeGeometryVertex>.stride
        if shapeVertexBuffer == nil || shapeVertexCapacity < byteCount {
            shapeVertexCapacity = max(byteCount, 64 * 1024)
            shapeVertexBuffer = device.makeBuffer(length: shapeVertexCapacity, options: .storageModeShared)
        }
        guard let shapeVertexBuffer else { return }
        vertices.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            shapeVertexBuffer.contents().copyMemory(from: baseAddress, byteCount: byteCount)
        }

        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].loadAction = .load
        descriptor.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        encoder.setFragmentTexture(userTexture, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        var uniforms = SIMD4<Float>(
            textureEnabled && textureIntensity > 0.001 ? 1 : 0,
            preset.textureWrap,
            textureIntensity,
            0
        )

        func draw(_ pipeline: MTLRenderPipelineState, vertexStart: Int, vertexCount: Int) {
            guard vertexCount > 0 else { return }
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(shapeVertexBuffer, offset: 0, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: vertexStart, vertexCount: vertexCount)
        }

        draw(shapePipeline, vertexStart: 0, vertexCount: alphaVertices.count)
        draw(additivePipeline, vertexStart: alphaVertices.count, vertexCount: additiveVertices.count)
        encoder.endEncoding()
    }

    private func updateShapeInstanceTexture(
        device: MTLDevice,
        preset: ProjectMDPreset,
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float
    ) -> MTLTexture {
        let textureCapacity = Self.shapeInstanceBudget
        let count = min(max(Int(preset.shapeInstances.x.rounded()), 1), textureCapacity)
        if shapeInstanceTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba32Float, width: textureCapacity, height: 1, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            shapeInstanceTexture = device.makeTexture(descriptor: descriptor)
        }
        var samples = [SIMD4<Float>](repeating: SIMD4<Float>(0.5, 0.5, 0.02, 1), count: textureCapacity)
        for index in 0..<count {
            samples[index] = shapeEvaluator(
                0, index, max(Int(preset.shapeInstances.x.rounded()), 1), time, bass, mid, treble,
                bass, mid, treble, 1
            )
        }
        if !loggedShapeSample && preset.shapeCode.x > 0.5 {
            loggedShapeSample = true
            let sample = samples[0]
            let visible = samples.prefix(count).filter { $0.x >= 0 && $0.x <= 1 && $0.y >= 0 && $0.y <= 1 && $0.w > 0.01 }.count
            let maxAlpha = samples.prefix(count).map(\.w).max() ?? 0
            diagnostics.record(event: "renderer.shape.sample", fields: [
                "x": String(format: "%.4f", sample.x),
                "y": String(format: "%.4f", sample.y),
                "radius": String(format: "%.4f", sample.z),
                "alpha": String(format: "%.4f", sample.w),
                "count": String(count),
                "visible": String(visible),
                "max_alpha": String(format: "%.4f", maxAlpha)
            ])
        }
        shapeInstanceTexture?.replace(
            region: MTLRegionMake2D(0, 0, textureCapacity, 1), mipmapLevel: 0,
            withBytes: samples, bytesPerRow: MemoryLayout<SIMD4<Float>>.stride * textureCapacity
        )
        return shapeInstanceTexture!
    }

    private func updatePixelEquationTexture(
        device: MTLDevice,
        preset: ProjectMDPreset,
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float
    ) -> MTLTexture {
        // Dense imported per-pixel programs are evaluated on the CPU before
        // upload. Keep the normal 32x32 field, but reduce only the pathological
        // equation-heavy presets so they cannot monopolize the render thread.
        let gridSize: Int
        if preset.pixelEquations.count >= 48 {
            gridSize = 8
        } else if preset.pixelEquations.count >= 24 {
            gridSize = 12
        } else if preset.pixelEquations.count >= 8 {
            gridSize = 16
        } else {
            gridSize = 32
        }
        if pixelEquationTexture == nil || pixelEquationTexture?.width != gridSize {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r32Float, width: gridSize, height: gridSize, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            pixelEquationTexture = device.makeTexture(descriptor: descriptor)
        }
        var samples = [Float](repeating: 0, count: gridSize * gridSize)
        if !preset.pixelEquations.isEmpty {
            for y in 0..<gridSize {
                for x in 0..<gridSize {
                    let normalizedX = Float(x) / Float(gridSize - 1) * 2 - 1
                    let normalizedY = Float(y) / Float(gridSize - 1) * 2 - 1
                    let variables: [String: Float] = [
                        "x": normalizedX, "y": normalizedY,
                        "u": normalizedX * 0.5 + 0.5, "v": normalizedY * 0.5 + 0.5,
                        "r": hypot(normalizedX, normalizedY),
                        "d": hypot(normalizedX, normalizedY),
                        "ang": atan2(normalizedY, normalizedX),
                        "time": time, "bass": bass, "mid": mid,
                        "treb": treble, "treble": treble,
                        "vol": (bass + mid + treble) / 3,
                        "volume": (bass + mid + treble) / 3,
                        "frame": time * 60, "i": Float(x + y * gridSize),
                        "n": Float(gridSize * gridSize), "aspect": 1
                    ]
                    let value = preset.pixelEquations.reduce(Float(0)) {
                        $0 + $1.expression.evaluate(variables: variables, fields: [:])
                    }
                    samples[y * gridSize + x] = min(max(value, -1), 1)
                }
            }
        }
        pixelEquationTexture?.replace(
            region: MTLRegionMake2D(0, 0, gridSize, gridSize), mipmapLevel: 0,
            withBytes: samples, bytesPerRow: gridSize * MemoryLayout<Float>.stride
        )
        return pixelEquationTexture!
    }

    private func updateWaveformSamplesTexture(
        device: MTLDevice,
        preset: ProjectMDPreset,
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float,
        advancedFeaturesEnabled: Bool
    ) -> MTLTexture {
        let sampleCount = 128
        if waveformSamplesTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r32Float, width: sampleCount, height: 1, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            waveformSamplesTexture = device.makeTexture(descriptor: descriptor)
        }
        let samples = levelProvider.waveformSamples
        var values = [Float](repeating: 0, count: sampleCount)
        for index in 0..<sampleCount {
            let x = Float(index) / Float(sampleCount - 1) * 2 - 1
            let phase = Float(index) / Float(sampleCount - 1) * .pi * 2
            let variables: [String: Float] = [
                "x": x, "u": x * 0.5 + 0.5,
                "time": time, "bass": bass, "mid": mid,
                "treb": treble, "treble": treble,
                "vol": (bass + mid + treble) / 3,
                "volume": (bass + mid + treble) / 3,
                "frame": time * 60, "i": Float(index),
                "n": Float(sampleCount), "sample": samples[index],
                "phase": phase, "ang": phase, "r": abs(x), "d": abs(x)
            ]
            var waveVariables = variables
            if advancedFeaturesEnabled {
                for equation in preset.waveEquations {
                    waveVariables[equation.target] = equation.expression.evaluate(
                        variables: waveVariables, fields: [:]
                    )
                }
            }
            let waveSample = waveVariables["sample"] ?? samples[index]
            let equationValue = advancedFeaturesEnabled
                ? preset.vertexEquations.reduce(Float(0)) {
                    $0 + $1.expression.evaluate(variables: waveVariables, fields: [:])
                }
                : 0
            values[index] = min(max(waveSample * 3.0 + equationValue, -1), 1)
        }
        waveformSamplesTexture?.replace(
            region: MTLRegionMake2D(0, 0, sampleCount, 1), mipmapLevel: 0,
            withBytes: values, bytesPerRow: sampleCount * MemoryLayout<Float>.stride
        )
        return waveformSamplesTexture!
    }

    private func updateSpectrumTexture(device: MTLDevice) -> MTLTexture {
        let sampleCount = 64
        if spectrumTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r32Float, width: sampleCount, height: 1, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            spectrumTexture = device.makeTexture(descriptor: descriptor)
        }
        let samples = levelProvider.spectrumSamples
        spectrumTexture?.replace(
            region: MTLRegionMake2D(0, 0, sampleCount, 1), mipmapLevel: 0,
            withBytes: samples, bytesPerRow: sampleCount * MemoryLayout<Float>.stride
        )
        return spectrumTexture!
    }

    private func updateSpectrumHistoryTexture(device: MTLDevice) -> MTLTexture {
        let binCount = 64
        let historyHeight = 24
        if spectrumHistoryTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r32Float, width: binCount, height: historyHeight, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            spectrumHistoryTexture = device.makeTexture(descriptor: descriptor)
        }
        for row in stride(from: historyHeight - 1, through: 1, by: -1) {
            for bin in 0..<binCount {
                spectrumHistory[row * binCount + bin] = spectrumHistory[(row - 1) * binCount + bin]
            }
        }
        let current = levelProvider.spectrumSamples
        for bin in 0..<binCount {
            spectrumHistory[bin] = current[bin]
        }
        spectrumHistoryTexture?.replace(
            region: MTLRegionMake2D(0, 0, binCount, historyHeight), mipmapLevel: 0,
            withBytes: spectrumHistory,
            bytesPerRow: binCount * MemoryLayout<Float>.stride
        )
        return spectrumHistoryTexture!
    }

    private func updateWaveformHistoryTexture(device: MTLDevice) -> MTLTexture {
        let sampleCount = 128
        let historyHeight = 12
        if waveformHistoryTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r32Float, width: sampleCount, height: historyHeight, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            waveformHistoryTexture = device.makeTexture(descriptor: descriptor)
        }
        for row in stride(from: historyHeight - 1, through: 1, by: -1) {
            for index in 0..<sampleCount {
                waveformHistory[row * sampleCount + index] = waveformHistory[(row - 1) * sampleCount + index]
            }
        }
        let current = levelProvider.waveformSamples
        for index in 0..<sampleCount {
            waveformHistory[index] = current[index]
        }
        waveformHistoryTexture?.replace(
            region: MTLRegionMake2D(0, 0, sampleCount, historyHeight), mipmapLevel: 0,
            withBytes: waveformHistory,
            bytesPerRow: sampleCount * MemoryLayout<Float>.stride
        )
        return waveformHistoryTexture!
    }

    private func updateStereoWaveformTexture(device: MTLDevice) -> MTLTexture {
        let sampleCount = 128
        if stereoWaveformTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rg32Float, width: sampleCount, height: 1, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            stereoWaveformTexture = device.makeTexture(descriptor: descriptor)
        }
        let samples = levelProvider.stereoWaveformSamples
        stereoWaveformTexture?.replace(
            region: MTLRegionMake2D(0, 0, sampleCount, 1), mipmapLevel: 0,
            withBytes: samples, bytesPerRow: sampleCount * 2 * MemoryLayout<Float>.stride
        )
        return stereoWaveformTexture!
    }

    private func makePipelines(device: MTLDevice, pixelFormat: MTLPixelFormat) {
        guard let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name: "projectmd_fullscreen_vertex"),
              let feedback = library.makeFunction(name: "projectmd_feedback_fragment"),
              let milkdrop = library.makeFunction(name: "projectmd_milkdrop_subset_fragment"),
              let particle = library.makeFunction(name: "projectmd_particle_fragment"),
              let tunnel = library.makeFunction(name: "projectmd_tunnel_fragment"),
              let primitive = library.makeFunction(name: "projectmd_primitives_fragment"),
              let vector = library.makeFunction(name: "projectmd_vector_fragment"),
              let volumetric = library.makeFunction(name: "projectmd_volumetric_fragment"),
              let plasma = library.makeFunction(name: "projectmd_plasma_fragment"),
              let kaleidoscope = library.makeFunction(name: "projectmd_kaleidoscope_fragment"),
              let ribbon = library.makeFunction(name: "projectmd_ribbon_fragment"),
              let starfield = library.makeFunction(name: "projectmd_starfield_fragment"),
              let fractal = library.makeFunction(name: "projectmd_fractal_bloom_fragment"),
              let depthMesh = library.makeFunction(name: "projectmd_depth_mesh_fragment"),
              let wavecodeFeature = library.makeFunction(name: "projectmd_wavecode_feature_fragment"),
              let liquidRibbon = library.makeFunction(name: "projectmd_liquid_ribbon_fragment"),
              let batchStyles = library.makeFunction(name: "projectmd_batch_styles_fragment"),
              let waveform = library.makeFunction(name: "projectmd_waveform_fragment"),
              let shapeVertex = library.makeFunction(name: "projectmd_shape_vertex"),
              let shapeFragment = library.makeFunction(name: "projectmd_shape_fragment"),
              let present = library.makeFunction(name: "projectmd_present_fragment") else {
            return
        }

        let feedbackDescriptor = MTLRenderPipelineDescriptor()
        feedbackDescriptor.vertexFunction = vertex
        feedbackDescriptor.fragmentFunction = feedback
        feedbackDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        feedbackPipeline = try? device.makeRenderPipelineState(descriptor: feedbackDescriptor)

        let milkdropDescriptor = MTLRenderPipelineDescriptor()
        milkdropDescriptor.vertexFunction = vertex
        milkdropDescriptor.fragmentFunction = milkdrop
        milkdropDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        milkdropPipeline = try? device.makeRenderPipelineState(descriptor: milkdropDescriptor)

        let particleDescriptor = MTLRenderPipelineDescriptor()
        particleDescriptor.vertexFunction = vertex
        particleDescriptor.fragmentFunction = particle
        particleDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        particlePipeline = try? device.makeRenderPipelineState(descriptor: particleDescriptor)

        let tunnelDescriptor = MTLRenderPipelineDescriptor()
        tunnelDescriptor.vertexFunction = vertex
        tunnelDescriptor.fragmentFunction = tunnel
        tunnelDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        tunnelPipeline = try? device.makeRenderPipelineState(descriptor: tunnelDescriptor)

        let primitiveDescriptor = MTLRenderPipelineDescriptor()
        primitiveDescriptor.vertexFunction = vertex
        primitiveDescriptor.fragmentFunction = primitive
        primitiveDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        primitivePipeline = try? device.makeRenderPipelineState(descriptor: primitiveDescriptor)

        let vectorDescriptor = MTLRenderPipelineDescriptor()
        vectorDescriptor.vertexFunction = vertex
        vectorDescriptor.fragmentFunction = vector
        vectorDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        vectorPipeline = try? device.makeRenderPipelineState(descriptor: vectorDescriptor)

        let volumetricDescriptor = MTLRenderPipelineDescriptor()
        volumetricDescriptor.vertexFunction = vertex
        volumetricDescriptor.fragmentFunction = volumetric
        volumetricDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        volumetricPipeline = try? device.makeRenderPipelineState(descriptor: volumetricDescriptor)

        let plasmaDescriptor = MTLRenderPipelineDescriptor()
        plasmaDescriptor.vertexFunction = vertex
        plasmaDescriptor.fragmentFunction = plasma
        plasmaDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        plasmaPipeline = try? device.makeRenderPipelineState(descriptor: plasmaDescriptor)

        let kaleidoscopeDescriptor = MTLRenderPipelineDescriptor()
        kaleidoscopeDescriptor.vertexFunction = vertex
        kaleidoscopeDescriptor.fragmentFunction = kaleidoscope
        kaleidoscopeDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        kaleidoscopePipeline = try? device.makeRenderPipelineState(descriptor: kaleidoscopeDescriptor)

        let ribbonDescriptor = MTLRenderPipelineDescriptor()
        ribbonDescriptor.vertexFunction = vertex
        ribbonDescriptor.fragmentFunction = ribbon
        ribbonDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        ribbonPipeline = try? device.makeRenderPipelineState(descriptor: ribbonDescriptor)

        let starfieldDescriptor = MTLRenderPipelineDescriptor()
        starfieldDescriptor.vertexFunction = vertex
        starfieldDescriptor.fragmentFunction = starfield
        starfieldDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        starfieldPipeline = try? device.makeRenderPipelineState(descriptor: starfieldDescriptor)

        let fractalDescriptor = MTLRenderPipelineDescriptor()
        fractalDescriptor.vertexFunction = vertex
        fractalDescriptor.fragmentFunction = fractal
        fractalDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        fractalPipeline = try? device.makeRenderPipelineState(descriptor: fractalDescriptor)

        let depthMeshDescriptor = MTLRenderPipelineDescriptor()
        depthMeshDescriptor.vertexFunction = vertex
        depthMeshDescriptor.fragmentFunction = depthMesh
        depthMeshDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        depthMeshPipeline = try? device.makeRenderPipelineState(descriptor: depthMeshDescriptor)

        let wavecodeFeatureDescriptor = MTLRenderPipelineDescriptor()
        wavecodeFeatureDescriptor.vertexFunction = vertex
        wavecodeFeatureDescriptor.fragmentFunction = wavecodeFeature
        wavecodeFeatureDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        wavecodeFeaturePipeline = try? device.makeRenderPipelineState(descriptor: wavecodeFeatureDescriptor)

        let liquidRibbonDescriptor = MTLRenderPipelineDescriptor()
        liquidRibbonDescriptor.vertexFunction = vertex
        liquidRibbonDescriptor.fragmentFunction = liquidRibbon
        liquidRibbonDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        liquidRibbonPipeline = try? device.makeRenderPipelineState(descriptor: liquidRibbonDescriptor)

        let batchStylesDescriptor = MTLRenderPipelineDescriptor()
        batchStylesDescriptor.vertexFunction = vertex
        batchStylesDescriptor.fragmentFunction = batchStyles
        batchStylesDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        batchStylesPipeline = try? device.makeRenderPipelineState(descriptor: batchStylesDescriptor)

        let waveformDescriptor = MTLRenderPipelineDescriptor()
        waveformDescriptor.vertexFunction = vertex
        waveformDescriptor.fragmentFunction = waveform
        waveformDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        waveformPipeline = try? device.makeRenderPipelineState(descriptor: waveformDescriptor)

        func makeShapePipeline(additive: Bool) -> MTLRenderPipelineState? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = shapeVertex
            descriptor.fragmentFunction = shapeFragment
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            guard let attachment = descriptor.colorAttachments[0] else { return nil }
            attachment.isBlendingEnabled = true
            attachment.rgbBlendOperation = .add
            attachment.alphaBlendOperation = .add
            attachment.sourceRGBBlendFactor = .sourceAlpha
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationRGBBlendFactor = additive ? .one : .oneMinusSourceAlpha
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
        shapePipeline = makeShapePipeline(additive: false)
        shapeAdditivePipeline = makeShapePipeline(additive: true)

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
        transitionTexture = device.makeTexture(descriptor: descriptor)
        transitionPending = false
        transitionProgress = 1
        waveformTexture = device.makeTexture(descriptor: descriptor)
        readTextureIndex = 0
        textureSize = size
    }
}
