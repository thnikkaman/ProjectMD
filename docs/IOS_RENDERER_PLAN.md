# iOS renderer boundary

ProjectMD pins projectM `v4.1.7`. The iOS target now uses one app renderer
boundary: Metal owns presentation, while the renderer-independent C bridge
retains the projectM-Eval expression/shape runtime. The vendored upstream
OpenGL source remains reference material and is not linked into the app.

The boundaries are:

1. `ProjectMBridge` owns the future C-compatible projectM calls and PCM feed.
   The current `CProjectMBridge` crosses the Swift/C boundary, links the
   upstream C-only `projectM-Eval` component, and exposes a small translated
   Metal MilkDrop subset. A persistent upstream evaluator program combines
   time and three analyzed audio bands, then supplies one bounded expression
   signal to the Metal frame uniforms. A deterministic setup probe reports
   `projectm-eval-ready+metal-milkdrop-subset`; this is an expression-engine
   slice, not the upstream projectM renderer.
2. `MetalPreviewRenderer` currently validates the iOS display surface and
   owns a first Metal-backed feedback slice: two rotating RGBA render
   textures, a fullscreen warp fragment, and a final present pass. It can run
   without starting audio; the PCM level remains an optional input until the
   audio phase is resumed.
3. `ProjectMDPreset` supplies the original bundled `Concentric Feedback`
   parameter set. Its time, zoom, rotation, warp, decay, ring, orbit, and tint
   values are uploaded through a 64-byte Metal uniform block.

Preset resources now pass through `ProjectMDPresetCatalog`, which loads the
app-owned `.milk` metadata files and maps a small set of standard MilkDrop
scalar aliases into `ProjectMDPreset`. Missing or malformed resources fall back
to the compiled defaults. This is a resource/parser boundary, not yet a full
MilkDrop interpreter: compositing shaders and texture packs remain unsupported,
while a bounded per-frame subset includes persistent local variables.
Standard wavecode equation blocks are parsed separately and evaluated in source
order for every waveform sample; their sample output feeds the Metal waveform
texture and existing wavecode compositing path.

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

The translated subset now eases in through a bounded transition parameter and
adds a separate procedural waveform overlay pass. The PCM adapter supplies
bounded Goertzel measurements for three fixed frequency bands; this is a
real-time-friendly first analysis stage, not a general-purpose FFT waveform.

Fractal Bloom is a separate Metal family rather than another parameter variant:
it folds the complex plane into audio-reactive petals, iterates a bounded
escape field, and mixes the result with feedback and spectrum energy.

This slice deliberately does not parse arbitrary MilkDrop preset equation
blocks, and it does not translate arbitrary GLSL shaders,
transitions, noise textures, or projectM's C++ preset engine.
Those remain the next adaptation layers; the current bounded evaluator signal
is a live compatibility seam, not full projectM output.

## First translated expression subset

The Metal adaptation evaluates a fixed, typed uniform block with four groups:
`timeAudio`, `motion`, `center`, and `color`. The supported values are time
plus three deterministic audio-reactive levels, zoom/rotation/decay/warp,
center and translation, and RGB/blend color. This gives the renderer a stable
place to add a real PCM spectrum and parsed preset expressions later without
putting parser or C++ ownership into SwiftUI.

The next projectM integration work must inventory the upstream renderer's
OpenGL calls, shader assumptions, feedback textures, and framebuffer lifecycle
as the reference for semantic parity. The current Metal output is a bounded
translated subset, not full upstream projectM output. Full parity and signed
physical-device acceptance remain separate gates in
`docs/METAL_PORT_PLAN.md`.
