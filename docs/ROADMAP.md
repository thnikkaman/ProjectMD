# ProjectMD roadmap

## Milestone 0 — repository and decisions

- Create the repository and record the projectM version to integrate.
- Keep the visualizer behind a narrow C-compatible bridge rather than exposing
  C++ types throughout Swift.
- Define an audio-source interface so playback can later be replaced or moved
  into a music-player feature.
- Decide and document the initial graphics backend.

## Milestone 1 — smallest feasible iPhone proof of concept

Target: an app that launches on an iPhone and visibly reacts to audio played by
the app.

- Create an Xcode iOS app target on the Mac.
- Build projectM as an arm64 static library or embedded framework.
- Exclude the desktop SDL frontend and use an iOS-owned view.
- Use Metal as the iOS renderer from the first validated target; keep the
  backend behind `MetalVisualizerView`/`MetalPreviewRenderer` boundaries.
- Bundle a small, legally cleared preset and texture set.
- Use `AVAudioEngine` or an app-owned decoder/player to produce PCM frames.
- Convert the audio callback data into projectM's expected channel/sample
  format without blocking the real-time audio thread.
- Render through a display-linked loop and add pause/resume behavior.
- Test on a physical iPhone with silent, simple, and shader-heavy presets.

## Milestone 2 — usable visualizer shell

- Add preset browsing, favorites, shuffle, and transition timing.
- Add a settings screen for render resolution, frame rate, and quality.
- Add a diagnostics screen showing audio format, render time, dropped frames,
  and shader failures.
- Move preset and texture lookup into an asset/resource service.
- Add graceful fallback behavior for incompatible presets.

## Milestone 3 — Metal cutover and projectM parity

- The initial Metal cutover is implemented: `MTKView` owns the display path,
  the translated MSL is in the Xcode target, and the iOS target no longer
  links the OpenGL host or archive.
- The signed Metal build has launched on Daniel’s paired iPhone; the remaining
  physical gates are sustained performance, memory, thermal, latency, and
  interaction coverage.
- Continue inventorying the projectM renderer's OpenGL operations and shader
  stages as the reference for semantic parity.
- Define a renderer-neutral frame/resource interface.
- Implement Metal textures, render targets, blending, feedback buffers, and
  command-buffer submission.
- Translate or compile projectM-generated shader programs for Metal.
- Compare Metal output against the OpenGL reference using fixed audio fixtures.
- Complete feature-corpus, signed physical-device, performance, and thermal
  gates before calling the Metal path projectM-compatible.
- Execute the dependency-aware work packages and acceptance protocols in
  [`PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md`](PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md)
  before making a full-parity or sustained-performance claim.

## Milestone 4 — music-player integration

- Implement a player abstraction that can supply decoded PCM and metadata.
- Connect local files and supported network streams first.
- Add MusicKit/library integration only within Apple's permitted APIs.
- Keep playback, visualization, and UI state independently testable.
- Add background, interruption, route-change, Bluetooth, and lock-screen
  behavior appropriate to the player feature.

## Validation gates

- Every milestone must build for simulator and physical arm64 device.
- Audio tests must use deterministic PCM fixtures as well as live playback.
- Rendering tests must cover preset loading, feedback buffers, textures, and
  shader compilation failures.
- Physical-device acceptance must report battery, thermal behavior, memory,
  frame rate, and audio-to-visual latency separately from automated checks.
