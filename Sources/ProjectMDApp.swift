import SwiftUI
import Foundation
import AVFoundation
import MetalKit
import UniformTypeIdentifiers
import Combine
import QuartzCore
import UIKit
import Darwin
import simd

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

    private var playbackController: PlaybackController
    private let visualizerController: VisualizerController
    let diagnostics: ProjectMDDiagnostics
    let pcmAdapter: PCMAdapter

    var playbackProgress: Double? {
        playbackController.progress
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

    func setProjectMRenderContext(
        viewportWidth: Int, viewportHeight: Int, aspectX: Float, aspectY: Float,
        progress: Float, meshX: Int, meshY: Int
    ) {
        visualizerController.setRenderContext(
            viewportWidth: viewportWidth, viewportHeight: viewportHeight,
            aspectX: aspectX, aspectY: aspectY, progress: progress,
            meshX: meshX, meshY: meshY
        )
    }

    func evaluateProjectMFrame(
        preset: ProjectMDPreset, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDFrameEvaluation? {
        visualizerController.evaluateFrame(
            preset: preset, time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
            fps: fps, frame: frame
        )
    }

    func prepareProjectMPixelRuntime(_ preset: ProjectMDPreset) {
        visualizerController.preparePixelRuntime(preset)
    }

    func evaluateProjectMPixel(
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        x: Float, y: Float, radius: Float, angle: Float
    ) -> ProjectMDPixelEvaluation? {
        visualizerController.evaluatePixel(
            time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
            fps: fps, frame: frame, x: x, y: y, radius: radius, angle: angle
        )
    }

    func evaluateProjectMPixels(
        x: [Float], y: [Float], radius: [Float], angle: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        into evaluations: inout [ProjectMDPixelEvaluation]
    ) -> Bool {
        visualizerController.evaluatePixels(
            x: x, y: y, radius: radius, angle: angle,
            time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
            fps: fps, frame: frame, into: &evaluations
        )
    }

    func prepareProjectMShapeRuntime(_ preset: ProjectMDPreset) {
        visualizerController.prepareShapeRuntime(preset)
    }

    func prepareProjectMWaveRuntime(_ preset: ProjectMDPreset) {
        visualizerController.prepareWaveRuntime(preset)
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
    ) -> ProjectMDShapeEvaluation {
        visualizerController.evaluateShape(
            shapeIndex: shapeIndex, instance: instance, count: count, time: time, bass: bass, mid: mid,
            treble: treble, bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt, reg32: reg32
        )
    }

    func evaluateProjectMWaveFrame(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> Bool {
        visualizerController.evaluateWaveFrame(
            index: index, time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt, fps: fps, frame: frame
        )
    }

    func evaluateProjectMWaveFrameState(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDWaveFrameState? {
        visualizerController.evaluateWaveFrameState(
            index: index, time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt, fps: fps, frame: frame
        )
    }

    func evaluateProjectMWavePoint(
        index: Int, sampleIndex: Int, sampleCount: Int, sample: Float, value1: Float, value2: Float,
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float
    ) -> ProjectMDWavePointEvaluation {
        visualizerController.evaluateWavePoint(
            index: index, sampleIndex: sampleIndex, sampleCount: sampleCount,
            sample: sample, value1: value1, value2: value2, time: time, bass: bass, mid: mid,
            treble: treble, bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt
        )
    }

    func evaluateProjectMWavePoints(
        index: Int, sampleCount: Int, samples: [Float], value1: [Float], value2: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float,
        into evaluations: inout [ProjectMDWavePointEvaluation]
    ) -> Bool {
        visualizerController.evaluateWavePoints(
            index: index, sampleCount: sampleCount, samples: samples, value1: value1, value2: value2,
            time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
            into: &evaluations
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
    @Published private(set) var gpuTimeMilliseconds: Double = 0
    @Published private(set) var thermalState = "unknown"
    @Published private(set) var memoryFootprintMegabytes: Double = -1
    @Published private(set) var frameCount = 0
    @Published private(set) var droppedFrames = 0

    func update(
        fps: Double,
        frameTimeMilliseconds: Double,
        frameCount: Int,
        droppedFrames: Int,
        thermalState: String = "unknown",
        memoryFootprintMegabytes: Double = -1
    ) {
        self.framesPerSecond = fps
        self.frameTimeMilliseconds = frameTimeMilliseconds
        self.frameCount = frameCount
        self.droppedFrames = droppedFrames
        self.thermalState = thermalState
        self.memoryFootprintMegabytes = memoryFootprintMegabytes
    }

    func updateGPUTime(_ milliseconds: Double) {
        DispatchQueue.main.async { [weak self] in
            self?.gpuTimeMilliseconds = milliseconds
        }
    }
}

private func projectMDThermalStateName(_ state: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState) -> String {
    switch state {
    case .nominal: return "nominal"
    case .fair: return "fair"
    case .serious: return "serious"
    case .critical: return "critical"
    @unknown default: return "unknown"
    }
}

private func projectMDMemoryFootprintMegabytes() -> Double {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(
        MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size
    )
    let result = withUnsafeMutablePointer(to: &info) { infoPointer in
        infoPointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { pointer in
            task_info(
                mach_task_self_,
                task_flavor_t(MACH_TASK_BASIC_INFO),
                pointer,
                &count
            )
        }
    }
    guard result == KERN_SUCCESS else { return -1 }
    return Double(info.resident_size) / (1024.0 * 1024.0)
}

private func projectMDCommandStatusName(_ status: MTLCommandBufferStatus) -> String {
    switch status {
    case .notEnqueued: return "not_enqueued"
    case .enqueued: return "enqueued"
    case .committed: return "committed"
    case .scheduled: return "scheduled"
    case .completed: return "completed"
    case .error: return "error"
    @unknown default: return "unknown"
    }
}

private func projectMDJSONEscaped(_ value: String) -> String {
    value
        .replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "\n", with: "\\n")
        .replacingOccurrences(of: "\r", with: "\\r")
}

/// Bounded JSONL telemetry for device qualification. It is intentionally
/// independent of the human-readable diagnostics switch so a performance run
/// always has a machine-readable artifact. Completion handlers enqueue one
/// short line and never perform file I/O on the Metal callback thread.
private final class ProjectMDQualificationRecorder {
    private let queue = DispatchQueue(label: "com.thnikkaman.ProjectMD.qualification")
    private let fileURL: URL
    private let maxBytes = 8 * 1024 * 1024
    private let runID = UUID().uuidString
    private let scenario: String
    private let deviceModel = UIDevice.current.model
    private let osVersion = UIDevice.current.systemVersion
    private var currentBytes: Int
    private var pending = Data()

    init(fileURL: URL? = nil) {
        scenario = ProcessInfo.processInfo.environment["PROJECTMD_QUALIFICATION_SCENARIO"]
            ?? UserDefaults.standard.string(forKey: "projectmd.qualificationScenario")
            ?? "interactive"
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.fileURL = fileURL ?? documentsURL.appendingPathComponent("ProjectMD-Qualification.jsonl")
        self.currentBytes = (try? FileManager.default.attributesOfItem(atPath: self.fileURL.path)[.size] as? NSNumber)
            .map { $0.intValue } ?? 0
    }

    func record(
        frame: Int,
        preset: String,
        timestamp: CFTimeInterval,
        frameIntervalMilliseconds: Double,
        cpuEncodeMilliseconds: Double,
        gpuMilliseconds: Double?,
        targetFPS: Int,
        thermalState: String,
        memoryFootprintMegabytes: Double,
        drawableWidth: Int,
        drawableHeight: Int,
        commandStatus: String
    ) {
        let gpuValue = gpuMilliseconds.map { String(format: "%.4f", $0) } ?? "null"
        let memoryValue = memoryFootprintMegabytes >= 0
            ? String(format: "%.3f", memoryFootprintMegabytes) : "null"
        let escapedRunID = projectMDJSONEscaped(runID)
        let escapedScenario = projectMDJSONEscaped(scenario)
        let escapedDeviceModel = projectMDJSONEscaped(deviceModel)
        let escapedOSVersion = projectMDJSONEscaped(osVersion)
        let escapedPreset = projectMDJSONEscaped(preset)
        let escapedThermalState = projectMDJSONEscaped(thermalState)
        let escapedCommandStatus = projectMDJSONEscaped(commandStatus)
        let timestampValue = String(format: "%.6f", timestamp)
        let intervalValue = String(format: "%.4f", frameIntervalMilliseconds)
        let cpuValue = String(format: "%.4f", cpuEncodeMilliseconds)
        let line = "{\"schema_version\":1,\"run_id\":\"\(escapedRunID)\",\"scenario\":\"\(escapedScenario)\",\"device_model\":\"\(escapedDeviceModel)\",\"os_version\":\"\(escapedOSVersion)\",\"frame\":\(frame),\"preset\":\"\(escapedPreset)\",\"timestamp\":\(timestampValue),\"frame_interval_ms\":\(intervalValue),\"cpu_encode_ms\":\(cpuValue),\"gpu_ms\":\(gpuValue),\"target_fps\":\(targetFPS),\"thermal_state\":\"\(escapedThermalState)\",\"memory_mb\":\(memoryValue),\"drawable_width\":\(drawableWidth),\"drawable_height\":\(drawableHeight),\"command_status\":\"\(escapedCommandStatus)\"}\n"
        queue.async { [weak self] in
            self?.append(line)
        }
    }

    func flush() {
        queue.sync {
            flushPending()
        }
    }

    private func append(_ line: String) {
        guard let data = line.data(using: .utf8) else { return }
        pending.append(data)
        guard pending.count >= 16 * 1024 else { return }
        flushPending()
    }

    private func flushPending() {
        guard !pending.isEmpty else { return }
        do {
            if currentBytes + pending.count > maxBytes {
                try pending.write(to: fileURL, options: .atomic)
                currentBytes = pending.count
                pending.removeAll(keepingCapacity: true)
                return
            }
            if FileManager.default.fileExists(atPath: fileURL.path) {
                let handle = try FileHandle(forWritingTo: fileURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: pending)
                try handle.close()
            } else {
                try pending.write(to: fileURL, options: .atomic)
            }
            currentBytes += pending.count
            pending.removeAll(keepingCapacity: true)
        } catch {
            // Qualification telemetry must never affect rendering or playback.
        }
    }

    deinit {
        queue.sync {
            flushPending()
        }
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
                // Feed the analyzer from the decoded player stream itself.
                // The mixer tap is reliable for the generated 44.1 kHz tone,
                // but a file can be resampled/channel-mapped at the mixer
                // boundary and otherwise leave the visualization with no
                // source samples. This is the same source-owned PCM boundary
                // used by the former OpenGL path.
                node.installTap(onBus: 0, bufferSize: 512, format: nil) { [pcmAdapter] buffer, _ in
                    pcmAdapter.receive(buffer)
                }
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
                node.installTap(onBus: 0, bufferSize: 512, format: nil) { [pcmAdapter] buffer, _ in
                    pcmAdapter.receive(buffer)
                }
                playerNode = node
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
                    "analysis": "projectm-576-window-480-waveform-1024fft-align-loudness",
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
        if let sourceNode {
            engine.detach(sourceNode)
        }
        if let playerNode {
            playerNode.removeTap(onBus: 0)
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
    var bassAttenuatedLevel: Float { get }
    var midAttenuatedLevel: Float { get }
    var trebleAttenuatedLevel: Float { get }
    var waveformSamples: [Float] { get }
    var stereoWaveformSamples: [Float] { get }
    var spectrumSamples: [Float] { get }
    var stereoSpectrumSamples: [Float] { get }
    func copyWaveformSamples(into samples: inout [Float])
    func copyStereoWaveformSamples(into samples: inout [Float])
    func copySpectrumSamples(into samples: inout [Float])
    func copyStereoSpectrumSamples(into samples: inout [Float])
    func readNativePCM(into samples: inout [Float]) -> Int
    func reset()
}

final class PCMAdapter: PCMLevelProvider {
    private let levelStore: OpaquePointer
    private let analysisQueue = DispatchQueue(
        label: "com.thnikkaman.ProjectMD.pcm-analysis",
        qos: .userInitiated
    )
    private var analysisTimer: DispatchSourceTimer?
    private let waveformLock = NSLock()
    private let stereoWaveformLock = NSLock()
    private let spectrumLock = NSLock()
    private var waveform: [Float] = Array(repeating: 0, count: 480)
    private var stereoWaveform: [Float] = Array(repeating: 0, count: 960)
    private var spectrum: [Float] = Array(repeating: 0, count: 512)
    private var stereoSpectrum: [Float] = Array(repeating: 0, count: 1024)
    private var analysisFrame: UInt32 = 0

    init() {
        levelStore = projectmd_pcm_level_create()
        let timer = DispatchSource.makeTimerSource(queue: analysisQueue)
        timer.schedule(deadline: .now(), repeating: 1.0 / 60.0, leeway: .milliseconds(2))
        timer.setEventHandler { [weak self] in
            self?.analyzeLatestFrame()
        }
        timer.resume()
        analysisTimer = timer
    }

    deinit {
        analysisTimer?.cancel()
        projectmd_pcm_level_destroy(levelStore)
    }

    var currentLevel: Float {
        projectmd_pcm_level_read(levelStore)
    }

    var bassLevel: Float { projectmd_pcm_level_read_bass(levelStore) }
    var midLevel: Float { projectmd_pcm_level_read_mid(levelStore) }
    var trebleLevel: Float { projectmd_pcm_level_read_treble(levelStore) }
    var bassAttenuatedLevel: Float { projectmd_pcm_level_read_bass_att(levelStore) }
    var midAttenuatedLevel: Float { projectmd_pcm_level_read_mid_att(levelStore) }
    var trebleAttenuatedLevel: Float { projectmd_pcm_level_read_treble_att(levelStore) }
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
    var stereoSpectrumSamples: [Float] {
        spectrumLock.lock()
        defer { spectrumLock.unlock() }
        return stereoSpectrum
    }
    var stereoWaveformSamples: [Float] {
        stereoWaveformLock.lock()
        defer { stereoWaveformLock.unlock() }
        return stereoWaveform
    }

    func copyWaveformSamples(into samples: inout [Float]) {
        waveformLock.lock()
        defer { waveformLock.unlock() }
        samples.withUnsafeMutableBufferPointer { destination in
            waveform.withUnsafeBufferPointer { source in
                let count = min(destination.count, source.count)
                for index in 0..<count {
                    destination[index] = source[index]
                }
            }
        }
    }

    func copyStereoWaveformSamples(into samples: inout [Float]) {
        stereoWaveformLock.lock()
        defer { stereoWaveformLock.unlock() }
        samples.withUnsafeMutableBufferPointer { destination in
            stereoWaveform.withUnsafeBufferPointer { source in
                let count = min(destination.count, source.count)
                for index in 0..<count {
                    destination[index] = source[index]
                }
            }
        }
    }

    func copySpectrumSamples(into samples: inout [Float]) {
        spectrumLock.lock()
        defer { spectrumLock.unlock() }
        samples.withUnsafeMutableBufferPointer { destination in
            spectrum.withUnsafeBufferPointer { source in
                let count = min(destination.count, source.count)
                for index in 0..<count {
                    destination[index] = source[index]
                }
            }
        }
    }

    func copyStereoSpectrumSamples(into samples: inout [Float]) {
        spectrumLock.lock()
        defer { spectrumLock.unlock() }
        samples.withUnsafeMutableBufferPointer { destination in
            stereoSpectrum.withUnsafeBufferPointer { source in
                let count = min(destination.count, source.count)
                for index in 0..<count {
                    destination[index] = source[index]
                }
            }
        }
    }

    func reset() {
        projectmd_pcm_level_reset(levelStore)
        analysisFrame = 0
    }

    private func analyzeLatestFrame() {
        projectmd_pcm_level_analyze_frame(levelStore, 1.0 / 60.0, analysisFrame)
        analysisFrame &+= 1
        waveformLock.lock()
        _ = waveform.withUnsafeMutableBufferPointer { buffer in
            projectmd_pcm_level_read_waveform(levelStore, buffer.baseAddress, buffer.count)
        }
        waveformLock.unlock()
        stereoWaveformLock.lock()
        _ = stereoWaveform.withUnsafeMutableBufferPointer { buffer in
            projectmd_pcm_level_read_stereo_waveform(levelStore, buffer.baseAddress, buffer.count)
        }
        stereoWaveformLock.unlock()
        spectrumLock.lock()
        _ = spectrum.withUnsafeMutableBufferPointer { buffer in
            projectmd_pcm_level_read_spectrum(levelStore, buffer.baseAddress, buffer.count)
        }
        _ = stereoSpectrum.withUnsafeMutableBufferPointer { buffer in
            projectmd_pcm_level_read_stereo_spectrum(levelStore, buffer.baseAddress, buffer.count)
        }
        spectrumLock.unlock()
    }

    func readNativePCM(into samples: inout [Float]) -> Int {
        samples.withUnsafeMutableBufferPointer { buffer in
            projectmd_pcm_level_read_stereo(levelStore, buffer.baseAddress, buffer.count / 2)
        }
    }

    func receive(_ buffer: AVAudioPCMBuffer) {
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return }
        let channelCount = max(1, Int(buffer.format.channelCount))
        if let channelData = buffer.floatChannelData {
            if buffer.format.isInterleaved {
                projectmd_pcm_level_write_stereo_interleaved(levelStore, channelData[0], frameCount, channelCount)
            } else {
                let right = channelCount > 1 ? channelData[1] : channelData[0]
                projectmd_pcm_level_write_stereo_planar(levelStore, channelData[0], right, frameCount)
            }
        } else if let channelData = buffer.int16ChannelData {
            if buffer.format.isInterleaved {
                projectmd_pcm_level_write_stereo_int16_interleaved(levelStore, channelData[0], frameCount, channelCount)
            } else {
                let right = channelCount > 1 ? channelData[1] : channelData[0]
                projectmd_pcm_level_write_stereo_int16_planar(levelStore, channelData[0], right, frameCount)
            }
        } else if let channelData = buffer.int32ChannelData {
            if buffer.format.isInterleaved {
                projectmd_pcm_level_write_stereo_int32_interleaved(levelStore, channelData[0], frameCount, channelCount)
            } else {
                let right = channelCount > 1 ? channelData[1] : channelData[0]
                projectmd_pcm_level_write_stereo_int32_planar(levelStore, channelData[0], right, frameCount)
            }
        }
        // The audio callback only transfers PCM into the bounded SPSC ring.
        // Float32, Int16, and Int32 buffers are normalized in C without
        // allocating; FFT, waveform alignment, loudness, and attack/release
        // attenuation run on the analysis queue.
    }
}

protocol VisualizerController {
    var state: RendererState { get }
    func start()
    func setRenderContext(
        viewportWidth: Int, viewportHeight: Int, aspectX: Float, aspectY: Float,
        progress: Float, meshX: Int, meshY: Int
    )
    func evaluateFrame(
        preset: ProjectMDPreset, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDFrameEvaluation?
    func preparePixelRuntime(_ preset: ProjectMDPreset)
    func evaluatePixel(
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        x: Float, y: Float, radius: Float, angle: Float
    ) -> ProjectMDPixelEvaluation?
    func evaluatePixels(
        x: [Float], y: [Float], radius: [Float], angle: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        into evaluations: inout [ProjectMDPixelEvaluation]
    ) -> Bool
    func prepareShapeRuntime(_ preset: ProjectMDPreset)
    func prepareWaveRuntime(_ preset: ProjectMDPreset)
    func evaluateShape(
        shapeIndex: Int, instance: Int, count: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, reg32: Float
    ) -> ProjectMDShapeEvaluation
    func evaluateWaveFrame(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> Bool
    func evaluateWaveFrameState(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDWaveFrameState?
    func evaluateWavePoint(
        index: Int, sampleIndex: Int, sampleCount: Int, sample: Float, value1: Float, value2: Float,
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float
    ) -> ProjectMDWavePointEvaluation
    func evaluateWavePoints(
        index: Int, sampleCount: Int, samples: [Float], value1: [Float], value2: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float,
        into evaluations: inout [ProjectMDWavePointEvaluation]
    ) -> Bool
}

struct ProjectMDFrameEvaluation {
    var zoom: Float
    var zoomExponent: Float
    var rotation: Float
    var warp: Float
    var centerX: Float
    var centerY: Float
    var translateX: Float
    var translateY: Float
    var scaleX: Float
    var scaleY: Float
    var decay: Float
    var waveAlpha: Float
    var waveRed: Float
    var waveGreen: Float
    var waveBlue: Float
    var waveX: Float
    var waveY: Float
    var waveMystery: Float
    var waveMode: Float
    var waveBrighten: Float
    var outerBorderSize: Float
    var outerBorderColor: SIMD4<Float>
    var innerBorderSize: Float
    var innerBorderColor: SIMD4<Float>
    var echoZoom: Float
    var echoAlpha: Float
    var echoOrientation: Float
    var waveDots: Float
    var waveThick: Float
    var waveAdditive: Float
    var darkenCenter: Float
    var gamma: Float
    var wrap: Float
    var invert: Float
    var brighten: Float
    var darken: Float
    var solarize: Float
    var motionVectorX: Float
    var motionVectorY: Float
    var motionVectorDX: Float
    var motionVectorDY: Float
    var motionVectorLength: Float
    var motionVectorRed: Float
    var motionVectorGreen: Float
    var motionVectorBlue: Float
    var motionVectorAlpha: Float
    var meshX: Float
    var meshY: Float
    var pixelsX: Float
    var pixelsY: Float
    var aspectX: Float
    var aspectY: Float
    var blur1Min: Float
    var blur2Min: Float
    var blur3Min: Float
    var blur1Max: Float
    var blur2Max: Float
    var blur3Max: Float
    var blur1EdgeDarken: Float
    var registers0: SIMD4<Float>
    var registers1: SIMD4<Float>
    var registers2: SIMD4<Float>
    var registers3: SIMD4<Float>
    var registers4: SIMD4<Float>
    var registers5: SIMD4<Float>
    var registers6: SIMD4<Float>
    var registers7: SIMD4<Float>
}

struct ProjectMDPixelEvaluation {
    var zoom: Float = 1
    var zoomExponent: Float = 1
    var rotation: Float = 0
    var warp: Float = 0
    var centerX: Float = 0.5
    var centerY: Float = 0.5
    var translateX: Float = 0
    var translateY: Float = 0
    var scaleX: Float = 1
    var scaleY: Float = 1
}

struct ProjectMDShapeEvaluation {
    var x: Float = 0.5
    var y: Float = 0.5
    var radius: Float = 0.02
    var angle: Float = 0
    var textureAngle: Float = 0
    var textureZoom: Float = 1
    var sides: Float = 4
    var textured: Float = 0
    var additive: Float = 0
    var thick: Float = 0
    var color = SIMD4<Float>(1, 1, 1, 1)
    var color2 = SIMD4<Float>(0, 1, 0, 0)
    var border = SIMD4<Float>(1, 1, 1, 0)
}

struct ProjectMDWavePointEvaluation {
    var position = SIMD2<Float>(0.5, 0.5)
    var color = SIMD4<Float>(1, 1, 1, 1)
}

struct ProjectMDWaveFrameState {
    var samples: Float
    var separation: Float
    var spectrum: Float
    var dots: Float
    var thick: Float
    var additive: Float
    var scaling: Float
    var smoothing: Float
    var red: Float
    var green: Float
    var blue: Float
    var alpha: Float
}

protocol ProjectMBridge {
    var statusMessage: String { get }
    func start() -> Bool
    func setRenderContext(
        viewportWidth: Int, viewportHeight: Int, aspectX: Float, aspectY: Float,
        progress: Float, meshX: Int, meshY: Int
    )
    func resetPreset()
    func prepareFrame(initSource: String, perFrameSource: String) -> Bool
    func evaluateFrame(
        preset: ProjectMDPreset, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDFrameEvaluation?
    func preparePixel(source: String) -> Bool
    func pixelError() -> String
    func evaluatePixel(
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        x: Float, y: Float, radius: Float, angle: Float
    ) -> ProjectMDPixelEvaluation?
    func evaluatePixels(
        x: [Float], y: [Float], radius: [Float], angle: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        into evaluations: inout [ProjectMDPixelEvaluation]
    ) -> Bool
    func prepareWave(index: Int, initSource: String, perFrameSource: String, perPointSource: String) -> Bool
    func setWaveDefaults(index: Int, slot: ProjectMDWaveSlot)
    func evaluateWaveFrame(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> Bool
    func evaluateWavePoint(
        index: Int, sampleIndex: Int, sampleCount: Int, sample: Float, value1: Float, value2: Float,
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float
    ) -> ProjectMDWavePointEvaluation
    func evaluateWavePoints(
        index: Int, sampleCount: Int, samples: [Float], value1: [Float], value2: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float,
        into evaluations: inout [ProjectMDWavePointEvaluation]
    ) -> Bool
}

final class UnavailableProjectMBridge: ProjectMBridge {
    let statusMessage = "metal-adaptation-not-linked"
    func start() -> Bool { false }
    func setRenderContext(
        viewportWidth: Int, viewportHeight: Int, aspectX: Float, aspectY: Float,
        progress: Float, meshX: Int, meshY: Int
    ) {}
    func resetPreset() {}
    func prepareFrame(initSource: String, perFrameSource: String) -> Bool { false }
    func evaluateFrame(
        preset: ProjectMDPreset, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDFrameEvaluation? { nil }
    func preparePixel(source: String) -> Bool { false }
    func pixelError() -> String { "projectm-pixel-context-unavailable" }
    func evaluatePixel(
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        x: Float, y: Float, radius: Float, angle: Float
    ) -> ProjectMDPixelEvaluation? { nil }
    func evaluatePixels(
        x: [Float], y: [Float], radius: [Float], angle: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        into evaluations: inout [ProjectMDPixelEvaluation]
    ) -> Bool { false }
    func evaluateWaveFrameState(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDWaveFrameState? { nil }
    func prepareWave(index: Int, initSource: String, perFrameSource: String, perPointSource: String) -> Bool { false }
    func setWaveDefaults(index: Int, slot: ProjectMDWaveSlot) {}
    func evaluateWaveFrame(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> Bool { false }
    func evaluateWavePoint(
        index: Int, sampleIndex: Int, sampleCount: Int, sample: Float, value1: Float, value2: Float,
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float
    ) -> ProjectMDWavePointEvaluation { ProjectMDWavePointEvaluation() }
    func evaluateWavePoints(
        index: Int, sampleCount: Int, samples: [Float], value1: [Float], value2: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float,
        into evaluations: inout [ProjectMDWavePointEvaluation]
    ) -> Bool { false }
}

final class CProjectMBridge: ProjectMBridge {
    private let handle: OpaquePointer
    private var waveBatchX = [Float](repeating: 0, count: 512)
    private var waveBatchY = [Float](repeating: 0, count: 512)
    private var waveBatchRed = [Float](repeating: 1, count: 512)
    private var waveBatchGreen = [Float](repeating: 1, count: 512)
    private var waveBatchBlue = [Float](repeating: 1, count: 512)
    private var waveBatchAlpha = [Float](repeating: 1, count: 512)
    private var pixelBatchX = [Float](repeating: 0, count: 3185)
    private var pixelBatchY = [Float](repeating: 0, count: 3185)
    private var pixelBatchRadius = [Float](repeating: 0, count: 3185)
    private var pixelBatchAngle = [Float](repeating: 0, count: 3185)
    private var pixelBatchStates = [ProjectMDPixelState](
        repeating: ProjectMDPixelState(), count: 3185
    )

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

    func setRenderContext(
        viewportWidth: Int, viewportHeight: Int, aspectX: Float, aspectY: Float,
        progress: Float, meshX: Int, meshY: Int
    ) {
        var context = ProjectMDRenderContext()
        context.viewport_x = Int32(max(viewportWidth, 1))
        context.viewport_y = Int32(max(viewportHeight, 1))
        context.per_pixel_mesh_x = Int32(max(meshX, 8))
        context.per_pixel_mesh_y = Int32(max(meshY, 8))
        context.aspect_x = max(aspectX, 0.0001)
        context.aspect_y = max(aspectY, 0.0001)
        context.inverse_aspect_x = 1.0 / context.aspect_x
        context.inverse_aspect_y = 1.0 / context.aspect_y
        context.progress = min(max(progress, 0), 1)
        projectmd_projectm_bridge_set_render_context(handle, &context)
    }

    func resetPreset() {
        projectmd_projectm_bridge_reset_preset(handle)
    }

    func prepareFrame(initSource: String, perFrameSource: String) -> Bool {
        initSource.withCString { initCString in
            perFrameSource.withCString { frameCString in
                projectmd_projectm_bridge_prepare_frame(handle, initCString, frameCString)
            }
        }
        return projectmd_projectm_bridge_frame_ready(handle) != 0
    }

    func evaluateFrame(
        preset: ProjectMDPreset, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDFrameEvaluation? {
        var defaults = ProjectMDFrameState()
        defaults.zoom = preset.zoom
        defaults.zoom_exponent = preset.zoomExponent
        defaults.rotation = preset.rotation
        defaults.warp = preset.warp
        defaults.center_x = preset.centerX
        defaults.center_y = preset.centerY
        defaults.translate_x = preset.translateX
        defaults.translate_y = preset.translateY
        defaults.scale_x = preset.scaleX
        defaults.scale_y = preset.scaleY
        defaults.decay = preset.decay
        defaults.wave_alpha = preset.waveAlpha
        defaults.wave_red = preset.tint.x
        defaults.wave_green = preset.tint.y
        defaults.wave_blue = preset.tint.z
        defaults.wave_x = preset.waveX
        defaults.wave_y = preset.waveY
        defaults.wave_mystery = preset.waveMystery
        defaults.wave_mode = preset.waveMode
        defaults.wave_brighten = preset.maximizeWaveColor
        defaults.outer_border_size = preset.outerShape.x
        defaults.outer_border_red = preset.outerShapeColor.x
        defaults.outer_border_green = preset.outerShapeColor.y
        defaults.outer_border_blue = preset.outerShapeColor.z
        defaults.outer_border_alpha = preset.outerShapeColor.w
        defaults.inner_border_size = preset.innerShape.x
        defaults.inner_border_red = preset.innerShapeColor.x
        defaults.inner_border_green = preset.innerShapeColor.y
        defaults.inner_border_blue = preset.innerShapeColor.z
        defaults.inner_border_alpha = preset.innerShapeColor.w
        defaults.echo_zoom = preset.echoZoom
        defaults.echo_alpha = preset.echoAlpha
        defaults.echo_orientation = preset.echoOrientation
        defaults.wave_dots = preset.waveDots
        defaults.wave_thick = preset.waveThick
        defaults.wave_additive = preset.waveAdditive
        defaults.darken_center = preset.darkenCenter
        defaults.gamma = preset.gammaAdjustment
        defaults.wrap = preset.textureWrap
        defaults.invert = preset.invertColors
        defaults.brighten = preset.brightenColors
        defaults.darken = preset.darkenColors
        defaults.solarize = preset.solarizeColors
        defaults.mv_x = preset.motionVectorX
        defaults.mv_y = preset.motionVectorY
        defaults.mv_dx = preset.motionVectorDX
        defaults.mv_dy = preset.motionVectorDY
        defaults.mv_l = preset.motionVectorLength
        defaults.mv_r = preset.motionVectorRed
        defaults.mv_g = preset.motionVectorGreen
        defaults.mv_b = preset.motionVectorBlue
        defaults.mv_a = preset.motionVectorAlpha
        defaults.mesh_x = preset.meshX
        defaults.mesh_y = preset.meshY
        defaults.pixels_x = preset.pixelsX
        defaults.pixels_y = preset.pixelsY
        defaults.aspect_x = preset.aspectX
        defaults.aspect_y = preset.aspectY
        defaults.blur1_min = preset.blur1Min
        defaults.blur2_min = preset.blur2Min
        defaults.blur3_min = preset.blur3Min
        defaults.blur1_max = preset.blur1Max
        defaults.blur2_max = preset.blur2Max
        defaults.blur3_max = preset.blur3Max
        defaults.blur1_edge_darken = preset.blur1EdgeDarken
        var output = ProjectMDFrameState()
        guard projectmd_projectm_bridge_evaluate_frame(
            handle, time, bass, mid, treble, bassAtt, midAtt, trebleAtt,
            fps, frame, &defaults, &output
        ) != 0 else { return nil }
        let q = output.q
        return ProjectMDFrameEvaluation(
            zoom: output.zoom, zoomExponent: output.zoom_exponent,
            rotation: output.rotation, warp: output.warp,
            centerX: output.center_x, centerY: output.center_y,
            translateX: output.translate_x, translateY: output.translate_y,
            scaleX: output.scale_x, scaleY: output.scale_y,
            decay: output.decay, waveAlpha: output.wave_alpha,
            waveRed: output.wave_red, waveGreen: output.wave_green,
            waveBlue: output.wave_blue, waveX: output.wave_x, waveY: output.wave_y,
            waveMystery: output.wave_mystery, waveMode: output.wave_mode,
            waveBrighten: output.wave_brighten,
            outerBorderSize: output.outer_border_size,
            outerBorderColor: SIMD4<Float>(
                output.outer_border_red, output.outer_border_green,
                output.outer_border_blue, output.outer_border_alpha
            ),
            innerBorderSize: output.inner_border_size,
            innerBorderColor: SIMD4<Float>(
                output.inner_border_red, output.inner_border_green,
                output.inner_border_blue, output.inner_border_alpha
            ),
            echoZoom: output.echo_zoom, echoAlpha: output.echo_alpha,
            echoOrientation: output.echo_orientation,
            waveDots: output.wave_dots, waveThick: output.wave_thick,
            waveAdditive: output.wave_additive,
            darkenCenter: output.darken_center, gamma: output.gamma,
            wrap: output.wrap, invert: output.invert,
            brighten: output.brighten, darken: output.darken,
            solarize: output.solarize,
            motionVectorX: output.mv_x, motionVectorY: output.mv_y,
            motionVectorDX: output.mv_dx, motionVectorDY: output.mv_dy,
            motionVectorLength: output.mv_l, motionVectorRed: output.mv_r,
            motionVectorGreen: output.mv_g, motionVectorBlue: output.mv_b,
            motionVectorAlpha: output.mv_a, meshX: output.mesh_x,
            meshY: output.mesh_y, pixelsX: output.pixels_x,
            pixelsY: output.pixels_y, aspectX: output.aspect_x,
            aspectY: output.aspect_y, blur1Min: output.blur1_min,
            blur2Min: output.blur2_min, blur3Min: output.blur3_min,
            blur1Max: output.blur1_max, blur2Max: output.blur2_max,
            blur3Max: output.blur3_max, blur1EdgeDarken: output.blur1_edge_darken,
            registers0: SIMD4<Float>(q.0, q.1, q.2, q.3),
            registers1: SIMD4<Float>(q.4, q.5, q.6, q.7),
            registers2: SIMD4<Float>(q.8, q.9, q.10, q.11),
            registers3: SIMD4<Float>(q.12, q.13, q.14, q.15),
            registers4: SIMD4<Float>(q.16, q.17, q.18, q.19),
            registers5: SIMD4<Float>(q.20, q.21, q.22, q.23),
            registers6: SIMD4<Float>(q.24, q.25, q.26, q.27),
            registers7: SIMD4<Float>(q.28, q.29, q.30, q.31)
        )
    }

    func preparePixel(source: String) -> Bool {
        source.withCString { sourceCString in
            projectmd_projectm_bridge_prepare_pixel(handle, sourceCString)
        }
        return projectmd_projectm_bridge_pixel_ready(handle) != 0
    }

    func pixelError() -> String {
        String(cString: projectmd_projectm_bridge_pixel_error(handle))
    }

    func evaluatePixel(
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        x: Float, y: Float, radius: Float, angle: Float
    ) -> ProjectMDPixelEvaluation? {
        var output = ProjectMDPixelState()
        guard projectmd_projectm_bridge_evaluate_pixel(
            handle, time, bass, mid, treble, bassAtt, midAtt, trebleAtt,
            fps, frame, x, y, radius, angle, &output
        ) != 0 else { return nil }
        return ProjectMDPixelEvaluation(
            zoom: output.zoom,
            zoomExponent: output.zoom_exponent,
            rotation: output.rotation,
            warp: output.warp,
            centerX: output.center_x,
            centerY: output.center_y,
            translateX: output.translate_x,
            translateY: output.translate_y,
            scaleX: output.scale_x,
            scaleY: output.scale_y
        )
    }

    func evaluatePixels(
        x: [Float], y: [Float], radius: [Float], angle: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        into evaluations: inout [ProjectMDPixelEvaluation]
    ) -> Bool {
        let count = min(x.count, min(y.count, min(radius.count, min(angle.count, evaluations.count))))
        guard count > 0 else { return false }
        if pixelBatchX.count < count {
            pixelBatchX = [Float](repeating: 0, count: count)
            pixelBatchY = [Float](repeating: 0, count: count)
            pixelBatchRadius = [Float](repeating: 0, count: count)
            pixelBatchAngle = [Float](repeating: 0, count: count)
            pixelBatchStates = [ProjectMDPixelState](
                repeating: ProjectMDPixelState(), count: count
            )
        }
        pixelBatchX[0..<count] = x[0..<count]
        pixelBatchY[0..<count] = y[0..<count]
        pixelBatchRadius[0..<count] = radius[0..<count]
        pixelBatchAngle[0..<count] = angle[0..<count]
        let result = pixelBatchX.withUnsafeBufferPointer { xBuffer in
            pixelBatchY.withUnsafeBufferPointer { yBuffer in
                pixelBatchRadius.withUnsafeBufferPointer { radiusBuffer in
                    pixelBatchAngle.withUnsafeBufferPointer { angleBuffer in
                        pixelBatchStates.withUnsafeMutableBufferPointer { stateBuffer in
                            projectmd_projectm_bridge_evaluate_pixels(
                                handle, Int32(count), xBuffer.baseAddress,
                                yBuffer.baseAddress, radiusBuffer.baseAddress,
                                angleBuffer.baseAddress, time, bass, mid, treble,
                                bassAtt, midAtt, trebleAtt, fps, frame,
                                stateBuffer.baseAddress
                            )
                        }
                    }
                }
            }
        }
        guard result != 0 else { return false }
        for index in 0..<count {
            let state = pixelBatchStates[index]
            evaluations[index] = ProjectMDPixelEvaluation(
                zoom: state.zoom,
                zoomExponent: state.zoom_exponent,
                rotation: state.rotation,
                warp: state.warp,
                centerX: state.center_x,
                centerY: state.center_y,
                translateX: state.translate_x,
                translateY: state.translate_y,
                scaleX: state.scale_x,
                scaleY: state.scale_y
            )
        }
        return true
    }

    func prepareWave(index: Int, initSource: String, perFrameSource: String, perPointSource: String) -> Bool {
        initSource.withCString { initCString in
            perFrameSource.withCString { frameCString in
                perPointSource.withCString { pointCString in
                    projectmd_projectm_bridge_prepare_wave(
                        handle, Int32(index), initCString, frameCString, pointCString
                    )
                }
            }
        }
        return projectmd_projectm_bridge_wave_ready(handle, Int32(index)) != 0
    }

    func setWaveDefaults(index: Int, slot: ProjectMDWaveSlot) {
        var defaults = ProjectMDWaveState()
        defaults.samples = slot.samples
        defaults.separation = slot.separation
        defaults.spectrum = slot.spectrum
        defaults.dots = slot.dots
        defaults.thick = slot.thick
        defaults.additive = slot.additive
        defaults.scaling = slot.scaling
        defaults.smoothing = slot.smoothing
        defaults.red = slot.color.x
        defaults.green = slot.color.y
        defaults.blue = slot.color.z
        defaults.alpha = slot.color.w
        projectmd_projectm_bridge_set_wave_defaults(handle, Int32(index), &defaults)
    }

    func evaluateWaveFrame(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> Bool {
        projectmd_projectm_bridge_evaluate_wave_frame(
            handle, Int32(index), time, bass, mid, treble,
            bassAtt, midAtt, trebleAtt, fps, frame
        ) != 0
    }

    func evaluateWaveFrameState(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDWaveFrameState? {
        var state = ProjectMDWaveState()
        let ready = projectmd_projectm_bridge_evaluate_wave_frame_state(
            handle, Int32(index), time, bass, mid, treble,
            bassAtt, midAtt, trebleAtt, fps, frame, &state
        ) != 0
        guard ready else { return nil }
        return ProjectMDWaveFrameState(
            samples: state.samples, separation: state.separation,
            spectrum: state.spectrum, dots: state.dots, thick: state.thick,
            additive: state.additive, scaling: state.scaling,
            smoothing: state.smoothing, red: state.red, green: state.green,
            blue: state.blue, alpha: state.alpha
        )
    }

    func evaluateWavePoint(
        index: Int, sampleIndex: Int, sampleCount: Int, sample: Float, value1: Float, value2: Float,
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float
    ) -> ProjectMDWavePointEvaluation {
        var x: Float = 0.5
        var y: Float = 0.5
        var red: Float = 1
        var green: Float = 1
        var blue: Float = 1
        var alpha: Float = 1
        _ = projectmd_projectm_bridge_evaluate_wave_point(
            handle, Int32(index), Int32(sampleIndex), Int32(sampleCount), sample, value1, value2,
            time, bass, mid, treble, bassAtt, midAtt, trebleAtt,
            &x, &y, &red, &green, &blue, &alpha
        )
        return ProjectMDWavePointEvaluation(
            position: SIMD2<Float>(x, y), color: SIMD4<Float>(red, green, blue, alpha)
        )
    }

    func evaluateWavePoints(
        index: Int, sampleCount: Int, samples: [Float], value1: [Float], value2: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float,
        into evaluations: inout [ProjectMDWavePointEvaluation]
    ) -> Bool {
        let count = min(sampleCount, min(samples.count, min(value1.count, value2.count)))
        guard count > 0, evaluations.count >= count else { return false }
        if waveBatchX.count < count {
            waveBatchX = [Float](repeating: 0, count: count)
            waveBatchY = [Float](repeating: 0, count: count)
            waveBatchRed = [Float](repeating: 1, count: count)
            waveBatchGreen = [Float](repeating: 1, count: count)
            waveBatchBlue = [Float](repeating: 1, count: count)
            waveBatchAlpha = [Float](repeating: 1, count: count)
        }
        let result = samples.withUnsafeBufferPointer { sampleBuffer in
            value1.withUnsafeBufferPointer { value1Buffer in
                value2.withUnsafeBufferPointer { value2Buffer in
                    waveBatchX.withUnsafeMutableBufferPointer { xBuffer in
                        waveBatchY.withUnsafeMutableBufferPointer { yBuffer in
                            waveBatchRed.withUnsafeMutableBufferPointer { redBuffer in
                                waveBatchGreen.withUnsafeMutableBufferPointer { greenBuffer in
                                    waveBatchBlue.withUnsafeMutableBufferPointer { blueBuffer in
                                        waveBatchAlpha.withUnsafeMutableBufferPointer { alphaBuffer in
                                            projectmd_projectm_bridge_evaluate_wave_points(
                                                handle, Int32(index), Int32(count),
                                                sampleBuffer.baseAddress, value1Buffer.baseAddress,
                                                value2Buffer.baseAddress, time, bass, mid, treble,
                                                bassAtt, midAtt, trebleAtt, xBuffer.baseAddress,
                                                yBuffer.baseAddress, redBuffer.baseAddress,
                                                greenBuffer.baseAddress, blueBuffer.baseAddress,
                                                alphaBuffer.baseAddress
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        guard result != 0 else { return false }
        for sampleIndex in 0..<count {
            evaluations[sampleIndex] = ProjectMDWavePointEvaluation(
                position: SIMD2<Float>(waveBatchX[sampleIndex], waveBatchY[sampleIndex]),
                color: SIMD4<Float>(
                    waveBatchRed[sampleIndex], waveBatchGreen[sampleIndex],
                    waveBatchBlue[sampleIndex], waveBatchAlpha[sampleIndex]
                )
            )
        }
        return true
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

    func waveError(index: Int) -> String {
        String(cString: projectmd_projectm_bridge_wave_error(handle, Int32(index)))
    }

    func evaluateShape(
        index: Int, instance: Int, count: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, reg32: Float
    ) -> ProjectMDShapeEvaluation {
        var output = ProjectMDShapeState()
        guard projectmd_projectm_bridge_evaluate_shape_state(
            handle, Int32(index), Int32(instance), Int32(count), time, bass, mid, treble,
            bassAtt, midAtt, trebleAtt, reg32, &output
        ) != 0 else {
            return ProjectMDShapeEvaluation()
        }
        return ProjectMDShapeEvaluation(
            x: output.x, y: output.y, radius: output.radius,
            angle: output.angle, textureAngle: output.texture_angle,
            textureZoom: output.texture_zoom, sides: output.sides,
            textured: output.textured, additive: output.additive,
            thick: output.thick,
            color: SIMD4<Float>(output.red, output.green, output.blue, output.alpha),
            color2: SIMD4<Float>(output.red2, output.green2, output.blue2, output.alpha2),
            border: SIMD4<Float>(
                output.border_red, output.border_green,
                output.border_blue, output.border_alpha
            )
        )
    }

    func setShapeDefaults(index: Int, slot: ProjectMDShapeSlot) {
        var defaults = ProjectMDShapeState()
        defaults.x = slot.geometry.z
        defaults.y = slot.geometry.w
        defaults.radius = slot.radius
        defaults.angle = slot.angle
        defaults.texture_angle = slot.textureAngle
        defaults.texture_zoom = slot.textureZoom
        defaults.sides = slot.geometry.y
        defaults.textured = slot.textured
        defaults.additive = slot.additive
        defaults.thick = slot.thick
        defaults.red = slot.color.x
        defaults.green = slot.color.y
        defaults.blue = slot.color.z
        defaults.alpha = slot.color.w
        defaults.red2 = slot.color2.x
        defaults.green2 = slot.color2.y
        defaults.blue2 = slot.color2.z
        defaults.alpha2 = slot.color2.w
        defaults.border_red = slot.border.x
        defaults.border_green = slot.border.y
        defaults.border_blue = slot.border.z
        defaults.border_alpha = slot.border.w
        projectmd_projectm_bridge_set_shape_defaults(handle, Int32(index), &defaults)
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

    func setRenderContext(
        viewportWidth: Int, viewportHeight: Int, aspectX: Float, aspectY: Float,
        progress: Float, meshX: Int, meshY: Int
    ) {
        bridge.setRenderContext(
            viewportWidth: viewportWidth, viewportHeight: viewportHeight,
            aspectX: aspectX, aspectY: aspectY, progress: progress,
            meshX: meshX, meshY: meshY
        )
    }

    func evaluateFrame(
        preset: ProjectMDPreset, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDFrameEvaluation? {
        bridge.evaluateFrame(
            preset: preset, time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
            fps: fps, frame: frame
        )
    }

    func preparePixelRuntime(_ preset: ProjectMDPreset) {
        guard let bridge = bridge as? CProjectMBridge else { return }
        let ready = bridge.preparePixel(source: preset.projectMPerPixelSource)
        diagnostics.record(event: "renderer.pixel.runtime", fields: [
            "ready": ready ? "true" : "false",
            "source": preset.projectMPerPixelSource.isEmpty ? "absent" : "present",
            "error": bridge.pixelError()
        ])
    }

    func evaluatePixel(
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        x: Float, y: Float, radius: Float, angle: Float
    ) -> ProjectMDPixelEvaluation? {
        guard let bridge = bridge as? CProjectMBridge else { return nil }
        return bridge.evaluatePixel(
            time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
            fps: fps, frame: frame, x: x, y: y, radius: radius, angle: angle
        )
    }

    func evaluatePixels(
        x: [Float], y: [Float], radius: [Float], angle: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float,
        into evaluations: inout [ProjectMDPixelEvaluation]
    ) -> Bool {
        bridge.evaluatePixels(
            x: x, y: y, radius: radius, angle: angle,
            time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
            fps: fps, frame: frame, into: &evaluations
        )
    }

    func prepareShapeRuntime(_ preset: ProjectMDPreset) {
        guard let bridge = bridge as? CProjectMBridge else { return }
        bridge.resetPreset()
        let frameSource = preset.projectMPerFrameSource
        let frameReady = bridge.prepareFrame(
            initSource: preset.projectMPerFrameInitSource,
            perFrameSource: frameSource
        )
        diagnostics.record(event: "renderer.frame.runtime", fields: [
            "ready": frameReady ? "true" : "false",
            "per_frame": preset.projectMPerFrameSource.isEmpty ? "absent" : "present",
            "per_frame_init": preset.projectMPerFrameInitSource.isEmpty ? "absent" : "present",
            "source_bytes": String(frameSource.utf8.count),
            "has_loop": frameSource.contains("loop(1024*c") ? "true" : "false",
            "has_gmegabuf": frameSource.contains("gmegabuf(2*i)") ? "true" : "false"
        ])
        for index in 0..<4 {
            let slot = preset.shapeSlots[safe: index] ?? ProjectMDShapeSlot(index: index)
            bridge.setShapeDefaults(index: index, slot: slot)
            let ready = bridge.prepareShape(
                index: index,
                initSource: slot.initSource.isEmpty
                    ? (preset.shapeInitSources[safe: index] ?? "") : slot.initSource,
                perFrameSource: slot.perFrameSource.isEmpty
                    ? (preset.shapePerFrameSources[safe: index] ?? "") : slot.perFrameSource
            )
            diagnostics.record(event: "renderer.shape.runtime", fields: [
                "shape": String(index), "ready": ready ? "true" : "false",
                "init": preset.shapeInitSources[safe: index]?.isEmpty == false ? "present" : "absent",
                "per_frame": preset.shapePerFrameSources[safe: index]?.isEmpty == false ? "present" : "absent",
                "error": bridge.shapeError(index: index)
            ])
        }
    }

    func prepareWaveRuntime(_ preset: ProjectMDPreset) {
        guard let bridge = bridge as? CProjectMBridge else { return }
        for index in 0..<4 {
            let slot = preset.waveCodeSlots[safe: index] ?? ProjectMDWaveSlot(index: index)
            bridge.setWaveDefaults(index: index, slot: slot)
            let ready = bridge.prepareWave(
                index: index, initSource: slot.initSource,
                perFrameSource: slot.perFrameSource, perPointSource: slot.perPointSource
            )
            diagnostics.record(event: "renderer.wave.runtime", fields: [
                "wave": String(index), "ready": ready ? "true" : "false",
                "init": slot.initSource.isEmpty ? "absent" : "present",
                "per_frame": slot.perFrameSource.isEmpty ? "absent" : "present",
                "per_point": slot.perPointSource.isEmpty ? "absent" : "present",
                "error": bridge.waveError(index: index)
            ])
        }
    }

    func evaluateShape(
        shapeIndex: Int, instance: Int, count: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, reg32: Float
    ) -> ProjectMDShapeEvaluation {
        guard let bridge = bridge as? CProjectMBridge else { return ProjectMDShapeEvaluation() }
        return bridge.evaluateShape(
            index: shapeIndex, instance: instance, count: count, time: time, bass: bass, mid: mid,
            treble: treble, bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt, reg32: reg32
        )
    }

    func evaluateWaveFrame(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> Bool {
        guard let bridge = bridge as? CProjectMBridge else { return false }
        return bridge.evaluateWaveFrame(
            index: index, time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt, fps: fps, frame: frame
        )
    }

    func evaluateWaveFrameState(
        index: Int, time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float, fps: Float, frame: Float
    ) -> ProjectMDWaveFrameState? {
        guard let bridge = bridge as? CProjectMBridge else { return nil }
        return bridge.evaluateWaveFrameState(
            index: index, time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt, fps: fps, frame: frame
        )
    }

    func evaluateWavePoint(
        index: Int, sampleIndex: Int, sampleCount: Int, sample: Float, value1: Float, value2: Float,
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float
    ) -> ProjectMDWavePointEvaluation {
        guard let bridge = bridge as? CProjectMBridge else { return ProjectMDWavePointEvaluation() }
        return bridge.evaluateWavePoint(
            index: index, sampleIndex: sampleIndex, sampleCount: sampleCount,
            sample: sample, value1: value1, value2: value2, time: time, bass: bass, mid: mid,
            treble: treble, bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt
        )
    }

    func evaluateWavePoints(
        index: Int, sampleCount: Int, samples: [Float], value1: [Float], value2: [Float],
        time: Float, bass: Float, mid: Float, treble: Float,
        bassAtt: Float, midAtt: Float, trebleAtt: Float,
        into evaluations: inout [ProjectMDWavePointEvaluation]
    ) -> Bool {
        bridge.evaluateWavePoints(
            index: index, sampleCount: sampleCount, samples: samples, value1: value1, value2: value2,
            time: time, bass: bass, mid: mid, treble: treble,
            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
            into: &evaluations
        )
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

struct ContentView: View {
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
    @State private var didFinishInitialPresetRestore = false
    @State private var presetChoices: [ProjectMDPresetChoice] = []
    @State private var loopSelectedFile = false
    @AppStorage("projectmd.selectedPreset") private var selectedPresetRawValue = "projectmd.fractal-bloom"
    @AppStorage("projectmd.importedPresetPath") private var importedPresetStoredPath = ""
    @AppStorage("projectmd.importedTexturePath") private var importedTextureStoredPath = ""
    @AppStorage("projectmd.textureIntensity") private var textureIntensity = 1.0
    @AppStorage("projectmd.advancedFeaturesEnabled") private var advancedFeaturesEnabled = true
    @AppStorage("projectmd.favoritePresetIDs") private var favoritePresetIDsRawValue = ""
    @AppStorage("projectmd.reviewPresetIDs") private var reviewPresetIDsRawValue = ""
    @AppStorage("projectmd.autoCyclePresets") private var autoCyclePresets = false
    @AppStorage("projectmd.frameRate") private var frameRateRawValue = ProjectMDFrameRate.sixty.rawValue
    @AppStorage("projectmd.renderQuality") private var renderQualityRawValue = ProjectMDRenderQuality.native.rawValue
    private let presetCycleTimer = Timer.publish(every: 20, on: .main, in: .common).autoconnect()

    private var selectedPreset: ProjectMDPresetChoice {
        presetChoices.first(where: { $0.id == selectedPresetRawValue }) ?? ProjectMDPresetChoice(
            id: "projectmd.fractal-bloom", displayName: "Fractal Bloom", fallback: .fractalBloom
        )
    }

    private var activePreset: ProjectMDPreset {
        importedPreset ?? selectedPreset.preset
    }

    private var rendererPreset: ProjectMDPreset {
        guard !didFinishInitialPresetRestore,
              let idlePreset = ProjectMDPresetCatalog.projectMIdlePreset() else {
            return activePreset
        }
        // Keep the Metal renderer on projectM's authored idle frame while the
        // persisted source import is restored. The incoming source then gets
        // a real outgoing frame, matching projectM's DrawInitialImage handoff.
        return idlePreset
    }

    private var activePresetTextureURL: URL? {
        selectedTextureURL ?? ProjectMDPresetChoice.assetTextureURL(for: activePreset)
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

    private var selectedPresetIsFavorite: Bool {
        favoritePresetIDs.contains(selectedPreset.id)
    }

    private var reviewPresetIDs: Set<String> {
        if let data = reviewPresetIDsRawValue.data(using: .utf8),
           let values = try? JSONDecoder().decode([String].self, from: data) {
            return Set(values)
        }
        // Accept the short-lived first implementation's delimiter format so
        // an early simulator review list is not silently discarded.
        return Set(reviewPresetIDsRawValue.split(separator: ",").map(String.init))
    }

    private var activePresetReviewID: String {
        importedPreset?.sourceURL?.standardizedFileURL.path ?? selectedPreset.id
    }

    private var activePresetIsMarkedForReview: Bool {
        reviewPresetIDs.contains(activePresetReviewID)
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

    private func toggleActivePresetReviewStatus() {
        var updated = reviewPresetIDs
        let wasMarked = updated.contains(activePresetReviewID)
        if wasMarked {
            updated.remove(activePresetReviewID)
        } else {
            updated.insert(activePresetReviewID)
        }
        if let data = try? JSONEncoder().encode(updated.sorted()),
           let encoded = String(data: data, encoding: .utf8) {
            reviewPresetIDsRawValue = encoded
        }
        model.diagnostics.record(event: "renderer.preset.review_status", fields: [
            "preset": activePresetReviewID,
            "marked": wasMarked ? "false" : "true",
            "imported": importedPreset == nil ? "false" : "true"
        ])
    }

    private func shufflePreset() {
        guard importedPreset == nil else { return }
        let candidates = presetChoices.filter { favoritePresetIDs.isEmpty || favoritePresetIDs.contains($0.id) }
        guard let choice = candidates.randomElement() else { return }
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
        let candidates = presetChoices.filter { favoritePresetIDs.isEmpty || favoritePresetIDs.contains($0.id) }
        guard let next = wrappedPreset(in: candidates, from: selectedPresetRawValue, offset: 1) else { return }
        selectedPresetRawValue = next.id
    }

    private func movePreset(by offset: Int) {
        guard importedPreset == nil,
              let next = wrappedPreset(in: presetChoices, from: selectedPresetRawValue, offset: offset) else { return }
        selectedPresetRawValue = next.id
    }

    private func restoreImportedPreset() {
        // AppStorage can briefly return its initial value after an in-place
        // install or simulator container migration even though the persisted
        // preference is already present. Read the same key directly before
        // giving up, and accept the pre-prefixed key used by older builds.
        let storedImportedPath = importedPresetStoredPath.isEmpty
            ? (UserDefaults.standard.string(forKey: "projectmd.importedPresetPath")
                ?? UserDefaults.standard.string(forKey: "importedPresetPath"))
            : importedPresetStoredPath
        let persistedImportedPath = storedImportedPath ?? ""
        model.diagnostics.record(event: "renderer.import.restore.attempt", fields: [
            "stored_path": persistedImportedPath,
            "has_imported": importedPreset == nil ? "false" : "true"
        ])
        guard importedPreset == nil, !persistedImportedPath.isEmpty else { return }
        let storedURL = URL(fileURLWithPath: persistedImportedPath)
        var candidates = [storedURL]
        if let applicationSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first {
            let currentContainerURL = applicationSupport
                .appendingPathComponent("ImportedPresets", isDirectory: true)
                .appendingPathComponent(storedURL.lastPathComponent)
            if currentContainerURL.standardizedFileURL != storedURL.standardizedFileURL {
                candidates.append(currentContainerURL)
            }
        }
        for url in candidates {
            guard FileManager.default.fileExists(atPath: url.path),
                  let parsed = ProjectMDPresetCatalog.preset(url: url, fallback: selectedPreset.preset) else {
                continue
            }
            importedPresetStoredPath = url.path
            importedPreset = parsed
            importedPresetName = url.lastPathComponent
            autoCyclePresets = false
            model.diagnostics.record(event: "renderer.import.restore", fields: [
                "status": "ready",
                "path": url.path,
                "bytes": String((try? Data(contentsOf: url).count) ?? 0)
            ])
            return
        }
        model.diagnostics.record(event: "renderer.import.restore", fields: [
            "status": "missing-or-invalid",
            "path": persistedImportedPath
        ])
        importedPresetStoredPath = ""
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

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 12) {
            ZStack(alignment: .topLeading) {
                MetalVisualizerView(
                    isActive: true,
                    levelProvider: model.pcmAdapter,
                    diagnostics: model.diagnostics,
                    // The Metal renderer is live as soon as the view exists;
                    // do not hold the port behind the playback bridge's
                    // initial `.placeholder` state.  The bridge still owns
                    // projectM semantic evaluation once playback starts, but
                    // the frame graph must exercise the Metal path from the
                    // first drawable so startup and qualification observe
                    // the same renderer.
                    useMilkdropSubset: true,
                    audioOnly: audioDiagnosticMode,
                    preset: rendererPreset,
                    frameRate: frameRate,
                    renderQuality: renderQuality,
                    textureURL: activePresetTextureURL,
                    textureIntensity: Float(textureIntensity),
                    advancedFeaturesEnabled: advancedFeaturesEnabled,
                    renderContextSetter: { width, height, aspectX, aspectY, progress, meshX, meshY in
                        model.setProjectMRenderContext(
                            viewportWidth: width, viewportHeight: height,
                            aspectX: aspectX, aspectY: aspectY, progress: progress,
                            meshX: meshX, meshY: meshY
                        )
                    },
                    frameEvaluator: model.evaluateProjectMFrame,
                    preparePixelRuntime: model.prepareProjectMPixelRuntime,
                    pixelEvaluator: model.evaluateProjectMPixel,
                    pixelPointsEvaluator: { x, y, radius, angle, time, bass, mid, treble, bassAtt, midAtt, trebleAtt, fps, frame, evaluations in
                        model.evaluateProjectMPixels(
                            x: x, y: y, radius: radius, angle: angle,
                            time: time, bass: bass, mid: mid, treble: treble,
                            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
                            fps: fps, frame: frame, into: &evaluations
                        )
                    },
                    prepareShapeRuntime: model.prepareProjectMShapeRuntime,
                    prepareWaveRuntime: model.prepareProjectMWaveRuntime,
                    shapeEvaluator: { shapeIndex, instance, count, time, bass, mid, treble, bassAtt, midAtt, trebleAtt, reg32 in
                        model.evaluateProjectMShape(
                            shapeIndex: shapeIndex,
                            instance: instance,
                            count: count,
                            time: time,
                            bass: bass,
                            mid: mid,
                            treble: treble,
                            bassAtt: bassAtt,
                            midAtt: midAtt,
                            trebleAtt: trebleAtt,
                            reg32: reg32
                        )
                    },
                    waveFrameEvaluator: { index, time, bass, mid, treble, bassAtt, midAtt, trebleAtt, fps, frame in
                        model.evaluateProjectMWaveFrame(
                            index: index, time: time, bass: bass, mid: mid, treble: treble,
                            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
                            fps: fps, frame: frame
                        )
                    },
                    waveFrameStateEvaluator: { index, time, bass, mid, treble, bassAtt, midAtt, trebleAtt, fps, frame in
                        model.evaluateProjectMWaveFrameState(
                            index: index, time: time, bass: bass, mid: mid, treble: treble,
                            bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt,
                            fps: fps, frame: frame
                        )
                    },
                    wavePointEvaluator: { index, sampleIndex, sampleCount, sample, value1, value2, time, bass, mid, treble, bassAtt, midAtt, trebleAtt in
                        model.evaluateProjectMWavePoint(
                            index: index, sampleIndex: sampleIndex, sampleCount: sampleCount,
                            sample: sample, value1: value1, value2: value2, time: time, bass: bass, mid: mid,
                            treble: treble, bassAtt: bassAtt, midAtt: midAtt, trebleAtt: trebleAtt
                        )
                    },
                    wavePointsEvaluator: { index, sampleCount, samples, value1, value2, time, bass, mid, treble, bassAtt, midAtt, trebleAtt, evaluations in
                        model.evaluateProjectMWavePoints(
                            index: index, sampleCount: sampleCount, samples: samples,
                            value1: value1, value2: value2, time: time, bass: bass,
                            mid: mid, treble: treble, bassAtt: bassAtt,
                            midAtt: midAtt, trebleAtt: trebleAtt, into: &evaluations
                        )
                    },
                    renderStats: renderStats
                )
                // Keep one Metal delegate across restoration and replacement.
                // projectM seeds a new source from the outgoing composited
                // framebuffer; recreating the representable here discards
                // that framebuffer and forces the renderer to use its
                // synthetic cold-start seed instead.
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    // Keep the visualizer surface visibly owned by the
                    // renderer even while a CAMetalLayer drawable is being
                    // acquired (or when a platform temporarily withholds a
                    // drawable during a ScrollView layout pass).
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 18))

                ProjectMDLiveRendererOverlay(
                    renderStats: renderStats,
                    levelProvider: model.pcmAdapter
                )

            }
            .accessibilityIdentifier("projectmd.visualizerWithDiagnostics")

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
                    shufflePreset()
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                }
                .buttonStyle(.bordered)
                .accessibilityHint(favoritePresetIDs.isEmpty ? "Chooses from all presets" : "Chooses from favorite presets")

                Button {
                    toggleActivePresetReviewStatus()
                } label: {
                    Label(
                        activePresetIsMarkedForReview ? "Marked for review" : "Mark for review",
                        systemImage: activePresetIsMarkedForReview
                            ? "checkmark.circle.fill" : "exclamationmark.triangle"
                    )
                }
                .buttonStyle(.bordered)
                .accessibilityLabel(
                    activePresetIsMarkedForReview
                        ? "Remove preset from review list" : "Mark preset for review"
                )
                .accessibilityHint("Persists this preset as needing rendering review")
                .accessibilityIdentifier("projectmd.markForReview")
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
            // Restore the persisted import before the large bundled catalog
            // enumeration. Give the initial built-in renderer one run-loop
            // interval first: projectM seeds an imported source from the
            // outgoing composited image, so restoration must not replace the
            // first renderer before it has produced that image.
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            restoreImportedPreset()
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
            didFinishInitialPresetRestore = true
        }
        .onReceive(presetCycleTimer) { _ in
            guard autoCyclePresets else { return }
            advancePreset()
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
            Text(String(format: "%.1f FPS · %.2f ms CPU · %.2f ms GPU", renderStats.framesPerSecond, renderStats.frameTimeMilliseconds, renderStats.gpuTimeMilliseconds))
            Text("Estimated misses: \(renderStats.droppedFrames)")
            let memoryText = renderStats.memoryFootprintMegabytes >= 0
                ? String(format: "%.0f MB", renderStats.memoryFootprintMegabytes)
                : "n/a"
            Text("Thermal \(renderStats.thermalState) · Mem \(memoryText)")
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
        .accessibilityLabel("Live renderer diagnostics: \(String(format: "%.1f frames per second, %.2f CPU milliseconds, %.2f GPU milliseconds, %d estimated misses, thermal %@", renderStats.framesPerSecond, renderStats.frameTimeMilliseconds, renderStats.gpuTimeMilliseconds, renderStats.droppedFrames, renderStats.thermalState))")
    }
}

private struct ProjectMDRendererDiagnosticsPanel: View {
    @ObservedObject var renderStats: ProjectMDRenderStats
    let frameRate: ProjectMDFrameRate
    let renderQuality: ProjectMDRenderQuality

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(String(format: "Measured %.1f FPS · %.2f ms CPU · %.2f ms GPU", renderStats.framesPerSecond, renderStats.frameTimeMilliseconds, renderStats.gpuTimeMilliseconds))
            Text("Frames \(renderStats.frameCount) · Estimated misses \(renderStats.droppedFrames)")
            let memoryText = renderStats.memoryFootprintMegabytes >= 0
                ? String(format: "%.0f MB", renderStats.memoryFootprintMegabytes)
                : "n/a"
            Text("Thermal \(renderStats.thermalState) · Mem \(memoryText)")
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
    let renderContextSetter: (Int, Int, Float, Float, Float, Int, Int) -> Void
    let frameEvaluator: (ProjectMDPreset, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDFrameEvaluation?
    let preparePixelRuntime: (ProjectMDPreset) -> Void
    let pixelEvaluator: (Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDPixelEvaluation?
    let pixelPointsEvaluator: ([Float], [Float], [Float], [Float], Float, Float, Float, Float, Float, Float, Float, Float, Float, inout [ProjectMDPixelEvaluation]) -> Bool
    let prepareShapeRuntime: (ProjectMDPreset) -> Void
    let prepareWaveRuntime: (ProjectMDPreset) -> Void
    let shapeEvaluator: (Int, Int, Int, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDShapeEvaluation
    let waveFrameEvaluator: (Int, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> Bool
    let waveFrameStateEvaluator: (Int, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDWaveFrameState?
    let wavePointEvaluator: (Int, Int, Int, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDWavePointEvaluation
    let wavePointsEvaluator: (Int, Int, [Float], [Float], [Float], Float, Float, Float, Float, Float, Float, Float, inout [ProjectMDWavePointEvaluation]) -> Bool
    let renderStats: ProjectMDRenderStats

    func makeCoordinator() -> MetalPreviewRenderer {
        let renderer = MetalPreviewRenderer(
            levelProvider: levelProvider,
            diagnostics: diagnostics,
            preset: preset,
            renderStats: renderStats
        )
        renderer.renderContextSetter = { width, height, aspectX, aspectY, progress, meshX, meshY in
            renderContextSetter(width, height, aspectX, aspectY, progress, meshX, meshY)
        }
        renderer.frameEvaluator = frameEvaluator
        renderer.preparePixelRuntime = preparePixelRuntime
        renderer.pixelEvaluator = pixelEvaluator
        renderer.pixelPointsEvaluator = pixelPointsEvaluator
        renderer.prepareShapeRuntime = prepareShapeRuntime
        renderer.prepareWaveRuntime = prepareWaveRuntime
        renderer.shapeEvaluator = shapeEvaluator
        renderer.waveFrameEvaluator = waveFrameEvaluator
        renderer.waveFrameStateEvaluator = waveFrameStateEvaluator
        renderer.wavePointEvaluator = wavePointEvaluator
        renderer.wavePointsEvaluator = wavePointsEvaluator
        renderer.useMilkdropSubset = useMilkdropSubset
        // The coordinator is initialized with the active preset before any
        // SwiftUI update arrives.  Run the same full setup transaction used
        // for later preset changes so imported .milk files do not start with
        // nil shader programs and the fallback feedback graph.
        renderer.configureInitialPreset(preset)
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
        view.isOpaque = true
        view.backgroundColor = .black
        view.layer.isOpaque = true
        view.layer.backgroundColor = UIColor.black.cgColor
        view.presentsWithTransaction = false
        view.clearColor = MTLClearColor(red: 0.01, green: 0.015, blue: 0.04, alpha: 1)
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
    var textureEnabled: Float
}

private struct ProjectMDWaveDrawRange {
    var start: Int
    var count: Int
    var dots: Bool
    var thick: Bool
}

private struct ProjectMDWaveDrawCommand {
    var start: Int
    var count: Int
    var dots: Bool
    var thick: Bool
    var additive: Bool
}

private struct ProjectMDShapeDrawCommand {
    var start: Int
    var count: Int
    var primitive: MTLPrimitiveType
    var additive: Bool
    var textureName: String
}

private struct ProjectMDBuiltInWaveSegment {
    var range: Range<Int>
    var closesLoop: Bool
}

private struct ProjectMDPerPixelMeshVertex {
    var position: SIMD2<Float>
    var radiusAngle: SIMD2<Float>
    var transforms: SIMD4<Float>
    var warpCenter: SIMD2<Float>
    var warpDistance: SIMD2<Float>
    var stretch: SIMD2<Float>

    init(
        position: SIMD2<Float> = .zero,
        radiusAngle: SIMD2<Float> = .zero,
        transforms: SIMD4<Float> = SIMD4<Float>(repeating: 0),
        warpCenter: SIMD2<Float> = SIMD2<Float>(repeating: 0.5),
        warpDistance: SIMD2<Float> = .zero,
        stretch: SIMD2<Float> = SIMD2<Float>(repeating: 1)
    ) {
        self.position = position
        self.radiusAngle = radiusAngle
        self.transforms = transforms
        self.warpCenter = warpCenter
        self.warpDistance = warpDistance
        self.stretch = stretch
    }
}

private struct ProjectMDMotionVectorVertex {
    var position: SIMD2<Float>
    var index: Int32
}

private struct ProjectMDCompositeVertex {
    var position: SIMD2<Float>
    var color: SIMD4<Float>
    var textureUV: SIMD2<Float>
    var radiusAngle: SIMD2<Float>
}

private struct ProjectMDLegacyCompositeVertex {
    var position: SIMD2<Float>
    var color: SIMD4<Float>
    var textureUV: SIMD2<Float>
}

/// ABI for the generated projectM shader wrapper.  The translation contract
/// deliberately exposes a fixed c0..c13 register file so generated Metal can
/// be compiled and reflected independently of the much larger renderer frame
/// structure.  The common MilkDrop names map to c2..c4 and texsize maps to c7.
private struct ProjectMDDynamicShaderUniforms {
    var c0 = SIMD4<Float>(repeating: 0)
    var c1 = SIMD4<Float>(repeating: 0)
    var c2 = SIMD4<Float>(repeating: 0)
    var c3 = SIMD4<Float>(repeating: 0)
    var c4 = SIMD4<Float>(repeating: 0)
    var c5 = SIMD4<Float>(repeating: 0)
    var c6 = SIMD4<Float>(repeating: 0)
    var c7 = SIMD4<Float>(repeating: 0)
    var c8 = SIMD4<Float>(repeating: 0)
    var c9 = SIMD4<Float>(repeating: 0)
    var c10 = SIMD4<Float>(repeating: 0)
    var c11 = SIMD4<Float>(repeating: 0)
    var c12 = SIMD4<Float>(repeating: 0)
    var c13 = SIMD4<Float>(repeating: 0)
    var textureSize0 = SIMD4<Float>(repeating: 0)
    var textureSize1 = SIMD4<Float>(repeating: 0)
    var textureSize2 = SIMD4<Float>(repeating: 0)
    var textureSize3 = SIMD4<Float>(repeating: 0)
    var textureSize4 = SIMD4<Float>(repeating: 0)
    var textureSize5 = SIMD4<Float>(repeating: 0)
    var textureSize6 = SIMD4<Float>(repeating: 0)
    var textureSize7 = SIMD4<Float>(repeating: 0)
    var randFrame = SIMD4<Float>(repeating: 0)
    var randPreset = SIMD4<Float>(repeating: 0)
    var q0 = SIMD4<Float>(repeating: 0)
    var q1 = SIMD4<Float>(repeating: 0)
    var q2 = SIMD4<Float>(repeating: 0)
    var q3 = SIMD4<Float>(repeating: 0)
    var q4 = SIMD4<Float>(repeating: 0)
    var q5 = SIMD4<Float>(repeating: 0)
    var q6 = SIMD4<Float>(repeating: 0)
    var q7 = SIMD4<Float>(repeating: 0)
    var rotS1 = simd_float3x4()
    var rotS2 = simd_float3x4()
    var rotS3 = simd_float3x4()
    var rotS4 = simd_float3x4()
    var rotD1 = simd_float3x4()
    var rotD2 = simd_float3x4()
    var rotD3 = simd_float3x4()
    var rotD4 = simd_float3x4()
    var rotF1 = simd_float3x4()
    var rotF2 = simd_float3x4()
    var rotF3 = simd_float3x4()
    var rotF4 = simd_float3x4()
    var rotVF1 = simd_float3x4()
    var rotVF2 = simd_float3x4()
    var rotVF3 = simd_float3x4()
    var rotVF4 = simd_float3x4()
    var rotUF1 = simd_float3x4()
    var rotUF2 = simd_float3x4()
    var rotUF3 = simd_float3x4()
    var rotUF4 = simd_float3x4()
    var rotRand1 = simd_float3x4()
    var rotRand2 = simd_float3x4()
    var rotRand3 = simd_float3x4()
    var rotRand4 = simd_float3x4()
    // These fields are outside projectM's c0..c13 register file and are used
    // only by the generated Metal warp vertex wrapper for the fixed upstream
    // mesh transform (warp scale, decay, and the four time-varying factors).
    var warpContext = SIMD4<Float>(repeating: 0)
    var warpFactors = SIMD4<Float>(repeating: 0)
}

private struct ProjectMDRotationParameters {
    var translation: SIMD3<Float>
    var center: SIMD3<Float>
    var speed: SIMD3<Float>
}

private struct ProjectMDParityDiagnosticFrame {
    let program: ProjectMDShaderProgram
    let uniforms: ProjectMDDynamicShaderUniforms
    let resourceTextures: [Int: MTLTexture]
    let vertexBuffer: MTLBuffer
    let indexBuffer: MTLBuffer
    let indexCount: Int
}

private struct ProjectMDParityPendingProbe {
    let name: String
    let buffer: MTLBuffer
}

private struct ProjectMDParityPendingTexture {
    let name: String
    let buffer: MTLBuffer
    let width: Int
    let height: Int
    let bytesPerRow: Int
}

final class MetalPreviewRenderer: NSObject, MTKViewDelegate {
    private static let shapeInstanceBudget = 4096
    private let levelProvider: PCMLevelProvider
    private let diagnostics: ProjectMDDiagnostics
    private let qualificationRecorder: ProjectMDQualificationRecorder
    private var preset: ProjectMDPreset
    private var projectMRotationSeed: UInt32 = 0
    private var projectMRotationParameters = [ProjectMDRotationParameters]()
    private var warpShaderProgram: ProjectMDShaderProgram?
    private var compositeShaderProgram: ProjectMDShaderProgram?
    private let renderStats: ProjectMDRenderStats
    var renderContextSetter: (Int, Int, Float, Float, Float, Int, Int) -> Void = {
        _, _, _, _, _, _, _ in
    }
    var frameEvaluator: (ProjectMDPreset, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDFrameEvaluation? = {
        _, _, _, _, _, _, _, _, _, _ in nil
    }
    var preparePixelRuntime: (ProjectMDPreset) -> Void = { _ in }
    var pixelEvaluator: (Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDPixelEvaluation? = {
        _, _, _, _, _, _, _, _, _, _, _, _, _ in nil
    }
    var pixelPointsEvaluator: ([Float], [Float], [Float], [Float], Float, Float, Float, Float, Float, Float, Float, Float, Float, inout [ProjectMDPixelEvaluation]) -> Bool = {
        _, _, _, _, _, _, _, _, _, _, _, _, _, _ in false
    }
    var prepareShapeRuntime: (ProjectMDPreset) -> Void = { _ in }
    var prepareWaveRuntime: (ProjectMDPreset) -> Void = { _ in }
    var shapeEvaluator: (Int, Int, Int, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDShapeEvaluation = {
        _, _, _, _, _, _, _, _, _, _, _ in ProjectMDShapeEvaluation()
    }
    var waveFrameEvaluator: (Int, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> Bool = {
        _, _, _, _, _, _, _, _, _, _ in false
    }
    var waveFrameStateEvaluator: (Int, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDWaveFrameState? = {
        _, _, _, _, _, _, _, _, _, _ in nil
    }
    var wavePointEvaluator: (Int, Int, Int, Float, Float, Float, Float, Float, Float, Float, Float, Float, Float) -> ProjectMDWavePointEvaluation = {
        _, _, _, _, _, _, _, _, _, _, _, _, _ in ProjectMDWavePointEvaluation()
    }
    var wavePointsEvaluator: (Int, Int, [Float], [Float], [Float], Float, Float, Float, Float, Float, Float, Float, inout [ProjectMDWavePointEvaluation]) -> Bool = {
        _, _, _, _, _, _, _, _, _, _, _, _, _ in false
    }
    private var commandQueue: MTLCommandQueue?
    // Render-pass descriptors are mutable command-encoding inputs and are
    // copied by Metal when an encoder is created.  Reusing one descriptor for
    // the sequential passes in a command buffer removes an Objective-C heap
    // allocation per pass without sharing mutable state across encoders.
    private let reusableRenderPassDescriptor = MTLRenderPassDescriptor()
    private var feedbackPipeline: MTLRenderPipelineState?
    private var initialSeedPipeline: MTLRenderPipelineState?
    private var semanticWarpPipeline: MTLRenderPipelineState?
    private var motionVectorPipeline: MTLRenderPipelineState?
    private var blurHorizontalPipeline: MTLRenderPipelineState?
    private var blurVerticalPipeline: MTLRenderPipelineState?
    private var semanticCompositePipeline: MTLRenderPipelineState?
    private var legacyCompositePipeline: MTLRenderPipelineState?
    private var legacyCompositeFlipPipeline: MTLRenderPipelineState?
    private var dynamicWarpPipeline: MTLRenderPipelineState?
    private var dynamicWarpPipelineKey: String?
    private var dynamicWarpAttemptedKey: String?
    private var dynamicCompositePipeline: MTLRenderPipelineState?
    private var dynamicCompositePipelineKey: String?
    private var dynamicCompositeAttemptedKey: String?
    private let parityDiagnosticsEnabled = ProjectMDParityDiagnosticSupport.isEnabled()
    private var parityDiagnosticDidCapture = false
    private var parityDiagnosticProductionReadbackDidCapture = false
    private var shaderResourceResolutionsByKey = [String: [ProjectMDTextureResourceResolution]]()
    private var shaderTexturesBySourceName = [String: MTLTexture]()
    private var attemptedShaderTexturePaths = Set<String>()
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
    private var clampSamplerState: MTLSamplerState?
    private var nearestSamplerState: MTLSamplerState?
    private var nearestClampSamplerState: MTLSamplerState?
    private var blurSamplerState: MTLSamplerState?
    private var feedbackTextures: [MTLTexture] = []
    private var blurTextures: [MTLTexture] = []
    private var compositeVertices = [ProjectMDCompositeVertex]()
    private var compositeIndices = [UInt32]()
    private var compositeVertexBuffer: MTLBuffer?
    private var compositeIndexBuffer: MTLBuffer?
    private var compositeViewport = SIMD2<Int>(0, 0)
    private var compositeAspect = SIMD2<Float>(-1, -1)
    private var compositeHueOffsets = SIMD3<Float>(repeating: 0)
    private var perPixelMeshVertexBuffer: MTLBuffer?
    private var perPixelMeshIndexBuffer: MTLBuffer?
    private var perPixelMeshVertices = [ProjectMDPerPixelMeshVertex]()
    private var perPixelMeshIndices = [UInt32]()
    private var perPixelMeshDimensions = SIMD2<Int>(0, 0)
    private var perPixelInputX = [Float](repeating: 0, count: 3185)
    private var perPixelInputY = [Float](repeating: 0, count: 3185)
    private var perPixelInputRadius = [Float](repeating: 0, count: 3185)
    private var perPixelInputAngle = [Float](repeating: 0, count: 3185)
    private var perPixelEvaluations = [ProjectMDPixelEvaluation](
        repeating: ProjectMDPixelEvaluation(), count: 3185
    )
    private var motionVectorVertices = [ProjectMDMotionVectorVertex]()
    private var motionVectorVertexBuffer: MTLBuffer?
    private var motionVectorVertexCapacity = 0
    private var transitionTexture: MTLTexture?
    // The texture most recently sent to the display.  On a preset transition
    // projectM seeds the incoming preset from the outgoing rendered image,
    // which may be the raw feedback texture for a native family or the
    // dedicated composite texture for a translated .milk preset.
    private var lastPresentedTexture: MTLTexture?
    private var lastPresentedWasSemantic = false
    private var projectMFrameStateLogCount = 0
    private var transitionPending = false
    private var transitionProgress: Float = 1
    private var transitionCompletionLogged = true
    // projectM has an outgoing framebuffer before a restored preset is
    // loaded.  SwiftUI can deliver the restored .milk as the renderer's very
    // first preset, so render one real built-in frame first and pass that
    // displayed texture through DrawInitialImage semantics on the next frame.
    // This is deliberately one frame, not an idle timeout or synthetic seed.
    private var pendingColdStartPreset: ProjectMDPreset?
    private var coldStartFallbackFramesRemaining = 0
    private var waveformTexture: MTLTexture?
    private var legacyCompositeTexture: MTLTexture?
    // projectM materializes a vertically flipped copy of the active
    // framebuffer before each texture-consuming stage. Keep that boundary as
    // an actual Metal texture instead of distributing one-off Y inversions
    // across warp, shape, and composite shaders.
    private var flippedMainTexture: MTLTexture?
    private var motionVectorTexture: MTLTexture?
    private var blurTextureSize = CGSize.zero
    private var shapeInstanceTexture: MTLTexture?
    private var shapeVertexBuffer: MTLBuffer?
    private var shapeVertexCapacity = 0
    private var customWaveVertexBuffer: MTLBuffer?
    private var customWaveVertexCapacity = 0
    // Reusable CPU staging storage for the geometry passes.  The previous
    // implementation rebuilt and concatenated these arrays every frame,
    // which made imported wave/shape presets show a measurable resident-memory
    // slope during sustained qualification.
    private var customWaveDrawCommands = [ProjectMDWaveDrawCommand]()
    private var customWaveUploadVertices = [ProjectMDShapeGeometryVertex]()
    // Reusable staging for the upstream projectM 4.1.7 built-in waveform
    // modes.  The reference math writes up to 512 source samples and then
    // applies its four-tap smoothing pass before line/loop rasterization.
    private var builtinWaveInputLeft = [Float](repeating: 0, count: 512)
    private var builtinWaveInputRight = [Float](repeating: 0, count: 512)
    private var builtinWaveInputVertices = [ProjectMDShapeGeometryVertex]()
    private var builtinWaveSmoothedVertices = [ProjectMDShapeGeometryVertex]()
    private var builtinWaveUploadVertices = [ProjectMDShapeGeometryVertex]()
    private var builtinWaveSegments = [ProjectMDBuiltInWaveSegment]()
    private var builtinWaveDrawRanges = [ProjectMDWaveDrawRange]()
    private var shapeUploadVertices = [ProjectMDShapeGeometryVertex]()
    private var shapeDrawCommands = [ProjectMDShapeDrawCommand]()
    private var pixelEquationTexture: MTLTexture?
    private var pixelEquationTransformTexture: MTLTexture?
    private var pixelEquationScaleTexture: MTLTexture?
    private var pixelEquationSamples = [SIMD4<Float>](repeating: SIMD4<Float>(repeating: 0), count: 32 * 32)
    private var pixelEquationTransformSamples = [SIMD4<Float>](repeating: SIMD4<Float>(repeating: 0), count: 32 * 32)
    private var pixelEquationScaleSamples = [SIMD4<Float>](repeating: SIMD4<Float>(repeating: 0), count: 32 * 32)
    private var pixelExpressionVariables: [String: Float] = [:]
    private var waveformSamplesTexture: MTLTexture?
    private var waveformUploadValues = [Float](repeating: 0, count: 480)
    private var waveformExpressionVariables: [String: Float] = [:]
    private var spectrumTexture: MTLTexture?
    private var spectrumHistoryTexture: MTLTexture?
    private var spectrumHistory = [Float](repeating: 0, count: 512 * 24)
    private var waveformHistoryTexture: MTLTexture?
    private var stereoWaveformTexture: MTLTexture?
    private var waveformAnalysisSamples = [Float](repeating: 0, count: 480)
    private var stereoWaveformAnalysisSamples = [Float](repeating: 0, count: 960)
    private var spectrumAnalysisSamples = [Float](repeating: 0, count: 512)
    private var stereoSpectrumAnalysisSamples = [Float](repeating: 0, count: 1024)
    private var waveformHistory = [Float](repeating: 0, count: 480 * 12)
    private var customWaveInputLeft = [Float](repeating: 0, count: 512)
    private var customWaveInputRight = [Float](repeating: 0, count: 512)
    private var customWavePointSamples = [Float](repeating: 0, count: 512)
    private var customWavePointEvaluations = [ProjectMDWavePointEvaluation](
        repeating: ProjectMDWavePointEvaluation(), count: 512
    )
    private var customWaveInputPoints = [ProjectMDShapeGeometryVertex]()
    private var customWaveSmoothedPoints = [ProjectMDShapeGeometryVertex]()
    private var waveFrameStates = [ProjectMDWaveFrameState?](repeating: nil, count: 4)
    private var textureURL: URL?
    private var userTexture: MTLTexture?
    private var missingResourceTexture: MTLTexture?
    private var builtinNoiseTextures: [String: MTLTexture] = [:]
    private var attemptedTexturePath: String?
    private var readTextureIndex = 0
    private var textureSize = CGSize.zero
    private var feedbackTexturesNeedInitialization = false
    private var phase = 0.0
    private var presetStartPhase = 0.0
    private var frameRegisters = [Float](repeating: 0, count: 32)
    private var frameVariables = [String: Float]()
    private let expressionMemory = ProjectMDExpressionMemory()
    private var frameCount = 0
    private var loggedShapeSample = false
    private var loggedShapeBridgeProbe = false
    private var loggedShapeGeometrySummary = false
    private var hasConfiguredPreset = false
    private var idleShapeTextures: [String: MTLTexture] = [:]
    private var attemptedIdleTextureNames = Set<String>()
    private var loggedShapeRoute = false
    private var loggedRoutePresetIdentifier: String?
    private var loggedPipelineStatus = false
    var useMilkdropSubset = false
    var audioOnly = false
    var frameRate = 60
    var textureIntensity: Float = 1
    var advancedFeaturesEnabled = true
    private var subsetTransition: Float = 0
    private var lastFrameTime = CACurrentMediaTime()
    private var estimatedDroppedFrames = 0
    private var lastThermalState = "unknown"
    private var lastMemoryFootprintMegabytes = -1.0
    private var activeRenderSeconds = 0.0
    private var visibilityGapCount = 0
    private var hasRenderedWarp = false
    private let frameCadenceTolerance = 0.98

    init(
        levelProvider: PCMLevelProvider,
        diagnostics: ProjectMDDiagnostics,
        preset: ProjectMDPreset = .concentricFeedback,
        renderStats: ProjectMDRenderStats = ProjectMDRenderStats()
    ) {
        self.levelProvider = levelProvider
        self.diagnostics = diagnostics
        self.qualificationRecorder = ProjectMDQualificationRecorder()
        self.preset = preset
        self.projectMRotationSeed = Self.projectMRotationSeed(for: preset.identifier)
        self.projectMRotationParameters = Self.makeProjectMRotationParameters(for: preset.identifier)
        self.compositeHueOffsets = Self.makeCompositeHueOffsets(preset.identifier)
        self.renderStats = renderStats
    }

    private static func makeCompositeHueOffsets(_ identifier: String) -> SIMD3<Float> {
        let hash = identifier.utf8.reduce(UInt32(2_166_136_261)) { value, byte in
            (value ^ UInt32(byte)) &* 16_777_619
        }
        return SIMD3<Float>(
            Float(hash & 0xFF) / 255.0 * 6.2831853,
            Float((hash >> 8) & 0xFF) / 255.0 * 6.2831853,
            Float((hash >> 16) & 0xFF) / 255.0 * 6.2831853
        )
    }

    private static func projectMRotationSeed(for identifier: String) -> UInt32 {
        identifier.utf8.reduce(UInt32(2_166_136_261)) { value, byte in
            (value ^ UInt32(byte)) &* 16_777_619
        }
    }

    private static func projectMRandomVector(seed: UInt32, salt: UInt32) -> SIMD4<Float> {
        var state = seed &+ salt
        func nextRandom() -> Float {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Float(state & 0x00FF_FFFF) / Float(0x00FF_FFFF)
        }
        return SIMD4<Float>(nextRandom(), nextRandom(), nextRandom(), nextRandom())
    }

    private func reusablePassDescriptor() -> MTLRenderPassDescriptor {
        guard let color0 = reusableRenderPassDescriptor.colorAttachments[0],
              let color1 = reusableRenderPassDescriptor.colorAttachments[1] else {
            return reusableRenderPassDescriptor
        }
        color0.texture = nil
        color0.resolveTexture = nil
        color0.loadAction = .dontCare
        color0.storeAction = .dontCare
        color1.texture = nil
        color1.resolveTexture = nil
        color1.loadAction = .dontCare
        color1.storeAction = .dontCare
        reusableRenderPassDescriptor.depthAttachment.texture = nil
        reusableRenderPassDescriptor.stencilAttachment.texture = nil
        return reusableRenderPassDescriptor
    }

    /// projectM seeds twenty persistent rotation streams when a shader is
    /// created. The upstream source uses process-global rand(); a stable
    /// preset-derived stream gives the Metal runtime the same lifetime and
    /// mutation semantics without coupling qualification runs to process
    /// launch order.
    private static func makeProjectMRotationParameters(
        for identifier: String
    ) -> [ProjectMDRotationParameters] {
        var state = projectMRotationSeed(for: identifier)
        func nextRandom() -> Float {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Float(state & 0x00FF_FFFF) / Float(0x00FF_FFFF)
        }
        // MilkdropShader constructs rand_preset before consuming the twenty
        // persistent rotation streams. Keep the deterministic surrogate's
        // random-stream lifetime aligned with that ABI order.
        _ = nextRandom(); _ = nextRandom(); _ = nextRandom(); _ = nextRandom()
        return (0..<20).map { index in
            let rotationMultiplier = 0.9 * pow(Float(index) / 8.0, 3.2)
            let translation = SIMD3<Float>(
                (nextRandom() * 2.0 - 1.0),
                (nextRandom() * 2.0 - 1.0),
                (nextRandom() * 2.0 - 1.0)
            )
            let center = SIMD3<Float>(
                nextRandom() * 6.28,
                nextRandom() * 6.28,
                nextRandom() * 6.28
            )
            let speed = SIMD3<Float>(
                (nextRandom() * 2.0 - 1.0) * rotationMultiplier,
                (nextRandom() * 2.0 - 1.0) * rotationMultiplier,
                (nextRandom() * 2.0 - 1.0) * rotationMultiplier
            )
            return ProjectMDRotationParameters(
                translation: translation,
                center: center,
                speed: speed
            )
        }
    }

    private static func makeProjectMRotationMatrix(
        translation: SIMD3<Float>,
        center: SIMD3<Float>,
        speed: SIMD3<Float>,
        time: Float
    ) -> simd_float3x4 {
        let angle = center + speed * time
        let sinX = sin(angle.x)
        let cosX = cos(angle.x)
        let sinY = sin(angle.y)
        let cosY = cos(angle.y)
        let sinZ = sin(angle.z)
        let cosZ = cos(angle.z)
        let rotationX = simd_float4x4(columns: (
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, cosX, sinX, 0),
            SIMD4<Float>(0, -sinX, cosX, 0),
            SIMD4<Float>(0, 0, 0, 1)
        ))
        let rotationY = simd_float4x4(columns: (
            SIMD4<Float>(cosY, 0, -sinY, 0),
            SIMD4<Float>(0, 1, 0, 0),
            SIMD4<Float>(sinY, 0, cosY, 0),
            SIMD4<Float>(0, 0, 0, 1)
        ))
        let rotationZ = simd_float4x4(columns: (
            SIMD4<Float>(cosZ, sinZ, 0, 0),
            SIMD4<Float>(-sinZ, cosZ, 0, 0),
            SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(0, 0, 0, 1)
        ))
        let randomTranslation = simd_float4x4(columns: (
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, 1, 0, 0),
            SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(translation.x, translation.y, translation.z, 1)
        ))
        let matrix = simd_mul(
            simd_mul(simd_mul(rotationY, rotationZ), randomTranslation),
            rotationX
        )
        // GLM's mat3x4 conversion used by SetUniformMat3x4 retains the
        // first three columns of the generated mat4. This is also the exact
        // memory shape of Metal's float3x4 constant-buffer field.
        return simd_float3x4(columns: (
            matrix.columns.0,
            matrix.columns.1,
            matrix.columns.2
        ))
    }

    private func projectMRotationMatrix(index: Int, time: Float, frame: Float) -> simd_float3x4 {
        if index < projectMRotationParameters.count {
            let parameter = projectMRotationParameters[index]
            return Self.makeProjectMRotationMatrix(
                translation: parameter.translation,
                center: parameter.center,
                speed: parameter.speed,
                time: time
            )
        }
        var state = projectMRotationSeed &+ UInt32(max(frame, 0).rounded(.down)) &* 2_246_822_519
        func nextRandom() -> Float {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Float(state & 0x00FF_FFFF) / Float(0x00FF_FFFF)
        }
        for _ in 0..<(index - 20) * 6 {
            _ = nextRandom()
        }
        let center = SIMD3<Float>(
            nextRandom() * 6.28,
            nextRandom() * 6.28,
            nextRandom() * 6.28
        )
        let translation = SIMD3<Float>(nextRandom(), nextRandom(), nextRandom())
        return Self.makeProjectMRotationMatrix(
            translation: translation,
            center: center,
            speed: .zero,
            time: 0
        )
    }

    /// Resolve shader resources only when the preset or selected texture
    /// changes. Internal feedback/blur symbols are graph-owned; external
    /// symbols require an explicit, bounded file resolution before a dynamic
    /// Metal pipeline is allowed to run.
    private func resolvedShaderResources(
        for program: ProjectMDShaderProgram
    ) -> [ProjectMDTextureResourceResolution] {
        let key = "\(program.stage.rawValue):\(program.source.hashValue):\(preset.sourceURL?.standardizedFileURL.path ?? ""):\(textureURL?.standardizedFileURL.path ?? "")"
        if let cached = shaderResourceResolutionsByKey[key] {
            return cached
        }
        let resolved = program.resources.map { resource in
            ProjectMDTextureResourceResolver.resolve(
                resource: resource,
                presetURL: preset.sourceURL,
                explicitURL: textureURL
            )
        }
        shaderResourceResolutionsByKey[key] = resolved
        diagnostics.record(event: "renderer.shader.resources", fields: [
            "stage": program.stage.rawValue,
            "resources": String(resolved.count),
            "resolved": String(resolved.filter { $0.status == .resolved }.count),
            "internal": String(resolved.filter {
                $0.status == .internalFeedback || $0.status == .internalBlur
                    || $0.status == .internalNoise
            }.count),
            "missing": String(resolved.filter { $0.status == .missing }.count),
            "rejected": String(resolved.filter { $0.status == .rejected }.count)
        ])
        return resolved
    }

    private func shaderResourcesAreBindable(_ program: ProjectMDShaderProgram) -> Bool {
        guard program.status == .translated else { return false }
        return resolvedShaderResources(for: program).allSatisfy { resolution in
            resolution.status == .internalFeedback
                || resolution.status == .internalBlur
                || resolution.status == .internalNoise
                || resolution.isExternallyBindable
                // projectM keeps a translated shader alive when a user
                // texture is absent: TextureManager supplies its black
                // placeholder texture. Rejecting the program here changes
                // the whole warp/composite route and is why many .milk
                // presets collapsed to the generic waveform or black.
                || resolution.status == .missing
                || resolution.status == .rejected
        }
    }

    private func shaderTexture(
        for resource: ProjectMDShaderResource,
        fallback: MTLTexture
    ) -> MTLTexture? {
        switch resource.className {
        case "blur1": return blurTextures[safe: 1] ?? fallback
        case "blur2": return blurTextures[safe: 3] ?? fallback
        case "blur3": return blurTextures[safe: 5] ?? fallback
        case "main": return fallback
        case "external":
            return shaderTexturesBySourceName[resource.sourceName.lowercased()]
                ?? builtinNoiseTextures[resource.normalizedName.lowercased()]
                ?? userTexture
                ?? missingResourceTexture
        default: return nil
        }
    }

    private func shaderSampler(for resource: ProjectMDShaderResource) -> MTLSamplerState? {
        if resource.usesNearestFilter {
            return resource.usesClampToEdge ? nearestClampSamplerState : nearestSamplerState
        }
        return resource.usesClampToEdge ? clampSamplerState : samplerState
    }

    /// Upload resolved MilkDrop assets once per source identity. OpenGL's
    /// TextureManager keeps the decoded texture separate from its sampler
    /// descriptor; doing the same here avoids silently replacing a real
    /// preset image with the selected user texture or a black placeholder.
    private func prepareShaderTextures(device: MTLDevice) {
        let programs = [warpShaderProgram, compositeShaderProgram].compactMap { $0 }
        let loader = MTKTextureLoader(device: device)
        for program in programs {
            let resolutions = resolvedShaderResources(for: program)
            for (resource, resolution) in zip(program.resources, resolutions) {
                guard resource.className == "external",
                      resolution.status == .resolved,
                      let url = resolution.url else { continue }
                let path = url.standardizedFileURL.path
                let sourceKey = resource.sourceName.lowercased()
                guard shaderTexturesBySourceName[sourceKey] == nil,
                      !attemptedShaderTexturePaths.contains(path) else { continue }
                attemptedShaderTexturePaths.insert(path)
                do {
                    let texture = try loader.newTexture(URL: url, options: [
                        MTKTextureLoader.Option.SRGB: false,
                        MTKTextureLoader.Option.textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)
                    ])
                    shaderTexturesBySourceName[sourceKey] = texture
                    diagnostics.record(event: "renderer.shader.texture.ready", fields: [
                        "sampler": resource.sourceName,
                        "bytes": String(resolution.url.flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } ?? 0)
                    ])
                } catch {
                    diagnostics.record(event: "renderer.shader.texture.failed", fields: [
                        "sampler": resource.sourceName
                    ])
                }
            }
        }
    }

    /// Compile a translated warp shader once per source/pixel-format. The
    /// generated vertex wrapper consumes the same evaluated per-pixel mesh
    /// ABI as projectM's PresetWarpVertexShader and the fragment wrapper
    /// preserves the motion-vector UV attachment.
    private func ensureDynamicWarpPipeline(
        device: MTLDevice,
        pixelFormat: MTLPixelFormat
    ) {
        guard let program = warpShaderProgram,
              shaderResourcesAreBindable(program) else {
            dynamicWarpPipeline = nil
            dynamicWarpPipelineKey = nil
            dynamicWarpAttemptedKey = nil
            return
        }
        let key = "\(program.version):\(program.metalSource.hashValue):\(pixelFormat.rawValue)"
        if dynamicWarpPipelineKey == key || dynamicWarpAttemptedKey == key {
            return
        }
        dynamicWarpAttemptedKey = key
        do {
            let library = try device.makeLibrary(source: program.metalSource, options: nil)
            guard let vertexFunction = library.makeFunction(name: "projectmd_dynamic_warp_vertex"),
                  let fragmentFunction = library.makeFunction(name: "projectmd_dynamic_warp") else {
                throw NSError(
                    domain: "ProjectMDShaderRuntime",
                    code: 3,
                    userInfo: [NSLocalizedDescriptionKey: "translated warp entry point is missing"]
                )
            }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertexFunction
            descriptor.fragmentFunction = fragmentFunction
            descriptor.colorAttachments[0].pixelFormat = pixelFormat
            descriptor.colorAttachments[1].pixelFormat = .rg32Float
            descriptor.colorAttachments[0].isBlendingEnabled = false
            descriptor.colorAttachments[1].isBlendingEnabled = false
            guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else {
                throw NSError(
                    domain: "ProjectMDShaderRuntime",
                    code: 4,
                    userInfo: [NSLocalizedDescriptionKey: "translated warp pipeline reflection failed"]
                )
            }
            dynamicWarpPipeline = pipeline
            dynamicWarpPipelineKey = key
            diagnostics.record(event: "renderer.shader.pipeline", fields: [
                "stage": "warp",
                "status": "ready",
                "resources": String(program.resources.count),
                "source_bytes": String(program.sourceBytes),
                "metal_bytes": String(program.metalSource.utf8.count)
            ])
        } catch {
            dynamicWarpPipeline = nil
            diagnostics.record(event: "renderer.shader.pipeline", fields: [
                "stage": "warp",
                "status": "compile-failed",
                "error": String(describing: error)
            ])
        }
    }

    /// Compile a translated composite shader once per source/pixel-format
    /// identity. Internal graph resources and explicitly resolved external
    /// resources are eligible; unresolved assets stay on the explicit
    /// semantic fallback. Compilation is intentionally outside the audio path
    /// and the failure is recorded rather than hidden behind a procedural
    /// success.
    private func ensureDynamicCompositePipeline(
        device: MTLDevice,
        pixelFormat: MTLPixelFormat
    ) {
        guard let program = compositeShaderProgram,
              shaderResourcesAreBindable(program) else {
            dynamicCompositePipeline = nil
            dynamicCompositePipelineKey = nil
            dynamicCompositeAttemptedKey = nil
            return
        }
        let key = "\(program.version):\(program.metalSource.hashValue):\(pixelFormat.rawValue)"
        if dynamicCompositePipelineKey == key || dynamicCompositeAttemptedKey == key {
            return
        }
        dynamicCompositeAttemptedKey = key
        do {
            let library = try device.makeLibrary(source: program.metalSource, options: nil)
            guard let vertexFunction = library.makeFunction(name: "projectmd_dynamic_vertex"),
                  let fragmentFunction = library.makeFunction(name: "projectmd_dynamic_composite") else {
                throw NSError(
                    domain: "ProjectMDShaderRuntime",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "translated composite entry point is missing"]
                )
            }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertexFunction
            descriptor.fragmentFunction = fragmentFunction
            descriptor.colorAttachments[0].pixelFormat = pixelFormat
            descriptor.colorAttachments[0].isBlendingEnabled = false
            guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor) else {
                throw NSError(
                    domain: "ProjectMDShaderRuntime",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "translated composite pipeline reflection failed"]
                )
            }
            dynamicCompositePipeline = pipeline
            dynamicCompositePipelineKey = key
            diagnostics.record(event: "renderer.shader.pipeline", fields: [
                "stage": "composite",
                "status": "ready",
                "resources": String(program.resources.count),
                "source_bytes": String(program.sourceBytes),
                "metal_bytes": String(program.metalSource.utf8.count)
            ])
        } catch {
            dynamicCompositePipeline = nil
            diagnostics.record(event: "renderer.shader.pipeline", fields: [
                "stage": "composite",
                "status": "compile-failed",
                "error": String(describing: error)
            ])
        }
    }

    private var parityDiagnosticFixtureMatches: Bool {
        guard parityDiagnosticsEnabled,
              let sourceURL = preset.sourceURL else { return false }
        return sourceURL.lastPathComponent == "ProjectMD-Matched-14.milk"
    }

    /// Render source-level checkpoint variants after the normal composite has
    /// been encoded.  Every variant receives the same buffers, textures,
    /// uniforms, mesh, and sampler bindings captured for that frame.  The
    /// production target remains rgba8Unorm; only these one-shot debug
    /// targets use rgba32Float so negative and out-of-range intermediates are
    /// observable.
    private func encodeParityDiagnostics(
        commandBuffer: MTLCommandBuffer,
        device: MTLDevice,
        frame: ProjectMDParityDiagnosticFrame,
        viewport: SIMD2<Int>,
        phase: Float,
        projectMFrame: Int
    ) {
        guard !parityDiagnosticDidCapture,
              parityDiagnosticFixtureMatches,
              let directory = ProjectMDParityDiagnosticSupport.outputDirectory() else {
            return
        }
        parityDiagnosticDidCapture = true

        let variants = ProjectMDParityDiagnosticSupport.variants(for: frame.program.metalSource)
        let metalURL = directory.appendingPathComponent("item14-generated.metal")
        ProjectMDParityDiagnosticSupport.writeText(frame.program.metalSource, to: metalURL)
        let resultsURL = directory.appendingPathComponent("item14-checkpoints.jsonl")
        let textureHashesURL = directory.appendingPathComponent("item14-texture-hashes.json")
        let manifestURL = directory.appendingPathComponent("item14-manifest.json")
        let sourceURL = preset.sourceURL
        let resourceManifest: [[String: Any]] = frame.program.resources.compactMap { resource in
            guard let texture = frame.resourceTextures[resource.textureIndex] else { return nil }
            return [
                "source_name": resource.sourceName,
                "class": resource.className,
                "texture_index": resource.textureIndex,
                "sampler_index": resource.metalSamplerIndex,
                "width": texture.width,
                "height": texture.height,
                "pixel_format": texture.pixelFormat.rawValue
            ]
        }
        let manifest: [String: Any] = [
            "kind": "projectmd-item14-frozen-metal-composite",
            "fixture_name": sourceURL?.lastPathComponent ?? "unknown",
            "fixture_sha256": ProjectMDParityDiagnosticSupport.sha256File(sourceURL),
            "generated_msl_sha256": ProjectMDParityDiagnosticSupport.sha256(
                Data(frame.program.metalSource.utf8)
            ),
            "generated_msl_path": metalURL.path,
            "texture_hashes_path": textureHashesURL.path,
            "production_target_path": directory.appendingPathComponent(
                "item14-production-target.json"
            ).path,
            "frame": projectMFrame,
            "phase": phase,
            "viewport_width": viewport.x,
            "viewport_height": viewport.y,
            "probe_width": ProjectMDParityDiagnosticSupport.probeWidth,
            "probe_height": ProjectMDParityDiagnosticSupport.probeHeight,
            "source_audio_is_frozen": true,
            "feedback_and_blur_state_is_shared": true,
            "variant_count": variants.count,
            "uniforms": [
                "c0": String(describing: frame.uniforms.c0),
                "c1": String(describing: frame.uniforms.c1),
                "c2": String(describing: frame.uniforms.c2),
                "c3": String(describing: frame.uniforms.c3),
                "c4": String(describing: frame.uniforms.c4),
                "c5": String(describing: frame.uniforms.c5),
                "c6": String(describing: frame.uniforms.c6),
                "c7": String(describing: frame.uniforms.c7),
                "c8": String(describing: frame.uniforms.c8),
                "c9": String(describing: frame.uniforms.c9),
                "c10": String(describing: frame.uniforms.c10),
                "c11": String(describing: frame.uniforms.c11),
                "c12": String(describing: frame.uniforms.c12),
                "c13": String(describing: frame.uniforms.c13),
                "rand_frame": String(describing: frame.uniforms.randFrame),
                "rand_preset": String(describing: frame.uniforms.randPreset),
                "q0": String(describing: frame.uniforms.q0),
                "q1": String(describing: frame.uniforms.q1),
                "q2": String(describing: frame.uniforms.q2),
                "q3": String(describing: frame.uniforms.q3),
                "q4": String(describing: frame.uniforms.q4),
                "q5": String(describing: frame.uniforms.q5),
                "q6": String(describing: frame.uniforms.q6),
                "q7": String(describing: frame.uniforms.q7)
            ],
            "resources": resourceManifest
        ]
        ProjectMDParityDiagnosticSupport.writeJSON(manifest, to: manifestURL)
        try? FileManager.default.removeItem(at: resultsURL)
        try? FileManager.default.removeItem(at: textureHashesURL)

        guard !variants.isEmpty else { return }
        var pending = [ProjectMDParityPendingProbe]()
        for variant in variants {
            guard let library = try? device.makeLibrary(source: variant.source, options: nil),
                  let vertexFunction = library.makeFunction(name: "projectmd_dynamic_vertex"),
                  let fragmentFunction = library.makeFunction(name: "projectmd_dynamic_composite") else {
                ProjectMDParityDiagnosticSupport.appendJSONLine([
                    "checkpoint": variant.name,
                    "status": "compile-failed"
                ], to: resultsURL)
                continue
            }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertexFunction
            descriptor.fragmentFunction = fragmentFunction
            descriptor.colorAttachments[0].pixelFormat = .rgba32Float
            descriptor.colorAttachments[0].isBlendingEnabled = false
            guard let pipeline = try? device.makeRenderPipelineState(descriptor: descriptor),
                  let target = makeParityDiagnosticTarget(device: device),
                  let buffer = device.makeBuffer(
                    length: ProjectMDParityDiagnosticSupport.probeWidth
                        * ProjectMDParityDiagnosticSupport.probeHeight
                        * MemoryLayout<SIMD4<Float>>.stride,
                    options: .storageModeShared
                  ) else {
                ProjectMDParityDiagnosticSupport.appendJSONLine([
                    "checkpoint": variant.name,
                    "status": "pipeline-or-target-failed"
                ], to: resultsURL)
                continue
            }
            guard let encoder = commandBuffer.makeRenderCommandEncoder(
                descriptor: parityRenderPassDescriptor(target: target)
            ) else { continue }
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(frame.vertexBuffer, offset: 0, index: 0)
            for resource in frame.program.resources {
                if let texture = frame.resourceTextures[resource.textureIndex] {
                    encoder.setFragmentTexture(texture, index: resource.textureIndex)
                }
                if let sampler = shaderSampler(for: resource) {
                    encoder.setFragmentSamplerState(sampler, index: resource.metalSamplerIndex)
                }
            }
            var uniforms = frame.uniforms
            encoder.setFragmentBytes(
                &uniforms,
                length: MemoryLayout<ProjectMDDynamicShaderUniforms>.stride,
                index: 0
            )
            encoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: frame.indexCount,
                indexType: .uint32,
                indexBuffer: frame.indexBuffer,
                indexBufferOffset: 0
            )
            encoder.endEncoding()
            guard let blit = commandBuffer.makeBlitCommandEncoder() else { continue }
            let bytesPerRow = ProjectMDParityDiagnosticSupport.probeWidth
                * MemoryLayout<SIMD4<Float>>.stride
            blit.copy(
                from: target,
                sourceSlice: 0,
                sourceLevel: 0,
                sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                sourceSize: MTLSize(
                    width: ProjectMDParityDiagnosticSupport.probeWidth,
                    height: ProjectMDParityDiagnosticSupport.probeHeight,
                    depth: 1
                ),
                to: buffer,
                destinationOffset: 0,
                destinationBytesPerRow: bytesPerRow,
                destinationBytesPerImage: bytesPerRow * ProjectMDParityDiagnosticSupport.probeHeight
            )
            blit.endEncoding()
            pending.append(ProjectMDParityPendingProbe(name: variant.name, buffer: buffer))
        }
        var pendingTextures = [ProjectMDParityPendingTexture]()
        var seenTextures = Set<ObjectIdentifier>()
        for resource in frame.program.resources {
            guard let texture = frame.resourceTextures[resource.textureIndex],
                  seenTextures.insert(ObjectIdentifier(texture)).inserted else { continue }
            let bytesPerRow = texture.width * 4
            guard let buffer = device.makeBuffer(
                length: bytesPerRow * texture.height,
                options: .storageModeShared
            ), let blit = commandBuffer.makeBlitCommandEncoder() else { continue }
            blit.copy(
                from: texture,
                sourceSlice: 0,
                sourceLevel: 0,
                sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                sourceSize: MTLSize(width: texture.width, height: texture.height, depth: 1),
                to: buffer,
                destinationOffset: 0,
                destinationBytesPerRow: bytesPerRow,
                destinationBytesPerImage: bytesPerRow * texture.height
            )
            blit.endEncoding()
            pendingTextures.append(ProjectMDParityPendingTexture(
                name: resource.sourceName,
                buffer: buffer,
                width: texture.width,
                height: texture.height,
                bytesPerRow: bytesPerRow
            ))
        }
        commandBuffer.addCompletedHandler { _ in
            for probe in pending {
                let statistics = ProjectMDParityDiagnosticSupport.floatImageStatistics(
                    buffer: probe.buffer,
                    width: ProjectMDParityDiagnosticSupport.probeWidth,
                    height: ProjectMDParityDiagnosticSupport.probeHeight
                )
                ProjectMDParityDiagnosticSupport.appendJSONLine([
                    "checkpoint": probe.name,
                    "status": "captured",
                    "statistics": statistics
                ], to: resultsURL)
            }
            var textureHashes = [String: Any]()
            for texture in pendingTextures {
                textureHashes[texture.name] = [
                    "width": texture.width,
                    "height": texture.height,
                    "bytes_per_row": texture.bytesPerRow,
                    "rgba8_sha256": ProjectMDParityDiagnosticSupport.byteImageHash(
                        buffer: texture.buffer,
                        width: texture.width,
                        height: texture.height,
                        bytesPerRow: texture.bytesPerRow
                    )
                ]
            }
            ProjectMDParityDiagnosticSupport.writeJSON(textureHashes, to: textureHashesURL)
        }
    }

    private func makeParityDiagnosticTarget(device: MTLDevice) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float,
            width: ProjectMDParityDiagnosticSupport.probeWidth,
            height: ProjectMDParityDiagnosticSupport.probeHeight,
            mipmapped: false
        )
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        return device.makeTexture(descriptor: descriptor)
    }

    private func parityRenderPassDescriptor(target: MTLTexture) -> MTLRenderPassDescriptor {
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor = MTLClearColor(
            red: 0, green: 0, blue: 0, alpha: 1
        )
        return descriptor
    }

    private func encodeParityProductionReadback(
        commandBuffer: MTLCommandBuffer,
        texture: MTLTexture
    ) {
        guard !parityDiagnosticProductionReadbackDidCapture,
              parityDiagnosticFixtureMatches,
              let directory = ProjectMDParityDiagnosticSupport.outputDirectory() else {
            return
        }
        parityDiagnosticProductionReadbackDidCapture = true
        let url = directory.appendingPathComponent("item14-production-target.json")
        let bytesPerRow = texture.width * 4
        guard let buffer = texture.device.makeBuffer(
            length: bytesPerRow * texture.height,
            options: .storageModeShared
        ), let blit = commandBuffer.makeBlitCommandEncoder() else { return }
        blit.copy(
            from: texture,
            sourceSlice: 0,
            sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: texture.width, height: texture.height, depth: 1),
            to: buffer,
            destinationOffset: 0,
            destinationBytesPerRow: bytesPerRow,
            destinationBytesPerImage: bytesPerRow * texture.height
        )
        blit.endEncoding()
        commandBuffer.addCompletedHandler { _ in
            ProjectMDParityDiagnosticSupport.writeJSON([
                "checkpoint": "normal_target_and_presentation_input",
                "pixel_format": texture.pixelFormat.rawValue,
                "width": texture.width,
                "height": texture.height,
                "rgba8_sha256": ProjectMDParityDiagnosticSupport.byteImageHash(
                    buffer: buffer,
                    width: texture.width,
                    height: texture.height,
                    bytesPerRow: bytesPerRow
                ),
                "statistics": ProjectMDParityDiagnosticSupport.byteImageStatistics(
                    buffer: buffer,
                    width: texture.width,
                    height: texture.height,
                    bytesPerRow: bytesPerRow
                )
            ], to: url)
        }
    }

    private func dynamicShaderUniforms(
        milkdrop: ProjectMDMilkdropFrameUniforms,
        time: Float,
        fps: Float,
        frame: Float,
        progress: Float,
        textureSize: CGSize,
        resourceTextures: [Int: MTLTexture] = [:],
        volume: Float,
        preserveProjectMAudio: Bool = false
    ) -> ProjectMDDynamicShaderUniforms {
        var uniforms = ProjectMDDynamicShaderUniforms()
        // Match projectM's packed shader header: c0 is the aspect tuple,
        // c2/c3/c4 are time/audio, c5/c6/c13 carry authored blur ranges, and
        // c7 is the live texture size.  The earlier preview mapping put
        // center/translation in c0, which made otherwise valid imported
        // shaders compile but read the wrong coordinate contract.
        uniforms.c0 = milkdrop.renderContext
        uniforms.c1 = SIMD4<Float>(repeating: 0)
        // MilkdropShader::LoadVariables wraps the public preset clock at
        // 10,000 seconds; the periodic helper registers use the raw clock.
        let wrappedTime = time - floor(time / 10_000.0) * 10_000.0
        uniforms.c2 = SIMD4<Float>(wrappedTime, fps, frame, progress)
        uniforms.c3 = SIMD4<Float>(
            milkdrop.timeAudio.y, milkdrop.timeAudio.z,
            milkdrop.timeAudio.w,
            preserveProjectMAudio
                ? min(max((milkdrop.timeAudio.y + milkdrop.timeAudio.z + milkdrop.timeAudio.w) / 3, 0), 8)
                : projectMDMetalAudioResponse(
                    (milkdrop.timeAudio.y + milkdrop.timeAudio.z + milkdrop.timeAudio.w) / 3
                )
        )
        uniforms.c4 = SIMD4<Float>(
            milkdrop.attenuatedAudio.x, milkdrop.attenuatedAudio.y,
            milkdrop.attenuatedAudio.z, milkdrop.attenuatedAudio.w
        )
        var blur1Min = milkdrop.blur1.x
        var blur1Max = milkdrop.blur1.y
        var blur2Min = milkdrop.blur2.x
        var blur2Max = milkdrop.blur2.y
        var blur3Min = milkdrop.blur3.x
        var blur3Max = milkdrop.blur3.y
        if blur1Max - blur1Min < 0.1 {
            let average = (blur1Min + blur1Max) * 0.5
            blur1Min = average - 0.05
            blur1Max = average + 0.05
        }
        blur2Max = min(blur1Max, blur2Max)
        blur2Min = max(blur1Min, blur2Min)
        if blur2Max - blur2Min < 0.1 {
            let average = (blur2Min + blur2Max) * 0.5
            blur2Min = average - 0.05
            blur2Max = average + 0.05
        }
        blur3Max = min(blur2Max, blur3Max)
        blur3Min = max(blur2Min, blur3Min)
        if blur3Max - blur3Min < 0.1 {
            let average = (blur3Min + blur3Max) * 0.5
            blur3Min = average - 0.05
            blur3Max = average + 0.05
        }
        // The scale/bias values used internally by projectM's blur render
        // passes do not belong in this uniform block.  The authored preset
        // header defines GetBlur1/2/3 as range reconstruction from normalized
        // pyramid samples, so these fields must remain max-minus-min/min
        // pairs.  Confusing the two contracts changes every composite shader
        // that reads a blur texture and can drive recursive feedback below
        // zero.
        uniforms.c5 = SIMD4<Float>(
            blur1Max - blur1Min, blur1Min,
            blur2Max - blur2Min, blur2Min
        )
        uniforms.c6 = SIMD4<Float>(
            blur3Max - blur3Min, blur3Min, blur1Min, blur1Max
        )
        uniforms.c7 = SIMD4<Float>(
            Float(max(textureSize.width, 1)), Float(max(textureSize.height, 1)),
            1.0 / Float(max(textureSize.width, 1)),
            1.0 / Float(max(textureSize.height, 1))
        )
        let mipX = log2(Float(max(textureSize.width, 1)))
        let mipY = log2(Float(max(textureSize.height, 1)))
        uniforms.c12 = SIMD4<Float>(mipX, mipY, (mipX + mipY) * 0.5, 0)
        uniforms.c13 = SIMD4<Float>(blur2Min, blur2Max, blur3Min, blur3Max)
        func resourceTextureSize(_ index: Int) -> SIMD4<Float> {
            guard let texture = resourceTextures[index] else {
                return uniforms.c7
            }
            let width = Float(max(texture.width, 1))
            let height = Float(max(texture.height, 1))
            return SIMD4<Float>(width, height, 1.0 / width, 1.0 / height)
        }
        uniforms.textureSize0 = resourceTextureSize(0)
        uniforms.textureSize1 = resourceTextureSize(1)
        uniforms.textureSize2 = resourceTextureSize(2)
        uniforms.textureSize3 = resourceTextureSize(3)
        uniforms.textureSize4 = resourceTextureSize(4)
        uniforms.textureSize5 = resourceTextureSize(5)
        uniforms.textureSize6 = resourceTextureSize(6)
        uniforms.textureSize7 = resourceTextureSize(7)
        uniforms.randFrame = Self.projectMRandomVector(
            seed: projectMRotationSeed &+ UInt32(max(frame, 0).rounded(.down)), salt: 0xA341_316C
        )
        uniforms.randPreset = Self.projectMRandomVector(
            seed: projectMRotationSeed, salt: 0
        )
        uniforms.c8 = SIMD4<Float>(
            0.5 + 0.5 * cos(time * 0.329 + 1.2),
            0.5 + 0.5 * cos(time * 1.293 + 3.9),
            0.5 + 0.5 * cos(time * 5.070 + 2.5),
            0.5 + 0.5 * cos(time * 20.051 + 5.4)
        )
        uniforms.c9 = SIMD4<Float>(
            0.5 + 0.5 * sin(time * 0.329 + 1.2),
            0.5 + 0.5 * sin(time * 1.293 + 3.9),
            0.5 + 0.5 * sin(time * 5.070 + 2.5),
            0.5 + 0.5 * sin(time * 20.051 + 5.4)
        )
        uniforms.c10 = SIMD4<Float>(
            0.5 + 0.5 * cos(time * 0.0050 + 2.7),
            0.5 + 0.5 * cos(time * 0.0085 + 5.3),
            0.5 + 0.5 * cos(time * 0.0133 + 4.5),
            0.5 + 0.5 * cos(time * 0.0217 + 3.8)
        )
        uniforms.c11 = SIMD4<Float>(
            0.5 + 0.5 * sin(time * 0.0050 + 2.7),
            0.5 + 0.5 * sin(time * 0.0085 + 5.3),
            0.5 + 0.5 * sin(time * 0.0133 + 4.5),
            0.5 + 0.5 * sin(time * 0.0217 + 3.8)
        )
        uniforms.q0 = milkdrop.registers0
        uniforms.q1 = milkdrop.registers1
        uniforms.q2 = milkdrop.registers2
        uniforms.q3 = milkdrop.registers3
        uniforms.q4 = milkdrop.registers4
        uniforms.q5 = milkdrop.registers5
        uniforms.q6 = milkdrop.registers6
        uniforms.q7 = milkdrop.registers7
        uniforms.rotS1 = projectMRotationMatrix(index: 0, time: time, frame: frame)
        uniforms.rotS2 = projectMRotationMatrix(index: 1, time: time, frame: frame)
        uniforms.rotS3 = projectMRotationMatrix(index: 2, time: time, frame: frame)
        uniforms.rotS4 = projectMRotationMatrix(index: 3, time: time, frame: frame)
        uniforms.rotD1 = projectMRotationMatrix(index: 4, time: time, frame: frame)
        uniforms.rotD2 = projectMRotationMatrix(index: 5, time: time, frame: frame)
        uniforms.rotD3 = projectMRotationMatrix(index: 6, time: time, frame: frame)
        uniforms.rotD4 = projectMRotationMatrix(index: 7, time: time, frame: frame)
        uniforms.rotF1 = projectMRotationMatrix(index: 8, time: time, frame: frame)
        uniforms.rotF2 = projectMRotationMatrix(index: 9, time: time, frame: frame)
        uniforms.rotF3 = projectMRotationMatrix(index: 10, time: time, frame: frame)
        uniforms.rotF4 = projectMRotationMatrix(index: 11, time: time, frame: frame)
        uniforms.rotVF1 = projectMRotationMatrix(index: 12, time: time, frame: frame)
        uniforms.rotVF2 = projectMRotationMatrix(index: 13, time: time, frame: frame)
        uniforms.rotVF3 = projectMRotationMatrix(index: 14, time: time, frame: frame)
        uniforms.rotVF4 = projectMRotationMatrix(index: 15, time: time, frame: frame)
        uniforms.rotUF1 = projectMRotationMatrix(index: 16, time: time, frame: frame)
        uniforms.rotUF2 = projectMRotationMatrix(index: 17, time: time, frame: frame)
        uniforms.rotUF3 = projectMRotationMatrix(index: 18, time: time, frame: frame)
        uniforms.rotUF4 = projectMRotationMatrix(index: 19, time: time, frame: frame)
        uniforms.rotRand1 = projectMRotationMatrix(index: 20, time: time, frame: frame)
        uniforms.rotRand2 = projectMRotationMatrix(index: 21, time: time, frame: frame)
        uniforms.rotRand3 = projectMRotationMatrix(index: 22, time: time, frame: frame)
        uniforms.rotRand4 = projectMRotationMatrix(index: 23, time: time, frame: frame)
        uniforms.warpContext = SIMD4<Float>(
            milkdrop.geometry.z, milkdrop.motion.z, milkdrop.specials.w,
            milkdrop.warpAnimSpeed
        )
        uniforms.warpFactors = SIMD4<Float>(
            11.68 + 4.0 * cos(time * 1.413 + 10.0),
            8.77 + 3.0 * cos(time * 1.113 + 7.0),
            10.54 + 3.0 * cos(time * 1.233 + 3.0),
            11.49 + 4.0 * cos(time * 0.933 + 5.0)
        )
        return uniforms
    }

    func updateTextureURL(_ url: URL?) {
        let oldPath = textureURL?.standardizedFileURL.path
        let newPath = url?.standardizedFileURL.path
        guard oldPath != newPath else { return }
        textureURL = url
        userTexture = nil
        attemptedTexturePath = nil
        shaderResourceResolutionsByKey.removeAll(keepingCapacity: true)
    }

    func configureInitialPreset(_ preset: ProjectMDPreset) {
        if !hasConfiguredPreset, preset.sourceURL != nil {
            pendingColdStartPreset = preset
            coldStartFallbackFramesRemaining = 1
            // projectM renders its bundled idle MilkDrop preset before a
            // restored source is handed the outgoing framebuffer.  Using
            // the procedural ProjectMD family here leaves self-referential
            // imported shaders with a different history and can make their
            // first feedback field collapse.  Keep this fallback entirely on
            // the Metal bootstrap path; the OpenGL reference remains the
            // read-only oracle.
            let coldStartPreset = ProjectMDPresetCatalog.projectMIdlePreset()
                ?? ProjectMDPreset.fractalBloom
            diagnostics.record(event: "renderer.metal.cold_start.bootstrap", fields: [
                "fallback": coldStartPreset.identifier,
                "frames": "1",
                "source": preset.identifier
            ])
            updatePreset(coldStartPreset)
            return
        }
        updatePreset(preset)
    }

    func updatePreset(_ preset: ProjectMDPreset) {
        if coldStartFallbackFramesRemaining > 0 {
            pendingColdStartPreset = preset
            return
        }
        guard !hasConfiguredPreset
                || self.preset.identifier != preset.identifier
                || self.preset.displayName != preset.displayName
                // An imported .milk file can intentionally inherit the
                // fallback preset's metadata when it has no ProjectMD
                // identifier/display name.  Its source URL is still the
                // renderer identity: omitting it makes SwiftUI keep the
                // previous built-in frame graph after the import is
                // restored, so the UI says "Imported" while Metal renders
                // the old procedural preset.
                || self.preset.sourceURL?.standardizedFileURL.path != preset.sourceURL?.standardizedFileURL.path
                || self.preset.version != preset.version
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
                || self.preset.waveMystery != preset.waveMystery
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
                || self.preset.warpAnimSpeed != preset.warpAnimSpeed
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
                || self.preset.warpShaderVersion != preset.warpShaderVersion
                || self.preset.compositeShaderVersion != preset.compositeShaderVersion
                || self.preset.warpShaderSource != preset.warpShaderSource
                || self.preset.compositeShaderSource != preset.compositeShaderSource
                || self.preset.perPointWarp != preset.perPointWarp
                || self.preset.perPixelWarp != preset.perPixelWarp
                || self.preset.styleMode != preset.styleMode
                || self.preset.echoAlpha != preset.echoAlpha
                || self.preset.echoZoom != preset.echoZoom
                || self.preset.motionVectorX != preset.motionVectorX
                || self.preset.motionVectorY != preset.motionVectorY
                || self.preset.motionVectorDX != preset.motionVectorDX
                || self.preset.motionVectorDY != preset.motionVectorDY
                || self.preset.motionVectorLength != preset.motionVectorLength
                || self.preset.motionVectorRed != preset.motionVectorRed
                || self.preset.motionVectorGreen != preset.motionVectorGreen
                || self.preset.motionVectorBlue != preset.motionVectorBlue
                || self.preset.motionVectorAlpha != preset.motionVectorAlpha
                || self.preset.meshX != preset.meshX
                || self.preset.meshY != preset.meshY
                || self.preset.pixelsX != preset.pixelsX
                || self.preset.pixelsY != preset.pixelsY
                || self.preset.aspectX != preset.aspectX
                || self.preset.aspectY != preset.aspectY
                || self.preset.blur1Min != preset.blur1Min
                || self.preset.blur2Min != preset.blur2Min
                || self.preset.blur3Min != preset.blur3Min
                || self.preset.blur1Max != preset.blur1Max
                || self.preset.blur2Max != preset.blur2Max
                || self.preset.blur3Max != preset.blur3Max
                || self.preset.blur1EdgeDarken != preset.blur1EdgeDarken
                || self.preset.perFrameInitSources != preset.perFrameInitSources
                || self.preset.waveCodeSlots.map({ slot in
                    [slot.enabled, slot.samples, slot.separation, slot.scaling, slot.smoothing, slot.mode,
                     slot.spectrum, slot.dots, slot.thick, slot.additive, slot.color.x, slot.color.y,
                     slot.color.z, slot.color.w, slot.position.x, slot.position.y]
                }) != preset.waveCodeSlots.map({ slot in
                    [slot.enabled, slot.samples, slot.separation, slot.scaling, slot.smoothing, slot.mode,
                     slot.spectrum, slot.dots, slot.thick, slot.additive, slot.color.x, slot.color.y,
                     slot.color.z, slot.color.w, slot.position.x, slot.position.y]
                })
                || self.preset.waveCodeSlots.map({ slot in
                    slot.initSource + "\u{1f}" + slot.perFrameSource + "\u{1f}" + slot.perPointSource
                }).joined() != preset.waveCodeSlots.map({ slot in
                    slot.initSource + "\u{1f}" + slot.perFrameSource + "\u{1f}" + slot.perPointSource
                }).joined()
                || self.preset.shapeSlots.map({ slot in
                    [slot.geometry.x, slot.geometry.y, slot.geometry.z, slot.geometry.w,
                     slot.color.x, slot.color.y, slot.color.z, slot.color.w,
                     slot.color2.x, slot.color2.y, slot.color2.z, slot.color2.w,
                     slot.border.x, slot.border.y, slot.border.z, slot.border.w,
                     slot.instances, slot.radius, slot.angle, slot.textureAngle, slot.textureZoom,
                     slot.additive, slot.textured, slot.thick]
                }) != preset.shapeSlots.map({ slot in
                    [slot.geometry.x, slot.geometry.y, slot.geometry.z, slot.geometry.w,
                     slot.color.x, slot.color.y, slot.color.z, slot.color.w,
                     slot.color2.x, slot.color2.y, slot.color2.z, slot.color2.w,
                     slot.border.x, slot.border.y, slot.border.z, slot.border.w,
                     slot.instances, slot.radius, slot.angle, slot.textureAngle, slot.textureZoom,
                     slot.additive, slot.textured, slot.thick]
                })
                || self.preset.shapeSlots.map({ slot in slot.image }).joined(separator: "\u{1f}")
                    != preset.shapeSlots.map({ slot in slot.image }).joined(separator: "\u{1f}")
                || self.preset.shapeSlots.map({ slot in
                    slot.initSource + "\u{1f}" + slot.perFrameSource
                }).joined() != preset.shapeSlots.map({ slot in
                    slot.initSource + "\u{1f}" + slot.perFrameSource
                }).joined()
                || self.preset.pixelEquations.map({ $0.source }) != preset.pixelEquations.map({ $0.source })
                || self.preset.vertexEquations.map({ $0.source }) != preset.vertexEquations.map({ $0.source }) else {
            return
        }
        self.preset = preset
        hasConfiguredPreset = true
        diagnostics.record(event: "renderer.preset.updated", fields: [
            "preset": preset.identifier,
            "source": preset.sourceURL?.standardizedFileURL.path ?? "none",
            "frame_source": preset.projectMPerFrameSource.isEmpty ? "absent" : "present",
            "wave_source": preset.waveCodeSlots.contains { !$0.perPointSource.isEmpty } ? "present" : "absent",
            "cold_start": hasConfiguredPreset ? "complete" : "initializing"
        ])
        projectMRotationSeed = Self.projectMRotationSeed(for: preset.identifier)
        projectMRotationParameters = Self.makeProjectMRotationParameters(for: preset.identifier)
        let translatedWarp = ProjectMDShaderTranslator.translate(
            stage: .warp,
            version: preset.warpShaderVersion,
            source: preset.warpShaderSource
        )
        let translatedComposite = ProjectMDShaderTranslator.translate(
            stage: .composite,
            version: preset.compositeShaderVersion,
            source: preset.compositeShaderSource
        )
        warpShaderProgram = translatedWarp
        compositeShaderProgram = translatedComposite
        dynamicWarpPipeline = nil
        dynamicWarpPipelineKey = nil
        dynamicWarpAttemptedKey = nil
        dynamicCompositePipeline = nil
        dynamicCompositePipelineKey = nil
        dynamicCompositeAttemptedKey = nil
        shaderResourceResolutionsByKey.removeAll(keepingCapacity: true)
        compositeHueOffsets = Self.makeCompositeHueOffsets(preset.identifier)
        presetStartPhase = phase
        // A preset switch starts a fresh temporal history in projectM.  Do
        // not let the first frame of the new preset consume the previous
        // preset's motion-vector UV map.
        hasRenderedWarp = false
        projectMFrameStateLogCount = 0
        loggedShapeGeometrySummary = false
        loggedShapeSample = false
        loggedShapeBridgeProbe = false
        loggedShapeRoute = false
        pixelEquationTexture = nil
        pixelEquationTransformTexture = nil
        pixelEquationScaleTexture = nil
        frameRegisters = Array(repeating: 0, count: 32)
        frameVariables = [:]
        expressionMemory.reset()
        prepareShapeRuntime(preset)
        prepareWaveRuntime(preset)
        preparePixelRuntime(preset)
        subsetTransition = 0
        transitionPending = true
        transitionProgress = 0
        transitionCompletionLogged = false
        diagnostics.record(event: "renderer.preset.configured", fields: [
            "preset": preset.identifier,
            "source": preset.sourceURL?.standardizedFileURL.path ?? "none",
            "preset_version": String(preset.version),
            "render_family": preset.renderFamilyName,
            "capabilities": preset.capabilitySummary,
            "frame_equations": String(preset.frameEquations.count),
            "pixel_equations": String(preset.pixelEquations.count),
            "vertex_equations": String(preset.vertexEquations.count),
            "warp_shader_version": String(preset.warpShaderVersion),
            "warp_shader_bytes": String(preset.warpShaderSource.utf8.count),
            "composite_shader_version": String(preset.compositeShaderVersion),
            "composite_shader_bytes": String(preset.compositeShaderSource.utf8.count),
                "shader_execution": (translatedWarp.status == .absent && translatedComposite.status == .absent)
                ? "none"
                : (translatedWarp.errorCount + translatedComposite.errorCount > 0
                    ? "translation-unsupported-explicit-fallback"
                    : "translated-pending-runtime-bind")
        ])
        if translatedWarp.status != .absent || translatedComposite.status != .absent {
            for program in [translatedWarp, translatedComposite] {
                diagnostics.record(event: "renderer.shader.translation", fields: [
                    "stage": program.stage.rawValue,
                    "status": program.status.rawValue,
                    "version": String(program.version),
                    "source_bytes": String(program.sourceBytes),
                    "normalized_bytes": String(program.normalizedSource.utf8.count),
                    "metal_bytes": String(program.metalSource.utf8.count),
                    "resources": String(program.resources.count),
                    "external_resources": String(program.externalResourceCount),
                    "errors": String(program.errorCount),
                    "warnings": String(program.diagnostics.count - program.errorCount)
                ])
            }
        }
        diagnostics.record(event: "renderer.transition.begin", fields: [
            "preset": preset.identifier,
            "duration_frames": String(Int(1.5 * Float(max(frameRate, 1))))
        ])
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        textureSize = .zero
        compositeViewport = SIMD2<Int>(0, 0)
        compositeAspect = SIMD2<Float>(-1, -1)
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
        if feedbackPipeline == nil || presentPipeline == nil
            || samplerState == nil || clampSamplerState == nil
            || nearestSamplerState == nil || nearestClampSamplerState == nil {
            makePipelines(device: device, pixelFormat: view.colorPixelFormat)
        }
        makeFeedbackTexturesIfNeeded(device: device, size: view.drawableSize)
        makeBuiltinNoiseTexturesIfNeeded(device: device)
        makeIdleShapeTexturesIfNeeded(device: device)
        prepareShaderTextures(device: device)
        guard feedbackPipeline != nil, presentPipeline != nil,
              samplerState != nil, clampSamplerState != nil,
              nearestSamplerState != nil, nearestClampSamplerState != nil else {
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
        let needsInitialSeed = feedbackTexturesNeedInitialization
        // A newly selected source preset inherits projectM's outgoing
        // composited frame.  Only a genuinely empty renderer may use the
        // deterministic bootstrap image; otherwise that bootstrap would
        // overwrite the copied outgoing frame immediately below.
        // projectM only calls DrawInitialImage when it has a real outgoing
        // composited framebuffer. An imported source at app cold start has no
        // such image, so its new feedback surfaces remain cleared; inventing
        // a colored seed changes every self-referential MilkDrop preset.
        // projectM always has its idle preset rendered before a selected
        // preset is introduced.  Metal can receive the selected .milk on
        // the first drawable callback, before an outgoing frame exists, so
        // use the same deterministic bootstrap for every cold-start preset;
        // leaving imported feedback cleared makes self-referential shaders
        // converge to black instead of entering the projectM feedback loop.
        let shouldSeedInitialFeedback = needsInitialSeed
            && preset.sourceURL != nil
            && lastPresentedTexture == nil
        lastThermalState = projectMDThermalStateName()
        if frameCount % 15 == 0 {
            lastMemoryFootprintMegabytes = projectMDMemoryFootprintMegabytes()
        }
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
              let motionVectorTexture,
              let waveformTexture,
              let legacyCompositeTexture,
              let flippedMainTexture,
              let feedbackPipeline,
              let presentPipeline,
              let samplerState,
              let clampSamplerState else {
            return
        }
        ensureDynamicCompositePipeline(
            device: view.device!, pixelFormat: .rgba8Unorm
        )
        ensureDynamicWarpPipeline(
            device: view.device!, pixelFormat: .rgba8Unorm
        )
        if feedbackTexturesNeedInitialization {
            let targets = feedbackTextures + [waveformTexture, legacyCompositeTexture,
                                               flippedMainTexture, transitionTexture].compactMap { $0 }
            for target in targets {
                let clearDescriptor = MTLRenderPassDescriptor()
                clearDescriptor.colorAttachments[0].texture = target
                clearDescriptor.colorAttachments[0].loadAction = .clear
                clearDescriptor.colorAttachments[0].storeAction = .store
                clearDescriptor.colorAttachments[0].clearColor = MTLClearColor(
                    red: 0.01, green: 0.015, blue: 0.04, alpha: 1
                )
                guard let clearEncoder = commandBuffer.makeRenderCommandEncoder(
                    descriptor: clearDescriptor
                ) else { continue }
                clearEncoder.endEncoding()
            }
            feedbackTexturesNeedInitialization = false
            diagnostics.record(event: "renderer.metal.feedback.initialized", fields: [
                "targets": String(targets.count),
                "width": String(Int(textureSize.width)),
                "height": String(Int(textureSize.height))
            ])
        }
        // Feature-family pipelines are independently optional. A single
        // unsupported shader must not make the core feedback/present path
        // disappear on a simulator or older Metal device.
        let milkdropPipeline = self.milkdropPipeline ?? feedbackPipeline
        let particlePipeline = self.particlePipeline ?? feedbackPipeline
        let tunnelPipeline = self.tunnelPipeline ?? feedbackPipeline
        let primitivePipeline = self.primitivePipeline ?? feedbackPipeline
        let vectorPipeline = self.vectorPipeline ?? feedbackPipeline
        let volumetricPipeline = self.volumetricPipeline ?? feedbackPipeline
        let plasmaPipeline = self.plasmaPipeline ?? feedbackPipeline
        let kaleidoscopePipeline = self.kaleidoscopePipeline ?? feedbackPipeline
        let ribbonPipeline = self.ribbonPipeline ?? feedbackPipeline
        let starfieldPipeline = self.starfieldPipeline ?? feedbackPipeline
        let fractalPipeline = self.fractalPipeline ?? feedbackPipeline
        let depthMeshPipeline = self.depthMeshPipeline ?? feedbackPipeline
        let wavecodeFeaturePipeline = self.wavecodeFeaturePipeline ?? feedbackPipeline
        let liquidRibbonPipeline = self.liquidRibbonPipeline ?? feedbackPipeline
        let batchStylesPipeline = self.batchStylesPipeline ?? feedbackPipeline
        let initialSeedPipeline = self.initialSeedPipeline
        let motionVectorPipeline = self.motionVectorPipeline
        let waveformPipeline = self.waveformPipeline
        let shapePipeline = self.shapePipeline
        let shapeAdditivePipeline = self.shapeAdditivePipeline
        let semanticCompositePipeline = self.semanticCompositePipeline
        let dynamicWarpPipeline = self.dynamicWarpPipeline
        let dynamicCompositePipeline = self.dynamicCompositePipeline
        if transitionPending, transitionTexture == nil {
            let transitionDescriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: max(Int(view.drawableSize.width), 1),
                height: max(Int(view.drawableSize.height), 1),
                mipmapped: false
            )
            transitionDescriptor.usage = [.renderTarget, .shaderRead]
            transitionTexture = view.device?.makeTexture(descriptor: transitionDescriptor)
        }
        // An imported .milk preset owns a different render graph from the
        // native Metal families, but projectM still seeds a transition from
        // the outgoing displayed image. Keep that image in both temporal
        // surfaces so the first warp/composite frame sees the same history as
        // OpenGL. A genuinely cold renderer has no outgoing image and remains
        // on the normal initialization path below.
        var didSeedFeedbackFromOutgoing = false
        if transitionPending, let transitionTexture,
           let blitEncoder = commandBuffer.makeBlitCommandEncoder() {
            // projectM's DrawInitialImage seeds the incoming preset from the
            // outgoing composited image, not from the old preset's raw warp
            // buffer.  The latter can be single-channel or otherwise below
            // the visible composite's dynamic range, which makes valid
            // source shaders collapse when they read that channel on frame 1.
            let outgoingTexture = lastPresentedTexture
                ?? feedbackTextures[readTextureIndex]
            blitEncoder.copy(from: outgoingTexture, to: transitionTexture)
            if lastPresentedTexture != nil {
                // MilkdropPreset::DrawInitialImage writes the outgoing
                // displayed image into the incoming preset's previous-frame
                // attachment, regardless of whether the outgoing preset was
                // native or projectM-backed. The next warp pass consumes this
                // exact surface; the other ping-pong target remains the
                // current attachment and is written by that first warp.
                didSeedFeedbackFromOutgoing = true
            }
            blitEncoder.endEncoding()
            transitionPending = false
        }

        // projectM's TimeKeeper advances preset time from the wall clock. A
        // fixed 0.035-second increment made the Metal path run at roughly
        // 2.1x real speed at 60 FPS, so per-frame equations, per-pixel warp,
        // hue animation, and feedback phase could never match OpenGL. Keep
        // the measured display interval, including a bounded catch-up after
        // a visibility gap, while preserving the audio-only freeze behavior.
        let projectMFrameDelta = frameInterval.isFinite
            ? min(max(frameInterval, 0), 0.25)
            : 1.0 / Double(max(frameRate, 1))
        if !audioOnly {
            phase += projectMFrameDelta
        }
        // ProjectM exposes the renderer's lifetime frame counter through its
        // RenderContext. Keep this global across preset transitions so
        // imported expressions see the same frame contract as OpenGL.
        let projectMFrameNumber = Float(frameCount)
        let animatedPulse = audioOnly ? 0 : (sin(phase) + 1.0) * 0.5
        // These are projectM relative loudness ratios, not normalized meter
        // values.  Keep the relative range for frame equations and geometry;
        // the Metal uniform builder applies a bounded monotonic transfer only
        // at the shader boundary.  The ceiling prevents a malformed audio
        // stream from generating unbounded vertex motion.
        let audioPulse = 1.0 - exp(-Double(max(levelProvider.currentLevel, 0)) * 0.8)
        let projectMAudioCeiling: Float = 8
        let bassLevel = min(max(levelProvider.bassLevel, 0), projectMAudioCeiling)
        let midLevel = min(max(levelProvider.midLevel, 0), projectMAudioCeiling)
        let trebleLevel = min(max(levelProvider.trebleLevel, 0), projectMAudioCeiling)
        let bassAttLevel = min(max(levelProvider.bassAttenuatedLevel, 0), projectMAudioCeiling)
        let midAttLevel = min(max(levelProvider.midAttenuatedLevel, 0), projectMAudioCeiling)
        let trebleAttLevel = min(max(levelProvider.trebleAttenuatedLevel, 0), projectMAudioCeiling)
        levelProvider.copyWaveformSamples(into: &waveformAnalysisSamples)
        levelProvider.copyStereoWaveformSamples(into: &stereoWaveformAnalysisSamples)
        levelProvider.copySpectrumSamples(into: &spectrumAnalysisSamples)
        levelProvider.copyStereoSpectrumSamples(into: &stereoSpectrumAnalysisSamples)
        let pulse = max(animatedPulse, audioPulse)
        let viewportWidth = max(Int(view.drawableSize.width.rounded()), 1)
        let viewportHeight = max(Int(view.drawableSize.height.rounded()), 1)
        let aspectX: Float = viewportHeight > viewportWidth
            ? Float(viewportWidth) / Float(viewportHeight) : 1
        let aspectY: Float = viewportWidth > viewportHeight
            ? Float(viewportHeight) / Float(viewportWidth) : 1
        let presetProgress = min(max(Float((phase - presetStartPhase) / 30.0), 0), 1)
        // These are the live projectM RenderContext values.  Set them before
        // any frame, pixel, wave, or shape code executes so every evaluator
        // observes one coherent viewport snapshot.
        renderContextSetter(
            viewportWidth, viewportHeight, aspectX, aspectY, presetProgress, 64, 48
        )
        let readTexture = feedbackTextures[readTextureIndex]
        let writeTexture = feedbackTextures[1 - readTextureIndex]
        // The native projectM evaluator owns the frame state whenever the
        // bridge has compiled the preset.  Swift expression evaluation is a
        // compatibility fallback only; running both would apply equations
        // twice and make the rendered state diverge from projectM.
        var animatedPreset = preset
        if let frameEvaluation = frameEvaluator(
            preset, Float(phase), bassLevel, midLevel, trebleLevel,
            bassAttLevel, midAttLevel, trebleAttLevel,
            Float(max(frameRate, 1)), projectMFrameNumber
        ) {
            frameRegisters[0] = frameEvaluation.registers0.x
            frameRegisters[1] = frameEvaluation.registers0.y
            frameRegisters[2] = frameEvaluation.registers0.z
            frameRegisters[3] = frameEvaluation.registers0.w
            frameRegisters[4] = frameEvaluation.registers1.x
            frameRegisters[5] = frameEvaluation.registers1.y
            frameRegisters[6] = frameEvaluation.registers1.z
            frameRegisters[7] = frameEvaluation.registers1.w
            frameRegisters[8] = frameEvaluation.registers2.x
            frameRegisters[9] = frameEvaluation.registers2.y
            frameRegisters[10] = frameEvaluation.registers2.z
            frameRegisters[11] = frameEvaluation.registers2.w
            frameRegisters[12] = frameEvaluation.registers3.x
            frameRegisters[13] = frameEvaluation.registers3.y
            frameRegisters[14] = frameEvaluation.registers3.z
            frameRegisters[15] = frameEvaluation.registers3.w
            frameRegisters[16] = frameEvaluation.registers4.x
            frameRegisters[17] = frameEvaluation.registers4.y
            frameRegisters[18] = frameEvaluation.registers4.z
            frameRegisters[19] = frameEvaluation.registers4.w
            frameRegisters[20] = frameEvaluation.registers5.x
            frameRegisters[21] = frameEvaluation.registers5.y
            frameRegisters[22] = frameEvaluation.registers5.z
            frameRegisters[23] = frameEvaluation.registers5.w
            frameRegisters[24] = frameEvaluation.registers6.x
            frameRegisters[25] = frameEvaluation.registers6.y
            frameRegisters[26] = frameEvaluation.registers6.z
            frameRegisters[27] = frameEvaluation.registers6.w
            frameRegisters[28] = frameEvaluation.registers7.x
            frameRegisters[29] = frameEvaluation.registers7.y
            frameRegisters[30] = frameEvaluation.registers7.z
            frameRegisters[31] = frameEvaluation.registers7.w
            animatedPreset = animatedPreset.applying(projectMFrame: frameEvaluation)
            if preset.sourceURL != nil {
                projectMFrameStateLogCount += 1
            }
            if preset.sourceURL != nil && (projectMFrameStateLogCount <= 3
                || projectMFrameStateLogCount % 30 == 0) {
                diagnostics.record(event: "renderer.projectm.frame.state", fields: [
                    "preset": preset.identifier,
                    "frame": String(format: "%.0f", projectMFrameNumber),
                    "sample": String(projectMFrameStateLogCount),
                    "zoom": String(format: "%.6g", frameEvaluation.zoom),
                    "zoomexp": String(format: "%.6g", frameEvaluation.zoomExponent),
                    "rot": String(format: "%.6g", frameEvaluation.rotation),
                    "warp": String(format: "%.6g", frameEvaluation.warp),
                    "decay": String(format: "%.6g", frameEvaluation.decay),
                    "q2": String(format: "%.6g", frameEvaluation.registers0.y),
                    "q6": String(format: "%.6g", frameEvaluation.registers1.y),
                    "q21": String(format: "%.6g", frameEvaluation.registers5.x),
                    "q22": String(format: "%.6g", frameEvaluation.registers5.y),
                    "q23": String(format: "%.6g", frameEvaluation.registers5.z),
                    "q24": String(format: "%.6g", frameEvaluation.registers5.w),
                    "q25": String(format: "%.6g", frameEvaluation.registers6.x),
                    "q26": String(format: "%.6g", frameEvaluation.registers6.y),
                    "q27": String(format: "%.6g", frameEvaluation.registers6.z),
                    "q29": String(format: "%.6g", frameEvaluation.registers7.x),
                    "q30": String(format: "%.6g", frameEvaluation.registers7.y),
                    "q31": String(format: "%.6g", frameEvaluation.registers7.z),
                    "q32": String(format: "%.6g", frameEvaluation.registers7.w)
                ])
            }
        } else if advancedFeaturesEnabled {
            animatedPreset = preset.animated(
                time: Float(phase), bass: bassLevel, mid: midLevel, treble: trebleLevel,
                registers: &frameRegisters, frameVariables: &frameVariables,
                memory: expressionMemory
            )
        }
        // projectM's per-pixel sampler changes address mode with bTexWrap.
        // Metal's default repeat sampler is observably wrong for presets that
        // author clamped feedback: out-of-range warp coordinates wrap around
        // the opposite edge instead of holding the edge texel.
        let feedbackSampler = animatedPreset.textureWrap > 0.5
            ? samplerState : clampSamplerState
        var fallbackUniforms = animatedPreset.frameUniforms(
            time: Float(phase), pulse: Float(pulse),
            aspect: Float(view.drawableSize.width / max(view.drawableSize.height, 1))
        )
        if shouldSeedInitialFeedback, let initialSeedPipeline {
            for target in [readTexture, writeTexture] {
                let seedDescriptor = reusablePassDescriptor()
                seedDescriptor.colorAttachments[0].texture = target
                seedDescriptor.colorAttachments[0].loadAction = .dontCare
                seedDescriptor.colorAttachments[0].storeAction = .store
                guard let seedEncoder = commandBuffer.makeRenderCommandEncoder(
                    descriptor: seedDescriptor
                ) else { continue }
                seedEncoder.setRenderPipelineState(initialSeedPipeline)
                seedEncoder.setFragmentBytes(
                    &fallbackUniforms,
                    length: MemoryLayout<ProjectMDFrameUniforms>.stride,
                    index: 0
                )
                seedEncoder.drawPrimitives(
                    type: .triangleStrip, vertexStart: 0, vertexCount: 4
                )
                seedEncoder.endEncoding()
            }
            diagnostics.record(event: "renderer.metal.feedback.seeded")
        }
        // MilkdropPreset::RenderFrame first copies the raw previous
        // attachment through CopyTexture(flipVertical: true) and exposes
        // that copy as mainTexture. Do this after the optional cold-start
        // seed so the first warp sees the initialized surface as projectM
        // does. Every per-pixel equation and textured custom shape consumes
        // this same orientation.
        guard let mainFlipPipeline = legacyCompositeFlipPipeline else {
            diagnostics.record(event: "renderer.metal.main_texture_flip.failed")
            return
        }
        if didSeedFeedbackFromOutgoing, let lastPresentedTexture {
            // Match projectM's MilkdropPreset::DrawInitialImage exactly:
            // the outgoing OutputTexture is copied without a flip into the
            // incoming preset's previous framebuffer. RenderFrame performs
            // the one required vertical flip immediately before warp.
            guard let blitEncoder = commandBuffer.makeBlitCommandEncoder() else {
                return
            }
            blitEncoder.copy(from: lastPresentedTexture, to: readTexture)
            blitEncoder.endEncoding()
        }
        encodeFlippedTextureCopy(
            commandBuffer: commandBuffer,
            source: readTexture,
            target: flippedMainTexture,
            pipeline: mainFlipPipeline,
            sampler: clampSamplerState
        )
        if frameCount == 0 {
            diagnostics.record(event: "renderer.fallback.uniforms", fields: [
                "timing": String(format: "%.6g,%.6g,%.6g,%.6g",
                    fallbackUniforms.timing.x, fallbackUniforms.timing.y,
                    fallbackUniforms.timing.z, fallbackUniforms.timing.w),
                "motion": String(format: "%.6g,%.6g,%.6g,%.6g",
                    fallbackUniforms.motion.x, fallbackUniforms.motion.y,
                    fallbackUniforms.motion.z, fallbackUniforms.motion.w),
                "pattern": String(format: "%.6g,%.6g,%.6g,%.6g",
                    fallbackUniforms.pattern.x, fallbackUniforms.pattern.y,
                    fallbackUniforms.pattern.z, fallbackUniforms.pattern.w),
                "tint": String(format: "%.6g,%.6g,%.6g,%.6g",
                    fallbackUniforms.tint.x, fallbackUniforms.tint.y,
                    fallbackUniforms.tint.z, fallbackUniforms.tint.w),
                "family": String(format: "%.6g,%.6g,%.6g,%.6g",
                    fallbackUniforms.family.x, fallbackUniforms.family.y,
                    fallbackUniforms.family.z, fallbackUniforms.family.w)
            ])
        }
        let sourceAudioParity = preset.sourceURL != nil
        var milkdropUniforms = animatedPreset.milkdropUniforms(
            time: Float(phase), bass: bassLevel, mid: midLevel,
            treble: trebleLevel, bassAtt: bassAttLevel, midAtt: midAttLevel,
            trebleAtt: trebleAttLevel, transition: subsetTransition, registers: frameRegisters,
            preserveProjectMAudio: sourceAudioParity
        )
        // Frame evaluation returns a value copy.  The source URL belongs to
        // the active preset identity, not to the per-frame scalar snapshot;
        // use the renderer's immutable preset here so an imported .milk
        // cannot fall through into a ProjectMD procedural family after its
        // first native frame evaluation.
        let hasSemanticProgram =
            !animatedPreset.projectMPerFrameInitSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !animatedPreset.projectMPerFrameSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !animatedPreset.projectMPerPixelSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !animatedPreset.warpShaderSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !animatedPreset.compositeShaderSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || animatedPreset.waveCodeSlots.contains { slot in
                    !slot.initSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || !slot.perFrameSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || !slot.perPointSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                || animatedPreset.shapeSlots.contains { slot in
                    !slot.initSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || !slot.perFrameSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
        let isSourceSemanticPreset = preset.sourceURL != nil || hasSemanticProgram
        // Imported .milk files must never be silently replaced by one of the
        // ProjectMD-only procedural fragments.  Even a source-light preset
        // still has projectM's feedback, mesh, waveform, and final-composite
        // semantics; keep those as the authoritative baseline.
        // The A/B switch controls ProjectMD's newer optional features; it
        // must not disable the projectM render graph for an imported source.
        // OpenGL baseline mode still evaluates the source's warp mesh,
        // custom waves/shapes, video echo, filters, and final composite.
        let usesSemanticWarp = useMilkdropSubset && isSourceSemanticPreset
        milkdropUniforms.renderContext = SIMD4<Float>(
            aspectX, aspectY, 1.0 / max(aspectX, 0.0001), 1.0 / max(aspectY, 0.0001)
        )
        if advancedFeaturesEnabled || isSourceSemanticPreset {
            waveFrameStates = Array(repeating: nil, count: 4)
            for index in 0..<4 {
                guard let slot = animatedPreset.waveCodeSlots[safe: index],
                      slot.enabled > 0.5 else {
                    continue
                }
                // projectM loads the per-frame evaluation variables for every
                // enabled custom wave, even when that wave has no own
                // per-frame equation.  That transfer refreshes q variables,
                // audio bands, frame/time values, and the wave defaults before
                // CustomWaveform.cpp evaluates its per-point code.  Restricting
                // this to waves with per-frame source leaves authored waves
                // reading a zero/stale q context and is the reason many
                // imported presets collapse to default geometry in Metal.
                waveFrameStates[index] = waveFrameStateEvaluator(
                    index, Float(phase), bassLevel, midLevel, trebleLevel,
                    bassAttLevel, midAttLevel, trebleAttLevel,
                    Float(max(frameRate, 1)), projectMFrameNumber
                )
                if waveFrameStates[index] == nil {
                    _ = waveFrameEvaluator(
                        index, Float(phase), bassLevel, midLevel, trebleLevel,
                        bassAttLevel, midAttLevel, trebleAttLevel,
                        Float(max(frameRate, 1)), projectMFrameNumber
                    )
                }
            }
        }
        let pixelTexture: MTLTexture?
        if usesSemanticWarp {
            pixelTexture = nil
        } else {
            pixelTexture = updatePixelEquationTexture(
                device: view.device!, preset: animatedPreset, time: Float(phase),
                bass: bassLevel, mid: midLevel, treble: trebleLevel,
                bassAtt: bassAttLevel, midAtt: midAttLevel, trebleAtt: trebleAttLevel,
                fps: Float(max(frameRate, 1)), frame: projectMFrameNumber,
                renderAspectX: aspectX, renderAspectY: aspectY
            )
        }
        let semanticMesh = usesSemanticWarp
            ? updatePerPixelMeshBuffer(
                device: view.device!, preset: animatedPreset, time: Float(phase),
                bass: bassLevel, mid: midLevel, treble: trebleLevel,
                bassAtt: bassAttLevel, midAtt: midAttLevel, trebleAtt: trebleAttLevel,
                fps: Float(max(frameRate, 1)), frame: projectMFrameNumber,
                aspectX: aspectX, aspectY: aspectY
            )
            : nil
        let waveformSamplesTexture = updateWaveformSamplesTexture(
            device: view.device!, preset: animatedPreset, time: Float(phase),
            bass: bassLevel, mid: midLevel, treble: trebleLevel,
            advancedFeaturesEnabled: advancedFeaturesEnabled,
            samples: waveformAnalysisSamples
        )
        let stereoWaveformTexture = updateStereoWaveformTexture(
            device: view.device!, samples: stereoWaveformAnalysisSamples
        )
        let waveformHistoryTexture = updateWaveformHistoryTexture(
            device: view.device!, samples: waveformAnalysisSamples
        )
        let spectrumTexture = updateSpectrumTexture(
            device: view.device!, samples: spectrumAnalysisSamples
        )
        let spectrumHistoryTexture = updateSpectrumHistoryTexture(
            device: view.device!, samples: spectrumAnalysisSamples
        )
        milkdropUniforms.textureInput = SIMD4<Float>(
            userTexture == nil ? 0 : 1,
            min(max(textureIntensity, 0), 1),
            // Imported projectM sources use the core semantic engine in both
            // A/B modes.  Native ProjectMD families continue to use this
            // channel as the optional-feature gate.
            (advancedFeaturesEnabled || isSourceSemanticPreset) ? 1 : 0,
            // This is a renderer-local audio modulation channel, not a
            // projectM expression result.  It is intentionally derived from
            // the already analyzed bands so no synthetic evaluator can leak
            // into the parity path.
            projectMDMetalAudioResponse((bassLevel + midLevel + trebleLevel) / 3)
        )
        // Standard .milk sources must stay on the source-semantic path. The
        // numbered procedural families are ProjectMD-native fixtures, not a
        // projectM/OpenGL interpretation of MilkDrop scalar fields. Keeping
        // this guard in the renderer makes the parity rule resilient to a
        // catalog fallback or an imported file containing an unrelated
        // style_mode key.
        let allowsDedicatedFamily = !isSourceSemanticPreset
        let usesParticleFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 4.5 && animatedPreset.styleMode < 5.5
        let usesTunnelFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 5.5
            && animatedPreset.styleMode < 6.5
        let usesPrimitiveFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 6.5
            && animatedPreset.styleMode < 7.5
        let usesVectorFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 7.5
            && animatedPreset.styleMode < 8.5
        let usesVolumetricFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 8.5
            && animatedPreset.styleMode < 9.5
        let usesPlasmaFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 9.5
            && animatedPreset.styleMode < 10.5
        let usesKaleidoscopeFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 10.5
            && animatedPreset.styleMode < 11.5
        let usesRibbonFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 11.5
            && animatedPreset.styleMode < 12.5
        let usesStarfieldFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 12.5
            && animatedPreset.styleMode < 13.5
        let usesFractalFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 14.5
            && animatedPreset.styleMode < 15.5
        let usesDepthMeshFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled && animatedPreset.styleMode >= 13.5
            && animatedPreset.styleMode < 14.5
        let usesWavecodeFeatureFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled
            && animatedPreset.styleMode >= 15.5 && animatedPreset.styleMode < 19.5
        let usesLiquidRibbonFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled
            && animatedPreset.styleMode >= 19.5 && animatedPreset.styleMode < 20.5
        let usesBatchStylesFamily = allowsDedicatedFamily && useMilkdropSubset && advancedFeaturesEnabled
            && animatedPreset.styleMode >= 20.5 && animatedPreset.styleMode < 40.5
        let usesDedicatedFamily = usesParticleFamily || usesTunnelFamily
            || usesPrimitiveFamily || usesVectorFamily || usesVolumetricFamily
            || usesPlasmaFamily || usesKaleidoscopeFamily || usesRibbonFamily
            || usesStarfieldFamily || usesFractalFamily || usesDepthMeshFamily
            || usesWavecodeFeatureFamily || usesLiquidRibbonFamily || usesBatchStylesFamily
        let hasEvaluatedShapes = animatedPreset.shapeSlots.contains {
            // Disabled MilkDrop shapes may still carry per-frame source in
            // the file.  Only an enabled slot is part of the visible graph.
            $0.geometry.x > 0.5
        }
        let hasCustomWaves = animatedPreset.waveCodeSlots.contains {
            $0.enabled > 0.5 && !$0.perPointSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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

        if usesSemanticWarp && hasRenderedWarp && milkdropUniforms.frameExtras.w > 0.0001,
           let motionVectorPipeline {
            drawMotionVectors(
                commandBuffer: commandBuffer,
                target: readTexture,
                warpCoordinates: motionVectorTexture,
                device: view.device!,
                uniforms: milkdropUniforms,
                pipeline: motionVectorPipeline
            )
        }

        if usesSemanticWarp {
            if let semanticMesh, let semanticWarpPipeline {
            let warpDescriptor = reusablePassDescriptor()
            warpDescriptor.colorAttachments[0].texture = writeTexture
            warpDescriptor.colorAttachments[0].loadAction = .clear
            warpDescriptor.colorAttachments[0].storeAction = .store
            warpDescriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            warpDescriptor.colorAttachments[1].texture = motionVectorTexture
            warpDescriptor.colorAttachments[1].loadAction = .clear
            warpDescriptor.colorAttachments[1].storeAction = .store
            warpDescriptor.colorAttachments[1].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            guard let warpEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: warpDescriptor) else {
                return
            }
            warpEncoder.setVertexBuffer(semanticMesh.vertex, offset: 0, index: 0)
            warpEncoder.setFragmentSamplerState(feedbackSampler, index: 0)
            if let dynamicWarpPipeline,
               let program = warpShaderProgram,
               shaderResourcesAreBindable(program) {
                warpEncoder.setRenderPipelineState(dynamicWarpPipeline)
                let resourceTextures: [Int: MTLTexture] = Dictionary(uniqueKeysWithValues: program.resources.compactMap { resource in
                    guard let texture = shaderTexture(for: resource, fallback: flippedMainTexture) else {
                        return nil
                    }
                    return (resource.textureIndex, texture)
                })
                for resource in program.resources {
                    if let texture = shaderTexture(for: resource, fallback: flippedMainTexture) {
                        warpEncoder.setFragmentTexture(texture, index: resource.textureIndex)
                    }
                    if let sampler = shaderSampler(for: resource) {
                        warpEncoder.setFragmentSamplerState(sampler, index: resource.metalSamplerIndex)
                    }
                }
                var dynamicUniforms = dynamicShaderUniforms(
                    milkdrop: milkdropUniforms,
                    time: Float(phase),
                    fps: Float(max(frameRate, 1)),
                    frame: projectMFrameNumber,
                    progress: transitionProgress,
                    textureSize: view.drawableSize,
                    resourceTextures: resourceTextures,
                    volume: Float(levelProvider.currentLevel),
                    preserveProjectMAudio: sourceAudioParity
                )
                warpEncoder.setVertexBytes(
                    &dynamicUniforms,
                    length: MemoryLayout<ProjectMDDynamicShaderUniforms>.stride,
                    index: 1
                )
                warpEncoder.setFragmentBytes(
                    &dynamicUniforms,
                    length: MemoryLayout<ProjectMDDynamicShaderUniforms>.stride,
                    index: 0
                )
            } else {
                warpEncoder.setRenderPipelineState(semanticWarpPipeline)
                warpEncoder.setFragmentTexture(flippedMainTexture, index: 0)
                warpEncoder.setVertexBytes(&milkdropUniforms,
                    length: MemoryLayout<ProjectMDMilkdropFrameUniforms>.stride, index: 1)
            }
            warpEncoder.drawIndexedPrimitives(
                type: .triangle, indexCount: semanticMesh.count,
                indexType: .uint32, indexBuffer: semanticMesh.index, indexBufferOffset: 0
            )
                warpEncoder.endEncoding()
                hasRenderedWarp = true
            } else {
                return
            }
        } else {
            let feedbackDescriptor = reusablePassDescriptor()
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
                feedbackEncoder.setFragmentTexture(pixelEquationTransformTexture ?? pixelTexture, index: 7)
                feedbackEncoder.setFragmentTexture(pixelEquationScaleTexture ?? pixelTexture, index: 8)
            }
            feedbackEncoder.setFragmentSamplerState(feedbackSampler, index: 0)
            if useMilkdropSubset {
                feedbackEncoder.setFragmentBytes(&milkdropUniforms,
                    length: MemoryLayout<ProjectMDMilkdropFrameUniforms>.stride, index: 0)
            } else {
                feedbackEncoder.setFragmentBytes(&fallbackUniforms,
                    length: MemoryLayout<ProjectMDFrameUniforms>.stride, index: 0)
            }
            feedbackEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            feedbackEncoder.endEncoding()
        }

        if usesSemanticWarp,
           let blurHorizontalPipeline,
           let blurVerticalPipeline,
           let blurSamplerState {
            drawBlurPasses(
                commandBuffer: commandBuffer,
                // projectM's BlurTexture::Update receives the previous
                // framebuffer attachment, while the freshly warped current
                // attachment is reserved for the later audio/shape and
                // final-composite stages. Preserve that source-role contract
                // instead of blurring the current write target.
                source: readTexture,
                device: view.device!,
                uniforms: milkdropUniforms,
                horizontalPipeline: blurHorizontalPipeline,
                verticalPipeline: blurVerticalPipeline,
                sampler: blurSamplerState
            )
        }

        // Imported projectM presets must not receive ProjectMD's procedural
        // radial-wave fallback.  Their wave target is needed only when the
        // source actually contributes a built-in waveform, custom wave, or
        // custom shape; otherwise the warped feedback surface is the source
        // for final composite.  Native ProjectMD fixtures retain the legacy
        // fullscreen waveform path.
        let hasBuiltInWaveform = milkdropUniforms.builtInWaveformGeometry > 0.5
        let shouldDrawWaveform = useMilkdropSubset
            && (hasEvaluatedShapes || hasCustomWaves || hasBuiltInWaveform
                || (!usesSemanticWarp && !usesDedicatedFamily))
        if loggedRoutePresetIdentifier != preset.identifier {
            loggedRoutePresetIdentifier = preset.identifier
            let route: String
            if dynamicCompositePipeline != nil {
                route = "translated-composite"
            } else if dynamicWarpPipeline != nil {
                route = "translated-warp"
            } else if usesBatchStylesFamily {
                route = "batch-styles"
            } else if usesLiquidRibbonFamily {
                route = "liquid-ribbon"
            } else if usesWavecodeFeatureFamily {
                route = "wavecode"
            } else if usesDepthMeshFamily {
                route = "depth-mesh"
            } else if usesFractalFamily {
                route = "fractal"
            } else if usesStarfieldFamily {
                route = "starfield"
            } else if usesRibbonFamily {
                route = "ribbon"
            } else if usesKaleidoscopeFamily {
                route = "kaleidoscope"
            } else if usesPlasmaFamily {
                route = "plasma"
            } else if usesVolumetricFamily {
                route = "volumetric"
            } else if usesVectorFamily {
                route = "vector"
            } else if usesPrimitiveFamily {
                route = "primitive"
            } else if usesTunnelFamily {
                route = "tunnel"
            } else if usesParticleFamily {
                route = "particle"
            } else if useMilkdropSubset {
                route = "milkdrop"
            } else {
                route = "feedback"
            }
            let shaderExecution: String
            if dynamicWarpPipeline != nil || dynamicCompositePipeline != nil {
                shaderExecution = "translated-runtime-bound"
            } else if (warpShaderProgram?.errorCount ?? 0) + (compositeShaderProgram?.errorCount ?? 0) > 0 {
                shaderExecution = "translation-unsupported-explicit-fallback"
            } else if warpShaderProgram?.status != .absent || compositeShaderProgram?.status != .absent {
                shaderExecution = "translated-pending-runtime-bind"
            } else {
                shaderExecution = "none"
            }
            diagnostics.record(event: "renderer.metal.route", fields: [
                "route": route,
                "style": String(format: "%.3f", animatedPreset.styleMode),
                "source_semantic": isSourceSemanticPreset ? "true" : "false",
                "dedicated": usesDedicatedFamily ? "true" : "false",
                "semantic_warp": usesSemanticWarp ? "true" : "false",
                "shader_warp_status": warpShaderProgram?.status.rawValue ?? "absent",
                "shader_composite_status": compositeShaderProgram?.status.rawValue ?? "absent",
                "shader_execution": shaderExecution,
                "waveform_pass": shouldDrawWaveform ? "true" : "false",
                "wave_mode": String(Int(animatedPreset.waveMode.rounded(.towardZero))),
                "builtin_waveform_geometry": milkdropUniforms.builtInWaveformGeometry > 0.5 ? "true" : "false",
                "custom_waves": hasCustomWaves ? "true" : "false",
                "evaluated_shapes": hasEvaluatedShapes ? "true" : "false",
                "shape0": String(format: "%.3g,%.3g,%.3g,%.3g",
                    animatedPreset.shapeSlots[safe: 0]?.geometry.x ?? 0,
                    animatedPreset.shapeSlots[safe: 0]?.geometry.y ?? 0,
                    animatedPreset.shapeSlots[safe: 0]?.geometry.z ?? 0,
                    animatedPreset.shapeSlots[safe: 0]?.geometry.w ?? 0),
                "wave": String(format: "%.3g,%.3g,%.3g,%.3g",
                    milkdropUniforms.wave.x, milkdropUniforms.wave.y,
                    milkdropUniforms.wave.z, milkdropUniforms.wave.w),
                "texture_input": String(format: "%.3g,%.3g,%.3g,%.3g",
                    milkdropUniforms.textureInput.x, milkdropUniforms.textureInput.y,
                    milkdropUniforms.textureInput.z, milkdropUniforms.textureInput.w),
                "transition_texture": transitionTexture == nil ? "false" : "true",
                "transition_progress": String(format: "%.3g", transitionProgress)
            ])
        }
        if usesSemanticWarp {
            // projectM's waveform/shape target is also the source for the
            // final composite.  Always seed it from the post-warp frame,
            // including presets with no authored wave or shape.  Without
            // this separate source texture the composite would sample and
            // render into writeTexture at the same time, which is undefined
            // on Metal and commonly collapses to a solid black frame.
            guard let blitEncoder = commandBuffer.makeBlitCommandEncoder() else {
                return
            }
            blitEncoder.copy(from: writeTexture, to: waveformTexture)
            blitEncoder.endEncoding()
        } else if shouldDrawWaveform, let waveformPipeline {
            let waveformDescriptor = reusablePassDescriptor()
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
            waveformEncoder.setFragmentTexture(pixelTexture ?? writeTexture, index: 3)
            waveformEncoder.setFragmentTexture(waveformHistoryTexture, index: 4)
            waveformEncoder.setFragmentTexture(stereoWaveformTexture, index: 5)
            waveformEncoder.setFragmentTexture(userTexture ?? pixelTexture ?? writeTexture, index: 6)
            waveformEncoder.setFragmentSamplerState(clampSamplerState, index: 0)
            waveformEncoder.setFragmentBytes(&milkdropUniforms,
                length: MemoryLayout<ProjectMDMilkdropFrameUniforms>.stride, index: 0)
            waveformEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            waveformEncoder.endEncoding()
        }

        // projectM's MilkdropPreset::RenderFrame order is part of the visual
        // contract: custom shapes are drawn onto the warped current frame,
        // then custom wavecode, then the built-in waveform.  Keep the same
        // order on the separate Metal source texture.  The previous order
        // drew the waveform first and let textured shapes overwrite it,
        // which changed feedback-driven presets and hid geometry.
        if useMilkdropSubset && hasEvaluatedShapes,
           let shapePipeline, let shapeAdditivePipeline {
            drawShapeGeometry(
                commandBuffer: commandBuffer,
                target: waveformTexture,
                device: view.device!,
                preset: animatedPreset,
                time: Float(phase),
                bass: bassLevel,
                mid: midLevel,
                treble: trebleLevel,
                userTexture: userTexture ?? flippedMainTexture,
                // projectM's custom-shape stage samples the explicit flipped
                // mainTexture copy. Never sample waveformTexture/writeTexture
                // while drawing into waveformTexture.
                textureEnabled: true,
                sampler: clampSamplerState,
                shapePipeline: shapePipeline,
                additivePipeline: shapeAdditivePipeline,
                shapeTextures: idleShapeTextures
            )
        }

        if useMilkdropSubset && hasCustomWaves,
           let shapePipeline, let shapeAdditivePipeline {
            drawCustomWaveGeometry(
                commandBuffer: commandBuffer,
                target: waveformTexture,
                device: view.device!,
                preset: animatedPreset,
                time: Float(phase),
                bass: bassLevel,
                mid: midLevel,
                treble: trebleLevel,
                bassAtt: bassAttLevel,
                midAtt: midAttLevel,
                trebleAtt: trebleAttLevel,
                stereoWaveformSamples: stereoWaveformAnalysisSamples,
                stereoSpectrumSamples: stereoSpectrumAnalysisSamples,
                sampler: clampSamplerState,
                shapePipeline: shapePipeline,
                additivePipeline: shapeAdditivePipeline
            )
        }

        if milkdropUniforms.builtInWaveformGeometry > 0.5,
           let shapePipeline, let shapeAdditivePipeline {
            drawBuiltInWaveGeometry(
                commandBuffer: commandBuffer,
                target: waveformTexture,
                device: view.device!,
                preset: animatedPreset,
                time: Float(phase),
                volume: min(max(levelProvider.currentLevel, 0), 1),
                aspectX: aspectX,
                aspectY: aspectY,
                stereoWaveformSamples: stereoWaveformAnalysisSamples,
                stereoSpectrumSamples: stereoSpectrumAnalysisSamples,
                sampler: clampSamplerState,
                shapePipeline: shapePipeline,
                additivePipeline: shapeAdditivePipeline
            )
        }

        if usesSemanticWarp {
            // projectM draws shapes and waveforms directly onto the current
            // framebuffer before final compositing. That post-geometry
            // framebuffer is also the next frame's temporal input after the
            // current/previous swap. Keep the Metal composite source split
            // for read/write safety, but write its completed image back to
            // the raw feedback surface so self-referential .milk presets
            // accumulate exactly as they do in OpenGL.
            guard let blitEncoder = commandBuffer.makeBlitCommandEncoder() else {
                return
            }
            blitEncoder.copy(from: waveformTexture, to: writeTexture)
            blitEncoder.endEncoding()
        }

        // projectM flips the post-warp/current attachment again before its
        // final composite and any authored comp_1 shader samples it.
        encodeFlippedTextureCopy(
            commandBuffer: commandBuffer,
            source: waveformTexture,
            target: flippedMainTexture,
            pipeline: mainFlipPipeline,
            sampler: clampSamplerState
        )

        // The semantic path mirrors projectM's final-composite stage.  The
        // waveform texture is the post-warp audio/shape source. The dedicated
        // composite target is display-only; writeTexture remains the raw
        // temporal feedback source after the ping-pong swap.
        if usesSemanticWarp {
            guard let compositeGeometry = updateCompositeGeometry(
                device: view.device!,
                viewport: view.drawableSize,
                aspectX: milkdropUniforms.renderContext.x,
                aspectY: milkdropUniforms.renderContext.y,
                time: Float(phase)
            ) else {
                diagnostics.record(event: "renderer.composite.geometry.failed")
                return
            }
            let usesLegacyComposite = compositeShaderProgram?.status == .absent
            let compositeTarget = usesLegacyComposite ? legacyCompositeTexture : readTexture
            let compositeDescriptor = reusablePassDescriptor()
            // projectM renders the final composite into the old previous
            // framebuffer. `readTexture` is that old previous target here;
            // `waveformTexture` already holds a copy of `writeTexture`, so
            // sampling the separate source avoids a Metal read/write hazard.
            // The next frame intentionally consumes the other surface: this
            // matches projectM's current/previous swap, where the raw warped
            // frame becomes temporal input while the composite is output.
            compositeDescriptor.colorAttachments[0].texture = compositeTarget
            compositeDescriptor.colorAttachments[0].loadAction = .clear
            compositeDescriptor.colorAttachments[0].storeAction = .store
            compositeDescriptor.colorAttachments[0].clearColor = MTLClearColor(
                red: 0, green: 0, blue: 0, alpha: 1
            )
            guard let compositeEncoder = commandBuffer.makeRenderCommandEncoder(
                descriptor: compositeDescriptor
            ) else {
                return
            }
            // VideoEcho consumes projectM's oriented mainTexture copy. The
            // raw ping-pong surface has framebuffer orientation and is only
            // the temporal source for the translated/semantic fallback.
            let compositeSource = usesLegacyComposite ? flippedMainTexture : writeTexture
            var parityDiagnosticFrame: ProjectMDParityDiagnosticFrame?
            compositeEncoder.setFragmentSamplerState(feedbackSampler, index: 0)
            if usesLegacyComposite, let legacyCompositePipeline {
                // A preset without comp_1 uses projectM's legacy fullscreen
                // VideoEcho/Filters path. It does not use FinalComposite's
                // 32x24 shader mesh; applying that mesh here was the source
                // of the broad wash and lost detail in marked presets.
                compositeEncoder.setRenderPipelineState(legacyCompositePipeline)
                compositeEncoder.setFragmentTexture(compositeSource, index: 0)
                compositeEncoder.setFragmentBytes(
                    &milkdropUniforms,
                    length: MemoryLayout<ProjectMDMilkdropFrameUniforms>.stride,
                    index: 0
                )
                // updateCompositeGeometry follows FinalComposite's x/y-up
                // interpolation, whose vertex colors are intentionally
                // arranged opposite to VideoEcho's four top-left ordered
                // corners. Legacy VideoEcho needs the original hue order,
                // not the composite mesh's display order.
                let shadeIndices = [
                    31,
                    0,
                    (24 - 1) * 32 + 31,
                    (24 - 1) * 32
                ]
                var shades = shadeIndices.map { compositeVertices[$0].color }
                compositeEncoder.setFragmentBytes(
                    &shades[0], length: MemoryLayout<SIMD4<Float>>.stride, index: 1
                )
                compositeEncoder.setFragmentBytes(
                    &shades[1], length: MemoryLayout<SIMD4<Float>>.stride, index: 2
                )
                compositeEncoder.setFragmentBytes(
                    &shades[2], length: MemoryLayout<SIMD4<Float>>.stride, index: 3
                )
                compositeEncoder.setFragmentBytes(
                    &shades[3], length: MemoryLayout<SIMD4<Float>>.stride, index: 4
                )
                compositeEncoder.drawPrimitives(
                    type: .triangleStrip, vertexStart: 0, vertexCount: 4
                )
            } else if let dynamicCompositePipeline,
               let program = compositeShaderProgram,
               shaderResourcesAreBindable(program) {
                // The translated entry point uses the same FinalComposite
                // mesh layout as the semantic Metal path.  Bind it before
                // issuing the shared indexed draw below; leaving buffer(0)
                // unset produces a valid pipeline with no rasterized output.
                compositeEncoder.setVertexBuffer(compositeGeometry.vertex, offset: 0, index: 0)
                compositeEncoder.setRenderPipelineState(dynamicCompositePipeline)
                let resourceTextures: [Int: MTLTexture] = Dictionary(uniqueKeysWithValues: program.resources.compactMap { resource in
                    // projectM exposes the post-warp attachment through its
                    // oriented mainTexture copy during FinalComposite. Keep
                    // graph-owned blur surfaces on their own pyramid while
                    // making sampler_main use that same boundary copy.
                    guard let texture = shaderTexture(for: resource, fallback: flippedMainTexture) else {
                        return nil
                    }
                    return (resource.textureIndex, texture)
                })
                for resource in program.resources {
                    if let texture = shaderTexture(for: resource, fallback: flippedMainTexture) {
                        compositeEncoder.setFragmentTexture(texture, index: resource.textureIndex)
                    }
                    if let sampler = shaderSampler(for: resource) {
                        compositeEncoder.setFragmentSamplerState(sampler, index: resource.metalSamplerIndex)
                    }
                }
                var dynamicUniforms = dynamicShaderUniforms(
                    milkdrop: milkdropUniforms,
                    time: Float(phase),
                    fps: Float(max(frameRate, 1)),
                    frame: projectMFrameNumber,
                    progress: transitionProgress,
                    textureSize: view.drawableSize,
                    resourceTextures: resourceTextures,
                    volume: Float(levelProvider.currentLevel),
                    preserveProjectMAudio: sourceAudioParity
                )
                compositeEncoder.setFragmentBytes(
                    &dynamicUniforms,
                    length: MemoryLayout<ProjectMDDynamicShaderUniforms>.stride,
                    index: 0
                )
                if parityDiagnosticFixtureMatches {
                    parityDiagnosticFrame = ProjectMDParityDiagnosticFrame(
                        program: program,
                        uniforms: dynamicUniforms,
                        resourceTextures: resourceTextures,
                        vertexBuffer: compositeGeometry.vertex,
                        indexBuffer: compositeGeometry.index,
                        indexCount: compositeGeometry.indexCount
                    )
                }
            } else if let semanticCompositePipeline {
                compositeEncoder.setVertexBuffer(compositeGeometry.vertex, offset: 0, index: 0)
                compositeEncoder.setRenderPipelineState(semanticCompositePipeline)
                compositeEncoder.setFragmentTexture(compositeSource, index: 0)
                compositeEncoder.setFragmentTexture(
                    blurTextures[safe: 1] ?? compositeSource, index: 1
                )
                compositeEncoder.setFragmentTexture(
                    blurTextures[safe: 3] ?? compositeSource, index: 2
                )
                compositeEncoder.setFragmentTexture(
                    blurTextures[safe: 5] ?? compositeSource, index: 3
                )
                compositeEncoder.setFragmentBytes(
                    &milkdropUniforms,
                    length: MemoryLayout<ProjectMDMilkdropFrameUniforms>.stride,
                    index: 0
                )
            } else {
                compositeEncoder.endEncoding()
                return
            }
            if !usesLegacyComposite {
                compositeEncoder.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: compositeGeometry.indexCount,
                    indexType: .uint32,
                    indexBuffer: compositeGeometry.index,
                    indexBufferOffset: 0
                )
            }
            compositeEncoder.endEncoding()
            if let parityDiagnosticFrame {
                encodeParityDiagnostics(
                    commandBuffer: commandBuffer,
                    device: view.device!,
                    frame: parityDiagnosticFrame,
                    viewport: SIMD2<Int>(
                        Int(view.drawableSize.width), Int(view.drawableSize.height)
                    ),
                    phase: Float(phase),
                    projectMFrame: Int(projectMFrameNumber.rounded())
                )
            }

        }

        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor = MTLClearColor(
            red: 0.01, green: 0.015, blue: 0.04, alpha: 1
        )
        guard let presentEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }
        presentEncoder.setRenderPipelineState(presentPipeline)
        // projectM's final composite renders into the old previous
        // framebuffer attachment. That attachment is `readTexture` here;
        // present it before the feedback indices are swapped for the next
        // frame. The non-semantic waveform path still presents its freshly
        // rendered write surface.
        let outputTexture = usesSemanticWarp
            ? (compositeShaderProgram?.status == .absent
                ? legacyCompositeTexture : readTexture)
            : (shouldDrawWaveform ? waveformTexture : writeTexture)
        // The present shader samples the newly rendered frame as `incoming`
        // and the held outgoing frame as `outgoing`.  Binding the transition
        // texture to both slots made a preset switch display the outgoing
        // frame until the transition disappeared, and could leave the
        // translated projectM path looking black when its first frame was
        // still being warmed up.
        presentEncoder.setFragmentTexture(outputTexture, index: 0)
        presentEncoder.setFragmentTexture(transitionTexture ?? outputTexture, index: 1)
        var currentTransitionProgress = transitionProgress
        presentEncoder.setFragmentBytes(&currentTransitionProgress,
            length: MemoryLayout<Float>.stride, index: 0)
        presentEncoder.setFragmentSamplerState(samplerState, index: 0)
        presentEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        presentEncoder.endEncoding()
        encodeParityProductionReadback(commandBuffer: commandBuffer, texture: outputTexture)
        lastPresentedTexture = outputTexture
        lastPresentedWasSemantic = usesSemanticWarp

        let qualificationFrame = frameCount + 1
        let cpuEncodeMilliseconds = (CACurrentMediaTime() - frameStart) * 1000.0
        let qualificationPreset = preset.identifier
        let qualificationThermalState = lastThermalState
        let qualificationMemory = lastMemoryFootprintMegabytes
        let qualificationIntervalMilliseconds = frameInterval * 1000.0
        let qualificationWidth = Int(view.drawableSize.width)
        let qualificationHeight = Int(view.drawableSize.height)
        let qualificationTargetFPS = frameRate
        commandBuffer.addCompletedHandler { [weak self] completedBuffer in
            guard let self else { return }
            let gpuMilliseconds: Double?
            if completedBuffer.gpuStartTime > 0, completedBuffer.gpuEndTime >= completedBuffer.gpuStartTime {
                gpuMilliseconds = (completedBuffer.gpuEndTime - completedBuffer.gpuStartTime) * 1000.0
            } else {
                gpuMilliseconds = nil
            }
            if let gpuMilliseconds, qualificationFrame % 15 == 0 {
                self.renderStats.updateGPUTime(gpuMilliseconds)
            }
            self.qualificationRecorder.record(
                frame: qualificationFrame,
                preset: qualificationPreset,
                timestamp: CACurrentMediaTime(),
                frameIntervalMilliseconds: qualificationIntervalMilliseconds,
                cpuEncodeMilliseconds: cpuEncodeMilliseconds,
                gpuMilliseconds: gpuMilliseconds,
                targetFPS: qualificationTargetFPS,
                thermalState: qualificationThermalState,
                memoryFootprintMegabytes: qualificationMemory,
                drawableWidth: qualificationWidth,
                drawableHeight: qualificationHeight,
                commandStatus: projectMDCommandStatusName(completedBuffer.status)
            )
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()
        if transitionTexture != nil {
            transitionProgress = min(transitionProgress
                    + 1.0 / Float(max(frameRate, 1)) / 1.5, 1.0)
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
        if coldStartFallbackFramesRemaining > 0 {
            coldStartFallbackFramesRemaining -= 1
            if coldStartFallbackFramesRemaining == 0,
               let pendingColdStartPreset {
                self.pendingColdStartPreset = nil
                diagnostics.record(event: "renderer.metal.cold_start.handoff", fields: [
                    "preset": pendingColdStartPreset.identifier
                ])
                updatePreset(pendingColdStartPreset)
            }
        }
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
                    droppedFrames: dropped,
                    thermalState: qualificationThermalState,
                    memoryFootprintMegabytes: qualificationMemory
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

    private func drawCustomWaveGeometry(
        commandBuffer: MTLCommandBuffer,
        target: MTLTexture,
        device: MTLDevice,
        preset: ProjectMDPreset,
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float,
        bassAtt: Float,
        midAtt: Float,
        trebleAtt: Float,
        stereoWaveformSamples: [Float],
        stereoSpectrumSamples: [Float],
        sampler: MTLSamplerState,
        shapePipeline: MTLRenderPipelineState,
        additivePipeline: MTLRenderPipelineState
    ) {
        customWaveDrawCommands.removeAll(keepingCapacity: true)
        customWaveUploadVertices.removeAll(keepingCapacity: true)

        let inverseAspectX = 1.0 / max(
            target.height > target.width ? Float(target.width) / Float(target.height) : 1.0,
            0.0001
        )
        let inverseAspectY = 1.0 / max(
            target.width > target.height ? Float(target.height) / Float(target.width) : 1.0,
            0.0001
        )

        func colorModulo(_ value: Float) -> Float {
            let modulus: Float = 256.0 / 255.0
            let remainder = value.truncatingRemainder(dividingBy: modulus)
            return remainder >= 0 ? remainder : remainder + modulus
        }

        for index in 0..<4 {
            guard let slot = preset.waveCodeSlots[safe: index],
                  slot.enabled > 0.5,
                  !slot.perPointSource.isEmpty else {
                continue
            }
            let frameState = waveFrameStates[safe: index] ?? nil
            let spectrumMode = (frameState?.spectrum ?? slot.spectrum) > 0.5
            let additive = (frameState?.additive ?? slot.additive) > 0.5
            let source = spectrumMode ? stereoSpectrumSamples : stereoWaveformSamples
            let maxSampleCount = spectrumMode ? 512 : 480
            let sourceSampleCount = source.count / 2
            let separation = Int((frameState?.separation ?? slot.separation).rounded())
            let preFramePointCount = min(
                max(Int((frameState?.samples ?? slot.samples).rounded()), 1),
                maxSampleCount
            ) - separation
            guard preFramePointCount > 1 || (frameState?.dots ?? slot.dots) > 0.5 else {
                continue
            }
            // CustomWaveform.cpp subtracts sep only for its pre-frame guard;
            // after per-frame code runs, the authoritative sample count is
            // min(maxSampleCount, samples).  Separation affects the two PCM
            // offsets and the spectrum sampling stride, not the final point
            // count. Subtracting it here shortened every marked waveform and
            // changed the authored per-point phase.
            let pointCount = min(
                max(Int((frameState?.samples ?? slot.samples).rounded()), 1),
                maxSampleCount
            )
            guard pointCount > 1 else { continue }

            let offset1 = spectrumMode
                ? 0
                : (maxSampleCount - pointCount) / 2 - separation / 2
            let offset2 = spectrumMode
                ? 0
                : (maxSampleCount - pointCount) / 2 + separation / 2
            let sampleScale = (frameState?.scaling ?? slot.scaling) * preset.waveScale
                * (spectrumMode ? 0.15 : 0.004)
            let smoothingMix1 = pow(max(frameState?.smoothing ?? slot.smoothing, 0) * 0.98, 0.5)
            let smoothingMix2 = 1.0 - smoothingMix1
            func sourceValue(_ sample: Int, channel: Int) -> Float {
                guard sourceSampleCount > 0 else { return 0 }
                let clampedSample = min(max(sample, 0), sourceSampleCount - 1)
                return source[clampedSample * 2 + min(max(channel, 0), 1)]
            }
            let sourceTimeScale = spectrumMode
                ? Float(maxSampleCount - separation) / Float(pointCount)
                : 1.0
            if customWaveInputLeft.count < pointCount {
                customWaveInputLeft.reserveCapacity(pointCount)
                customWaveInputRight.reserveCapacity(pointCount)
            }
            customWaveInputLeft.removeAll(keepingCapacity: true)
            customWaveInputRight.removeAll(keepingCapacity: true)
            customWaveInputLeft.append(sourceValue(offset1, channel: 0))
            customWaveInputRight.append(sourceValue(offset2, channel: 1))
            if pointCount > 1 {
                for sampleIndex in 1..<pointCount {
                    let sourceIndex = Int(Float(sampleIndex) * sourceTimeScale)
                    let left = sourceValue(sourceIndex + offset1, channel: 0)
                    let right = sourceValue(sourceIndex + offset2, channel: 1)
                    customWaveInputLeft.append(left * smoothingMix2
                        + customWaveInputLeft[sampleIndex - 1] * smoothingMix1)
                    customWaveInputRight.append(right * smoothingMix2
                        + customWaveInputRight[sampleIndex - 1] * smoothingMix1)
                }
                for sampleIndex in stride(from: pointCount - 2, through: 0, by: -1) {
                    customWaveInputLeft[sampleIndex] = customWaveInputLeft[sampleIndex] * smoothingMix2
                        + customWaveInputLeft[sampleIndex + 1] * smoothingMix1
                    customWaveInputRight[sampleIndex] = customWaveInputRight[sampleIndex] * smoothingMix2
                        + customWaveInputRight[sampleIndex + 1] * smoothingMix1
                }
            }
            for sampleIndex in 0..<pointCount {
                customWaveInputLeft[sampleIndex] *= sampleScale
                customWaveInputRight[sampleIndex] *= sampleScale
            }

            customWaveInputPoints.removeAll(keepingCapacity: true)
            customWaveSmoothedPoints.removeAll(keepingCapacity: true)
            customWaveInputPoints.reserveCapacity(pointCount)
            customWaveSmoothedPoints.reserveCapacity(pointCount * 2)
            for pointIndex in 0..<pointCount {
                customWavePointSamples[pointIndex] = Float(pointIndex) / Float(pointCount - 1)
            }
            let batchEvaluated = wavePointsEvaluator(
                index, pointCount, customWavePointSamples, customWaveInputLeft,
                customWaveInputRight, time, bass, mid, treble,
                bassAtt, midAtt, trebleAtt, &customWavePointEvaluations
            )
            for pointIndex in 0..<pointCount {
                let point: ProjectMDWavePointEvaluation
                if batchEvaluated {
                    point = customWavePointEvaluations[pointIndex]
                } else {
                    point = wavePointEvaluator(
                        index, pointIndex, pointCount, customWavePointSamples[pointIndex],
                        customWaveInputLeft[pointIndex], customWaveInputRight[pointIndex],
                        time, bass, mid, treble, bassAtt, midAtt, trebleAtt
                    )
                }
                let pointPosition = point.position
                let pointColor = point.color
                guard pointPosition.x.isFinite, pointPosition.y.isFinite,
                      pointColor.x.isFinite, pointColor.y.isFinite,
                      pointColor.z.isFinite, pointColor.w.isFinite else { continue }
                let color = simd_clamp(
                    SIMD4<Float>(
                        colorModulo(pointColor.x), colorModulo(pointColor.y),
                        colorModulo(pointColor.z), colorModulo(pointColor.w)
                    ),
                    SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1)
                )
                guard color.w > 0.001 else { continue }
                customWaveInputPoints.append(ProjectMDShapeGeometryVertex(
                    position: SIMD2<Float>(
                        (pointPosition.x * 2 - 1) * inverseAspectX,
                        (1 - pointPosition.y * 2) * inverseAspectY
                    ),
                    color: color,
                    uv: pointPosition,
                    textureEnabled: 0
                ))
            }
            guard customWaveInputPoints.count > 1 else { continue }

            // Exact projectM CustomWaveform::SmoothWave topology: every
            // input point is followed by a four-point weighted interpolant,
            // while the last source point is emitted once.
            let c1: Float = -0.15
            let c2: Float = 1.15
            let c3: Float = 1.15
            let c4: Float = -0.15
            let inverseSum: Float = 1.0 / (c1 + c2 + c3 + c4)
            var below = 0
            var above2 = 1
            for inputIndex in 0..<(customWaveInputPoints.count - 1) {
                let above = above2
                above2 = min(customWaveInputPoints.count - 1, inputIndex + 2)
                let input = customWaveInputPoints[inputIndex]
                customWaveSmoothedPoints.append(input)
                var smoothed = input
                smoothed.position = (
                    customWaveInputPoints[below].position * c1
                        + input.position * c2
                        + customWaveInputPoints[above].position * c3
                        + customWaveInputPoints[above2].position * c4
                ) * inverseSum
                customWaveSmoothedPoints.append(smoothed)
                below = inputIndex
            }
            customWaveSmoothedPoints.append(customWaveInputPoints[customWaveInputPoints.count - 1])

            let start = customWaveUploadVertices.count
            customWaveUploadVertices.append(contentsOf: customWaveSmoothedPoints)
            let count = customWaveUploadVertices.count - start
            guard count > 1 else { continue }
            customWaveDrawCommands.append(ProjectMDWaveDrawCommand(
                start: start, count: count,
                dots: (frameState?.dots ?? slot.dots) > 0.5,
                thick: (frameState?.thick ?? slot.thick) > 0.5,
                additive: additive
            ))
        }

        guard !customWaveUploadVertices.isEmpty else {
            return
        }
        let byteCount = customWaveUploadVertices.count * MemoryLayout<ProjectMDShapeGeometryVertex>.stride
        if customWaveVertexBuffer == nil || customWaveVertexCapacity < byteCount {
            customWaveVertexCapacity = max(byteCount, 64 * 1024)
            customWaveVertexBuffer = device.makeBuffer(length: customWaveVertexCapacity, options: .storageModeShared)
        }
        guard let customWaveVertexBuffer else { return }
        customWaveUploadVertices.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            customWaveVertexBuffer.contents().copyMemory(from: baseAddress, byteCount: byteCount)
        }

        let descriptor = reusablePassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].loadAction = .load
        descriptor.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        encoder.setFragmentTexture(target, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        var uniforms = SIMD4<Float>(repeating: 0)

        let incrementX = 1.0 / max(Float(target.width), 1)
        let incrementY = 1.0 / max(Float(target.height), 1)
        func draw(_ command: ProjectMDWaveDrawCommand) {
            encoder.setRenderPipelineState(command.additive ? additivePipeline : shapePipeline)
            encoder.setVertexBuffer(customWaveVertexBuffer, offset: 0, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
            let iterationCount = command.thick && !command.dots ? 4 : 1
            let primitive: MTLPrimitiveType = command.dots ? .point : .lineStrip
            for iteration in 0..<iterationCount {
                let vertexOffset: SIMD2<Float>
                switch iteration {
                case 1: vertexOffset = SIMD2<Float>(incrementX, 0)
                case 2: vertexOffset = SIMD2<Float>(incrementX, incrementY)
                case 3: vertexOffset = SIMD2<Float>(0, incrementY)
                default: vertexOffset = .zero
                }
                var offsetUniform = SIMD4<Float>(
                    vertexOffset.x, vertexOffset.y, 0,
                    command.thick ? 2 : 1
                )
                encoder.setVertexBytes(
                    &offsetUniform, length: MemoryLayout<SIMD4<Float>>.stride, index: 2
                )
                encoder.drawPrimitives(
                    type: primitive,
                    vertexStart: command.start,
                    vertexCount: command.count
                )
            }
        }
        for command in customWaveDrawCommands {
            draw(command)
        }
        encoder.endEncoding()
    }

    /// Emit projectM 4.1.7's built-in waveform modes as line geometry.  The
    /// fullscreen waveform shader remains responsible for custom wavecode
    /// and shape compositing, but the sixteen upstream built-in modes use the
    /// same sample windows, mystery-parameter handling, aspect correction,
    /// smoothing kernel, clipping, and thick/dot expansion as the OpenGL
    /// reference.  Keeping this CPU plan separate also makes it possible to
    /// compare vertices without involving a rasterizer.
    private func drawBuiltInWaveGeometry(
        commandBuffer: MTLCommandBuffer,
        target: MTLTexture,
        device: MTLDevice,
        preset: ProjectMDPreset,
        time: Float,
        volume: Float,
        aspectX: Float,
        aspectY: Float,
        stereoWaveformSamples: [Float],
        stereoSpectrumSamples: [Float],
        sampler: MTLSamplerState,
        shapePipeline: MTLRenderPipelineState,
        additivePipeline: MTLRenderPipelineState
    ) {
        let mode = min(max(Int(preset.waveMode.rounded(.towardZero)), 0), 15)
        let waveformCount = 480
        let spectrumCount = 512
        let sourceSamples = mode == 8 ? stereoSpectrumSamples : stereoWaveformSamples
        let sourceCount = mode == 8 ? spectrumCount : waveformCount

        func sourceValue(_ sample: Int, _ channel: Int) -> Float {
            guard sample >= 0, sample < sourceCount else { return 0 }
            let offset = sample * 2 + min(max(channel, 0), 1)
            guard offset < sourceSamples.count else { return 0 }
            return sourceSamples[offset]
        }

        // WaveformMath::GetVertices first applies the same IIR smoothing to
        // every mode, with 512 storage slots and only 480 valid waveform
        // samples.  Do this in reusable storage to avoid a frame allocation.
        for index in 0..<builtinWaveInputLeft.count {
            builtinWaveInputLeft[index] = 0
            builtinWaveInputRight[index] = 0
        }
        let scale = preset.waveScale / 128.0
        let smoothing = preset.waveSmoothing
        let mix1 = scale * (1.0 - smoothing)
        let mix2 = smoothing
        builtinWaveInputLeft[0] = sourceValue(0, 0) * scale
        builtinWaveInputRight[0] = sourceValue(0, 1) * scale
        for index in 1..<builtinWaveInputLeft.count {
            let rawLeft = sourceValue(index, 0)
            let rawRight = sourceValue(index, 1)
            builtinWaveInputLeft[index] = rawLeft * mix1 + builtinWaveInputLeft[index - 1] * mix2
            builtinWaveInputRight[index] = rawRight * mix1 + builtinWaveInputRight[index - 1] * mix2
        }

        var mystery = preset.waveMystery
        if mode == 0 || mode == 1 || mode == 4,
           mystery < -1.0 || mystery > 1.0 {
            mystery = mystery * 0.5 + 0.5
            mystery -= floor(mystery)
            mystery = abs(mystery)
            mystery = mystery * 2.0 - 1.0
        }
        let waveX = preset.waveX * 2.0 - 1.0
        let waveY = preset.waveY * 2.0 - 1.0
        let width = max(target.width, 1)

        func append(_ x: Float, _ y: Float, into vertices: inout [ProjectMDShapeGeometryVertex], color: SIMD4<Float>) {
            guard x.isFinite, y.isFinite else { return }
            vertices.append(ProjectMDShapeGeometryVertex(
                position: SIMD2<Float>(x, y), color: color,
                uv: SIMD2<Float>(0.5, 0.5), textureEnabled: 0
            ))
        }

        var alpha = preset.waveAlpha
        switch mode {
        case 2:
            alpha *= width <= 256 ? 0.07 : width <= 512 ? 0.09 : width <= 1024 ? 0.11 : width <= 2048 ? 0.13 : 0.15
        case 3:
            alpha *= width <= 256 ? 0.075 : width <= 512 ? 0.15 : width <= 1024 ? 0.22 : width <= 2048 ? 0.33 : 0.44
            alpha *= 1.3 * pow(max(volume, 0), 2)
        default:
            break
        }
        if preset.modWaveAlphaByVolume > 0.5 {
            if volume <= preset.modWaveAlphaStart {
                alpha = 0
            } else if volume >= preset.modWaveAlphaEnd {
                alpha = preset.waveAlpha
            } else {
                let denominator = max(preset.modWaveAlphaEnd - preset.modWaveAlphaStart, 0.0001)
                alpha = preset.waveAlpha * (volume - preset.modWaveAlphaStart) / denominator
            }
        }
        alpha = min(max(alpha, 0), 1)
        var red = preset.tint.x
        var green = preset.tint.y
        var blue = preset.tint.z
        if preset.maximizeWaveColor > 0.5 {
            let maximum = max(red, max(green, blue))
            if maximum > 0.01 {
                red /= maximum
                green /= maximum
                blue /= maximum
            }
        }
        let color = simd_clamp(
            SIMD4<Float>(red, green, blue, alpha),
            SIMD4<Float>(repeating: 0), SIMD4<Float>(repeating: 1)
        )
        guard color.w > 0.0001 else { return }

        builtinWaveInputVertices.removeAll(keepingCapacity: true)
        builtinWaveSmoothedVertices.removeAll(keepingCapacity: true)
        builtinWaveSegments.removeAll(keepingCapacity: true)
        builtinWaveDrawRanges.removeAll(keepingCapacity: true)
        let count: Int
        var closesLoop = false

        func lineGeometry(_ angle: Float, lineCount: Int) -> (edgeX: Float, edgeY: Float, distanceX: Float, distanceY: Float, perpetualX: Float, perpetualY: Float, sampleOffset: Int) {
            var distanceX = cos(angle)
            var distanceY = sin(angle)
            var edgeX = [
                waveX * cos(angle + 1.57) - distanceX * 3.0,
                waveX * cos(angle + 1.57) + distanceX * 3.0
            ]
            var edgeY = [
                waveX * sin(angle + 1.57) - distanceY * 3.0,
                waveX * sin(angle + 1.57) + distanceY * 3.0
            ]
            for side in 0..<2 {
                for boundary in 0..<4 {
                    var clipped = false
                    var t: Float = 0
                    switch boundary {
                    case 0 where edgeX[side] > 1.1:
                        t = (1.1 - edgeX[1 - side]) / max(edgeX[side] - edgeX[1 - side], 0.0001); clipped = true
                    case 1 where edgeX[side] < -1.1:
                        t = (-1.1 - edgeX[1 - side]) / min(edgeX[side] - edgeX[1 - side], -0.0001); clipped = true
                    case 2 where edgeY[side] > 1.1:
                        t = (1.1 - edgeY[1 - side]) / max(edgeY[side] - edgeY[1 - side], 0.0001); clipped = true
                    case 3 where edgeY[side] < -1.1:
                        t = (-1.1 - edgeY[1 - side]) / min(edgeY[side] - edgeY[1 - side], -0.0001); clipped = true
                    default:
                        break
                    }
                    if clipped {
                        let diffX = edgeX[side] - edgeX[1 - side]
                        let diffY = edgeY[side] - edgeY[1 - side]
                        edgeX[side] = edgeX[1 - side] + diffX * t
                        edgeY[side] = edgeY[1 - side] + diffY * t
                    }
                }
            }
            distanceX = (edgeX[1] - edgeX[0]) / Float(max(lineCount, 1))
            distanceY = (edgeY[1] - edgeY[0]) / Float(max(lineCount, 1))
            let clippedAngle = atan2(distanceY, distanceX)
            return (
                edgeX[0], edgeY[0], distanceX, distanceY,
                cos(clippedAngle + 1.57), sin(clippedAngle + 1.57),
                (waveformCount - lineCount) / 2
            )
        }

        switch mode {
        case 0:
            count = waveformCount / 2
            closesLoop = true
            let sampleOffset = (waveformCount - count) / 2
            for index in 0..<count {
                var radius = 0.5 + 0.4 * builtinWaveInputRight[index + sampleOffset] + mystery
                let angle = Float(index) / Float(count) * 6.28 + time * 0.2
                if index < count / 10 {
                    var mix = Float(index) / (Float(count) * 0.1)
                    mix = 0.5 - 0.5 * cos(mix * 3.1416)
                    let radius2 = 0.5 + 0.4 * builtinWaveInputRight[index + count + sampleOffset] + mystery
                    radius = radius2 * (1 - mix) + radius * mix
                }
                append(radius * cos(angle) * aspectY + waveX, radius * sin(angle) * aspectX + waveY, into: &builtinWaveInputVertices, color: color)
            }
        case 1:
            count = waveformCount / 2
            closesLoop = true
            for index in 0..<count {
                let radius = 0.53 + 0.43 * builtinWaveInputRight[index] + mystery
                let angle = builtinWaveInputLeft[index + 32] * 1.57 + time * 2.3
                append(radius * cos(angle) * aspectY + waveX, radius * sin(angle) * aspectX + waveY, into: &builtinWaveInputVertices, color: color)
            }
        case 2, 3:
            count = waveformCount
            for index in 0..<count {
                append(builtinWaveInputRight[index] * aspectY + waveX, builtinWaveInputLeft[index + 32] * aspectX + waveY, into: &builtinWaveInputVertices, color: color)
            }
        case 4:
            count = min(waveformCount, width / 3)
            let sampleOffset = (waveformCount - count) / 2
            let w1 = 0.45 + 0.5 * (mystery * 0.5 + 0.5)
            let w2 = 1.0 - w1
            for index in 0..<count {
                var x = -1.0 + 2.0 * Float(index) / Float(count) + waveX
                var y = builtinWaveInputLeft[index + sampleOffset] * 0.47 + waveY
                x += builtinWaveInputRight[index + 25 + sampleOffset] * 0.44
                if index > 1 {
                    x = x * w2 + w1 * (builtinWaveInputVertices[index - 1].position.x * 2 - builtinWaveInputVertices[index - 2].position.x)
                    y = y * w2 + w1 * (builtinWaveInputVertices[index - 1].position.y * 2 - builtinWaveInputVertices[index - 2].position.y)
                }
                append(x, y, into: &builtinWaveInputVertices, color: color)
            }
        case 5:
            count = waveformCount
            let cosineRotation = cos(time * 0.3)
            let sineRotation = sin(time * 0.3)
            for index in 0..<count {
                let x0 = builtinWaveInputRight[index] * builtinWaveInputLeft[index + 32]
                    + builtinWaveInputLeft[index] * builtinWaveInputRight[index + 32]
                let y0 = builtinWaveInputRight[index] * builtinWaveInputRight[index]
                    - builtinWaveInputLeft[index + 32] * builtinWaveInputLeft[index + 32]
                append((x0 * cosineRotation - y0 * sineRotation) * aspectY + waveX,
                       (x0 * sineRotation + y0 * cosineRotation) * aspectX + waveY,
                       into: &builtinWaveInputVertices, color: color)
            }
        case 6, 9, 10:
            count = min(waveformCount / 2, width / 3)
            let line: (edgeX: Float, edgeY: Float, distanceX: Float, distanceY: Float, perpetualX: Float, perpetualY: Float, sampleOffset: Int)
            switch mode {
            case 10: line = lineGeometry(-0.75 + mystery * 3.15, lineCount: count)
            default: line = lineGeometry(1.57 * mystery, lineCount: count)
            }
            for index in 0..<count {
                let left = builtinWaveInputLeft[index + line.sampleOffset]
                let amplitude: Float = mode == 9 || mode == 10 ? 0.35 : 0.25
                let x = line.edgeX + line.distanceX * Float(index) + line.perpetualX * amplitude * left
                let y = line.edgeY + line.distanceY * Float(index) + line.perpetualY * amplitude * left
                append(x, y, into: &builtinWaveInputVertices, color: color)
            }
        case 7:
            count = min(waveformCount / 2, width / 3)
            let line = lineGeometry(1.57 * mystery, lineCount: count)
            let separation = pow(waveY * 0.5 + 0.5, 2)
            let firstStart = builtinWaveInputVertices.count
            for index in 0..<count {
                let sample = builtinWaveInputLeft[index + line.sampleOffset]
                append(
                    line.edgeX + line.distanceX * Float(index)
                        + line.perpetualX * (0.25 * sample + separation),
                    line.edgeY + line.distanceY * Float(index)
                        + line.perpetualY * (0.25 * sample + separation),
                    into: &builtinWaveInputVertices, color: color
                )
            }
            let firstEnd = builtinWaveInputVertices.count
            let secondStart = firstEnd
            for index in 0..<count {
                let sample = builtinWaveInputRight[index + line.sampleOffset]
                append(
                    line.edgeX + line.distanceX * Float(index)
                        + line.perpetualX * (0.25 * sample - separation),
                    line.edgeY + line.distanceY * Float(index)
                        + line.perpetualY * (0.25 * sample - separation),
                    into: &builtinWaveInputVertices, color: color
                )
            }
            let secondEnd = builtinWaveInputVertices.count
            builtinWaveSegments.append(ProjectMDBuiltInWaveSegment(
                range: firstStart..<firstEnd, closesLoop: false
            ))
            builtinWaveSegments.append(ProjectMDBuiltInWaveSegment(
                range: secondStart..<secondEnd, closesLoop: false
            ))
        case 11:
            count = min(waveformCount / 2, width / 3)
            let line = lineGeometry(1.57, lineCount: count)
            let firstStart = builtinWaveInputVertices.count
            for index in 0..<count {
                let sample = builtinWaveInputLeft[index + line.sampleOffset]
                append(
                    line.edgeX - 0.45 + line.distanceX * Float(index)
                        + line.perpetualX * 0.35 * sample,
                    line.edgeY + line.distanceY * Float(index)
                        + line.perpetualY * 0.35 * sample,
                    into: &builtinWaveInputVertices, color: color
                )
            }
            let firstEnd = builtinWaveInputVertices.count
            let secondStart = firstEnd
            for index in 0..<count {
                let sample = builtinWaveInputRight[index + line.sampleOffset]
                append(
                    line.edgeX + 0.45 + line.distanceX * Float(index)
                        + line.perpetualX * 0.35 * sample,
                    line.edgeY + line.distanceY * Float(index)
                        + line.perpetualY * 0.35 * sample,
                    into: &builtinWaveInputVertices, color: color
                )
            }
            let secondEnd = builtinWaveInputVertices.count
            builtinWaveSegments.append(ProjectMDBuiltInWaveSegment(
                range: firstStart..<firstEnd, closesLoop: false
            ))
            builtinWaveSegments.append(ProjectMDBuiltInWaveSegment(
                range: secondStart..<secondEnd, closesLoop: false
            ))
        case 8:
            count = 256
            let line = lineGeometry(1.57 * mystery, lineCount: count)
            for index in 0..<count {
                let sum = builtinWaveInputLeft[index * 2] + builtinWaveInputLeft[index * 2 + 1]
                let value = sum > 0 ? 0.1 * log(sum) : -20
                append(line.edgeX + line.distanceX * Float(index) + line.perpetualX * value,
                       line.edgeY + line.distanceY * Float(index) + line.perpetualY * value,
                       into: &builtinWaveInputVertices, color: color)
            }
        case 12:
            count = waveformCount / 2
            for index in 0..<count {
                let alphaOffset = preset.modWaveAlphaByVolume > 0.5 ? alpha : preset.waveAlpha
                let radius = 0.63 + 0.23 * builtinWaveInputRight[index] + mystery
                let angle = builtinWaveInputLeft[index + 32] * 0.9 + time * 3.3
                append(radius * cos(angle + alphaOffset) * aspectY + waveX,
                       radius * sin(angle) * aspectX + waveY,
                       into: &builtinWaveInputVertices, color: color)
            }
        case 13, 14:
            count = waveformCount / 2
            closesLoop = true
            let sampleOffset = (waveformCount - count) / 2
            let inverted = 1.0 / Float(max(count - 1, 1))
            for index in 0..<count {
                var radius = mode == 13
                    ? 0.7 + 0.4 * builtinWaveInputRight[index + sampleOffset] + mystery
                    : 0.7 + 0.7 * builtinWaveInputRight[index + sampleOffset] + mystery
                let angleBase = Float(index) * inverted * 6.28 + time * 0.2
                if Float(index) < Float(count) / max(radius, 0.001) {
                    var mix = Float(index) / (Float(count) * 0.1)
                    mix = mode == 13
                        ? 0.5 - 0.5 * cos(mix * 3.1416)
                        : 0.7 - 0.7 * cos(mix * 3.1416)
                    let radius2 = mode == 13
                        ? 0.5 + 0.4 * builtinWaveInputRight[index + count - sampleOffset] + mystery
                        : 0.7 + 0.7 * builtinWaveInputRight[index + count - sampleOffset] + mystery
                    radius = mode == 13
                        ? radius2 * (1 - mix) + radius * mix
                        : radius2 * (1 - mix) + radius * mix * 0.25
                }
                if mode == 13 {
                    append(radius * cos(angleBase) * aspectY + waveX,
                           radius * sin(angleBase) * aspectX + waveY,
                           into: &builtinWaveInputVertices, color: color)
                } else {
                    append(radius * cos(angleBase * 3.1416) * aspectY / 1.5 - waveX,
                           radius * sin(angleBase - time / 3.0) * aspectX / 1.5 - waveY,
                           into: &builtinWaveInputVertices, color: color)
                }
            }
        case 15:
            count = waveformCount / 2
            for index in 0..<count {
                let angle = builtinWaveInputLeft[index + 32] * 1.57 + time * 2.0
                let safeAngle = abs(angle) < 0.0001 ? (angle < 0 ? -0.0001 : 0.0001) : angle
                append(cos(time) / 2.0 + cos(angle * 2.0 + tan(time / safeAngle)),
                       sin(time) * 2.0 * sin(angle * 3.14) * aspectX / 2.8 + waveY,
                       into: &builtinWaveInputVertices, color: color)
            }
        default:
            count = 0
        }

        guard builtinWaveInputVertices.count > 1 else { return }
        if builtinWaveSegments.isEmpty {
            builtinWaveSegments.append(ProjectMDBuiltInWaveSegment(
                range: 0..<builtinWaveInputVertices.count,
                closesLoop: closesLoop
            ))
        }
        // WaveformMath::SmoothWave's exact four-point kernel.
        let c1: Float = -0.15
        let c2: Float = 1.15
        let c3: Float = 1.15
        let c4: Float = -0.15
        let inverseSum: Float = 1.0 / (c1 + c2 + c3 + c4)
        for segment in builtinWaveSegments {
            let rawStart = segment.range.lowerBound
            let rawEnd = segment.range.upperBound
            guard rawEnd - rawStart > 1 else { continue }
            let smoothedStart = builtinWaveSmoothedVertices.count
            var below = rawStart
            var above2 = min(rawEnd - 1, rawStart + 1)
            for index in rawStart..<(rawEnd - 1) {
                let above = above2
                above2 = min(rawEnd - 1, index + 2)
                builtinWaveSmoothedVertices.append(builtinWaveInputVertices[index])
                var interpolated = builtinWaveInputVertices[index]
                interpolated.position = (
                    builtinWaveInputVertices[below].position * c1
                        + builtinWaveInputVertices[index].position * c2
                        + builtinWaveInputVertices[above].position * c3
                        + builtinWaveInputVertices[above2].position * c4
                ) * inverseSum
                builtinWaveSmoothedVertices.append(interpolated)
                below = index
            }
            builtinWaveSmoothedVertices.append(builtinWaveInputVertices[rawEnd - 1])
            if segment.closesLoop,
               let first = builtinWaveSmoothedVertices[safe: smoothedStart] {
                builtinWaveSmoothedVertices.append(first)
            }
            builtinWaveDrawRanges.append(ProjectMDWaveDrawRange(
                start: smoothedStart,
                count: builtinWaveSmoothedVertices.count - smoothedStart,
                dots: preset.waveDots > 0.5,
                thick: preset.waveThick > 0.5
            ))
        }

        builtinWaveUploadVertices.removeAll(keepingCapacity: true)
        builtinWaveUploadVertices.append(contentsOf: builtinWaveSmoothedVertices)
        let byteCount = builtinWaveUploadVertices.count * MemoryLayout<ProjectMDShapeGeometryVertex>.stride
        if customWaveVertexBuffer == nil || customWaveVertexCapacity < byteCount {
            customWaveVertexCapacity = max(byteCount, 64 * 1024)
            customWaveVertexBuffer = device.makeBuffer(length: customWaveVertexCapacity, options: .storageModeShared)
        }
        guard let customWaveVertexBuffer else { return }
        builtinWaveUploadVertices.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            customWaveVertexBuffer.contents().copyMemory(from: baseAddress, byteCount: byteCount)
        }

        let descriptor = reusablePassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].loadAction = .load
        descriptor.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        encoder.setVertexBuffer(customWaveVertexBuffer, offset: 0, index: 0)
        encoder.setFragmentTexture(target, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        var textureUniforms = SIMD4<Float>(repeating: 0)
        encoder.setFragmentBytes(&textureUniforms, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
        encoder.setVertexBytes(
            &textureUniforms, length: MemoryLayout<SIMD4<Float>>.stride, index: 2
        )
        let primitive: MTLPrimitiveType = preset.waveDots > 0.5 ? .point : .lineStrip
        let incrementX = 2.0 / Float(max(target.width, 1))
        let incrementY = 2.0 / Float(max(target.height, 1))
        encoder.setRenderPipelineState(preset.waveAdditive > 0.5 ? additivePipeline : shapePipeline)
        for range in builtinWaveDrawRanges {
            let iterations = range.thick || range.dots ? 4 : 1
            for iteration in 0..<iterations {
                let offset: SIMD2<Float>
                switch iteration {
                case 1: offset = SIMD2<Float>(incrementX, 0)
                case 2: offset = SIMD2<Float>(incrementX, incrementY)
                case 3: offset = SIMD2<Float>(0, incrementY)
                default: offset = .zero
                }
                var vertexOffset = SIMD4<Float>(
                    offset.x, offset.y, 0,
                    1
                )
                encoder.setVertexBytes(&vertexOffset, length: MemoryLayout<SIMD4<Float>>.stride, index: 2)
                encoder.drawPrimitives(
                    type: primitive,
                    vertexStart: range.start,
                    vertexCount: range.count
                )
            }
        }
        encoder.endEncoding()
    }

    private static func compositeSquishToCenter(_ value: Float, exponent: Float) -> Float {
        if value > 0.5 {
            return pow(value * 2.0 - 1.0, exponent) * 0.5 + 0.5
        }
        return (1.0 - pow(1.0 - value * 2.0, exponent)) * 0.5
    }

    private func updateCompositeGeometry(
        device: MTLDevice,
        viewport: CGSize,
        aspectX: Float,
        aspectY: Float,
        time: Float
    ) -> (vertex: MTLBuffer, index: MTLBuffer, indexCount: Int)? {
        let gridWidth = 32
        let gridHeight = 24
        let viewportSize = SIMD2<Int>(
            max(Int(viewport.width.rounded()), 1),
            max(Int(viewport.height.rounded()), 1)
        )
        let needsGeometry = compositeVertices.count != gridWidth * gridHeight
            || compositeViewport != viewportSize
            || abs(compositeAspect.x - aspectX) > 0.00001
            || abs(compositeAspect.y - aspectY) > 0.00001
            || compositeVertexBuffer == nil
            || compositeIndexBuffer == nil

        if needsGeometry {
            let emptyVertex = ProjectMDCompositeVertex(
                position: SIMD2<Float>(repeating: 0),
                color: SIMD4<Float>(repeating: 1),
                textureUV: SIMD2<Float>(repeating: 0),
                radiusAngle: SIMD2<Float>(repeating: 0)
            )
            compositeVertices = [ProjectMDCompositeVertex](
                repeating: emptyVertex, count: gridWidth * gridHeight
            )
            compositeIndices.removeAll(keepingCapacity: true)
            compositeIndices.reserveCapacity((gridWidth - 2) * (gridHeight - 2) * 6)

            let halfTexelWidth = 0.5 / Float(viewportSize.x)
            let halfTexelHeight = 0.5 / Float(viewportSize.y)
            let dividedByX = 1.0 / Float(gridWidth - 2)
            let dividedByY = 1.0 / Float(gridHeight - 2)
            let pi = Float.pi
            let aspectMagnitude = max(sqrt(aspectX * aspectX + aspectY * aspectY), 0.0001)

            for gridY in 0..<gridHeight {
                let gridY2 = gridY - gridY / (gridHeight / 2)
                let v = Self.compositeSquishToCenter(
                    Float(gridY2) * dividedByY, exponent: 3.0
                )
                let sy = -(v * 2.0 - 1.0)
                for gridX in 0..<gridWidth {
                    let gridX2 = gridX - gridX / (gridWidth / 2)
                    let u = Self.compositeSquishToCenter(
                        Float(gridX2) * dividedByX, exponent: 3.0
                    )
                    let sx = u * 2.0 - 1.0
                    let px = (u * 2.0 - 1.0) * aspectX
                    let py = (v * 2.0 - 1.0) * aspectY
                    let radius = sqrt(px * px + py * py) / aspectMagnitude
                    var angle = atan2(py, px)
                    if angle < 0 { angle += 2.0 * pi }

                    if gridX == gridWidth / 2 - 1 {
                        if gridY < gridHeight / 2 - 1 {
                            angle = pi * 1.5
                        } else if gridY == gridHeight / 2 - 1 {
                            angle = pi * 1.25
                        } else if gridY == gridHeight / 2 {
                            angle = pi * 0.75
                        } else {
                            angle = pi * 0.5
                        }
                    } else if gridX == gridWidth / 2 {
                        if gridY < gridHeight / 2 - 1 {
                            angle = pi * 1.5
                        } else if gridY == gridHeight / 2 - 1 {
                            angle = pi * 1.75
                        } else if gridY == gridHeight / 2 {
                            angle = pi * 0.25
                        } else {
                            angle = pi * 0.5
                        }
                    } else if gridY == gridHeight / 2 - 1 {
                        angle = gridX < gridWidth / 2 - 1 ? pi : pi * 2.0
                    } else if gridY == gridHeight / 2 {
                        angle = gridX < gridWidth / 2 - 1 ? pi : 0
                    }

                    compositeVertices[gridX + gridY * gridWidth] = ProjectMDCompositeVertex(
                        position: SIMD2<Float>(sx, sy),
                        color: SIMD4<Float>(repeating: 1),
                        textureUV: SIMD2<Float>(u + halfTexelWidth, v + halfTexelHeight),
                        radiusAngle: SIMD2<Float>(radius, angle)
                    )
                }
            }

            for gridY in 0..<(gridHeight - 1) {
                if gridY == gridHeight / 2 - 1 { continue }
                for gridX in 0..<(gridWidth - 1) {
                    if gridX == gridWidth / 2 - 1 { continue }
                    let leftHalf = gridX < gridWidth / 2
                    let topHalf = gridY < gridHeight / 2
                    let centerFour = gridX == gridWidth / 2 && gridY == gridHeight / 2
                    let topFirst = ((leftHalf ? 1 : 0) + (topHalf ? 1 : 0)
                        + (centerFour ? 1 : 0)) % 2 == 1
                    if topFirst {
                        compositeIndices.append(UInt32(gridY * gridWidth + gridX))
                        compositeIndices.append(UInt32(gridY * gridWidth + gridX + 1))
                        compositeIndices.append(UInt32((gridY + 1) * gridWidth + gridX + 1))
                        compositeIndices.append(UInt32((gridY + 1) * gridWidth + gridX + 1))
                        compositeIndices.append(UInt32((gridY + 1) * gridWidth + gridX))
                        compositeIndices.append(UInt32(gridY * gridWidth + gridX))
                    } else {
                        compositeIndices.append(UInt32((gridY + 1) * gridWidth + gridX))
                        compositeIndices.append(UInt32(gridY * gridWidth + gridX))
                        compositeIndices.append(UInt32(gridY * gridWidth + gridX + 1))
                        compositeIndices.append(UInt32(gridY * gridWidth + gridX + 1))
                        compositeIndices.append(UInt32((gridY + 1) * gridWidth + gridX + 1))
                        compositeIndices.append(UInt32((gridY + 1) * gridWidth + gridX))
                    }
                }
            }

            let vertexBytes = compositeVertices.count * MemoryLayout<ProjectMDCompositeVertex>.stride
            let indexBytes = compositeIndices.count * MemoryLayout<UInt32>.stride
            guard let vertexBuffer = device.makeBuffer(length: vertexBytes, options: .storageModeShared),
                  let indexBuffer = device.makeBuffer(length: indexBytes, options: .storageModeShared) else {
                compositeVertexBuffer = nil
                compositeIndexBuffer = nil
                return nil
            }
            compositeVertexBuffer = vertexBuffer
            compositeIndexBuffer = indexBuffer
            compositeIndices.withUnsafeBytes { rawBuffer in
                guard let baseAddress = rawBuffer.baseAddress else { return }
                indexBuffer.contents().copyMemory(from: baseAddress, byteCount: indexBytes)
            }
            compositeViewport = viewportSize
            compositeAspect = SIMD2<Float>(aspectX, aspectY)
        }

        let hue0 = SIMD3<Float>(
            0.6 + 0.3 * sin(time * 30.0 * 0.0143 + 3.0 + compositeHueOffsets.z),
            0.6 + 0.3 * sin(time * 30.0 * 0.0107 + 1.0 + compositeHueOffsets.x),
            0.6 + 0.3 * sin(time * 30.0 * 0.0129 + 6.0 + compositeHueOffsets.y)
        )
        let hue1 = SIMD3<Float>(
            0.6 + 0.3 * sin(time * 30.0 * 0.0143 + 24.0 + compositeHueOffsets.z),
            0.6 + 0.3 * sin(time * 30.0 * 0.0107 + 14.0 + compositeHueOffsets.x),
            0.6 + 0.3 * sin(time * 30.0 * 0.0129 + 15.0 + compositeHueOffsets.y)
        )
        let hue2 = SIMD3<Float>(
            0.6 + 0.3 * sin(time * 30.0 * 0.0143 + 45.0 + compositeHueOffsets.z),
            0.6 + 0.3 * sin(time * 30.0 * 0.0107 + 27.0 + compositeHueOffsets.x),
            0.6 + 0.3 * sin(time * 30.0 * 0.0129 + 24.0 + compositeHueOffsets.y)
        )
        let hue3 = SIMD3<Float>(
            0.6 + 0.3 * sin(time * 30.0 * 0.0143 + 66.0 + compositeHueOffsets.z),
            0.6 + 0.3 * sin(time * 30.0 * 0.0107 + 40.0 + compositeHueOffsets.x),
            0.6 + 0.3 * sin(time * 30.0 * 0.0129 + 33.0 + compositeHueOffsets.y)
        )
        // Match projectM's FinalComposite::ApplyHueShaderColors exactly:
        // normalize each corner by its brightest channel, then bias the
        // result into the 0.5...1.0 range.  Leaving out that final bias
        // makes the Metal composite substantially darker than OpenGL and
        // changes the feedback decay balance for every preset.
        let normalizedShade: (SIMD3<Float>) -> SIMD3<Float> = { hue in
            let maximum = max(max(hue.x, hue.y), hue.z)
            return hue / maximum * 0.5 + SIMD3<Float>(repeating: 0.5)
        }
        let shade0 = normalizedShade(hue0)
        let shade1 = normalizedShade(hue1)
        let shade2 = normalizedShade(hue2)
        let shade3 = normalizedShade(hue3)
        for index in compositeVertices.indices {
            let x = compositeVertices[index].position.x * 0.5 + 0.5
            let y = compositeVertices[index].position.y * 0.5 + 0.5
            let color = shade0 * (x * y)
                + shade1 * ((1.0 - x) * y)
                + shade2 * (x * (1.0 - y))
                + shade3 * ((1.0 - x) * (1.0 - y))
            compositeVertices[index].color = SIMD4<Float>(color, 1)
        }
        guard let vertexBuffer = compositeVertexBuffer,
              let indexBuffer = compositeIndexBuffer else { return nil }
        let vertexBytes = compositeVertices.count * MemoryLayout<ProjectMDCompositeVertex>.stride
        compositeVertices.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            vertexBuffer.contents().copyMemory(from: baseAddress, byteCount: vertexBytes)
        }
        return (vertexBuffer, indexBuffer, compositeIndices.count)
    }

    private func drawBlurPasses(
        commandBuffer: MTLCommandBuffer,
        source: MTLTexture,
        device: MTLDevice,
        uniforms: ProjectMDMilkdropFrameUniforms,
        horizontalPipeline: MTLRenderPipelineState,
        verticalPipeline: MTLRenderPipelineState,
        sampler: MTLSamplerState
    ) {
        guard blurTextures.count == 6 else { return }

        var min0 = uniforms.blur1.x
        var min1 = uniforms.blur2.x
        var min2 = uniforms.blur3.x
        var max0 = uniforms.blur1.y
        var max1 = uniforms.blur2.y
        var max2 = uniforms.blur3.y

        func widen(_ minimum: inout Float, _ maximum: inout Float) {
            if maximum - minimum < 0.1 {
                let center = (minimum + maximum) * 0.5
                minimum = center - 0.05
                maximum = center + 0.05
            }
        }
        widen(&min0, &max0)
        max1 = min(max0, max1)
        min1 = max(min0, min1)
        widen(&min1, &max1)
        max2 = min(max1, max2)
        min2 = max(min1, min2)
        widen(&min2, &max2)

        let scale0 = 1.0 / max(max0 - min0, 0.1)
        let bias0 = -min0 * scale0
        let tempMin1 = (min1 - min0) / max(max0 - min0, 0.1)
        let tempMax1 = (max1 - min0) / max(max0 - min0, 0.1)
        let scale1 = 1.0 / max(tempMax1 - tempMin1, 0.1)
        let bias1 = -tempMin1 * scale1
        let tempMin2 = (min2 - min1) / max(max1 - min1, 0.1)
        let tempMax2 = (max2 - min1) / max(max1 - min1, 0.1)
        let scale2 = 1.0 / max(tempMax2 - tempMin2, 0.1)
        let bias2 = -tempMin2 * scale2

        var horizontalWeights = SIMD4<Float>(
            4.0 + 3.8, 3.5 + 2.9, 1.9 + 1.2, 0.7 + 0.3
        )
        var horizontalDistances = SIMD4<Float>(
            2.0 * 3.8 / horizontalWeights.x,
            2.0 + 2.0 * 2.9 / horizontalWeights.y,
            4.0 + 2.0 * 1.2 / horizontalWeights.z,
            6.0 + 2.0 * 0.3 / horizontalWeights.w
        )
        let horizontalWeightDivisor = 0.5 / (
            horizontalWeights.x + horizontalWeights.y
                + horizontalWeights.z + horizontalWeights.w
        )
        let verticalWeights = SIMD4<Float>(
            4.0 + 3.8 + 3.5 + 2.9,
            1.9 + 1.2 + 0.7 + 0.3,
            2.0 * ((3.5 + 2.9) / (4.0 + 3.8 + 3.5 + 2.9)),
            2.0 * ((0.7 + 0.3) / (1.9 + 1.2 + 0.7 + 0.3))
        )
        let verticalWeightDivisor = 1.0 / ((
            verticalWeights.x + verticalWeights.y
        ) * 2.0)

        var currentSource = source
        for pass in 0..<6 {
            let target = blurTextures[pass]
            let descriptor = reusablePassDescriptor()
            descriptor.colorAttachments[0].texture = target
            descriptor.colorAttachments[0].loadAction = .dontCare
            descriptor.colorAttachments[0].storeAction = .store
            guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
                return
            }
            // projectM changes glViewport for every pyramid level. Metal
            // does not inherit that OpenGL state, so make the target-sized
            // viewport explicit for each blur framebuffer.
            encoder.setViewport(MTLViewport(
                originX: 0,
                originY: 0,
                width: Double(target.width),
                height: Double(target.height),
                znear: 0,
                zfar: 1
            ))
            encoder.setRenderPipelineState(pass.isMultiple(of: 2)
                ? horizontalPipeline : verticalPipeline)
            encoder.setFragmentTexture(currentSource, index: 0)
            encoder.setFragmentSamplerState(sampler, index: 0)

            var sourceInfo = SIMD4<Float>(
                Float(currentSource.width), Float(currentSource.height),
                1.0 / Float(max(currentSource.width, 1)),
                1.0 / Float(max(currentSource.height, 1))
            )
            encoder.setFragmentBytes(
                &sourceInfo, length: MemoryLayout<SIMD4<Float>>.stride, index: 0
            )

            let level = pass / 2
            if pass.isMultiple(of: 2) {
                let scale = level == 0 ? scale0 : (level == 1 ? scale1 : scale2)
                let bias = level == 0 ? bias0 : (level == 1 ? bias1 : bias2)
                var scaleBiasDiv = SIMD4<Float>(
                    scale, bias, horizontalWeightDivisor, 0
                )
                var options = SIMD4<Float>(pass == 0 ? 1 : 0, 0, 0, 0)
                encoder.setFragmentBytes(
                    &horizontalWeights, length: MemoryLayout<SIMD4<Float>>.stride, index: 1
                )
                encoder.setFragmentBytes(
                    &horizontalDistances, length: MemoryLayout<SIMD4<Float>>.stride, index: 2
                )
                encoder.setFragmentBytes(
                    &scaleBiasDiv, length: MemoryLayout<SIMD4<Float>>.stride, index: 3
                )
                encoder.setFragmentBytes(
                    &options, length: MemoryLayout<SIMD4<Float>>.stride, index: 4
                )
            } else {
                var weightsAndDistances = verticalWeights
                let edgeDarken = pass == 1
                    ? min(max(uniforms.blur1.z, 0), 1) : 0
                var options = SIMD4<Float>(
                    verticalWeightDivisor,
                    pass == 1 ? 1.0 - edgeDarken : 1.0,
                    pass == 1 ? edgeDarken : 0.0,
                    pass == 1 ? 5.0 : 5.0
                )
                encoder.setFragmentBytes(
                    &weightsAndDistances,
                    length: MemoryLayout<SIMD4<Float>>.stride,
                    index: 1
                )
                encoder.setFragmentBytes(
                    &options, length: MemoryLayout<SIMD4<Float>>.stride, index: 2
                )
            }
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
            currentSource = target
        }
    }

    private func encodeFlippedTextureCopy(
        commandBuffer: MTLCommandBuffer,
        source: MTLTexture,
        target: MTLTexture,
        pipeline: MTLRenderPipelineState,
        sampler: MTLSamplerState
    ) {
        let descriptor = reusablePassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].loadAction = .dontCare
        descriptor.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(source, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
    }

    private func drawMotionVectors(
        commandBuffer: MTLCommandBuffer,
        target: MTLTexture,
        warpCoordinates: MTLTexture,
        device: MTLDevice,
        uniforms: ProjectMDMilkdropFrameUniforms,
        pipeline: MTLRenderPipelineState
    ) {
        var countX = min(max(Int(uniforms.motionVectors.x.rounded(.towardZero)), 0), 64)
        var countY = min(max(Int(uniforms.motionVectors.y.rounded(.towardZero)), 0), 48)
        guard countX > 0, countY > 0 else { return }

        var divertX = uniforms.motionVectors.x - Float(countX)
        var divertY = uniforms.motionVectors.y - Float(countY)
        if uniforms.motionVectors.x > 64 {
            countX = 64
            divertX = 0
        }
        if uniforms.motionVectors.y > 48 {
            countY = 48
            divertY = 0
        }
        divertX = min(max(divertX, 0), 1)
        divertY = min(max(divertY, 0), 1)

        let inverseWidth = 1.25 / Float(max(target.width, 1))
        let inverseHeight = 1.25 / Float(max(target.height, 1))
        let minimumLength = sqrt(inverseWidth * inverseWidth + inverseHeight * inverseHeight)
        let divertX2 = uniforms.motionVectors.z
        let divertY2 = uniforms.motionVectors.w

        motionVectorVertices.removeAll(keepingCapacity: true)
        motionVectorVertices.reserveCapacity(countX * countY * 2)
        for y in 0..<countY {
            let denominatorY = Float(countY) + divertY + 0.25 - 1.0
            let posY = (Float(y) + 0.25) / max(denominatorY, 0.0001) - divertY2
            guard posY > 0.0001, posY < 0.9999 else { continue }
            for x in 0..<countX {
                let denominatorX = Float(countX) + divertX + 0.25 - 1.0
                let posX = (Float(x) + 0.25) / max(denominatorX, 0.0001) + divertX2
                guard posX > 0.0001, posX < 0.9999 else { continue }
                let index = Int32(motionVectorVertices.count)
                motionVectorVertices.append(ProjectMDMotionVectorVertex(
                    position: SIMD2<Float>(posX, posY), index: index
                ))
                motionVectorVertices.append(ProjectMDMotionVectorVertex(
                    position: SIMD2<Float>(posX, posY), index: index + 1
                ))
            }
        }
        guard !motionVectorVertices.isEmpty else { return }

        let byteCount = motionVectorVertices.count * MemoryLayout<ProjectMDMotionVectorVertex>.stride
        if motionVectorVertexBuffer == nil || motionVectorVertexCapacity < byteCount {
            motionVectorVertexCapacity = max(byteCount, 16 * 1024)
            motionVectorVertexBuffer = device.makeBuffer(
                length: motionVectorVertexCapacity, options: .storageModeShared
            )
        }
        guard let motionVectorVertexBuffer else { return }
        motionVectorVertices.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            motionVectorVertexBuffer.contents().copyMemory(from: baseAddress, byteCount: byteCount)
        }

        let descriptor = reusablePassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].loadAction = .load
        descriptor.colorAttachments[0].storeAction = .store
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(motionVectorVertexBuffer, offset: 0, index: 0)
        encoder.setVertexTexture(warpCoordinates, index: 0)
        encoder.setVertexSamplerState(samplerState, index: 0)
        var motionParameters = SIMD4<Float>(
            uniforms.motionVectorColor.x, minimumLength, 0, 0
        )
        var motionColor = SIMD4<Float>(
            uniforms.motionVectorColor.y,
            uniforms.motionVectorColor.z,
            uniforms.motionVectorColor.w,
            uniforms.frameExtras.w
        )
        encoder.setVertexBytes(
            &motionParameters, length: MemoryLayout<SIMD4<Float>>.stride, index: 1
        )
        encoder.setVertexBytes(
            &motionColor, length: MemoryLayout<SIMD4<Float>>.stride, index: 2
        )
        encoder.drawPrimitives(
            type: .line, vertexStart: 0, vertexCount: motionVectorVertices.count
        )
        encoder.endEncoding()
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
        additivePipeline: MTLRenderPipelineState,
        shapeTextures: [String: MTLTexture]
    ) {
        shapeUploadVertices.removeAll(keepingCapacity: true)
        shapeDrawCommands.removeAll(keepingCapacity: true)
        let aspectX = Float(target.height) / max(Float(target.width), 1)
        var evaluatedInstances = 0
        var acceptedInstances = 0
        var minimumRadius = Float.greatestFiniteMagnitude
        var maximumRadius: Float = 0
        var minimumX = Float.greatestFiniteMagnitude
        var maximumX = -Float.greatestFiniteMagnitude
        var minimumY = Float.greatestFiniteMagnitude
        var maximumY = -Float.greatestFiniteMagnitude

        func colorModulo(_ value: Float) -> Float {
            let modulus: Float = 256.0 / 255.0
            let remainder = value.truncatingRemainder(dividingBy: modulus)
            return min(max(remainder >= 0 ? remainder : remainder + modulus, 0), 1)
        }

        func moduloColor(_ color: SIMD4<Float>) -> SIMD4<Float> {
            SIMD4<Float>(
                colorModulo(color.x), colorModulo(color.y),
                colorModulo(color.z), colorModulo(color.w)
            )
        }

        func appendShape(
            index: Int,
            enabled: Float,
            sidesValue: Float,
            baseX: Float,
            baseY: Float,
            baseRadius: Float,
            instanceCount: Float,
            color: SIMD4<Float>,
            color2: SIMD4<Float>,
            border: SIMD4<Float>,
            angle: Float,
            textureAngle: Float,
            textureZoom: Float,
            textured: Float,
            thick: Float,
            additive: Bool
        ) {
            guard enabled > 0.5 else { return }
            let authoredCount = Int(instanceCount.rounded())
            let count = min(max(authoredCount, 1), Self.shapeInstanceBudget)
            let sourcePresent = preset.shapeSlots[safe: index]?.initSource.isEmpty == false
                || preset.shapeSlots[safe: index]?.perFrameSource.isEmpty == false
                || preset.shapeInitSources[safe: index]?.isEmpty == false
                || preset.shapePerFrameSources[safe: index]?.isEmpty == false
            let radius = max(baseRadius, 0.001)
            for instance in 0..<count {
                evaluatedInstances += 1
                let evaluated = sourcePresent
                    ? shapeEvaluator(
                        index, instance, count, time, bass, mid, treble,
                        bass, mid, treble, 1
                    )
                    : ProjectMDShapeEvaluation(
                        x: baseX, y: baseY, radius: radius, angle: angle,
                        textureAngle: textureAngle, textureZoom: textureZoom,
                        sides: sidesValue, textured: textured, additive: additive ? 1 : 0,
                        thick: thick, color: color, color2: color2, border: border
                    )
                // projectM leaves clipping to the rasterizer.  Do not clamp
                // or discard an evaluated shape merely because its center is
                // outside normalized coordinates; large shapes and animated
                // projections are intentionally allowed to cross the edge.
                guard evaluated.x.isFinite, evaluated.y.isFinite,
                      evaluated.radius.isFinite, evaluated.color.w > 0.001 else { continue }
                acceptedInstances += 1
                minimumRadius = min(minimumRadius, abs(evaluated.radius))
                maximumRadius = max(maximumRadius, abs(evaluated.radius))
                minimumX = min(minimumX, evaluated.x)
                maximumX = max(maximumX, evaluated.x)
                minimumY = min(minimumY, evaluated.y)
                maximumY = max(maximumY, evaluated.y)
                let centerX = evaluated.x
                let centerY = evaluated.y
                // CustomShape.cpp uses the authored radius directly.  Its
                // X coordinate receives renderContext.aspectY while Y stays
                // unscaled; the radius is already in clip-space units.
                let instanceRadius = max(abs(evaluated.radius), 0.001)
                let center = SIMD2<Float>(centerX * 2 - 1, 1 - centerY * 2)
                let radiusX = instanceRadius * aspectX
                let radiusY = instanceRadius
                let centerColor = moduloColor(evaluated.color)
                let rimColor = moduloColor(evaluated.color2)
                let borderColor = moduloColor(evaluated.border)
                let shapeAngle = evaluated.angle
                let textureScale = max(abs(evaluated.textureZoom), 0.01)
                let shapeAdditive = evaluated.additive > 0.5
                let shapeTextured = evaluated.textured > 0.5
                let shapeThick = evaluated.thick > 0.5
                let evaluatedSides = min(max(Int(evaluated.sides.rounded()), 3), 100)
                let textureEnabledValue: Float = shapeTextured ? 1 : 0
                let fillStart = shapeUploadVertices.count
                var borderEdges: [(
                    p0: SIMD2<Float>, p1: SIMD2<Float>,
                    uv0: SIMD2<Float>, uv1: SIMD2<Float>
                )] = []
                borderEdges.reserveCapacity(evaluatedSides)

                for side in 0..<evaluatedSides {
                    // projectM starts polygon corners at pi/4, matching the
                    // legacy OpenGL custom-shape renderer.
                    let startAngle = Float(side) / Float(evaluatedSides) * 2 * Float.pi
                        + shapeAngle + Float.pi * 0.25
                    let endAngle = Float(side + 1) / Float(evaluatedSides) * 2 * Float.pi
                        + shapeAngle + Float.pi * 0.25
                    let p0 = center + SIMD2<Float>(cos(startAngle) * radiusX, sin(startAngle) * radiusY)
                    let p1 = center + SIMD2<Float>(cos(endAngle) * radiusX, sin(endAngle) * radiusY)
                    let startTextureAngle = startAngle + evaluated.textureAngle
                    let endTextureAngle = endAngle + evaluated.textureAngle
                    let uv0 = SIMD2<Float>(
                        0.5 + 0.5 * cos(startTextureAngle) / textureScale * aspectX,
                        1 - (0.5 - 0.5 * sin(startTextureAngle) / textureScale)
                    )
                    let uv1 = SIMD2<Float>(
                        0.5 + 0.5 * cos(endTextureAngle) / textureScale * aspectX,
                        1 - (0.5 - 0.5 * sin(endTextureAngle) / textureScale)
                    )
                    shapeUploadVertices.append(ProjectMDShapeGeometryVertex(
                        position: center, color: centerColor,
                        uv: SIMD2<Float>(0.5, 0.5), textureEnabled: textureEnabledValue
                    ))
                    shapeUploadVertices.append(ProjectMDShapeGeometryVertex(
                        position: p0, color: rimColor, uv: uv0,
                        textureEnabled: textureEnabledValue
                    ))
                    shapeUploadVertices.append(ProjectMDShapeGeometryVertex(
                        position: p1, color: rimColor, uv: uv1,
                        textureEnabled: textureEnabledValue
                    ))
                    if borderColor.w > 0.001 {
                        borderEdges.append((p0: p0, p1: p1, uv0: uv0, uv1: uv1))
                    }
                }
                let fillCount = shapeUploadVertices.count - fillStart
                if fillCount > 0 {
                    // projectM draws each shape's fill before its border and
                    // preserves the authored slot/instance order. Keeping a
                    // command per shape retains that blend-state ordering.
                    shapeDrawCommands.append(ProjectMDShapeDrawCommand(
                        start: fillStart, count: fillCount, primitive: .triangle,
                        additive: shapeAdditive,
                        textureName: preset.shapeSlots[safe: index]?.image.lowercased() ?? ""
                    ))
                }

                let borderStart = shapeUploadVertices.count
                if !borderEdges.isEmpty {
                    // CustomShape.cpp draws the original line, then applies
                    // cumulative +X, +Y, -X offsets. Custom shapes use each
                    // viewport dimension independently.
                    let offsetCount = shapeThick ? 4 : 1
                    let incrementX = 1.0 / max(Float(target.width), 1)
                    let incrementY = 1.0 / max(Float(target.height), 1)
                    for edge in borderEdges {
                        for offsetIndex in 0..<offsetCount {
                            let offset: SIMD2<Float>
                            switch offsetIndex {
                            case 1: offset = SIMD2<Float>(incrementX, 0)
                            case 2: offset = SIMD2<Float>(incrementX, incrementY)
                            case 3: offset = SIMD2<Float>(0, incrementY)
                            default: offset = .zero
                            }
                            shapeUploadVertices.append(ProjectMDShapeGeometryVertex(
                                position: edge.p0 + offset, color: borderColor, uv: edge.uv0,
                                textureEnabled: 0
                            ))
                            shapeUploadVertices.append(ProjectMDShapeGeometryVertex(
                                position: edge.p1 + offset, color: borderColor, uv: edge.uv1,
                                textureEnabled: 0
                            ))
                        }
                    }
                }
                let borderCount = shapeUploadVertices.count - borderStart
                if borderCount > 0 {
                    shapeDrawCommands.append(ProjectMDShapeDrawCommand(
                        start: borderStart, count: borderCount, primitive: .line,
                        additive: shapeAdditive,
                        textureName: preset.shapeSlots[safe: index]?.image.lowercased() ?? ""
                    ))
                }
            }
        }

        for index in 0..<4 {
            let fallbackGeometry: SIMD4<Float>
            let fallbackColor: SIMD4<Float>
            let fallbackColor2: SIMD4<Float>
            let fallbackBorder: SIMD4<Float>
            let fallbackRadius: Float
            let fallbackInstances: Float
            if index == 0 {
                fallbackGeometry = preset.shapeCode
                fallbackColor = preset.shapeCodeColor
                fallbackColor2 = preset.shapeSlots[safe: index]?.color2 ?? SIMD4<Float>(0, 1, 0, 0)
                fallbackBorder = preset.shapeCodeBorder
                fallbackRadius = preset.shapeInstances.z
                fallbackInstances = preset.shapeInstances.x
            } else if index == 1 {
                fallbackGeometry = preset.shapeCode1
                fallbackColor = preset.shapeCode1Color
                fallbackColor2 = preset.shapeSlots[safe: index]?.color2 ?? SIMD4<Float>(0, 1, 0, 0)
                fallbackBorder = preset.shapeCode1Border
                fallbackRadius = preset.shapeInstances.w
                fallbackInstances = preset.shapeInstances.y
            } else {
                fallbackGeometry = SIMD4<Float>(0, 3, 0.5, 0.5)
                fallbackColor = SIMD4<Float>(1, 1, 1, 0)
                fallbackColor2 = SIMD4<Float>(0, 1, 0, 0)
                fallbackBorder = SIMD4<Float>(1, 1, 1, 0)
                fallbackRadius = 0.02
                fallbackInstances = 1
            }
            let slot = preset.shapeSlots[safe: index]
            let geometry = slot?.geometry ?? fallbackGeometry
            appendShape(
                index: index,
                enabled: geometry.x,
                sidesValue: geometry.y,
                baseX: geometry.z,
                baseY: geometry.w,
                baseRadius: slot?.radius ?? fallbackRadius,
                instanceCount: slot?.instances ?? fallbackInstances,
                color: slot?.color ?? fallbackColor,
                color2: slot?.color2 ?? fallbackColor2,
                border: slot?.border ?? fallbackBorder,
                angle: slot?.angle ?? 0,
                textureAngle: slot?.textureAngle ?? 0,
                textureZoom: slot?.textureZoom ?? 1,
                textured: slot?.textured ?? 0,
                thick: slot?.thick ?? 0,
                additive: (slot?.additive ?? (index == 0 ? 1 : 0)) > 0.5
            )
        }

        if evaluatedInstances > 0
            && (!loggedShapeGeometrySummary || frameCount % 600 == 0) {
            loggedShapeGeometrySummary = true
            let firstVertex = shapeUploadVertices.first
            let diagnosticVertices = shapeUploadVertices
            let alphaVertexCount = shapeDrawCommands
                .filter { !$0.additive }
                .reduce(0) { $0 + $1.count }
            let additiveVertexCount = shapeDrawCommands
                .filter(\.additive)
                .reduce(0) { $0 + $1.count }
            let maxAlpha = diagnosticVertices.map(\.color.w).max() ?? 0
            let maxColor = diagnosticVertices
                .map { max($0.color.x, max($0.color.y, $0.color.z)) }
                .max() ?? 0
            diagnostics.record(event: "renderer.shape.geometry.summary", fields: [
                "evaluated": String(evaluatedInstances),
                "accepted": String(acceptedInstances),
                "alpha_vertices": String(alphaVertexCount),
                "additive_vertices": String(additiveVertexCount),
                "first_color": firstVertex.map {
                    String(format: "%.3f,%.3f,%.3f,%.3f", $0.color.x, $0.color.y, $0.color.z, $0.color.w)
                } ?? "none",
                "max_alpha": String(format: "%.3f", maxAlpha),
                "max_color": String(format: "%.3f", maxColor),
                "min_x": String(format: "%.3f", minimumX.isFinite ? minimumX : 0),
                "max_x": String(format: "%.3f", maximumX.isFinite ? maximumX : 0),
                "min_y": String(format: "%.3f", minimumY.isFinite ? minimumY : 0),
                "max_y": String(format: "%.3f", maximumY.isFinite ? maximumY : 0),
                "min_radius": String(format: "%.4f", minimumRadius.isFinite ? minimumRadius : 0),
                "max_radius": String(format: "%.4f", maximumRadius),
                "frame": String(frameCount)
            ])
        }

        guard !shapeUploadVertices.isEmpty, !shapeDrawCommands.isEmpty else {
            return
        }
        let byteCount = shapeUploadVertices.count * MemoryLayout<ProjectMDShapeGeometryVertex>.stride
        if shapeVertexBuffer == nil || shapeVertexCapacity < byteCount {
            shapeVertexCapacity = max(byteCount, 64 * 1024)
            shapeVertexBuffer = device.makeBuffer(length: shapeVertexCapacity, options: .storageModeShared)
        }
        guard let shapeVertexBuffer else { return }
        shapeUploadVertices.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            shapeVertexBuffer.contents().copyMemory(from: baseAddress, byteCount: byteCount)
        }

        let descriptor = reusablePassDescriptor()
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

        func draw(
            _ pipeline: MTLRenderPipelineState,
            textureName: String,
            primitive: MTLPrimitiveType,
            vertexStart: Int,
            vertexCount: Int
        ) {
            guard vertexCount > 0 else { return }
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(shapeVertexBuffer, offset: 0, index: 0)
            encoder.setFragmentTexture(shapeTextures[textureName] ?? userTexture, index: 0)
            var vertexOffset = SIMD4<Float>(repeating: 0)
            encoder.setVertexBytes(
                &vertexOffset, length: MemoryLayout<SIMD4<Float>>.stride, index: 2
            )
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<SIMD4<Float>>.stride, index: 1)
            encoder.drawPrimitives(type: primitive, vertexStart: vertexStart, vertexCount: vertexCount)
        }

        for command in shapeDrawCommands {
            draw(
                command.additive ? additivePipeline : shapePipeline,
                textureName: command.textureName,
                primitive: command.primitive,
                vertexStart: command.start,
                vertexCount: command.count
            )
        }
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
            let evaluated = shapeEvaluator(
                0, index, max(Int(preset.shapeInstances.x.rounded()), 1), time, bass, mid, treble,
                bass, mid, treble, 1
            )
            samples[index] = SIMD4<Float>(
                evaluated.x, evaluated.y, evaluated.radius, evaluated.color.w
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

    private func updatePerPixelMeshBuffer(
        device: MTLDevice,
        preset: ProjectMDPreset,
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float,
        bassAtt: Float,
        midAtt: Float,
        trebleAtt: Float,
        fps: Float,
        frame: Float,
        aspectX: Float,
        aspectY: Float
    ) -> (vertex: MTLBuffer, index: MTLBuffer, count: Int)? {
        // Keep this resolution aligned with the render-context setter.  The
        // topology is the same four-quadrant ordering projectM uses and is
        // regenerated only when the configured mesh dimensions change.
        let meshX = 64
        let meshY = 48
        let vertexCount = (meshX + 1) * (meshY + 1)
        if perPixelMeshDimensions.x != meshX || perPixelMeshDimensions.y != meshY {
            perPixelMeshDimensions = SIMD2<Int>(meshX, meshY)
            perPixelMeshVertices = [ProjectMDPerPixelMeshVertex](
                repeating: ProjectMDPerPixelMeshVertex(), count: vertexCount
            )
            perPixelMeshIndices.removeAll(keepingCapacity: true)
            perPixelMeshIndices.reserveCapacity(meshX * meshY * 6)
            for quadrant in 0..<4 {
                for slice in 0..<(meshY / 2) {
                    for gridX in 0..<(meshX / 2) {
                        var xReference = gridX
                        var yReference = slice
                        if (quadrant & 1) != 0 { xReference = meshX - 1 - xReference }
                        if (quadrant & 2) != 0 { yReference = meshY - 1 - yReference }
                        let vertex = UInt32(xReference + yReference * (meshX + 1))
                        let row = UInt32(meshX + 1)
                        perPixelMeshIndices.append(vertex)
                        perPixelMeshIndices.append(vertex + 1)
                        perPixelMeshIndices.append(vertex + row)
                        perPixelMeshIndices.append(vertex + 1)
                        perPixelMeshIndices.append(vertex + row)
                        perPixelMeshIndices.append(vertex + row + 1)
                    }
                }
            }
            let vertexBytes = vertexCount * MemoryLayout<ProjectMDPerPixelMeshVertex>.stride
            let indexBytes = perPixelMeshIndices.count * MemoryLayout<UInt32>.stride
            perPixelMeshVertexBuffer = device.makeBuffer(length: vertexBytes, options: .storageModeShared)
            perPixelMeshIndexBuffer = device.makeBuffer(length: indexBytes, options: .storageModeShared)
            if let indexBuffer = perPixelMeshIndexBuffer {
                perPixelMeshIndices.withUnsafeBytes { rawBuffer in
                    guard let baseAddress = rawBuffer.baseAddress else { return }
                    indexBuffer.contents().copyMemory(from: baseAddress, byteCount: indexBytes)
                }
            }
        }

        let hasPerPixelCode = !preset.projectMPerPixelSource
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let baseTransforms = SIMD4<Float>(preset.zoom, preset.zoomExponent,
                                           preset.rotation, preset.warp)
        let baseCenter = SIMD2<Float>(preset.centerX, preset.centerY)
        let baseDistance = SIMD2<Float>(preset.translateX, preset.translateY)
        let baseStretch = SIMD2<Float>(preset.scaleX, preset.scaleY)
        if perPixelInputX.count < vertexCount {
            perPixelInputX = [Float](repeating: 0, count: vertexCount)
            perPixelInputY = [Float](repeating: 0, count: vertexCount)
            perPixelInputRadius = [Float](repeating: 0, count: vertexCount)
            perPixelInputAngle = [Float](repeating: 0, count: vertexCount)
            perPixelEvaluations = [ProjectMDPixelEvaluation](
                repeating: ProjectMDPixelEvaluation(), count: vertexCount
            )
        }
        for gridY in 0...meshY {
            for gridX in 0...meshX {
                let index = gridY * (meshX + 1) + gridX
                let position = SIMD2<Float>(
                    Float(gridX) / Float(meshX) * 2 - 1,
                    Float(gridY) / Float(meshY) * 2 - 1
                )
                let scaledX = position.x * aspectX
                let scaledY = position.y * aspectY
                let radius = hypot(scaledX, scaledY)
                let isCenter = gridY == meshY / 2 && gridX == meshX / 2
                let rawAngle = isCenter ? 0 : atan2(scaledY, scaledX)
                let pixelX = position.x * 0.5 * aspectX + 0.5
                let pixelY = position.y * 0.5 * aspectY + 0.5
                perPixelInputX[index] = pixelX
                perPixelInputY[index] = pixelY
                perPixelInputRadius[index] = radius
                perPixelInputAngle[index] = -rawAngle
            }
        }
        let batchEvaluated = hasPerPixelCode && pixelPointsEvaluator(
            perPixelInputX, perPixelInputY, perPixelInputRadius, perPixelInputAngle,
            time, bass, mid, treble, bassAtt, midAtt, trebleAtt, fps, frame,
            &perPixelEvaluations
        )
        for gridY in 0...meshY {
            for gridX in 0...meshX {
                let index = gridY * (meshX + 1) + gridX
                let position = SIMD2<Float>(
                    Float(gridX) / Float(meshX) * 2 - 1,
                    Float(gridY) / Float(meshY) * 2 - 1
                )
                let radius = perPixelInputRadius[index]
                var transforms = baseTransforms
                var center = baseCenter
                var distance = baseDistance
                var stretch = baseStretch
                if hasPerPixelCode {
                    let evaluated = batchEvaluated
                        ? perPixelEvaluations[index]
                        : (pixelEvaluator(
                            time, bass, mid, treble, bassAtt, midAtt, trebleAtt,
                            fps, frame, perPixelInputX[index], perPixelInputY[index],
                            radius, perPixelInputAngle[index]
                        ) ?? ProjectMDPixelEvaluation())
                    if evaluated.zoom.isFinite, evaluated.zoomExponent.isFinite,
                   evaluated.rotation.isFinite, evaluated.warp.isFinite,
                   evaluated.centerX.isFinite, evaluated.centerY.isFinite,
                   evaluated.translateX.isFinite, evaluated.translateY.isFinite,
                   evaluated.scaleX.isFinite, evaluated.scaleY.isFinite {
                        transforms = SIMD4<Float>(
                            evaluated.zoom, evaluated.zoomExponent,
                            evaluated.rotation, evaluated.warp
                        )
                        center = SIMD2<Float>(evaluated.centerX, evaluated.centerY)
                        distance = SIMD2<Float>(evaluated.translateX, evaluated.translateY)
                        stretch = SIMD2<Float>(evaluated.scaleX, evaluated.scaleY)
                    }
                }
                perPixelMeshVertices[index] = ProjectMDPerPixelMeshVertex(
                    position: position,
                    radiusAngle: SIMD2<Float>(radius, perPixelInputAngle[index]),
                    transforms: transforms,
                    warpCenter: center,
                    warpDistance: distance,
                    stretch: stretch
                )
            }
        }
        guard let vertexBuffer = perPixelMeshVertexBuffer,
              let indexBuffer = perPixelMeshIndexBuffer else { return nil }
        let vertexBytes = perPixelMeshVertices.count * MemoryLayout<ProjectMDPerPixelMeshVertex>.stride
        perPixelMeshVertices.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            vertexBuffer.contents().copyMemory(from: baseAddress, byteCount: vertexBytes)
        }
        return (vertexBuffer, indexBuffer, perPixelMeshIndices.count)
    }

    private func updatePixelEquationTexture(
        device: MTLDevice,
        preset: ProjectMDPreset,
        time: Float,
        bass: Float,
        mid: Float,
        treble: Float,
        bassAtt: Float,
        midAtt: Float,
        trebleAtt: Float,
        fps: Float,
        frame: Float,
        renderAspectX: Float,
        renderAspectY: Float
    ) -> MTLTexture {
        // projectM's CPU mesh is the semantic authority for per-pixel code.
        // Keep a bounded field texture for the translated Metal stage; the
        // evaluator still receives projectM's x/y/rad/ang coordinate contract.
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
        let needsTextureUpload = pixelEquationTexture == nil
            || pixelEquationTransformTexture == nil
            || pixelEquationScaleTexture == nil
            || pixelEquationTexture?.width != gridSize
        if needsTextureUpload {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba32Float, width: gridSize, height: gridSize, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            pixelEquationTexture = device.makeTexture(descriptor: descriptor)
            let transformDescriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba32Float, width: gridSize, height: gridSize, mipmapped: false
            )
            transformDescriptor.usage = [.shaderRead]
            pixelEquationTransformTexture = device.makeTexture(descriptor: transformDescriptor)
            let scaleDescriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba32Float, width: gridSize, height: gridSize, mipmapped: false
            )
            scaleDescriptor.usage = [.shaderRead]
            pixelEquationScaleTexture = device.makeTexture(descriptor: scaleDescriptor)
        }
        if preset.pixelEquations.isEmpty && !needsTextureUpload {
            return pixelEquationTexture!
        }
        if pixelEquationSamples.count != gridSize * gridSize {
            pixelEquationSamples = [SIMD4<Float>](
                repeating: SIMD4<Float>(repeating: 0), count: gridSize * gridSize
            )
            pixelEquationTransformSamples = [SIMD4<Float>](
                repeating: SIMD4<Float>(repeating: 0), count: gridSize * gridSize
            )
            pixelEquationScaleSamples = [SIMD4<Float>](
                repeating: SIMD4<Float>(repeating: 0), count: gridSize * gridSize
            )
        }
        for y in 0..<gridSize {
            for x in 0..<gridSize {
                let normalizedX = Float(x) / Float(max(gridSize - 1, 1)) * 2 - 1
                let normalizedY = Float(y) / Float(max(gridSize - 1, 1)) * 2 - 1
                let aspectX = renderAspectX.isFinite ? renderAspectX : 1
                let aspectY = renderAspectY.isFinite ? renderAspectY : 1
                let scaledX = normalizedX * aspectX
                let scaledY = normalizedY * aspectY
                let pixelX = scaledX * 0.5 + 0.5
                let pixelY = scaledY * 0.5 + 0.5
                let radius = hypot(scaledX, scaledY)
                let angle = radius < 0.000001 ? 0 : -atan2(scaledY, scaledX)
                let hasProjectMAssignments = preset.projectMPerPixelSource.contains("=")
                let evaluated = hasProjectMAssignments
                    ? pixelEvaluator(
                        time, bass, mid, treble, bassAtt, midAtt, trebleAtt, fps, frame,
                        pixelX, pixelY, radius, angle
                    )
                    : nil
                if let evaluated,
                   evaluated.zoom.isFinite, evaluated.zoomExponent.isFinite,
                   evaluated.rotation.isFinite, evaluated.warp.isFinite,
                   evaluated.centerX.isFinite, evaluated.centerY.isFinite,
                   evaluated.translateX.isFinite, evaluated.translateY.isFinite {
                    pixelEquationSamples[y * gridSize + x] = SIMD4<Float>(
                        evaluated.warp, evaluated.zoom, evaluated.rotation, evaluated.zoomExponent
                    )
                    pixelEquationTransformSamples[y * gridSize + x] = SIMD4<Float>(
                        evaluated.centerX, evaluated.centerY,
                        evaluated.translateX, evaluated.translateY
                    )
                    pixelEquationScaleSamples[y * gridSize + x] = SIMD4<Float>(
                        evaluated.scaleX, evaluated.scaleY, 0, 0
                    )
                    continue
                }

                // Keep a compatibility fallback for the small ProjectMD
                // fixture format and for a bridge compile failure. A raw
                // multi-assignment MilkDrop block has no scalar Swift AST;
                // it is therefore represented by the identity transform until
                // the diagnostic reports the failed projectM-Eval compile.
                pixelExpressionVariables.removeAll(keepingCapacity: true)
                pixelExpressionVariables["x"] = pixelX
                pixelExpressionVariables["y"] = pixelY
                pixelExpressionVariables["u"] = pixelX
                pixelExpressionVariables["v"] = pixelY
                pixelExpressionVariables["r"] = radius
                pixelExpressionVariables["d"] = radius
                pixelExpressionVariables["ang"] = angle
                pixelExpressionVariables["time"] = time
                pixelExpressionVariables["bass"] = bass
                pixelExpressionVariables["mid"] = mid
                pixelExpressionVariables["treb"] = treble
                pixelExpressionVariables["treble"] = treble
                pixelExpressionVariables["bass_att"] = bassAtt
                pixelExpressionVariables["mid_att"] = midAtt
                pixelExpressionVariables["treb_att"] = trebleAtt
                pixelExpressionVariables["vol"] = (bass + mid + treble) / 3
                pixelExpressionVariables["volume"] = (bass + mid + treble) / 3
                pixelExpressionVariables["frame"] = frame
                pixelExpressionVariables["i"] = Float(x + y * gridSize)
                pixelExpressionVariables["n"] = Float(gridSize * gridSize)
                pixelExpressionVariables["aspectx"] = aspectX
                pixelExpressionVariables["aspecty"] = aspectY
                pixelExpressionVariables["aspect"] = aspectX / max(aspectY, 0.0001)
                let value = preset.pixelEquations.reduce(Float(0)) {
                    guard let expression = $1.expression else { return $0 }
                    return $0 + expression.evaluate(variables: pixelExpressionVariables, fields: [:])
                }
                pixelEquationSamples[y * gridSize + x] = SIMD4<Float>(
                    min(max(value, -1), 1), preset.zoom, preset.rotation,
                    preset.zoomExponent
                )
                pixelEquationTransformSamples[y * gridSize + x] = SIMD4<Float>(
                    preset.centerX, preset.centerY, preset.translateX, preset.translateY
                )
                pixelEquationScaleSamples[y * gridSize + x] = SIMD4<Float>(
                    preset.scaleX, preset.scaleY, 0, 0
                )
            }
        }
        pixelEquationTexture?.replace(
            region: MTLRegionMake2D(0, 0, gridSize, gridSize), mipmapLevel: 0,
            withBytes: pixelEquationSamples,
            bytesPerRow: gridSize * MemoryLayout<SIMD4<Float>>.stride
        )
        pixelEquationTransformTexture?.replace(
            region: MTLRegionMake2D(0, 0, gridSize, gridSize), mipmapLevel: 0,
            withBytes: pixelEquationTransformSamples,
            bytesPerRow: gridSize * MemoryLayout<SIMD4<Float>>.stride
        )
        pixelEquationScaleTexture?.replace(
            region: MTLRegionMake2D(0, 0, gridSize, gridSize), mipmapLevel: 0,
            withBytes: pixelEquationScaleSamples,
            bytesPerRow: gridSize * MemoryLayout<SIMD4<Float>>.stride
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
        advancedFeaturesEnabled: Bool,
        samples: [Float]
    ) -> MTLTexture {
        let sampleCount = 480
        if waveformSamplesTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r32Float, width: sampleCount, height: 1, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            waveformSamplesTexture = device.makeTexture(descriptor: descriptor)
        }
        if waveformUploadValues.count != sampleCount {
            waveformUploadValues = [Float](repeating: 0, count: sampleCount)
        }
        let hasWaveformEquations = advancedFeaturesEnabled
            && (!preset.waveEquations.isEmpty || !preset.vertexEquations.isEmpty)
        if !hasWaveformEquations {
            for index in 0..<sampleCount {
                waveformUploadValues[index] = min(max(samples[index] * 3.0, -1), 1)
            }
            waveformSamplesTexture?.replace(
                region: MTLRegionMake2D(0, 0, sampleCount, 1), mipmapLevel: 0,
                withBytes: waveformUploadValues, bytesPerRow: sampleCount * MemoryLayout<Float>.stride
            )
            return waveformSamplesTexture!
        }
        for index in 0..<sampleCount {
            let x = Float(index) / Float(sampleCount - 1) * 2 - 1
            let phase = Float(index) / Float(sampleCount - 1) * .pi * 2
            waveformExpressionVariables.removeAll(keepingCapacity: true)
            waveformExpressionVariables["x"] = x
            waveformExpressionVariables["u"] = x * 0.5 + 0.5
            waveformExpressionVariables["time"] = time
            waveformExpressionVariables["bass"] = bass
            waveformExpressionVariables["mid"] = mid
            waveformExpressionVariables["treb"] = treble
            waveformExpressionVariables["treble"] = treble
            waveformExpressionVariables["vol"] = (bass + mid + treble) / 3
            waveformExpressionVariables["volume"] = (bass + mid + treble) / 3
            waveformExpressionVariables["frame"] = time * 60
            waveformExpressionVariables["i"] = Float(index)
            waveformExpressionVariables["n"] = Float(sampleCount)
            waveformExpressionVariables["sample"] = samples[index]
            waveformExpressionVariables["phase"] = phase
            waveformExpressionVariables["ang"] = phase
            waveformExpressionVariables["r"] = abs(x)
            waveformExpressionVariables["d"] = abs(x)
            if advancedFeaturesEnabled {
                for equation in preset.waveEquations {
                    waveformExpressionVariables[equation.target] = equation.expression.evaluate(
                        variables: waveformExpressionVariables, fields: [:]
                    )
                }
            }
            let waveSample = waveformExpressionVariables["sample"] ?? samples[index]
            let equationValue = advancedFeaturesEnabled
                ? preset.vertexEquations.reduce(Float(0)) {
                    guard let expression = $1.expression else { return $0 }
                    return $0 + expression.evaluate(variables: waveformExpressionVariables, fields: [:])
                }
                : 0
            waveformUploadValues[index] = min(max(waveSample * 3.0 + equationValue, -1), 1)
        }
        waveformSamplesTexture?.replace(
            region: MTLRegionMake2D(0, 0, sampleCount, 1), mipmapLevel: 0,
            withBytes: waveformUploadValues, bytesPerRow: sampleCount * MemoryLayout<Float>.stride
        )
        return waveformSamplesTexture!
    }

    private func updateSpectrumTexture(device: MTLDevice, samples: [Float]) -> MTLTexture {
        let sampleCount = 512
        if spectrumTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r32Float, width: sampleCount, height: 1, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            spectrumTexture = device.makeTexture(descriptor: descriptor)
        }
        spectrumTexture?.replace(
            region: MTLRegionMake2D(0, 0, sampleCount, 1), mipmapLevel: 0,
            withBytes: samples, bytesPerRow: sampleCount * MemoryLayout<Float>.stride
        )
        return spectrumTexture!
    }

    private func updateSpectrumHistoryTexture(device: MTLDevice, samples: [Float]) -> MTLTexture {
        let binCount = 512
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
        for bin in 0..<binCount {
            spectrumHistory[bin] = samples[bin]
        }
        spectrumHistoryTexture?.replace(
            region: MTLRegionMake2D(0, 0, binCount, historyHeight), mipmapLevel: 0,
            withBytes: spectrumHistory,
            bytesPerRow: binCount * MemoryLayout<Float>.stride
        )
        return spectrumHistoryTexture!
    }

    private func updateWaveformHistoryTexture(device: MTLDevice, samples: [Float]) -> MTLTexture {
        let sampleCount = 480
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
        for index in 0..<sampleCount {
            waveformHistory[index] = samples[index]
        }
        waveformHistoryTexture?.replace(
            region: MTLRegionMake2D(0, 0, sampleCount, historyHeight), mipmapLevel: 0,
            withBytes: waveformHistory,
            bytesPerRow: sampleCount * MemoryLayout<Float>.stride
        )
        return waveformHistoryTexture!
    }

    private func updateStereoWaveformTexture(device: MTLDevice, samples: [Float]) -> MTLTexture {
        let sampleCount = 480
        if stereoWaveformTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rg32Float, width: sampleCount, height: 1, mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            stereoWaveformTexture = device.makeTexture(descriptor: descriptor)
        }
        stereoWaveformTexture?.replace(
            region: MTLRegionMake2D(0, 0, sampleCount, 1), mipmapLevel: 0,
            withBytes: samples, bytesPerRow: sampleCount * 2 * MemoryLayout<Float>.stride
        )
        return stereoWaveformTexture!
    }

    private func makePipelines(device: MTLDevice, pixelFormat: MTLPixelFormat) {
        guard let library = device.makeDefaultLibrary() else {
            diagnostics.record(event: "renderer.metal.library.failed")
            return
        }
        let expectedFunctions = [
            "projectmd_fullscreen_vertex", "projectmd_blur_vertex", "projectmd_warp_vertex",
            "projectmd_warp_fragment", "projectmd_motion_vector_vertex",
            "projectmd_motion_vector_fragment", "projectmd_blur_horizontal_fragment",
            "projectmd_blur_vertical_fragment", "projectmd_composite_vertex",
            "projectmd_semantic_composite_fragment", "projectmd_legacy_composite_fragment",
            "projectmd_legacy_flip_fragment",
            "projectmd_feedback_fragment",
            "projectmd_initial_seed_fragment",
            "projectmd_milkdrop_subset_fragment", "projectmd_particle_fragment",
            "projectmd_tunnel_fragment", "projectmd_primitives_fragment",
            "projectmd_vector_fragment", "projectmd_volumetric_fragment",
            "projectmd_plasma_fragment", "projectmd_kaleidoscope_fragment",
            "projectmd_ribbon_fragment", "projectmd_starfield_fragment",
            "projectmd_fractal_bloom_fragment", "projectmd_depth_mesh_fragment",
            "projectmd_wavecode_feature_fragment", "projectmd_liquid_ribbon_fragment",
            "projectmd_batch_styles_fragment", "projectmd_waveform_fragment",
            "projectmd_shape_vertex", "projectmd_shape_fragment",
            "projectmd_present_fragment"
        ]
        let missingFunctions = expectedFunctions.filter {
            library.makeFunction(name: $0) == nil
        }
        guard missingFunctions.isEmpty else {
            diagnostics.record(event: "renderer.metal.functions.failed", fields: [
                "missing": missingFunctions.joined(separator: ",")
            ])
            return
        }
        guard let vertex = library.makeFunction(name: "projectmd_fullscreen_vertex"),
              let blurVertex = library.makeFunction(name: "projectmd_blur_vertex"),
              let semanticWarpVertex = library.makeFunction(name: "projectmd_warp_vertex"),
              let semanticWarpFragment = library.makeFunction(name: "projectmd_warp_fragment"),
              let motionVectorVertex = library.makeFunction(name: "projectmd_motion_vector_vertex"),
              let motionVectorFragment = library.makeFunction(name: "projectmd_motion_vector_fragment"),
              let blurHorizontal = library.makeFunction(name: "projectmd_blur_horizontal_fragment"),
              let blurVertical = library.makeFunction(name: "projectmd_blur_vertical_fragment"),
              let compositeVertex = library.makeFunction(name: "projectmd_composite_vertex"),
              let semanticComposite = library.makeFunction(name: "projectmd_semantic_composite_fragment"),
              let legacyComposite = library.makeFunction(name: "projectmd_legacy_composite_fragment"),
              let legacyFlip = library.makeFunction(name: "projectmd_legacy_flip_fragment"),
              let feedback = library.makeFunction(name: "projectmd_feedback_fragment"),
              let initialSeed = library.makeFunction(name: "projectmd_initial_seed_fragment"),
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
            diagnostics.record(event: "renderer.metal.functions.failed")
            return
        }

        let feedbackDescriptor = MTLRenderPipelineDescriptor()
        feedbackDescriptor.vertexFunction = vertex
        feedbackDescriptor.fragmentFunction = feedback
        feedbackDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        feedbackPipeline = try? device.makeRenderPipelineState(descriptor: feedbackDescriptor)

        let initialSeedDescriptor = MTLRenderPipelineDescriptor()
        initialSeedDescriptor.vertexFunction = vertex
        initialSeedDescriptor.fragmentFunction = initialSeed
        initialSeedDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        initialSeedPipeline = try? device.makeRenderPipelineState(descriptor: initialSeedDescriptor)

        let semanticWarpDescriptor = MTLRenderPipelineDescriptor()
        semanticWarpDescriptor.vertexFunction = semanticWarpVertex
        semanticWarpDescriptor.fragmentFunction = semanticWarpFragment
        semanticWarpDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        semanticWarpDescriptor.colorAttachments[1].pixelFormat = .rg32Float
        semanticWarpPipeline = try? device.makeRenderPipelineState(descriptor: semanticWarpDescriptor)

        let motionVectorDescriptor = MTLRenderPipelineDescriptor()
        motionVectorDescriptor.vertexFunction = motionVectorVertex
        motionVectorDescriptor.fragmentFunction = motionVectorFragment
        motionVectorDescriptor.colorAttachments[0].pixelFormat = .rg32Float
        if let attachment = motionVectorDescriptor.colorAttachments[0] {
            attachment.isBlendingEnabled = true
            attachment.rgbBlendOperation = .add
            attachment.alphaBlendOperation = .add
            attachment.sourceRGBBlendFactor = .sourceAlpha
            attachment.sourceAlphaBlendFactor = .sourceAlpha
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        motionVectorPipeline = try? device.makeRenderPipelineState(descriptor: motionVectorDescriptor)

        let blurHorizontalDescriptor = MTLRenderPipelineDescriptor()
        blurHorizontalDescriptor.vertexFunction = blurVertex
        blurHorizontalDescriptor.fragmentFunction = blurHorizontal
        blurHorizontalDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        blurHorizontalPipeline = try? device.makeRenderPipelineState(
            descriptor: blurHorizontalDescriptor
        )

        let blurVerticalDescriptor = MTLRenderPipelineDescriptor()
        blurVerticalDescriptor.vertexFunction = blurVertex
        blurVerticalDescriptor.fragmentFunction = blurVertical
        blurVerticalDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        blurVerticalPipeline = try? device.makeRenderPipelineState(
            descriptor: blurVerticalDescriptor
        )

        let semanticCompositeDescriptor = MTLRenderPipelineDescriptor()
        semanticCompositeDescriptor.vertexFunction = compositeVertex
        semanticCompositeDescriptor.fragmentFunction = semanticComposite
        semanticCompositeDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        semanticCompositePipeline = try? device.makeRenderPipelineState(
            descriptor: semanticCompositeDescriptor
        )

        let legacyCompositeDescriptor = MTLRenderPipelineDescriptor()
        legacyCompositeDescriptor.vertexFunction = vertex
        legacyCompositeDescriptor.fragmentFunction = legacyComposite
        legacyCompositeDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        legacyCompositePipeline = try? device.makeRenderPipelineState(
            descriptor: legacyCompositeDescriptor
        )

        let legacyFlipDescriptor = MTLRenderPipelineDescriptor()
        legacyFlipDescriptor.vertexFunction = vertex
        legacyFlipDescriptor.fragmentFunction = legacyFlip
        legacyFlipDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        legacyCompositeFlipPipeline = try? device.makeRenderPipelineState(
            descriptor: legacyFlipDescriptor
        )

        let milkdropDescriptor = MTLRenderPipelineDescriptor()
        milkdropDescriptor.vertexFunction = vertex
        milkdropDescriptor.fragmentFunction = milkdrop
        milkdropDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        milkdropPipeline = try? device.makeRenderPipelineState(descriptor: milkdropDescriptor)

        let particleDescriptor = MTLRenderPipelineDescriptor()
        particleDescriptor.vertexFunction = vertex
        particleDescriptor.fragmentFunction = particle
        particleDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        particlePipeline = try? device.makeRenderPipelineState(descriptor: particleDescriptor)

        let tunnelDescriptor = MTLRenderPipelineDescriptor()
        tunnelDescriptor.vertexFunction = vertex
        tunnelDescriptor.fragmentFunction = tunnel
        tunnelDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        tunnelPipeline = try? device.makeRenderPipelineState(descriptor: tunnelDescriptor)

        let primitiveDescriptor = MTLRenderPipelineDescriptor()
        primitiveDescriptor.vertexFunction = vertex
        primitiveDescriptor.fragmentFunction = primitive
        primitiveDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        primitivePipeline = try? device.makeRenderPipelineState(descriptor: primitiveDescriptor)

        let vectorDescriptor = MTLRenderPipelineDescriptor()
        vectorDescriptor.vertexFunction = vertex
        vectorDescriptor.fragmentFunction = vector
        vectorDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        vectorPipeline = try? device.makeRenderPipelineState(descriptor: vectorDescriptor)

        let volumetricDescriptor = MTLRenderPipelineDescriptor()
        volumetricDescriptor.vertexFunction = vertex
        volumetricDescriptor.fragmentFunction = volumetric
        volumetricDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        volumetricPipeline = try? device.makeRenderPipelineState(descriptor: volumetricDescriptor)

        let plasmaDescriptor = MTLRenderPipelineDescriptor()
        plasmaDescriptor.vertexFunction = vertex
        plasmaDescriptor.fragmentFunction = plasma
        plasmaDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        plasmaPipeline = try? device.makeRenderPipelineState(descriptor: plasmaDescriptor)

        let kaleidoscopeDescriptor = MTLRenderPipelineDescriptor()
        kaleidoscopeDescriptor.vertexFunction = vertex
        kaleidoscopeDescriptor.fragmentFunction = kaleidoscope
        kaleidoscopeDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        kaleidoscopePipeline = try? device.makeRenderPipelineState(descriptor: kaleidoscopeDescriptor)

        let ribbonDescriptor = MTLRenderPipelineDescriptor()
        ribbonDescriptor.vertexFunction = vertex
        ribbonDescriptor.fragmentFunction = ribbon
        ribbonDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        ribbonPipeline = try? device.makeRenderPipelineState(descriptor: ribbonDescriptor)

        let starfieldDescriptor = MTLRenderPipelineDescriptor()
        starfieldDescriptor.vertexFunction = vertex
        starfieldDescriptor.fragmentFunction = starfield
        starfieldDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        starfieldPipeline = try? device.makeRenderPipelineState(descriptor: starfieldDescriptor)

        let fractalDescriptor = MTLRenderPipelineDescriptor()
        fractalDescriptor.vertexFunction = vertex
        fractalDescriptor.fragmentFunction = fractal
        fractalDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        fractalPipeline = try? device.makeRenderPipelineState(descriptor: fractalDescriptor)

        let depthMeshDescriptor = MTLRenderPipelineDescriptor()
        depthMeshDescriptor.vertexFunction = vertex
        depthMeshDescriptor.fragmentFunction = depthMesh
        depthMeshDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        depthMeshPipeline = try? device.makeRenderPipelineState(descriptor: depthMeshDescriptor)

        let wavecodeFeatureDescriptor = MTLRenderPipelineDescriptor()
        wavecodeFeatureDescriptor.vertexFunction = vertex
        wavecodeFeatureDescriptor.fragmentFunction = wavecodeFeature
        wavecodeFeatureDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        wavecodeFeaturePipeline = try? device.makeRenderPipelineState(descriptor: wavecodeFeatureDescriptor)

        let liquidRibbonDescriptor = MTLRenderPipelineDescriptor()
        liquidRibbonDescriptor.vertexFunction = vertex
        liquidRibbonDescriptor.fragmentFunction = liquidRibbon
        liquidRibbonDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        liquidRibbonPipeline = try? device.makeRenderPipelineState(descriptor: liquidRibbonDescriptor)

        let batchStylesDescriptor = MTLRenderPipelineDescriptor()
        batchStylesDescriptor.vertexFunction = vertex
        batchStylesDescriptor.fragmentFunction = batchStyles
        batchStylesDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        batchStylesPipeline = try? device.makeRenderPipelineState(descriptor: batchStylesDescriptor)

        let waveformDescriptor = MTLRenderPipelineDescriptor()
        waveformDescriptor.vertexFunction = vertex
        waveformDescriptor.fragmentFunction = waveform
        waveformDescriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        waveformPipeline = try? device.makeRenderPipelineState(descriptor: waveformDescriptor)

        func makeShapePipeline(additive: Bool) -> MTLRenderPipelineState? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = shapeVertex
            descriptor.fragmentFunction = shapeFragment
            descriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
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

        let clampSamplerDescriptor = MTLSamplerDescriptor()
        clampSamplerDescriptor.minFilter = .linear
        clampSamplerDescriptor.magFilter = .linear
        clampSamplerDescriptor.sAddressMode = .clampToEdge
        clampSamplerDescriptor.tAddressMode = .clampToEdge
        clampSamplerState = device.makeSamplerState(descriptor: clampSamplerDescriptor)

        let nearestSamplerDescriptor = MTLSamplerDescriptor()
        nearestSamplerDescriptor.minFilter = .nearest
        nearestSamplerDescriptor.magFilter = .nearest
        nearestSamplerDescriptor.sAddressMode = .repeat
        nearestSamplerDescriptor.tAddressMode = .repeat
        nearestSamplerState = device.makeSamplerState(descriptor: nearestSamplerDescriptor)

        let nearestClampSamplerDescriptor = MTLSamplerDescriptor()
        nearestClampSamplerDescriptor.minFilter = .nearest
        nearestClampSamplerDescriptor.magFilter = .nearest
        nearestClampSamplerDescriptor.sAddressMode = .clampToEdge
        nearestClampSamplerDescriptor.tAddressMode = .clampToEdge
        nearestClampSamplerState = device.makeSamplerState(descriptor: nearestClampSamplerDescriptor)

        let blurSamplerDescriptor = MTLSamplerDescriptor()
        blurSamplerDescriptor.minFilter = .linear
        blurSamplerDescriptor.magFilter = .linear
        blurSamplerDescriptor.sAddressMode = .clampToEdge
        blurSamplerDescriptor.tAddressMode = .clampToEdge
        blurSamplerState = device.makeSamplerState(descriptor: blurSamplerDescriptor)

        if !loggedPipelineStatus {
            loggedPipelineStatus = true
            diagnostics.record(event: "renderer.metal.pipeline.status", fields: [
                "feedback": feedbackPipeline == nil ? "failed" : "ready",
                "warp": semanticWarpPipeline == nil ? "failed" : "ready",
                "motion_vectors": motionVectorPipeline == nil ? "failed" : "ready",
                "blur_horizontal": blurHorizontalPipeline == nil ? "failed" : "ready",
                "blur_vertical": blurVerticalPipeline == nil ? "failed" : "ready",
                "composite": semanticCompositePipeline == nil ? "failed" : "ready",
                "milkdrop": milkdropPipeline == nil ? "failed" : "ready",
                "particle": particlePipeline == nil ? "failed" : "ready",
                "tunnel": tunnelPipeline == nil ? "failed" : "ready",
                "primitive": primitivePipeline == nil ? "failed" : "ready",
                "vector": vectorPipeline == nil ? "failed" : "ready",
                "volumetric": volumetricPipeline == nil ? "failed" : "ready",
                "plasma": plasmaPipeline == nil ? "failed" : "ready",
                "kaleidoscope": kaleidoscopePipeline == nil ? "failed" : "ready",
                "ribbon": ribbonPipeline == nil ? "failed" : "ready",
                "starfield": starfieldPipeline == nil ? "failed" : "ready",
                "fractal": fractalPipeline == nil ? "failed" : "ready",
                "depth_mesh": depthMeshPipeline == nil ? "failed" : "ready",
                "wavecode": wavecodeFeaturePipeline == nil ? "failed" : "ready",
                "liquid_ribbon": liquidRibbonPipeline == nil ? "failed" : "ready",
                "batch_styles": batchStylesPipeline == nil ? "failed" : "ready",
                "waveform": waveformPipeline == nil ? "failed" : "ready",
                "shape": shapePipeline == nil ? "failed" : "ready",
                "shape_additive": shapeAdditivePipeline == nil ? "failed" : "ready",
                "present": presentPipeline == nil ? "failed" : "ready",
                "sampler": samplerState == nil ? "failed" : "ready",
                "clamp_sampler": clampSamplerState == nil ? "failed" : "ready",
                "nearest_sampler": nearestSamplerState == nil ? "failed" : "ready",
                "nearest_clamp_sampler": nearestClampSamplerState == nil ? "failed" : "ready",
                "blur_sampler": blurSamplerState == nil ? "failed" : "ready"
            ])
        }
    }

    private func makeBuiltinNoiseTexturesIfNeeded(device: MTLDevice) {
        if missingResourceTexture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm,
                width: 1,
                height: 1,
                mipmapped: false
            )
            descriptor.usage = [.shaderRead]
            if let texture = device.makeTexture(descriptor: descriptor) {
                let pixel: [UInt8] = [0, 0, 0, 255]
                pixel.withUnsafeBytes { rawBuffer in
                    guard let baseAddress = rawBuffer.baseAddress else { return }
                    texture.replace(
                        region: MTLRegionMake2D(0, 0, 1, 1),
                        mipmapLevel: 0,
                        withBytes: baseAddress,
                        bytesPerRow: 4
                    )
                }
                missingResourceTexture = texture
            }
        }
        let requiredNames = [
            "noise_lq_lite", "noise_lq", "noise_mq", "noise_hq",
            "noisevol_lq", "noisevol_hq"
        ]
        let randomNames = (0..<16).map { String(format: "rand%02d", $0) }
        let allNames = requiredNames + randomNames
        guard builtinNoiseTextures.count < allNames.count else { return }
        for name in allNames where builtinNoiseTextures[name] == nil {
            let isVolume = name.hasPrefix("noisevol_")
            let width = isVolume ? 32 : (name == "noise_lq_lite" ? 32 : 256)
            let height = width
            let depth = isVolume ? 32 : 1
            let descriptor: MTLTextureDescriptor
            if isVolume {
                descriptor = MTLTextureDescriptor()
                descriptor.textureType = .type3D
                descriptor.pixelFormat = .rgba8Unorm
                descriptor.width = width
                descriptor.height = height
                descriptor.depth = depth
                descriptor.mipmapLevelCount = 1
                descriptor.usage = [.shaderRead]
            } else {
                descriptor = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: .rgba8Unorm,
                    width: width,
                    height: height,
                    mipmapped: false
                )
                descriptor.usage = [.shaderRead]
            }
            guard let texture = device.makeTexture(descriptor: descriptor) else { continue }
            var bytes = [UInt8](repeating: 0, count: width * height * depth * 4)
            var state = UInt32(0x9E3779B9) ^ UInt32(name.utf8.reduce(0) {
                ($0 &* 33) &+ UInt32($1)
            })
            for index in stride(from: 0, to: bytes.count, by: 4) {
                state = state &* 1664525 &+ 1013904223
                let red = UInt8((state >> 24) & 0xFF)
                state = state &* 1664525 &+ 1013904223
                let green = UInt8((state >> 24) & 0xFF)
                state = state &* 1664525 &+ 1013904223
                let blue = UInt8((state >> 24) & 0xFF)
                bytes[index] = red
                bytes[index + 1] = green
                bytes[index + 2] = blue
                bytes[index + 3] = 255
            }
            bytes.withUnsafeBytes { rawBuffer in
                guard let baseAddress = rawBuffer.baseAddress else { return }
                let region = MTLRegionMake3D(0, 0, 0, width, height, depth)
                if isVolume {
                    texture.replace(
                        region: region,
                        mipmapLevel: 0,
                        slice: 0,
                        withBytes: baseAddress,
                        bytesPerRow: width * 4,
                        bytesPerImage: width * height * 4
                    )
                } else {
                    texture.replace(
                        region: MTLRegionMake2D(0, 0, width, height),
                        mipmapLevel: 0,
                        withBytes: baseAddress,
                        bytesPerRow: width * 4
                    )
                }
            }
            builtinNoiseTextures[name] = texture
        }
        diagnostics.record(event: "renderer.shader.noise", fields: [
            "resources": String(builtinNoiseTextures.count),
            "status": builtinNoiseTextures.count == allNames.count ? "ready" : "partial"
        ])
    }

    /// Decode the three upstream projectM idle TGA payloads without routing
    /// them through an image framework that may reinterpret TGA origin or
    /// alpha. The OpenGL reference loads these exact bytes through SOIL with
    /// alpha multiplication enabled; this decoder preserves that contract.
    private func makeIdleShapeTexturesIfNeeded(device: MTLDevice) {
        guard preset.identifier == "projectm.idle" else { return }
        for name in ["idlem", "idleheadphones"] where idleShapeTextures[name] == nil {
            guard !attemptedIdleTextureNames.contains(name) else { continue }
            attemptedIdleTextureNames.insert(name)
            var length = 0
            let sourceBytes = name.withCString { projectmd_idle_texture_bytes($0, &length) }
            guard let sourceBytes, length > 0 else {
                diagnostics.record(event: "renderer.idle.texture.missing", fields: ["name": name])
                continue
            }
            let data = Data(bytes: sourceBytes, count: length)
            guard let texture = makeProjectMDTGATexture(data: data, device: device) else {
                diagnostics.record(event: "renderer.idle.texture.decode_failed", fields: ["name": name])
                continue
            }
            idleShapeTextures[name] = texture
            diagnostics.record(event: "renderer.idle.texture.ready", fields: [
                "name": name,
                "bytes": String(length)
            ])
        }
    }

    private func makeProjectMDTGATexture(data: Data, device: MTLDevice) -> MTLTexture? {
        let bytes = [UInt8](data)
        guard bytes.count >= 18,
              bytes[1] == 0,
              bytes[2] == 10,
              bytes[16] == 32 else { return nil }
        let width = Int(bytes[12]) | (Int(bytes[13]) << 8)
        let height = Int(bytes[14]) | (Int(bytes[15]) << 8)
        guard width > 0, height > 0 else { return nil }
        let originTop = (bytes[17] & 0x20) != 0
        let originRight = (bytes[17] & 0x10) != 0
        let pixelCount = width * height
        var rgba = [UInt8](repeating: 0, count: pixelCount * 4)
        var cursor = 18
        var sourcePixel = 0

        func readPixel() -> (UInt8, UInt8, UInt8, UInt8)? {
            guard cursor + 4 <= bytes.count else { return nil }
            let blue = bytes[cursor]
            let green = bytes[cursor + 1]
            let red = bytes[cursor + 2]
            let alpha = bytes[cursor + 3]
            cursor += 4
            return (red, green, blue, alpha)
        }

        while sourcePixel < pixelCount {
            guard cursor < bytes.count else { return nil }
            let packet = bytes[cursor]
            cursor += 1
            let count = Int(packet & 0x7f) + 1
            guard sourcePixel + count <= pixelCount else { return nil }
            if packet & 0x80 != 0 {
                guard let pixel = readPixel() else { return nil }
                for _ in 0..<count {
                    let x = sourcePixel % width
                    let sourceY = sourcePixel / width
                    let y = originTop ? sourceY : height - 1 - sourceY
                    let outputX = originRight ? width - 1 - x : x
                    let destination = (y * width + outputX) * 4
                    let alpha = Float(pixel.3) / 255
                    rgba[destination] = UInt8((Float(pixel.0) * alpha).rounded())
                    rgba[destination + 1] = UInt8((Float(pixel.1) * alpha).rounded())
                    rgba[destination + 2] = UInt8((Float(pixel.2) * alpha).rounded())
                    rgba[destination + 3] = pixel.3
                    sourcePixel += 1
                }
            } else {
                for _ in 0..<count {
                    guard let pixel = readPixel() else { return nil }
                    let x = sourcePixel % width
                    let sourceY = sourcePixel / width
                    let y = originTop ? sourceY : height - 1 - sourceY
                    let outputX = originRight ? width - 1 - x : x
                    let destination = (y * width + outputX) * 4
                    let alpha = Float(pixel.3) / 255
                    rgba[destination] = UInt8((Float(pixel.0) * alpha).rounded())
                    rgba[destination + 1] = UInt8((Float(pixel.1) * alpha).rounded())
                    rgba[destination + 2] = UInt8((Float(pixel.2) * alpha).rounded())
                    rgba[destination + 3] = pixel.3
                    sourcePixel += 1
                }
            }
        }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = [.shaderRead]
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        rgba.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            texture.replace(
                region: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0,
                withBytes: baseAddress,
                bytesPerRow: width * 4
            )
        }
        return texture
    }
    private func makeFeedbackTexturesIfNeeded(device: MTLDevice, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        guard feedbackTextures.count != 2 || textureSize != size || blurTextures.count != 6
                || flippedMainTexture == nil else {
            return
        }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: Int(size.width),
            height: Int(size.height),
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        feedbackTextures = [
            device.makeTexture(descriptor: descriptor),
            device.makeTexture(descriptor: descriptor)
        ].compactMap { $0 }
        let motionDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rg32Float,
            width: Int(size.width),
            height: Int(size.height),
            mipmapped: false
        )
        motionDescriptor.usage = [.renderTarget, .shaderRead]
        motionVectorTexture = device.makeTexture(descriptor: motionDescriptor)
        transitionTexture = device.makeTexture(descriptor: descriptor)
        legacyCompositeTexture = device.makeTexture(descriptor: descriptor)
        lastPresentedTexture = nil
        lastPresentedWasSemantic = false
        transitionPending = false
        transitionProgress = 1
        waveformTexture = device.makeTexture(descriptor: descriptor)
        flippedMainTexture = device.makeTexture(descriptor: descriptor)
        blurTextures.removeAll(keepingCapacity: true)
        var blurWidth = Int(size.width.rounded())
        var blurHeight = Int(size.height.rounded())
        for pass in 0..<6 {
            if pass.isMultiple(of: 2) || pass < 2 {
                blurWidth = max(16, blurWidth / 2)
                blurHeight = max(16, blurHeight / 2)
            }
            // Match projectM's renderer allocation exactly.  Its blur
            // framebuffer rounds the working width down to the nearest
            // 16-pixel block (with the same +3 guard used upstream), rather
            // than rounding each reduced level up.
            let alignedWidth = max(16, ((blurWidth + 3) / 16) * 16)
            let alignedHeight = max(16, ((blurHeight + 3) / 4) * 4)
            let blurTextureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: alignedWidth,
                height: alignedHeight,
                mipmapped: false
            )
            blurTextureDescriptor.usage = [.renderTarget, .shaderRead]
            guard let texture = device.makeTexture(descriptor: blurTextureDescriptor) else {
                blurTextures.removeAll(keepingCapacity: true)
                blurTextureSize = .zero
                return
            }
            blurTextures.append(texture)
        }
        blurTextureSize = size
        // projectM starts with framebuffer 1 as the previous/raw history and
        // framebuffer 0 as the first current draw target.  Keep that
        // attachment role on the first Metal frame; swapping the logical
        // index is not equivalent when DrawInitialImage seeds the previous
        // framebuffer before the first warp.
        readTextureIndex = 1
        hasRenderedWarp = false
        feedbackTexturesNeedInitialization = true
        textureSize = size
    }
}
