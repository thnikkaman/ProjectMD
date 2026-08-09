import Foundation
import Metal
import MetalKit

/// The renderer-facing contract used by the Metal migration.
///
/// This object deliberately does not replace the working OpenGL ES surface yet.
/// It establishes the Metal resource and frame lifecycle first, so the Mac can
/// validate the graphics boundary before projectM's render passes are moved.
final class ProjectMDMetalRenderer: NSObject, MTKViewDelegate {
    private let diagnostics: ProjectMDDiagnostics
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let pipelineState: MTLRenderPipelineState
    private var time: Float = 0
    private var audioLevel: Float = 0
    private var frameCount = 0
    private var lastSize = CGSize.zero

    var isReady: Bool { true }

    init?(view: MTKView, diagnostics: ProjectMDDiagnostics) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let commandQueue = device.makeCommandQueue() else {
            return nil
        }

        do {
            let library = try device.makeDefaultLibrary(bundle: Bundle(for: ProjectMDMetalRenderer.self))
            guard let vertexFunction = library.makeFunction(name: "projectmd_metal_vertex"),
                  let fragmentFunction = library.makeFunction(name: "projectmd_metal_fragment") else {
                return nil
            }

            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertexFunction
            descriptor.fragmentFunction = fragmentFunction
            descriptor.colorAttachments[0].pixelFormat = view.colorPixelFormat
            self.pipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            diagnostics.record(event: "renderer.metal.unavailable", fields: ["message": error.localizedDescription])
            return nil
        }

        self.device = device
        self.commandQueue = commandQueue
        self.diagnostics = diagnostics
        super.init()

        view.device = device
        view.framebufferOnly = true
        view.enableSetNeedsDisplay = false
        view.delegate = self
        diagnostics.record(event: "renderer.metal.ready", fields: [
            "backend": "metal",
            "stage": "surface-and-present"
        ])
    }

    /// Matches the OpenGL bridge's audio handoff without making the audio
    /// callback depend on a Metal command buffer or render-thread lock.
    func submitAudioLevel(_ level: Float) {
        audioLevel = max(0, min(level, 1))
    }

    func drawableSizeWillChange(_ size: CGSize) {
        lastSize = size
        diagnostics.record(event: "renderer.metal.resize", fields: [
            "width": String(Int(size.width)),
            "height": String(Int(size.height))
        ])
    }

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            return
        }

        time += 1 / Float(max(view.preferredFramesPerSecond, 1))
        let uniforms = ProjectMDMetalFrameUniforms(
            time: time,
            audioLevel: audioLevel,
            drawableWidth: Float(max(view.drawableSize.width, 1)),
            drawableHeight: Float(max(view.drawableSize.height, 1))
        )

        encoder.setRenderPipelineState(pipelineState)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<ProjectMDMetalFrameUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()

        frameCount += 1
        if frameCount == 1 {
            diagnostics.record(event: "renderer.metal.frame", fields: [
                "stage": "surface-and-present",
                "width": String(Int(lastSize.width)),
                "height": String(Int(lastSize.height))
            ])
        }
    }
}

private struct ProjectMDMetalFrameUniforms {
    var time: Float
    var audioLevel: Float
    var drawableWidth: Float
    var drawableHeight: Float
}
