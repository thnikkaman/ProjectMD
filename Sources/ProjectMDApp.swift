import SwiftUI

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

    private let playbackController: PlaybackController
    private let visualizerController: VisualizerController

    init(
        playbackController: PlaybackController = AppOwnedPlaybackController(),
        visualizerController: VisualizerController = ProjectMVisualizerController()
    ) {
        self.playbackController = playbackController
        self.visualizerController = visualizerController
    }

    func startProofOfConcept() {
        playbackController.start()
        visualizerController.start()
        playbackState = playbackController.state
        rendererState = visualizerController.state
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
        }
        .padding()
    }
}
