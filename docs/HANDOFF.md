# ProjectMD development handoff

## Current state

- Project: ProjectMD
- Purpose: iPhone MilkDrop/projectM visualizer that can later live inside a
  music player.
- Host used for scaffold: SaiyanServer, Windows.
- Mac checkout: `/Users/brian/ProjectMD` on `main`, cloned from
  `https://github.com/thnikkaman/ProjectMD.git`.
- Repository state: first local iOS app target, diagnostics logger, pinned
  projectM source, AVAudioEngine PCM source, adapter, and explicit projectM
  bridge boundary are implemented in the current local commit after this
  update; the commit is not yet pushed.
- Toolchain evidence: Xcode 26.6 (17F113), Swift 6.3.3, deployment target
  iOS 17.0, Swift language mode 5.0.
- Validation evidence: `xcodebuild -list` succeeded; unsigned Debug builds
  succeeded for both `iphonesimulator` and `iphoneos` arm64 targets.
- Build warnings: Xcode reports the existing empty supported-platforms
  destination warning; AppIntents metadata extraction is skipped because the
  target has no AppIntents dependency. Neither blocked compilation.
- Runtime state: the updated Debug build is installed and launched on the
  iPhone 17 Pro simulator (`75BAB492-8B4C-4496-889C-020C7E746243`). Diagnostics
  logging is enabled. The current Metal preview launch is recorded; the proof
  of concept button has not yet been activated after this update.
- Diagnostics: the app now has opt-in local structured logging at
  `Documents/ProjectMD-Diagnostics.log`, with a 512 KiB bound and a UI preview.
  Events cover launch, playback state, PCM-adapter readiness, renderer state,
  and diagnostic-toggle changes. Logging is disabled by default and no audio,
  credentials, or authenticated URLs are recorded.
- Dependency: official projectM `v4.1.7` is vendored under
  `vendor/projectm/libprojectM-4.1.7/` with its SHA-256 and LGPL record in
  `vendor/projectm/PROJECTM-4.1.7.md`. Upstream CMake currently rejects iOS
  OpenGL ES builds, so no projectM binary is claimed yet.
- Renderer: a clear-only MetalKit preview surface now runs at a preferred
  60 FPS while playback is active. It validates the iOS display surface and
  cadence and now reacts to the PCM adapter's lock-free RMS level; it is not
  projectM output.
- PCM transport: `ProjectMDPCMLevel.c` uses a C11 atomic float so the audio
  tap can publish RMS level without Swift locks, queues, file I/O, or UI work.
  The Metal renderer reads that level on its display callback.
- Simulator evidence: the PCM-reactive build was installed and visually
  confirmed working. The latest log recorded stereo 44.1 kHz, 512-frame audio,
  `transport=lock-free-atomic-level`, `audio.engine.started`, a 60 FPS Metal
  preview, and the expected unavailable projectM backend.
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

1. Design the iOS renderer adaptation for the pinned projectM source before
   attempting a static-library build.
2. Replace `UnavailableProjectMBridge` with a narrow C-compatible bridge and
   add a legally cleared bundled preset.
3. Feed the generated/app-owned PCM through that bridge and verify one preset
   renders.
4. Run on a physical iPhone and record measured frame rate and latency.

## Not yet verified

- Physical-device install and runtime acceptance
- projectM iOS static-library build
- OpenGL ES or Metal rendering on iPhone
- audio-session behavior
- preset licensing for redistribution
- App Store compliance
