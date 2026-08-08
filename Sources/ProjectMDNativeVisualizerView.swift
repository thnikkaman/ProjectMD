import Foundation
import GLKit
import SwiftUI

/// The native projectM display surface. projectM renders into the current
/// OpenGL ES framebuffer; no Metal shader or translated family pipeline is
/// involved here.
struct ProjectMDNativeVisualizerView: UIViewRepresentable {
    let isActive: Bool
    let levelProvider: PCMLevelProvider
    let diagnostics: ProjectMDDiagnostics
    let renderStats: ProjectMDRenderStats
    let preset: ProjectMDPreset
    let textureURL: URL?
    let frameRate: ProjectMDFrameRate

    func makeCoordinator() -> Coordinator {
        Coordinator(
            levelProvider: levelProvider,
            diagnostics: diagnostics,
            renderStats: renderStats,
            preset: preset,
            textureURL: textureURL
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
        context.coordinator.attach(to: view, isActive: isActive, frameRate: frameRate.rawValue)
        return view
    }

    func updateUIView(_ view: GLKView, context: Context) {
        context.coordinator.setActive(isActive, frameRate: frameRate.rawValue)
        context.coordinator.updatePreset(preset)
        context.coordinator.updateTextureURL(textureURL)
    }

    final class Coordinator: NSObject, GLKViewDelegate {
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
        private var lastSize = CGSize.zero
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
        private var transitionTelemetryFramesRemaining = 0
        private var transitionTelemetryFrameIndex = 0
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
            textureURL: URL?
        ) {
            self.levelProvider = levelProvider
            self.diagnostics = diagnostics
            self.renderStats = renderStats
            self.preset = preset
            self.textureURL = textureURL
        }

        func attach(to view: GLKView, isActive: Bool, frameRate: Int) {
            self.view = view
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
            hasSynchronizedInitialPreset = false
        }

        @objc private func displayTick() {
            guard active else { return }
            guard let view, let window = view.window, !view.isHidden, view.alpha > 0 else { return }
            let visibleRect = view.convert(view.bounds, to: window)
            guard visibleRect.intersects(window.bounds) else { return }
            view.display()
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
                let expectedFrames = Int(1.0 * Double(max(frameRate, 1)))
                transitionTelemetryFramesRemaining = max(expectedFrames, 1)
                transitionTelemetryFrameIndex = 0
                diagnostics.record(event: "renderer.transition.request", fields: [
                    "preset": preset.identifier,
                    "smooth": "true",
                    "expected_frames": String(expectedFrames),
                    "duration_seconds": "1.0"
                ])
            }
            diagnostics.record(event: smooth ? "renderer.transition.begin" : "renderer.native.preset.loaded", fields: ["backend": "projectm-opengles"])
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
            if size != lastSize {
                lastSize = size
                projectmd_native_projectm_set_window_size(renderer, Int(size.width), Int(size.height))
            }
            var targetFramebuffer: GLint = 0
            glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &targetFramebuffer)
            projectmd_native_projectm_set_target_framebuffer(renderer, UInt32(max(targetFramebuffer, 0)))
            let transitionTelemetryActive = transitionTelemetryFramesRemaining > 0
            let glErrorBefore = glGetError()
            var viewportBefore = [GLint](repeating: 0, count: 4)
            var vaoBefore: GLint = 0
            var framebufferBefore: GLint = 0
            glGetIntegerv(GLenum(GL_VIEWPORT), &viewportBefore)
            glGetIntegerv(GLenum(GL_VERTEX_ARRAY_BINDING), &vaoBefore)
            glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &framebufferBefore)
            let blendBefore = glIsEnabled(GLenum(GL_BLEND)) != 0
            let scissorBefore = glIsEnabled(GLenum(GL_SCISSOR_TEST)) != 0
            let frameCount = levelProvider.readNativePCM(into: &nativePCMSamples)
            if frameCount > 0 {
                nativePCMSamples.withUnsafeBufferPointer { samples in
                    projectmd_native_projectm_add_stereo_pcm(renderer, samples.baseAddress, frameCount)
                }
            }
            if !loggedRenderBegin {
                loggedRenderBegin = true
                diagnostics.record(event: "renderer.native.frame.begin", fields: ["width": String(Int(size.width)), "height": String(Int(size.height))])
            }
            projectmd_native_projectm_render(renderer)
            let glErrorAfter = glGetError()
            var viewportAfter = [GLint](repeating: 0, count: 4)
            var vaoAfter: GLint = 0
            var framebufferAfter: GLint = 0
            glGetIntegerv(GLenum(GL_VIEWPORT), &viewportAfter)
            glGetIntegerv(GLenum(GL_VERTEX_ARRAY_BINDING), &vaoAfter)
            glGetIntegerv(GLenum(GL_FRAMEBUFFER_BINDING), &framebufferAfter)
            let blendAfter = glIsEnabled(GLenum(GL_BLEND)) != 0
            let scissorAfter = glIsEnabled(GLenum(GL_SCISSOR_TEST)) != 0
            if transitionTelemetryActive {
                let telemetryIndex = transitionTelemetryFrameIndex
                if telemetryIndex % 10 == 0 || glErrorBefore != GLenum(GL_NO_ERROR) || glErrorAfter != GLenum(GL_NO_ERROR) {
                    diagnostics.record(event: "renderer.transition.frame", fields: [
                        "index": String(telemetryIndex),
                        "target_fbo": String(targetFramebuffer),
                        "before_fbo": String(framebufferBefore),
                        "after_fbo": String(framebufferAfter),
                        "before_vao": String(vaoBefore),
                        "after_vao": String(vaoAfter),
                        "before_viewport": viewportBefore.map(String.init).joined(separator: ","),
                        "after_viewport": viewportAfter.map(String.init).joined(separator: ","),
                        "before_blend": blendBefore ? "true" : "false",
                        "after_blend": blendAfter ? "true" : "false",
                        "before_scissor": scissorBefore ? "true" : "false",
                        "after_scissor": scissorAfter ? "true" : "false",
                        "gl_error_before": String(glErrorBefore),
                        "gl_error_after": String(glErrorAfter)
                    ])
                }
                transitionTelemetryFrameIndex += 1
                transitionTelemetryFramesRemaining -= 1
                if transitionTelemetryFramesRemaining == 0 {
                    diagnostics.record(event: "renderer.transition.telemetry.end", fields: [
                        "frames": String(transitionTelemetryFrameIndex)
                    ])
                }
            }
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
                renderStats.update(
                    fps: measuredFPS,
                    frameTimeMilliseconds: averageRenderMilliseconds,
                    frameCount: measuredFrameCount,
                    droppedFrames: misses
                )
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
            if let renderer {
                projectmd_native_projectm_destroy(renderer)
            }
        }
    }
}
