# iOS renderer boundary

ProjectMD pins projectM `v4.1.7`, but that release's upstream CMake logic
rejects OpenGL ES when the platform is iOS. The app therefore keeps two
separate boundaries:

1. `ProjectMBridge` owns the future C-compatible projectM calls and PCM feed.
   The current `CProjectMBridge` now crosses the Swift/C boundary and reports
   `metal-adaptation-not-linked` without pretending that projectM is ready.
2. `MetalPreviewRenderer` currently validates the iOS display surface and
   owns a first Metal-backed feedback slice: two rotating RGBA render
   textures, a fullscreen warp fragment, and a final present pass. It can run
   without starting audio; the PCM level remains an optional input until the
   audio phase is resumed.
3. `ProjectMDPreset` supplies the original bundled `Concentric Feedback`
   parameter set. Its time, zoom, rotation, warp, decay, ring, orbit, and tint
   values are uploaded through a 64-byte Metal uniform block.

## Upstream-to-Metal mapping

The projectM renderer is organized around OpenGL framebuffers and textures,
GLSL 3.30 preset/transition shaders, and a per-frame render call. The first
iOS mapping is therefore:

- `Renderer::Framebuffer` read/draw attachments → two `MTLTexture` feedback
  targets rotated once per frame.
- fullscreen quad vertex path → `projectmd_fullscreen_vertex`.
- preset warp/feedback fragment stage →
  `projectmd_feedback_fragment` with a bounded UV distortion and prior-frame
  sample.
- default framebuffer presentation → `projectmd_present_fragment` into the
  `MTKView` drawable.
- projectM's texture/sampler ownership → explicit Metal sampler and texture
  resources owned by `MetalPreviewRenderer`.

This slice deliberately does not translate MilkDrop expressions, GLSL
shaders, transitions, noise textures, or projectM's C++ preset engine. Those
remain the next adaptation layers, and the current generated pattern must not
be described as projectM output.

The next projectM integration work must inventory the upstream renderer's
OpenGL calls, shader assumptions, feedback textures, and framebuffer lifecycle
before selecting a platform strategy. A Metal implementation should be added
behind the same renderer ownership boundary and compared against fixed audio
fixtures. The current blue pulse is a diagnostic preview, not projectM output.
