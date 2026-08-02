# ProjectMD development handoff

Last updated: 2026-08-02

## Current state

- Project: ProjectMD
- Purpose: iPhone MilkDrop/projectM visualizer that can later live inside a
  music player.
- Host used for scaffold: SaiyanServer, Windows.
- Mac checkout: `/Users/brian/ProjectMD` on `main`, cloned from
  `https://github.com/thnikkaman/ProjectMD.git`.
- Repository state: first local iOS app target, diagnostics logger, pinned
  projectM source, AVAudioEngine PCM source, adapter, and C-compatible
  projectM bridge seam are implemented locally; the commit is not yet pushed.
- Toolchain evidence: Xcode 26.6 (17F113), Swift 6.3.3, deployment target
  iOS 17.0, Swift language mode 5.0.
- Validation evidence: `xcodebuild -list` succeeded; unsigned Debug builds
  succeeded for both `iphonesimulator` and `iphoneos` arm64 targets.
- Renderer checks: `Tools/RendererChecks.sh` compiles the Metal shader into a
  metallib and verifies the three entry points, two-texture feedback contract,
  texture rotation, drawable resize hook, guarded render-pass path, and the
  64-byte preset uniform-buffer contract.
- Build warnings: Xcode reports the existing empty supported-platforms
  destination warning; AppIntents metadata extraction is skipped because the
  target has no AppIntents dependency. Neither blocked compilation.
- Runtime state: the updated Debug build is installed and launched on the
  iPhone 17 Pro simulator (`75BAB492-8B4C-4496-889C-020C7E746243`). Diagnostics
  logging is enabled. The Metal feedback preview now starts immediately on
  launch, without starting audio; the proof-of-concept audio button was not
  activated for this renderer validation.
- Diagnostics: the app now has opt-in local structured logging at
  `Documents/ProjectMD-Diagnostics.log`, with a 512 KiB bound and a UI preview.
  Events cover launch, playback state, PCM-adapter readiness, renderer state,
  and diagnostic-toggle changes. Logging is disabled by default and no audio,
  credentials, or authenticated URLs are recorded.
- Dependency: official projectM `v4.1.7` is vendored under
  `vendor/projectm/libprojectM-4.1.7/` with its SHA-256 and LGPL record in
  `vendor/projectm/PROJECTM-4.1.7.md`. Upstream CMake currently rejects iOS
  OpenGL ES builds, so no projectM binary is claimed yet.
- Bridge status: `CProjectMBridge` is wired through the bridging header and
  reports `metal-adaptation-not-linked`. It intentionally remains unavailable
  until the renderer adaptation is implemented; no projectM symbols are linked
  and no audio work was changed in this step.
- Renderer: a first Metal-backed feedback preview now runs at a preferred
  60 FPS without audio. It owns two rotating RGBA render textures, a
  fullscreen warp/feedback fragment, and a present pass into the MTKView
  drawable. The original bundled `Concentric Feedback` preset supplies
  time/zoom/rotation/warp/decay/ring/orbit/tint parameters through the Metal
  uniform block. It is still not projectM output.
- PCM transport: `ProjectMDPCMLevel.c` uses a C11 atomic float so the audio
  tap can publish RMS level without Swift locks, queues, file I/O, or UI work.
  The Metal renderer reads that level on its display callback.
- Simulator evidence: the Metal feedback build was installed and launched on
  the iPhone 17 Pro simulator. A screenshot visually confirmed animated
  concentric feedback rings before audio started. Diagnostics recorded the
  fallback reason `metal-adaptation-not-linked` and the Metal preview path;
  audio was not started for this validation. The latest launch also recorded
  `renderer.metal.resize`, `renderer.metal.resources.ready` with two textures,
  the preset identifier/version, and a 60-frame cadence event. A clean launch
  screenshot confirmed the parameterized rings after correcting a 16-byte vs
  64-byte uniform upload mismatch.
- Runtime observation: the first Metal preview build showed a black framed
  surface in the simulator. The render-pass clear color was moved before
  encoder creation. The corrected build is installed and the simulator
  visually confirmed the preview is working.
- Canonical engine candidate: projectM, not the original Windows/DirectX
  MilkDrop plugin.

## Decisions recorded

- Start with app-owned playback and PCM feeding. Do not promise capture of
  arbitrary audio produced by unrelated iPhone apps.
- Keep the visualizer behind a bridge and renderer interface.
- Use the shortest viable graphics path for the proof of concept, then plan a
  Metal backend for a durable App Store implementation.

## Exact next continuation point

1. Translate the first projectM/MilkDrop expression subset into Metal
   uniforms and shader stages behind `ProjectMBridge`, keeping the original
   Concentric Feedback preset as the fallback fixture.
2. Add transition and waveform stages only after deterministic shader tests
   cover their resource lifecycles.
3. Run on a physical iPhone and record measured frame rate and latency.

Tomorrow's starting point is item 1. Keep audio integration deferred, use
`Tools/RendererChecks.sh` before simulator inspection, and do not claim
projectM output until the translated expression subset is actually rendered.

## Not yet verified

- Physical-device install and runtime acceptance
- projectM iOS static-library build
- OpenGL ES or Metal rendering on iPhone
- audio-session behavior
- preset licensing for redistribution
- App Store compliance
