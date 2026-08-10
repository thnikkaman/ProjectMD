import Foundation
import GLKit
import SwiftUI

/// The native projectM display surface. projectM renders into the current
/// OpenGL ES framebuffer; no Metal shader or translated family pipeline is
/// involved here.
struct ProjectMDNativeVisualizerView: UIViewRepresentable, Equatable {
    let isActive: Bool
    let levelProvider: PCMLevelProvider
    let diagnostics: ProjectMDDiagnostics
    let renderStats: ProjectMDRenderStats
    let preset: ProjectMDPreset
    private let presetIdentity: String
    let textureURL: URL?
    let frameRate: ProjectMDFrameRate
    let publishesRenderStats: Bool
    let lyricsEnabled: Bool
    let lyricsFeed: ProjectMDLyricsFeed?

    init(
        isActive: Bool,
        levelProvider: PCMLevelProvider,
        diagnostics: ProjectMDDiagnostics,
        renderStats: ProjectMDRenderStats,
        preset: ProjectMDPreset,
        textureURL: URL?,
        frameRate: ProjectMDFrameRate,
        publishesRenderStats: Bool = true,
        lyricsEnabled: Bool = false,
        lyricsFeed: ProjectMDLyricsFeed? = nil
    ) {
        self.isActive = isActive
        self.levelProvider = levelProvider
        self.diagnostics = diagnostics
        self.renderStats = renderStats
        self.preset = preset
        self.presetIdentity = preset.identifier
        self.textureURL = textureURL
        self.frameRate = frameRate
        self.publishesRenderStats = publishesRenderStats
        self.lyricsEnabled = lyricsEnabled
        self.lyricsFeed = lyricsFeed
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.presetIdentity == rhs.presetIdentity &&
            lhs.isActive == rhs.isActive &&
            lhs.lyricsEnabled == rhs.lyricsEnabled &&
            lhs.frameRate == rhs.frameRate &&
            lhs.publishesRenderStats == rhs.publishesRenderStats &&
            lhs.textureURL?.standardizedFileURL.path == rhs.textureURL?.standardizedFileURL.path
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            levelProvider: levelProvider,
            diagnostics: diagnostics,
            renderStats: renderStats,
            preset: preset,
            textureURL: textureURL,
            lyricsFeed: lyricsFeed,
            publishesRenderStats: publishesRenderStats
        )
    }

    func makeUIView(context: Context) -> GLKView {
        let glContext = EAGLContext(api: .openGLES3)!
        let view = GLKView(frame: .zero, context: glContext)
        view.delegate = context.coordinator
        view.drawableColorFormat = .RGBA8888
        view.drawableDepthFormat = .formatNone
        // The CADisplayLink below is the sole display driver. Leaving this enabled
        // lets UIKit/SwiftUI schedule an additional GLKView presentation while the
        // visualizer is embedded in the scrolling interface, which can corrupt the
        // shared Core Animation frame during a preset change.
        view.enableSetNeedsDisplay = false
        context.coordinator.attach(
            to: view,
            isActive: isActive,
            frameRate: frameRate.rawValue,
            lyricsEnabled: lyricsEnabled,
            lyricsFeed: lyricsFeed
        )
        return view
    }

    func updateUIView(_ view: GLKView, context: Context) {
        context.coordinator.updateTextureURL(textureURL)
        context.coordinator.updatePublishesRenderStats(publishesRenderStats)
        context.coordinator.updateLyrics(enabled: lyricsEnabled, feed: lyricsFeed)
        context.coordinator.setActive(isActive, frameRate: frameRate.rawValue)
        context.coordinator.updatePreset(preset)
    }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency GLKViewDelegate {
        private let levelProvider: PCMLevelProvider
        private let diagnostics: ProjectMDDiagnostics
        private let renderStats: ProjectMDRenderStats
        private var preset: ProjectMDPreset
        private var textureURL: URL?
        private var renderer: OpaquePointer?
        private weak var view: GLKView?
        private var displayLink: CADisplayLink?
        private var active = false
        private var frameRate = 60
        private var publishesRenderStats = true
        private var lastSize = CGSize.zero
        private var targetFramebuffer: UInt32?
        private let maximumDrawableScale: CGFloat = 0.5
        private var nativeDrawableScale: CGFloat = 1.0
        // projectM 4.1.7 consumes a 480-frame waveform window. Keep the
        // render-side drain bounded to that upstream contract.
        private var nativePCMSamples = Array(repeating: Float(0), count: 960)
        private var loggedRenderBegin = false
        private var loggedRenderEnd = false
        private var totalFrameCount = 0
        private var timingIntervalCount = 0
        private var timingWallElapsed = 0.0
        private var timingRenderElapsed = 0.0
        private var lastFrameStart = 0.0
        private var lyricsFeed: ProjectMDLyricsFeed?
        private var activeLyricKey: String?
        private var pendingLyricKey: String?
        private var preparingLyricKey: String?
        private var preparedLyricKey: String?
        private var preparedLyricAddress: UInt?
        private var lyricPreparationTask: Task<Void, Never>?
        private var lyricPreparationGeneration: UInt = 0
        private var lyricsEnabled = false
        // SwiftUI can call updateUIView immediately after attach. The native
        // renderer has already loaded its hard-cut initial preset by then,
        // but the first update may still carry the user's persisted preset.
        // Treat that synchronization as a hard cut so the default preset is
        // never shown as an unintended transition source at launch.
        private var hasSynchronizedInitialPreset = false

        init(
            levelProvider: PCMLevelProvider,
            diagnostics: ProjectMDDiagnostics,
            renderStats: ProjectMDRenderStats,
            preset: ProjectMDPreset,
            textureURL: URL?,
            lyricsFeed: ProjectMDLyricsFeed?,
            publishesRenderStats: Bool
        ) {
            self.levelProvider = levelProvider
            self.diagnostics = diagnostics
            self.renderStats = renderStats
            self.preset = preset
            self.textureURL = textureURL
            self.lyricsFeed = lyricsFeed
            self.publishesRenderStats = publishesRenderStats
        }

        func attach(
            to view: GLKView,
            isActive: Bool,
            frameRate: Int,
            lyricsEnabled: Bool,
            lyricsFeed: ProjectMDLyricsFeed?
        ) {
            self.view = view
            self.lyricsEnabled = lyricsEnabled
            self.lyricsFeed = lyricsFeed
            setActive(isActive, frameRate: frameRate)
        }

        func setActive(_ active: Bool, frameRate: Int) {
            self.active = active
            self.frameRate = max(frameRate, 1)
            if active {
                ensureRenderer()
                guard displayLink == nil else {
                    displayLink?.preferredFramesPerSecond = self.frameRate
                    return
                }
                let link = CADisplayLink(target: self, selector: #selector(displayTick))
                link.preferredFramesPerSecond = self.frameRate
                link.add(to: .main, forMode: .common)
                displayLink = link
            } else {
                displayLink?.invalidate()
                displayLink = nil
                releaseRenderer()
                resetLyricState()
            }
        }

        private func ensureRenderer() {
            guard renderer == nil, let view else { return }
            EAGLContext.setCurrent(view.context)
            let createdRenderer = projectmd_native_projectm_create()
            renderer = createdRenderer
            guard let createdRenderer,
                  projectmd_native_projectm_is_ready(createdRenderer) else {
                diagnostics.record(event: "renderer.native.unavailable", fields: ["backend": "projectm-opengles"])
                renderer = nil
                return
            }
            hasSynchronizedInitialPreset = false
            updatePreset(preset, smooth: false)
            diagnostics.record(event: "renderer.native.ready", fields: ["backend": "projectm-opengles", "version": "4.1.7"])
        }

        private func releaseRenderer() {
            guard let renderer else { return }
            if let view {
                EAGLContext.setCurrent(view.context)
            }
            projectmd_native_projectm_destroy(renderer)
            self.renderer = nil
            lastSize = .zero
            targetFramebuffer = nil
            hasSynchronizedInitialPreset = false
        }

        @objc private func displayTick() {
            guard active else { return }
            guard let view, let window = view.window, !view.isHidden, view.alpha > 0 else { return }
            let visibleRect = view.convert(view.bounds, to: window)
            guard visibleRect.intersects(window.bounds) else { return }
            adaptDrawableScaleIfNeeded(view)
            view.display()
        }

        private func adaptDrawableScaleIfNeeded(_ view: GLKView) {
            guard nativeDrawableScale != maximumDrawableScale else { return }
            setDrawableScale(maximumDrawableScale, on: view)
            diagnostics.record(event: "renderer.native.drawable_scale", fields: [
                "scale": String(format: "%.2f", maximumDrawableScale),
                "reason": "fullscreen_main_run_loop_budget"
            ])
        }

        private func setDrawableScale(_ scale: CGFloat, on view: GLKView) {
            guard view.bounds.width > 1, view.bounds.height > 1 else { return }
            let screenScale = view.window?.screen.scale ?? UIScreen.main.scale
            let target = CGSize(
                width: view.bounds.width * screenScale * scale,
                height: view.bounds.height * screenScale * scale
            )
            guard abs(CGFloat(view.drawableWidth) - target.width) > 1 || abs(CGFloat(view.drawableHeight) - target.height) > 1 else {
                nativeDrawableScale = scale
                return
            }
            // GLKView exposes drawableWidth/Height as read-only. Its drawable
            // size is controlled by the view's content scale factor.
            view.contentScaleFactor = screenScale * scale
            nativeDrawableScale = scale
            lastSize = .zero
        }

        func updatePreset(_ preset: ProjectMDPreset) {
            guard preset.identifier != self.preset.identifier else { return }
            self.preset = preset
            let smooth = hasSynchronizedInitialPreset
            hasSynchronizedInitialPreset = true
            updatePreset(preset, smooth: smooth)
        }

        func updateTextureURL(_ textureURL: URL?) {
            self.textureURL = textureURL
        }

        func updatePublishesRenderStats(_ publishes: Bool) {
            publishesRenderStats = publishes
        }

        func updateLyrics(enabled: Bool, feed: ProjectMDLyricsFeed?) {
            guard lyricsEnabled != enabled || lyricsFeed !== feed else { return }
            lyricsEnabled = enabled
            lyricsFeed = feed
            feed?.update(enabled: enabled)
            if !enabled, let renderer {
                projectmd_native_projectm_clear_lyric(renderer)
                resetLyricState()
            }
        }

        private func updatePreset(_ preset: ProjectMDPreset, smooth: Bool) {
            self.preset = preset
            guard let renderer, projectmd_native_projectm_is_ready(renderer) else { return }
            let path = preset.sourceURL?.path
                ?? Bundle.main.url(
                    forResource: "MilkDrop2077.034 The Escargot 006f",
                    withExtension: "milk",
                    subdirectory: "MilkDrop3Test/presets"
                )?.path
            guard let path else {
                diagnostics.record(event: "renderer.native.preset.missing", fields: ["preset": preset.identifier])
                return
            }
            let textureDirectory = URL(fileURLWithPath: path).deletingLastPathComponent().path
            let bundledTextureDirectory = Bundle.main.url(
                forResource: "textures",
                withExtension: nil,
                subdirectory: "MilkDrop3Test"
            )?.path
            let bundledSpritesDirectory = Bundle.main.url(
                forResource: "sprites",
                withExtension: nil,
                subdirectory: "MilkDrop3Test"
            )?.path
            let selectedTextureDirectory = textureURL?.deletingLastPathComponent().path
            let selectedIsBundled = selectedTextureDirectory?.contains("/MilkDrop3Test/") == true
            textureDirectory.withCString { primaryPath in
                if let selectedTextureDirectory, !selectedIsBundled {
                    selectedTextureDirectory.withCString { selectedPath in
                        if let bundledTextureDirectory {
                            bundledTextureDirectory.withCString { bundledPath in
                                projectmd_native_projectm_set_texture_paths(renderer, selectedPath, bundledPath)
                            }
                        } else {
                            projectmd_native_projectm_set_texture_paths(renderer, selectedPath, primaryPath)
                        }
                    }
                } else if let bundledTextureDirectory, let bundledSpritesDirectory {
                    bundledTextureDirectory.withCString { texturePath in
                        bundledSpritesDirectory.withCString { spritePath in
                            projectmd_native_projectm_set_texture_paths(renderer, texturePath, spritePath)
                        }
                    }
                } else if let bundledTextureDirectory {
                    bundledTextureDirectory.withCString { texturePath in
                        projectmd_native_projectm_set_texture_paths(renderer, texturePath, primaryPath)
                    }
                } else {
                    projectmd_native_projectm_set_texture_path(renderer, primaryPath)
                }
            }
            let loaded = path.withCString { projectmd_native_projectm_load_preset_file(renderer, $0, smooth) }
            if !loaded, let error = projectmd_native_projectm_last_error(renderer), !String(cString: error).isEmpty {
                diagnostics.record(event: "renderer.native.preset.failed", fields: ["message": String(cString: error)])
                return
            }
            if smooth {
                diagnostics.record(event: "renderer.transition.request", fields: [
                    "preset": preset.identifier,
                    "smooth": "true",
                    "expected_frames": String(max(frameRate, 1)),
                    "duration_seconds": "1.0"
                ])
            }
            diagnostics.record(event: smooth ? "renderer.transition.begin" : "renderer.native.preset.loaded", fields: ["backend": "projectm-opengles"])
        }

        private func prepareNativeLyric(renderer: OpaquePointer) {
            guard lyricsEnabled, let snapshot = lyricsFeed?.snapshot() else {
                if activeLyricKey != nil || pendingLyricKey != nil || preparedLyricAddress != nil {
                    projectmd_native_projectm_clear_lyric(renderer)
                    resetLyricState()
                }
                return
            }

            if activeLyricKey == nil {
                ensurePrepared(snapshot)
                if preparedLyricKey == snapshot.key {
                    applyPreparedLyric(snapshot, renderer: renderer)
                }
            } else if activeLyricKey != snapshot.key {
                ensurePrepared(snapshot)
                if preparedLyricKey == snapshot.key {
                    projectmd_native_projectm_set_lyric_progress(renderer, 1)
                    pendingLyricKey = snapshot.key
                }
            } else {
                projectmd_native_projectm_set_lyric_progress(renderer, snapshot.progress)
            }
        }

        private func installPendingLyric(renderer: OpaquePointer) {
            guard let pendingLyricKey,
                  let snapshot = lyricsFeed?.snapshot(),
                  snapshot.key == pendingLyricKey,
                  preparedLyricKey == pendingLyricKey else { return }
            self.pendingLyricKey = nil
            applyPreparedLyric(snapshot, renderer: renderer)
        }

        private func ensurePrepared(_ snapshot: ProjectMDLyricsFeed.Snapshot) {
            guard preparedLyricKey != snapshot.key,
                  preparingLyricKey != snapshot.key else { return }
            lyricPreparationTask?.cancel()
            destroyPreparedLyric()
            let key = snapshot.key
            let text = snapshot.text
            lyricPreparationGeneration &+= 1
            let generation = lyricPreparationGeneration
            preparingLyricKey = key
            lyricPreparationTask = Task { [weak self] in
                let address = await Task.detached(priority: .userInitiated) {
                    text.withCString { pointer in
                        projectmd_native_projectm_prepare_lyric(pointer).map { UInt(bitPattern: $0) }
                    }
                }.value
                guard !Task.isCancelled else {
                    if let address, let pointer = OpaquePointer(bitPattern: address) {
                        projectmd_native_projectm_destroy_prepared_lyric(pointer)
                    }
                    return
                }
                guard let self, self.lyricPreparationGeneration == generation else {
                    if let address, let pointer = OpaquePointer(bitPattern: address) {
                        projectmd_native_projectm_destroy_prepared_lyric(pointer)
                    }
                    return
                }
                self.preparingLyricKey = nil
                self.preparedLyricKey = key
                self.preparedLyricAddress = address
            }
        }

        private func applyPreparedLyric(
            _ snapshot: ProjectMDLyricsFeed.Snapshot,
            renderer: OpaquePointer
        ) {
            guard preparedLyricKey == snapshot.key,
                  let address = preparedLyricAddress,
                  let pointer = OpaquePointer(bitPattern: address) else { return }
            guard projectmd_native_projectm_apply_prepared_lyric(renderer, pointer) else { return }
            activeLyricKey = snapshot.key
            projectmd_native_projectm_set_lyric_progress(renderer, snapshot.progress)
            preparedLyricKey = nil
            preparedLyricAddress = nil
        }

        private func destroyPreparedLyric() {
            guard let address = preparedLyricAddress,
                  let pointer = OpaquePointer(bitPattern: address) else { return }
            projectmd_native_projectm_destroy_prepared_lyric(pointer)
            preparedLyricAddress = nil
            preparedLyricKey = nil
        }

        private func resetLyricState() {
            lyricPreparationTask?.cancel()
            lyricPreparationTask = nil
            destroyPreparedLyric()
            activeLyricKey = nil
            pendingLyricKey = nil
            preparingLyricKey = nil
        }

        func glkView(_ view: GLKView, drawIn rect: CGRect) {
            let frameStart = CACurrentMediaTime()
            EAGLContext.setCurrent(view.context)
            guard let renderer, projectmd_native_projectm_is_ready(renderer) else {
                glClearColor(0, 0, 0, 1)
                glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
                return
            }
            let size = CGSize(width: view.drawableWidth, height: view.drawableHeight)
            let drawableResized = size != lastSize
            if drawableResized {
                lastSize = size
                projectmd_native_projectm_set_window_size(renderer, Int(size.width), Int(size.height))
            }
            // GLKView can recreate its drawable framebuffer when SwiftUI
            // changes the surrounding hierarchy, even when the drawable size
            // is unchanged. Controls, favorites, and preset transitions all
            // cause those updates. Reacquire the current drawable every draw
            // callback so ProjectM never receives a stale FBO.
            var framebuffer: GLint = 0
            glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &framebuffer)
            let resolved = UInt32(max(framebuffer, 0))
            targetFramebuffer = resolved
            projectmd_native_projectm_set_target_framebuffer(renderer, resolved)
            let frameCount = levelProvider.readNativePCM(into: &nativePCMSamples)
            if frameCount > 0 {
                nativePCMSamples.withUnsafeBufferPointer { samples in
                    projectmd_native_projectm_add_stereo_pcm(renderer, samples.baseAddress, frameCount)
                }
            }
            prepareNativeLyric(renderer: renderer)
            if !loggedRenderBegin {
                loggedRenderBegin = true
                diagnostics.record(event: "renderer.native.frame.begin", fields: ["width": String(Int(size.width)), "height": String(Int(size.height))])
            }
            projectmd_native_projectm_render(renderer)
            installPendingLyric(renderer: renderer)
            let frameEnd = CACurrentMediaTime()
            let frameElapsed = frameEnd - frameStart
            if lastFrameStart > 0 {
                let wallInterval = frameStart - lastFrameStart
                if wallInterval > 0.5 {
                    timingIntervalCount = 0
                    timingWallElapsed = 0
                    timingRenderElapsed = 0
                } else {
                    timingIntervalCount += 1
                    timingWallElapsed += wallInterval
                }
            }
            lastFrameStart = frameStart
            totalFrameCount += 1
            timingRenderElapsed += frameElapsed
            if timingIntervalCount >= 15 {
                let measuredFPS = timingWallElapsed > 0
                    ? Double(timingIntervalCount) / timingWallElapsed
                    : 0
                let expectedFrames = timingWallElapsed * Double(frameRate)
                let misses = max(0, Int((expectedFrames - Double(timingIntervalCount)).rounded()))
                let measuredFrameCount = totalFrameCount
                let averageRenderMilliseconds = timingRenderElapsed
                    / Double(max(timingIntervalCount + 1, 1)) * 1000
                if publishesRenderStats {
                    renderStats.update(
                        fps: measuredFPS,
                        frameTimeMilliseconds: averageRenderMilliseconds,
                        frameCount: measuredFrameCount,
                        droppedFrames: misses
                    )
                }
                timingIntervalCount = 0
                timingWallElapsed = 0
                timingRenderElapsed = 0
            }
            if !loggedRenderEnd {
                loggedRenderEnd = true
                diagnostics.record(event: "renderer.native.frame.end")
            }
        }

        deinit {
            displayLink?.invalidate()
            lyricPreparationTask?.cancel()
            if let address = preparedLyricAddress,
               let pointer = OpaquePointer(bitPattern: address) {
                projectmd_native_projectm_destroy_prepared_lyric(pointer)
            }
            if let renderer {
                projectmd_native_projectm_destroy(renderer)
            }
        }
    }
}
