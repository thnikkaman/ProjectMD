# ProjectMD development handoff

Last updated: 2026-08-03

## Current state

- Project: ProjectMD
- Current release: `0.2.0` (build `2`), release tag `v0.2.0`.
- Purpose: iPhone MilkDrop/projectM visualizer that can later live inside a
  music player.
- Host used for scaffold: SaiyanServer, Windows.
- Mac checkout: `/Users/brian/ProjectMD` on `main`, cloned from
  `https://github.com/thnikkaman/ProjectMD.git`.
- Repository state: standalone iOS visualizer harness with the translated
  Metal MilkDrop subset, persisted imported presets, the official Cream of the
  Crop catalog, bounded per-frame equation support, and a channel-safe PCM
  analyzer aligned with Resonance. The current iteration is ready to commit
  and push from the ProjectMD feature branch.
- Toolchain evidence: Xcode 26.6 (17F113), Swift 6.3.3, deployment target
  iOS 17.0, Swift language mode 5.0.
- Validation evidence: `xcodebuild -list` succeeded; unsigned Debug builds
  succeeded for both `iphonesimulator` and `iphoneos` arm64 targets.
- Renderer checks: `Tools/RendererChecks.sh` compiles the Metal shader into a
  metallib and verifies the five entry points, two-texture feedback contract,
  texture rotation, drawable resize hook, guarded render-pass path, and the
  64-byte preset uniform-buffer contract.
- Build warnings: Xcode reports the existing empty supported-platforms
  destination warning; AppIntents metadata extraction is skipped because the
  target has no AppIntents dependency. Neither blocked compilation.
- Runtime state: the updated Debug build is installed, but not launched, on
  the iPhone 17 Pro simulator
  (`75BAB492-8B4C-4496-889C-020C7E746243`). The installed bundle is
  `com.thnikkaman.ProjectMD`, build `1`. The launch-time Metal feedback
  fallback remains available; pressing the proof-of-concept button selects the
  translated MilkDrop subset and starts the generated audio source.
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
  links the upstream C-only projectM-Eval component. It reports
  `projectm-eval-ready+metal-milkdrop-subset` after the deterministic
  expression probe, then enables the translated Metal stage; the upstream
  OpenGL projectM renderer is not linked.
- Renderer: a first Metal-backed feedback preview now runs at a preferred
  60 FPS without audio. It owns two rotating RGBA render textures, a
  fullscreen warp/feedback fragment, a translated MilkDrop subset fragment, a
  procedural waveform overlay fragment, and a present pass into the MTKView
  drawable. The original bundled
  `Concentric Feedback` preset supplies both the fallback parameters and the
  subset's typed time/audio, motion, center, and color uniforms. It is not the
  upstream projectM engine.
- PCM transport: `ProjectMDPCMLevel.c` uses a C11 atomic float so the audio
  tap can publish RMS level without Swift locks, queues, file I/O, or UI work.
  It now publishes RMS plus three atomic Goertzel measurements centered at
  220 Hz, 880 Hz, and 3520 Hz. The Metal renderer reads those levels on its
  display callback.
- Simulator evidence: the Metal feedback build was installed and launched on
  the iPhone 17 Pro simulator. A screenshot visually confirmed animated
  concentric feedback rings before audio started. Diagnostics recorded the
  the Metal fallback path; audio was not started for this validation. The
  latest launch also recorded
  `renderer.metal.resize`, `renderer.metal.resources.ready` with two textures,
  the preset identifier/version, and a 60-frame cadence event. A clean launch
  screenshot confirmed the parameterized rings after correcting a 16-byte vs
  64-byte uniform upload mismatch.
- Runtime observation: the first Metal preview build showed a black framed
  surface in the simulator. The render-pass clear color was moved before
  encoder creation. The corrected build is installed and the simulator
  visually confirmed the preview is working.
- Latest iteration validation: `git diff --check`,
  `Tools/RendererChecks.sh`, unsigned Debug simulator compilation, and
  unsigned Debug physical-device-target compilation passed. The simulator
  build was installed in place without launching it. The new subset takeover
  uses a bounded transition parameter, and the waveform overlay has a separate
  texture/pipeline lifecycle. Its waveform is procedural and driven by the
  existing RMS-derived test levels, not a real FFT buffer. Xcode retained the known
  harmless AppIntents metadata-skip warning because the target has no
  `AppIntents.framework` dependency.
- Frequency-response iteration: the PCM tap now computes bounded bass/mid/
  treble levels without allocation or blocking, stores them through the C11
  atomic adapter, and passes them directly to the Metal subset uniforms.
  Simulator and physical-device-target Debug builds passed, and the simulator
  build was installed in place without launching it.
- Audio-verification iteration: the UI now includes **Audio Diagnostic Mode**.
  It freezes synthetic phase animation, displays live RMS/bass/mid/treble
  values from the PCM adapter, and leaves the translated subset driven by PCM
  levels. The mode is opt-in and does not alter normal visualization behavior.
  Simulator and physical-device-target Debug builds passed, and the simulator
  build was installed in place without launching it.
- Test-tone iteration: the proof-of-concept screen now provides a segmented
  generated-tone selector for low (220 Hz), mid (880 Hz), and high (3520 Hz)
  test signals. The selected frequency is passed through the playback
  interface and recorded in the privacy-safe start diagnostic, allowing the
  three Goertzel bands to be checked one at a time. Renderer checks, unsigned
  Debug simulator compilation, unsigned Debug physical-device-target
  compilation, and in-place simulator installation passed. The simulator was
  not launched.
- Audio reset iteration: the proof-of-concept screen now exposes **Stop and
  reset audio**. It stops and detaches the generated source node, removes the
  mixer tap, deactivates the audio session, and clears the atomic PCM levels so
  another test tone can be selected without relaunching. Renderer checks,
  unsigned Debug simulator compilation, and unsigned Debug physical-device-
  target compilation passed; the resulting simulator build was installed in
  place without launching it.
- Playback lifecycle iteration: **Pause audio** and **Resume audio** now use
  AVAudioEngine pause/start while preserving the active source node and PCM
  analyzer state; Start is disabled until Stop and reset audio returns the
  controller to stopped. Pause/resume diagnostics are recorded. Renderer
  checks, unsigned Debug simulator compilation, and unsigned Debug
  physical-device-target compilation passed; the simulator build was
  installed in place without launching it.
- Sweep-source iteration: the tone selector now includes **Sweep**, a
  generated 220–3520 Hz ramp over eight seconds. The existing PCM analyzer and
  diagnostic readout therefore exercise bass, mid, and treble in one
  continuous run. Renderer checks, unsigned Debug simulator compilation, and
  unsigned Debug physical-device-target compilation passed; the simulator
  build was installed in place without launching it.
- Meter presentation iteration: Audio Diagnostic Mode now shows live vertical
  Bass, Mid, and Treble meters above the numeric readout, using the same atomic
  analyzer values and a 200 ms refresh cadence. Renderer checks, unsigned
  Debug simulator compilation, and unsigned Debug physical-device-target
  compilation passed; the simulator build was installed in place without
  launching it.
- App-owned file-source iteration: **Choose audio file** opens the iOS
  document picker. A selected file is scheduled on AVAudioPlayerNode, routed
  through the mixer tap, and analyzed by the same lock-free PCM adapter as the
  generated sources. Security-scoped access is released during stop/reset or
  failed setup; no file path is written to diagnostics. Renderer checks,
  unsigned Debug simulator compilation, and unsigned Debug physical-device-
  target compilation passed; the simulator build was installed in place
  without launching it.
- File-completion iteration: selected-file scheduling now reports completion
  back to the main-actor app model. The UI returns to stopped, clears PCM
  meters, releases the audio node and security-scoped access, and records
  `playback.completed`; generated sources remain unaffected. Renderer checks,
  unsigned Debug simulator compilation, and unsigned Debug physical-device-
  target compilation passed after correcting controller mutability for the
  completion callback. The simulator build was installed in place without
  launching it.
- File-loop iteration: the selected-file controls now include an opt-in **Loop
  selected audio file** toggle. Looping reschedules the same AVAudioFile at its
  natural boundary; generated sources and the non-looping completion path are
  unchanged. Renderer checks, unsigned Debug simulator compilation, and
  unsigned Debug physical-device-target compilation passed; the simulator
  build was installed in place without launching it.
- Track-progress iteration: selected audio files now expose a determinate
  progress bar based on file frame count and sample rate. It freezes during
  pause, resets when a loop reschedules, and disappears after stop/completion.
  Renderer checks, unsigned Debug simulator compilation, and unsigned Debug
  physical-device-target compilation passed; the simulator build was
  installed in place without launching it.
- Preset-selection iteration: the shell now offers **Concentric Feedback**,
  **Aurora Pulse**, and **Ember Spiral**, three parameter sets for the
  translated Metal adaptation.
  Switching recreates only the renderer surface; playback, PCM analysis, and
  diagnostics remain shared. Renderer checks, unsigned Debug simulator
  compilation, and unsigned Debug physical-device-target compilation passed;
  the simulator build was installed in place without launching it.
- Third-preset iteration: **Ember Spiral** adds a warm, high-rotation parameter
  set with independent ring and orbit motion. The picker remains a persisted
  raw-value selection and renderer identity changes do not recreate playback.
  Renderer checks, unsigned Debug simulator compilation, unsigned Debug
  physical-device-target compilation, diff validation, and in-place simulator
  installation passed; the app was not launched automatically.
- Playback-observability iteration: the shell now presents a live PCM-link
  status beside the playback state: **Receiving PCM**, **PCM held (paused)**,
  or **PCM idle**. It is driven from the same analyzer level used by the
  visualization and refreshes at the existing 200 ms UI cadence. Renderer
  checks, simulator and physical-device-target Debug builds, diff validation,
  and simulator installation passed; the app was not launched automatically.
- Preset-library iteration: preset favorites now persist locally, and Shuffle
  chooses from the saved favorites when available or from all presets otherwise.
  This changes only SwiftUI/AppStorage selection state; playback, PCM analysis,
  and renderer resources remain independent. Renderer checks, simulator and
  physical-device-target Debug builds, diff validation, and simulator
  installation passed; the app was not launched automatically.
- Scrollability iteration: the full ProjectMD control surface is now wrapped in
  an identifiable vertical ScrollView, with the diagnostics preview retaining
  its own bounded region. This keeps the visualizer, playback controls, meters,
  and log actions reachable when the content exceeds the display height.
  Renderer checks, simulator and physical-device-target Debug builds, diff
  validation, and simulator installation passed; the app was not launched
  automatically.
- Automatic-preset iteration: an opt-in, persisted **Auto-cycle visualizations**
  toggle advances through all presets or the favorites subset every 20 seconds.
  The timer changes only the selected renderer identity; it never starts,
  pauses, resumes, or stops audio. Renderer checks, simulator and
  physical-device-target Debug builds, diff validation, and simulator
  installation passed; the app was not launched automatically.
- Render-settings iteration: persisted controls now select 30 or 60 FPS and
  Reduced or Native Metal drawable quality. The frame target and transition
  step update together; reduced quality scales the drawable to 75 percent.
  These settings do not alter playback, PCM analysis, or preset persistence.
  Renderer checks, simulator and physical-device-target Debug builds, diff
  validation, and simulator installation passed; the app was not launched
  automatically.
- Renderer-diagnostics iteration: the shell now reports measured FPS, CPU
  encode time, total frames, and an estimated dropped-frame count from the
  Metal delegate. Metrics publish at a bounded 15-frame cadence and do not
  enter the audio callback. Renderer checks, simulator and physical-device-
  target Debug builds, diff validation, and simulator installation passed; the
  app was not launched automatically.
- Inline-diagnostics iteration: the visualizer now carries a compact overlay
  showing FPS, CPU encode time, and cumulative drops, while the expanded
  diagnostics section retains frame totals and target settings. This keeps
  renderer behavior visible beside the animation instead of requiring a
  scroll. Renderer checks, simulator and physical-device-target Debug builds,
  diff validation, and simulator installation passed; the app was not launched
  automatically.
- Diagnostics-gap iteration: renderer diagnostics now exclude draw-callback
  gaps of 500 ms or more, which occur when the visualizer is scrolled off-screen
  and should not be reported as dropped frames. Short on-screen stalls remain
  counted. Renderer checks, simulator and physical-device-target Debug builds,
  diff validation, and simulator installation passed; the app was not launched
  automatically.
- Preset-resource iteration: the three current adaptation presets are now
  bundled as app-owned `.milk`-style metadata resources and loaded through
  `ProjectMDPresetCatalog`, with hard-coded fallback values if a resource is
  missing or malformed. This establishes the resource boundary for future
  MilkDrop parsing without claiming arbitrary equation/shader support.
  Renderer checks, simulator and physical-device-target Debug builds, diff
  validation, resource presence in the built app, and simulator installation
  passed; the app was not launched automatically.
- MilkDrop-scalar iteration: the catalog now accepts standard `[preset00]`
  sections and maps common scalar aliases (`fDecay`, `rot`, `wave_r/g/b`) into
  the translated parameter block, while retaining ProjectMD metadata support.
  Equations, per-frame code, wave code, compositing shaders, and textures remain
  unsupported until their separate parser/resource stages are implemented.
  Renderer checks, simulator and physical-device-target Debug builds, diff
  validation, and simulator installation passed; the app was not launched
  automatically.
- External-preset iteration: the shell can now import a user-selected `.milk`
  file, parse the supported scalar subset immediately, and return to the
  built-in catalog with **Use built-in**. Unsupported equations, shaders, and
  malformed files fail safely without touching playback. Renderer checks,
  simulator and physical-device-target Debug builds, diff validation, and
  simulator installation passed; the app was not launched automatically.
- Importer-regression fix: audio-file and `.milk` selection now share one routed
  SwiftUI file importer. Each button selects its route before presentation, so
  adding preset import no longer disables audio-file selection. Renderer
  checks, simulator and physical-device-target Debug builds, diff validation,
  and simulator installation passed; the app was not launched automatically.
- Importer-route fix: the shared picker now retains an explicit audio/preset
  route through SwiftUI dismissal and clears it only after completion processes
  the result. This prevents an imported `.milk` file from being assigned as the
  selected audio file. Renderer checks, simulator and physical-device-target
  Debug builds, diff validation, and simulator installation passed; the app was
  not launched automatically.
- Importer-presentation fix: picker presentation now uses a normal resettable
  Boolean, while the audio/preset route is stored separately until completion.
  This allows both buttons to present the picker repeatedly. Renderer checks,
  simulator and physical-device-target Debug builds, diff validation, and
  simulator installation passed; the app was not launched automatically.
- Imported-preset activation fix: the Metal renderer coordinator now receives
  preset changes after the view is created, so imported scalar parameters are
  applied to the live visualization. Imported presets remain active and keep
  their **Imported: filename.milk** status; built-in auto-cycle and the built-in
  preset picker are suspended until **Use built-in** is selected. Renderer
  checks and simulator/device-target builds remain the required validation.
- Imported-preset persistence iteration: a selected `.milk` file is copied to
  app-owned Application Support storage and restored on relaunch. **Use
  built-in** removes the saved import and returns to the persisted built-in
  selection. The saved file contains no credentials or authenticated URLs.
- MilkDrop wave/echo scalar iteration: the translated subset now imports and
  applies `fWaveAlpha`, `fWaveScale`, `fVideoEchoAlpha`, and `fVideoEchoZoom`
  to waveform intensity/scale and feedback sampling. Equations, custom shaders,
  and per-frame expressions remain outside this scalar phase.
- Preset-catalog iteration: the official projectM-visualizer Cream of the Crop
  repository was downloaded as 9,795 `.milk` files and added as a bundled folder
  resource. The UI now exposes one active preset with Previous and Next controls
  instead of a segmented three-preset picker. Preset IDs and the current choice
  remain persisted; the catalog still uses only the currently selected file's
  supported scalar subset, so equations and shaders are future renderer work.
- Preset-loop fix: manual Previous/Next and timed auto-cycle now share an
  explicit wrapped navigation helper. The last catalog entry returns to the
  first, the first returns to the last, and a favorites subset wraps within its
  own filtered sequence even when the restored selection is not in that subset.
- Preset-boundary identity fix: catalog-loaded presets now receive a stable
  per-file renderer identifier and the UI shows the active `N of total`
  position. This prevents first/last entries that share fallback metadata from
  appearing visually stuck at the wrap boundary.
- Scalar-diversity iteration: standard MilkDrop wave scale and video-echo
  values now derive ring frequency/speed and orbit frequency/speed when a file
  lacks ProjectMD-specific fields. This makes catalog entries visibly distinct
  without pretending that their equations or custom shaders are executed.
- Per-frame equation iteration: the translated Metal path now evaluates a
  bounded arithmetic/function subset (`+`, `-`, `*`, `/`, `sin`, `cos`, `abs`,
  `tan`) for common `per_frame_*` assignments targeting zoom, rotation, warp,
  decay, and wave RGB. Values are evaluated from time and analyzer bands on
  each render frame; custom shaders and unsupported equation constructs remain
  deferred.
- Resonance audio-alignment iteration: ProjectMD's PCM tap now follows the
  same channel-safe RMS approach as Resonance's `GaplessAudioEngine` meter,
  averaging all channels correctly for interleaved and non-interleaved float
  buffers. Its three Goertzel bands remain as an additional visualization
  signal; file sample rate and channel layout are taken from each tap buffer.
- Preset-persistence iteration: the selected preset raw value is stored with
  `@AppStorage("projectmd.selectedPreset")` and restored safely to Concentric
  Feedback when absent or invalid. Renderer recreation still leaves playback,
  PCM analysis, and diagnostics shared. Renderer checks, unsigned Debug
  simulator compilation, unsigned Debug physical-device-target compilation,
  and simulator installation passed; the app was not launched automatically.
- Canonical engine candidate: projectM, not the original Windows/DirectX
  MilkDrop plugin.

## Decisions recorded

- Start with app-owned playback and PCM feeding. Do not promise capture of
  arbitrary audio produced by unrelated iPhone apps.
- Keep the visualizer behind a bridge and renderer interface.
- Use the shortest viable graphics path for the proof of concept, then plan a
  Metal backend for a durable App Store implementation.

## Exact next continuation point

1. Launch the newly installed simulator build manually. Select each generated
   tone in turn, press **Start proof of concept**, and enable **Audio
   Diagnostic Mode**. Confirm the corresponding bass, mid, or treble value is
   highest. Use **Stop and reset audio** between tone tests.
2. While playing, tap **Pause audio** and confirm playback state changes to
   paused and the analyzer values hold; tap **Resume audio** and confirm the
   values and visualization response return. Then use **Stop and reset audio**
   and verify the values clear.
3. Select **Sweep**, start playback, and watch the dominant analyzer value move
   from Bass through Mid toward Treble over roughly eight seconds, in both the
   meters and numeric readout.
4. Confirm synthetic animation stops in diagnostic mode, live PCM values are
   non-zero, and disabling the mode restores normal animation. Confirm
   diagnostics report `goertzel-three-band` and the selected `frequency_hz`.
5. Use **Choose audio file** with a short local audio file, start it, and
   confirm the meters and diagnostic readout respond to the file. Verify Stop
   and reset releases it cleanly; let the file finish and confirm playback
   returns to stopped and the meters clear, then confirm generated sources
   still work.
6. Enable **Loop selected audio file**, let the file cross its end boundary,
   and confirm playback remains active and the meters continue responding.
7. With looping off, confirm the progress bar reaches 100% as the file ends;
   with looping on, confirm it wraps back to 0% at the boundary.
8. Switch among **Concentric Feedback**, **Aurora Pulse**, and **Ember Spiral**
   while stopped, then start a tone or file and confirm each visualization style
   changes while the meters and playback controls continue working.
9. Select **Ember Spiral**, quit and relaunch the app manually, and confirm the
   selected preset remains Ember Spiral. Start playback after relaunch and
   confirm the persisted renderer choice does not interrupt playback.
10. While a tone or file is playing, confirm the status reads **Receiving PCM**;
   pause and confirm **PCM held (paused)**; stop and confirm **PCM idle**. Use
   this as a quick check that renderer switching did not sever the analyzer
   path.
11. Favorite one or more presets, relaunch manually, and confirm the star state
   persists. Use Shuffle with no favorites and then with favorites, confirming
   the selected preset comes from the expected set without interrupting
   playback.
12. On the simulator, drag vertically from the preset controls through the
   diagnostic controls and confirm the entire screen scrolls without changing
   playback state or losing access to the visualizer.
13. Enable **Auto-cycle visualizations** with at least two presets available,
   start playback, and confirm the preset changes after 20 seconds while the
   PCM status and playback state continue. Favorite a subset and confirm the
   cycle stays within that subset; disable the toggle and confirm it stops.
14. Switch between 30/60 FPS and Reduced/Native quality while stopped and while
   playing. Confirm the visualizer remains responsive, the selected settings
   persist after relaunch, and playback/PCM status are unchanged.
15. Confirm the compact overlay is visible on the visualizer and that FPS, CPU
   encode time, and cumulative drops update during playback. Expand
   **Renderer diagnostics** for frame totals and target settings. Compare 30
   FPS/Reduced
   against 60 FPS/Native without treating simulator numbers as physical-device
   performance acceptance.
16. This validates the app's generated-audio control path, not microphone or
   music-library audio.
17. Run the translated subset on a physical iPhone and record measured frame
   rate and latency.

The translated subset is now compiled behind the bridge. Keep arbitrary audio
capture and full-spectrum analysis deferred, use
`Tools/RendererChecks.sh` before simulator inspection, and do not claim full
projectM output until the upstream engine or a broader compatible adaptation is
actually integrated.

## Not yet verified

- Physical-device install and runtime acceptance
- projectM iOS static-library build
- OpenGL ES or Metal rendering on iPhone
- audio-session behavior
- preset licensing for redistribution
- App Store compliance

## Latest checkpoint — 2026-08-02

- Follow-up performance fix: catalog `.milk` files are now parsed once and
  retained in an `NSCache`. Previously, every SwiftUI renderer-stat update
  could synchronously reread and parse the active preset, producing a visible
  burst of cumulative drops before a preset transition appeared.
- Follow-up validation passed: `Tools/RendererChecks.sh`, source diff review,
  unsigned Debug simulator build, and simulator installation. The physical
  device was not launched or updated.
- Follow-up UI-performance fix: high-frequency renderer statistics now render
  through isolated overlay and diagnostics subviews. `ContentView` no longer
  rebuilds the entire scrollable catalog screen whenever FPS/drop counters
  publish, reducing main-thread pressure during playback and preset cycling.
- Follow-up startup fix: Cream of the Crop catalog discovery and sorting now
  run at utility priority off the main actor before the resulting choices are
  installed into SwiftUI state. This prevents initial catalog enumeration from
  starving MetalKit callbacks as soon as the screen opens.
- Follow-up transition fix: preset changes now use the renderer's existing
  in-place `updatePreset` path instead of changing the SwiftUI identity of the
  `MTKView`. This avoids tearing down and rebuilding Metal pipelines and
  textures at each automatic transition.
- Follow-up measurement fix: the cumulative drop counter now reports the
  accumulated frame-cadence deficit rather than rounding each late simulator
  callback into a whole dropped frame. The previous estimator reported 830
  drops alongside approximately 58 FPS and 0.30 ms CPU encode time while
  playback was stopped, so it was measuring callback jitter rather than a
  credible rendering failure.
- Post-fix simulator smoke evidence: after a clean terminate/relaunch, the
  overlay showed 60.1 FPS, 0.62 ms CPU encode, and 31 cumulative estimated
  drops after approximately five seconds. This is a substantial measurement
  correction, not physical-device GPU acceptance; a sustained 30/60 FPS
  comparison remains the next runtime check.
- Warm simulator evidence then showed 59.4 FPS, 0.42 ms CPU encode, and only
  24 additional estimated misses over eight seconds. The estimator therefore
  applies a documented 2% callback-cadence tolerance to avoid treating stable
  59–60 FPS simulator scheduling as a renderer failure; substantially lower
  sustained cadence remains visible.
- Cadence-tolerance build smoke evidence: after clean terminate/relaunch, the
  simulator showed 60.0 FPS, 0.16 ms CPU encode, and 25 cumulative estimated
  misses after approximately eight seconds. The remaining count is startup or
  intermittent callback debt, not a sustained CPU-rendering stall; physical
  device profiling remains required for display-GPU conclusions.
- The overlay and expanded diagnostics now label this recomputed value
  **Estimated misses**, not cumulative drops. It is expected to move within a
  small range as callback cadence changes.
- The next renderer iteration adds layered audio-reactive geometry inside the
  existing Metal subset: bass-driven radial petals and deformation, mid-driven
  secondary waveform structure, treble-driven ring/color motion, and radial
  spokes. The three-pass pipeline and audio uniform contract are unchanged.
- Audio-band calibration now applies a Hann window to each analysis block and
  reduces visual-band gain before the shader. The previous analyzer gain
  pushed low/mid/high values into the same clamp ceiling, so low, mid, and high
  test tones appeared identical even though the Goertzel paths were distinct.
- Generated test tones now use a controlled 1.25 Hz amplitude pulse from
  0.12 to 0.48 peak while retaining their selected frequency. This makes
  reactivity visible without changing the low/mid/high band-selection test.
- Band ownership is now intentionally explicit in the Metal stage: bass drives
  scale and petal expansion, mid drives field rotation and secondary-ring
  displacement, and treble drives a high-frequency contour and color lift.
- The visualizer overlay now shows the live analyzer values delivered to the
  renderer (`Bass`, `Mid`, and `Treble`) at 5 Hz. This is the next diagnostic
  checkpoint before adding more geometry rules: if these values differ across
  tones while the image does not, the remaining defect is in the Metal input
  application; if they do not differ, the defect remains in audio analysis.
- Test-tone selection now restarts the generated source immediately when
  playback is active. Previously the source node captured the frequency only
  at Start, so changing Low/Mid/High during playback continued analyzing the
  original tone. Imported audio playback is not restarted by tone selection.
- The next visual iteration adds a procedural kaleidoscope/orbital layer to
  the Metal subset: mirrored radial sectors, a folded ribbon field, and an
  audio-driven orbit glow are composited with the existing feedback and
  waveform stages.
- The following visual iteration adds three-sample rotating feedback echoes.
  The center, forward, and reverse samples create layered motion trails, with
  echo spread responding to mid-band energy and preset rotation.
- The next visual iteration adds slow palette evolution anchored to each
  preset's tint. Time and treble gently rotate secondary RGB components while
  mid energy shifts the palette phase, adding color development without
  changing the preset's base identity.
- The MilkDrop subset now receives each preset's parsed ring/orbit frequency
  and speed values. Its kaleidoscope sector count, ring motion, and secondary
  orbit pattern therefore vary by preset instead of relying only on fixed
  shader constants.
- The subset also uses parsed wave alpha/scale and echo alpha values for
  ribbon detail, feedback echo weighting, and generated-frame blend strength,
  making those imported preset controls visible in the animation.
- The expression subset now supports per-frame center and translation targets
  (`cx`, `cy`, `dx`, and `dy`, including common aliases). These values feed the
  Metal coordinate origin and echo offset and can animate with audio/time.
- MilkDrop wave position scalars (`wave_x`/`wave_y` and `fWaveX`/`fWaveY`) now
  shift the translated waveform geometry away from its default center.
- MilkDrop `bAdditive`/`wave_additive` is now parsed and controls waveform
  compositing. The built-in Additive Wave fixture exercises that mode.
- MilkDrop `bUseDots`/`wave_dots` is now parsed and applies a moving dotted
  waveform mask. The built-in Dotted Wave fixture exercises that mode.
- MilkDrop `bDrawThick`/`wave_thick` is now parsed and widens waveform strokes.
  The built-in Thick Wave fixture exercises that mode.
- MilkDrop `bSpectrum`/`wave_spectrum` is now parsed as a bounded three-band
  spectrum approximation using the live bass/mid/treble analyzer values. The
  built-in Spectrum Wave fixture exercises that mode; full FFT-bin spectrum
  transport remains a later analyzer milestone.
- Basic MilkDrop inner-box shape scalars (`ib_size`, `ib_a`, and `ib_r/g/b`)
  are now parsed and rendered as a centered square edge. The restored 100
  Square projectM fixture now exercises this first custom-shape stage.
- Outer-box shape scalars (`ob_size`, `ob_a`, and `ob_r/g/b`) are now parsed
  and rendered alongside inner shapes. The built-in Box Shape fixture exercises
  both layers.
- MilkDrop `bDarkenCenter` is now parsed and applied as a bounded radial center
  attenuation. The built-in Darkened Core fixture exercises the behavior.
- MilkDrop `bMotionVectors` is now parsed and rendered as audio-reactive radial
  streaks. The built-in Motion Vectors fixture exercises this geometry layer.
- MilkDrop `bRedBlueStereo` is now parsed and applied as a bounded red/blue
  feedback-channel separation. The built-in Stereo Split fixture exercises it.
- MilkDrop `bTexWrap` is now parsed and applies wrapped feedback sampling at
  texture edges. The built-in Texture Wrap fixture exercises the behavior.
- MilkDrop `bInvert` is now parsed and applies bounded feedback-color
  inversion. The built-in Inverted Feedback fixture exercises the effect.
- MilkDrop `bSolarize` is now parsed and applies bounded color solarization.
  The built-in Solarized Feedback fixture exercises the effect.
- MilkDrop `bBlur` is now parsed and applies bounded four-sample feedback
  smoothing. The built-in Soft Blur fixture exercises the effect.
- MilkDrop `bBrighten` is now parsed and applies a bounded color lift. The
  built-in Brightened Feedback fixture exercises the effect.
- MilkDrop `bDarken` is now parsed and applies bounded color attenuation. The
  built-in Darkened Feedback fixture exercises the effect.
- MilkDrop `bMirror` is now parsed and applies bounded horizontal feedback
  mirroring. The built-in Mirrored Feedback fixture exercises the effect.
- MilkDrop `nVideoEchoOrientation` is now parsed and applies bounded 90-degree
  feedback rotation/flip modes. The built-in Echo Orientation fixture
  exercises the effect.
- MilkDrop `nWaveMode` is now parsed and applies bounded waveform geometry
  modes in the translated wave stage. The built-in Wave Mode fixture exercises
  the mode-specific waveform paths.
- MilkDrop `bModWaveAlphaByVolume` and `bModWaveScaleByVolume` are now parsed
  and apply bounded audio-volume modulation to waveform opacity and size. The
  built-in Volume-Modulated Wave fixture exercises both controls.
- The next three scalar controls are now covered together: `fZoomExponent`
  shapes feedback radius, `fWaveSmoothing` softens waveform response, and the
  `fModWaveAlpha/ScaleStart` and `End` ranges shape when volume modulation
  activates. The built-in Wave Controls fixture exercises the combined path.
- The following three geometry scalars are now covered together: `sx` and
  `sy` apply independent horizontal/vertical coordinate scaling, while
  `fWarpScale` controls warp amplitude. The built-in Wave Geometry fixture
  exercises the combined geometry path.
- The first bounded wavecode layer now parses and applies
  `wavecode_0_enabled`, `wavecode_0_scaling`, and `wavecode_0_smoothing` to
  an audio-reactive secondary waveform. The built-in Wavecode Layer fixture
  exercises those controls; arbitrary MilkDrop wavecode expressions remain
  future work.
- A second independent bounded wavecode layer now parses and applies
  `wavecode_1_enabled`, `wavecode_1_scaling`, and `wavecode_1_smoothing`.
  The built-in Dual Wavecode fixture exercises layered wavecode behavior.
- A third independent bounded wavecode layer now parses and applies
  `wavecode_2_enabled`, `wavecode_2_scaling`, and `wavecode_2_smoothing`.
  The built-in Triple Wavecode fixture exercises three-layer waveform output.
- Wavecode color now parses the three standard channel controls
  `wavecode_0_r`, `wavecode_0_g`, and `wavecode_0_b` and applies them to the
  layered waveform accent. The built-in Color Wavecode fixture exercises the
  color path.
- Wavecode alpha and placement now parse `wavecode_0_a`, `wavecode_0_x`, and
  `wavecode_0_y`, applying bounded opacity and phase placement to the layered
  waveform. The built-in Placed Wavecode fixture exercises those controls.
- Wavecode color/mode controls now parse `bMaximizeWaveColor`,
  `wavecode_0_mode`, and `wavecode_0_samples`, applying bounded color
  normalization, harmonic selection, and angular sampling. The built-in
  Wavecode Modes fixture exercises the behavior.
- Wavecode layer separation now parses `wavecode_0_sep`, `wavecode_1_sep`,
  and `wavecode_2_sep`, applying bounded angular offsets to the three layers.
  The built-in Separated Wavecode fixture exercises independent placement.
- The bounded advanced-renderer bridge now recognizes `comp_1` blend mode,
  wave per-point presence, and per-pixel presence. These drive additive,
  multiply, or screen compositing plus audio-reactive per-point radius and
  per-pixel sampling warps. The built-in Advanced Equations fixture exercises
  all three paths; arbitrary equation execution remains future work.
- Geometry style dispatch now provides distinct tunnel, kaleidoscope, vortex,
  and lattice spatial paths through the shader. The built-in Tunnel Geometry,
  Vortex Geometry, and Lattice Geometry fixtures exercise structural differences
  in sampling, radial deformation, and grid/shape generation rather than only
  palette changes.
- The first independent render family is `Particle Field`. It uses its own
  Metal pipeline and fragment entry point for audio-reactive orbiting particles,
  depth-scaled point size, trails, core glow, and bass/mid/treble-driven motion.
  It does not use the radial MilkDrop subset or waveform overlay path.
- The second independent render family is `Depth Tunnel`. It uses its own
  Metal pipeline and fragment entry point for perspective rings, receding depth
  layers, spokes, camera drift, a vanishing point, and audio-driven depth speed.
- The third independent render family is `Primitive Mesh`. It uses its own
  Metal pipeline and fragment entry point for rotating triangle-through-hexagon
  objects, orbiting centers, filled and outlined layers, audio-driven radial
  deformation, and a supporting perspective grid.
- The fourth independent render family is `Vector Wave`. It uses its own Metal
  pipeline and fragment entry point for separated bass/mid/treble oscilloscope
  traces, radial vectors, spokes, and spectrum bars rather than the feedback
  waveform overlay.
- The fifth and sixth independent render families are `Volumetric Depth` and
  `Plasma Field`. Volumetric Depth uses a bounded ray-march with transmittance,
  twisted shells, wisps, and audio-driven density. Plasma Field uses iterative
  domain folding, layered field energy, contour bands, and audio-driven color
  energy. Both have separate Metal pipelines and bypass the radial/waveform
  renderer path.
- Standard downloaded `.milk` files now select those independent families from
  their declared features when they do not provide ProjectMD metadata: dense
  `per_pixel_*` equations route to Plasma Field, lighter per-pixel deformation
  routes to Volumetric Depth, high motion-vector counts route to Particle Field,
  non-zero inner/outer shapes route to Primitive Mesh, wave modes 4–7 route to
  Vector Wave, and video-echo depth/orientation routes to Depth Tunnel. Explicit
  `style_mode`/`geometry_style`/`render_family` metadata remains authoritative.
  This is dispatch only; unsupported MilkDrop equations and true imported 3D
  scene geometry remain future parser/renderer work.
- The family pipelines now also consume normalized imported motion-vector
  density, wave scale, video-echo alpha, and wave-mode intensity. Those values
  affect particle speed/size, tunnel depth, primitive radius, and vector-wave
  frequency, making family dispatch change structure as well as pipeline type.
- Dense imported per-pixel programs use adaptive CPU equation grids: 32×32 for
  ordinary presets, 16×16 above 8 equations, 12×12 above 24 equations, and
  8×8 above 48 equations.
  The reduced resolution applies only to the expensive compatibility path and
  prevents equation-heavy catalog entries from collapsing the render cadence.
- Renderer frame diagnostics now include measured FPS and frame encode time at
  the existing 60-frame cadence, allowing expensive catalog positions to be
  compared quantitatively.
- Standard downloaded wave aliases `bAdditiveWaves`, `bWaveDots`, and
  `bWaveThick` are accepted alongside the ProjectMD fixture names, so common
  catalog wave styling now reaches the waveform renderer.
- Three additional independent families are now available: Kaleidoscope uses
  folded mirrored sectors, Ribbon Field uses layered flowing bands, and
  Starfield uses bounded depth-scaled star particles. Imported presets route
  to them from echo orientation, wavecode, and high motion-vector density.
- Imported `per_frame_*` values now support multiple semicolon-separated
  assignments per line, common `fZoom`/`fRotation`/`fWave*` aliases, and
  `vol`/`volume`/`beat` variables derived from the live analyzer. This allows
  more of the downloaded catalog's original motion logic to reach the renderer.
- The first imported `shapecode_0_*` layer is now parsed and rendered across
  the visualizer: bounded polygon sides, position, radius, fill color/alpha,
  border color/alpha, and additive compositing are supported. Additional
  shapecode layers and textured shape capture remain future work.
- The volumetric family ray march is bounded to 16 samples per pixel, down from
  30, preserving its depth structure while keeping imported volumetric presets
  from monopolizing the frame budget.
- Iteration 1 of imported-equation support expands the expression engine with
  multi-argument functions (`min`, `max`, `clamp`, `if`, `pow`, `atan2`, and
  common math functions), modulus/power/comparison operators, and animated
  targets for wave, ring/orbit, and echo controls. The built-in Equation Motion
  fixture exercises those targets and functions; per-pixel and per-vertex
  equation execution remain later iterations.
- Iteration 2 adds sampled per-pixel equation fields. Imported `per_pixel_*`
  expressions and the Equation Motion fixture are evaluated on a bounded 32×32
  CPU grid with `x`, `y`, `u`, `v`, `r`, `d`, `ang`, time, and analyzer-band
  variables, uploaded as an `r32Float` Metal texture, and sampled by the
  MilkDrop subset warp path.
- Iteration 3 adds a thread-safe 128-sample PCM waveform snapshot and parses
  `per_vertex_*` equations. Samples plus vertex-equation deformation are
  uploaded as a one-dimensional `r32Float` texture and consumed by the
  waveform fragment, so waveform rendering now responds to actual audio shape
  rather than only three analyzer bands.
- Iteration 4 adds a thread-safe 64-bin log-spaced PCM spectrum snapshot,
  uploads it as a one-dimensional `r32Float` Metal texture, and samples it in
  the waveform fragment so different frequencies can produce different radial
  geometry rather than only changing shared band amplitude.
- Iteration 5 binds the spectrum texture to every independent render family.
  Particle size, tunnel depth, primitive vertex pulse, vector frequency,
  volumetric density, and plasma contour now respond to the detailed spectrum
  instead of only the three analyzer-band values.
- Iteration 6 keeps a 24-frame spectrum history texture. Volumetric and plasma
  families sample recent frequency energy to create temporal spectral trails,
  extending reactivity beyond the current PCM analysis block.
- Iteration 7 derives the visible bass, mid, and treble levels from the same
  64-bin log-spaced spectrum used by the renderer. This removes short-buffer
  Goertzel leakage that could make a midrange test tone appear bass-dominant.
- Iteration 8 uses frequency-aware 20–300 Hz, 300–2.2 kHz, and 2.2–16 kHz
  ranges with median-spectrum noise-floor subtraction for the visible bands,
  reducing low-frequency baseline motion during midrange tests.
- Iteration 8 follow-up fixes a variable-shadowing defect in the band-range
  frequency mapping. Bass now scans the actual 20–300 Hz portion of the shared
  20–16 kHz analysis grid instead of accidentally scanning the full spectrum.
- Iteration 9 implements waveform modes 4–7 in Metal: layered angular pulses,
  square-pulse spokes, concentric ring waves, and spectrum-driven spokes. The
  parser’s full 0–7 wave-mode range now produces distinct geometry styles.
- Iteration 10 keeps a 12-frame waveform history texture. The waveform pass
  samples older waveform shapes by radius to create audio-shape echo trails.
- Iteration 11 preserves 128 stereo waveform samples in an `rg32Float` texture.
  Left/right differences now deform the primary and secondary waveform radii,
  while mono or centered stereo remains visually stable.
- Iteration 12 binds the stereo texture to every independent render family.
  Left/right differences now add subtle family-specific offsets to volumetric,
  plasma, vector, primitive, tunnel, and particle geometry as well as the wave.
- The main control surface now starts directly with the visualizer: the former
  icon/title/subtitle block above it was removed, the root vertical spacing was
  tightened, and button rows use smaller controls with six-point spacing.
- Validation policy: before adding another renderer feature, inspect the latest
  simulator `Documents/ProjectMD-Diagnostics.log`, search for actionable error,
  failure, pipeline, audio, and playback events, and resolve regressions first.
  The current 6,375-line simulator log shows steady 60 FPS frame events,
  successful renderer/backend readiness, preset transitions, and generated-tone
  startup; no actionable failure or pipeline error was found in the reviewed
  tail/current run.
- ProjectMD bundles 9,795 Cream of the Crop `.milk` presets, but the current
  manual rotation is intentionally focused to 24 representative files: one
  for each render family, one shape-code case, and two equation-heavy
  performance cases. The full library remains bundled and can be restored to
  rotation by removing the focused filter. Previous/next wraps across the
  focused set; the separate `100-square` projectM parser fixture remains
  importable for focused testing.
- Standard MilkDrop wave/echo scalar values now influence the translated
  renderer. A bounded parser evaluates a useful per-frame subset (`zoom`,
  `rot`, `warp`, `decay`, and wave color targets) with `time`, `bass`, `mid`,
  `treb`, and `frame` variables. Unsupported full MilkDrop shader/equation
  features remain intentionally outside this harness.
- The audio analyzer now follows Resonance's channel-safe RMS convention:
  interleaved and non-interleaved buffers are handled, all channels contribute
  to the level, and the actual tap sample rate drives the Goertzel bands.
- Validation passed: `Tools/RendererChecks.sh`, source whitespace/diff review,
  unsigned Debug simulator build, and simulator installation. The physical
  device was not launched or updated.
- Signed-device validation also passed on SaiyanDenwa on 2026-08-02. Because
  `com.thnikkaman.ProjectMD` is unavailable to the configured development team,
  the build used the non-source override
  `PRODUCT_BUNDLE_IDENTIFIER=com.briangarcia.ProjectMD.saiyandenwa`.
  `devicectl` verified ProjectMD version `0.2.0`, build `2`; it was installed
  in place and not launched. The signed build retained only the known
  empty-destination warning and harmless AppIntents metadata-skip warning.
- The latest variation iteration gives every preset a deterministic FNV-style
  identity seed derived from its preset path. The seed is carried in the style
  uniform and changes family geometry phase, orbit rates, tunnel twist,
  particle timing, kaleidoscope sector count, ribbon spacing, and starfield
  depth speed. This targets same-family presets that previously differed mostly
  by color while keeping the same preset visually stable across revisits.
- Variation validation passed `Tools/RendererChecks.sh`, `git diff --check`,
  and the unsigned Debug simulator build. The simulator installed and launched
  successfully; the current diagnostics showed approximately 60 FPS with
  1.1–3.0 ms frame times and no renderer failure events. The physical device
  was not launched or updated.
- Equation compatibility iteration: the bounded expression engine now parses
  logical OR/AND, `!=`, `<=`, `>=`, unary boolean `!`, and nested logical
  expressions inside function arguments. It also supports common MilkDrop
  helpers `sign`, `mod`, `lerp`, `step`, `above`, `below`, and `equal`, plus
  standard constants and environment values including `pi`, `e`, `fps`,
  `aspect`, `meshx`, `meshy`, `pixelsx`, `pixelsy`, and `progress`. The
  Equation Motion fixture exercises the new logical and interpolation paths.
- Equation validation passed `Tools/RendererChecks.sh`, `git diff --check`,
  and the unsigned Debug simulator build. The updated app installed and
  launched on the simulator; diagnostics held approximately 60 FPS with
  1.0–3.2 ms frame times and no failure/error events. The physical device was
  not launched or updated.
- Batched Part 1 equation iteration: frame equations now support persistent
  MilkDrop-style `q1`–`q8` registers, including assignments found in bounded
  `wavecode_0`, `wavecode_1`, and `wavecode_2` blocks. Register state resets
  when the preset changes and is carried into the Metal wavecode layers.
  Per-vertex equation evaluation now exposes `sample`, `phase`, `ang`, `r`,
  `d`, `i`, `n`, `vol`, `volume`, `frame`, and the bounded waveform sample
  value. Per-pixel evaluation receives the corresponding frame/volume/index
  environment. This remains a compatibility bridge; arbitrary MilkDrop
  shader programs and unrestricted state are still outside the harness.
- The batched equation validation passed renderer checks, diff validation, and
  the unsigned Debug simulator build. The simulator installed and launched
  successfully with no failure/error/pipeline events. The equation-heavy Plasma
  preset measured approximately 58–60 FPS with roughly 12.6–13.8 ms frame
  times; simpler presets remain near the 60-FPS target. The physical device
  was not launched or updated.
- Broad effect-fidelity iteration: standard `fGammaAdj`/`gamma_adjustment` is
  now parsed and transported through the MilkDrop uniforms. A shared Metal
  effect pass applies gamma, inversion, solarization, brighten, and darken
  controls consistently to the independent Particle, Tunnel, Primitive,
  Vector, Volumetric, Plasma, Kaleidoscope, Ribbon, and Starfield families.
  This keeps imported effect flags meaningful after family dispatch instead of
  limiting them to the radial subset.
- Effect-pass validation passed `Tools/RendererChecks.sh`, diff validation,
  and the unsigned Debug simulator build. The simulator installed and launched
  successfully on a Starfield catalog preset at approximately 60 FPS with
  1.0–1.9 ms frame times and no failure/error/pipeline events. The physical
  device was not launched or updated.
- Structural render-family iteration: a dedicated `Depth Mesh` family (style
  14) now uses its own Metal pipeline and a bounded 14-step perspective ray
  pass over repeated animated box geometry. It includes audio-driven face
  expansion, camera rotation, stereo offset, spectrum edge emphasis, feedback,
  and the shared effect/gamma pass. A focused built-in `Depth Mesh` entry is
  appended to the 24 downloaded catalog test entries, bringing the visible
  rotation to 25 items; the full catalog remains bundled.
- Depth Mesh validation passed Metal renderer checks, diff validation, and the
  unsigned Debug simulator build. The simulator installed and launched with
  stable renderer diagnostics near 60 FPS and no failure/error/pipeline events.
  The simulator retained the prior catalog selection during automated launch,
  so direct visual acceptance of the new Depth Mesh entry remains the next
  manual test. The physical device was not launched or updated.
- Multi-shapecode iteration: the parser and Metal waveform stage now support a
  second standard `shapecode_1_*` layer with independent sides, position, fill,
  border, color, and alpha controls. It is composited alongside the existing
  `shapecode_0_*` polygon, so presets with layered shape declarations no longer
  lose every layer after the first.
- Multi-shapecode validation passed renderer checks, diff validation, and the
  unsigned Debug simulator build. The simulator installed and launched on a
  catalog preset at approximately 60 FPS with 6.4–7.0 ms frame times and no
  failure/error/pipeline events. The physical device was not launched or
  updated.
- Animated-shapecode iteration: `shape_0_per_frame*` and
  `shape_1_per_frame*` declarations are now parsed as bounded equations.
  Position, side count, fill alpha/color, and border alpha/color can animate
  from time, audio, and persistent `q` registers while the waveform stage is
  rendering. Unsupported texture-angle and arbitrary shape shader statements
  remain ignored safely.
- Animated-shapecode validation passed renderer checks, diff validation, and
  the unsigned Debug simulator build. The simulator installed and launched on
  a catalog preset at approximately 60 FPS with 1.3–3.7 ms frame times and no
  failure/error/pipeline events. The physical device was not launched or
  updated.
- Imported compositing-shader iteration: non-numeric `comp_1` blocks are now
  recognized for common sampler/texture/shader and blur declarations. Their
  mode reaches the shared Metal effect pass, which supplies deterministic
  procedural shader-like modulation when the referenced external image or
  custom shader source is unavailable. This is explicitly a safe fallback;
  ProjectMD still does not link upstream `libprojectM` or execute arbitrary
  GLSL/HLSL shader text.
- Shader-mode validation passed renderer checks, diff validation, and the
  unsigned Debug simulator build. The simulator installed and launched on the
  focused Depth Mesh entry at approximately 60 FPS with 1.5–2.7 ms frame
  times and no failure/error/pipeline events. The physical device was not
  launched or updated.
- User-texture iteration: the control surface now offers **Choose texture**
  through the shared document importer. Selected images are copied into
  Application Support/ImportedTextures, restored through AppStorage, decoded
  once with `MTKTextureLoader`, and bound to the translated MilkDrop subset at
  Metal texture slot 6. Shader-mode presets sample the imported image; missing
  assets continue using the deterministic procedural fallback. Texture paths
  and image contents are not written to diagnostics.
- User-texture validation passed renderer checks, diff validation, and the
  unsigned Debug simulator build. A disposable local PNG fixture loaded with a
  `renderer.texture.ready` event; the simulator remained near 60 FPS at
  1.9–3.6 ms frame times with no failure/error/pipeline events. The physical
  device was not launched or updated.
- Texture visibility/persistence repair: imported images are now sampled in the
  final waveform composite for every translated render family, rather than
  only shader-mode presets, with a stronger verification blend so the selected
  image is visibly identifiable. Startup recovery also resolves a stored
  absolute path by filename inside the current app container after an install
  or restore. The simulator reproduced the stale-container path, recovered the
  image, and emitted `renderer.texture.ready` after relaunch.
- Repair validation passed renderer checks, diff validation, and the unsigned
  Debug simulator build. The simulator ran at roughly 60 FPS with no renderer
  failure/error/pipeline events. Final visual acceptance still requires
  pressing Start and viewing the active canvas. The physical device was not
  launched or updated.
- Texture readability polish: the final composite now applies a gentle
  low-light lift before blending the imported image, preserving hue while
  making dark source regions visible on dark visualization families.
- Texture transform iteration: the final imported-image composite now follows
  the preset's zoom and rotation motion, adds a slow animated drift, and uses
  the parsed `bTexWrap`/`texture_wrap` value to choose repeat or clamped edge
  sampling.
- Texture feedback iteration: imported images now also modulate the translated
  feedback/history buffer using the preset's warped sample coordinates. The
  effect is deliberately bounded and audio-responsive so feedback contributes
  visible texture trails without overwhelming the preset geometry.
- Texture contrast repair: the final image composite now applies a
  luminance-aware visibility floor, lifting the imported texture only when a
  dark preset would otherwise hide it. This keeps texture visibility consistent
  across the focused preset set, including the darker entries 18 and 25.
- Audio-texture motion iteration: imported textures now receive band-specific
  transform motion in the final composite. Bass drives a small scale pulse,
  midrange adds radial bending, and treble contributes fine rotation motion;
  the existing preset zoom/rotation and wrap behavior remain the base values.
- Textured-shapecode iteration: when an imported image is active, both supported
  shapecode layers can sample it inside their bounded polygons. The image uses
  the preset wrap/clamp mode and a slow counter-motion per layer, while the
  existing fill and border controls remain in effect when no texture is loaded.
- Texture removal control: the texture row now includes **Remove texture**.
  It clears the persisted selection, deletes only the app-owned copy under
  `Application Support/ImportedTextures`, and returns the renderer to its
  procedural fallback without deleting the user's source file.
- Texture intensity control: a persisted **Texture intensity** slider now
  adjusts the imported image's final overlay, feedback contribution, and
  shapecode fill from 0–100% without removing the selected file.
- Pixel-texture warp iteration: imported image coordinates in the final pass
  now sample the existing bounded `per_pixel_*` equation field, using the same
  per-pixel warp strength that drives feedback. Equation-heavy presets can
  therefore deform the imported image independently of the ordinary family
  motion.
- Preset capability summary: the active preset area now identifies the render
  family and the parsed paths it exercises, including per-frame/per-pixel/
  per-vertex equations, animated shapes, wavecode, compositing shader mode,
  and pixel warp. This provides a direct before/after reference while cycling
  complex presets.
- A/B feature comparison: **Advanced MilkDrop features** is a persisted toggle.
  Turning it off bypasses per-frame animation equations and gates translated
  per-pixel warp, wavecode, and animated shape layers while keeping the same
  preset family and baseline scalar rendering. The UI labels the active mode
  so complex presets can be compared directly without changing selections.
- A/B gate repair: the baseline comparison now also gates `wavecode_1` and
  `wavecode_2`; the earlier toggle only disabled wavecode 0, which made the
  EoS Glowsticks presets and multi-wavecode preset 11 appear unchanged.
- Default audio selection: on startup the app now discovers
  `Resonance Beta/Resonance Music/Globular/Holobiont/02 - Emergent Resurgence.flac`
  inside its Documents container and selects it automatically when no audio
  file has been chosen. The simulator copy is private app data and is not
  committed to the repository.
- Compact visualizer header: playback/renderer status, PCM status, preset
  description, and capability text were removed from the space between the
  visualizer and the Advanced MilkDrop toggle; the active comparison control
  now follows the visualizer directly.
- Wavecode additive iteration: `wavecode_2_bAdditive` is now parsed and
  transported into the waveform stage. Additive and non-additive complex
  presets now produce distinct wave geometry rather than collapsing to the
  same translated layer.
- Wavecode visibility repair: active wavecode layers now receive a bounded
  alpha contribution after waveform geometry is calculated. This prevents
  catalog presets with near-zero `fWaveAlpha`—including EoS Glowsticks 19/20—
  from computing wavecode successfully but rendering it invisibly.
- Wavecode additive repair: `wavecode_2_bAdditive` now selects a distinct
  additive wavecode pass and ring contribution instead of being treated as a
  small blend scalar. EoS Glowsticks 19/20 should therefore render visibly
  different geometry.
- Manual test rotation rule: keep only the smallest built-in preset set needed
  for the current renderer patch. The full downloaded catalog remains bundled,
  but the active rotation is currently three distinct family cases: Particle
  Field, Vector Wave, and Plasma Field. Downloaded, equation, and depth
  presets remain in source but are not loaded unless a feature-specific patch
  needs them.
  The `Latest MilkDrop features` A/B toggle is the single switch for the newest
  feature set added by each renderer patch; every new advanced shader path must
  be gated through that switch.
- Shape-composition repair: the final dotted-wave composition now preserves
  shape and shape-code-1 contributions instead of overwriting them. Aurora 257
  and Crystal Ball Magical Reaction should retain their advanced layers when
  `Latest MilkDrop features` is enabled.
- Multi-wavecode layer iteration: translated wavecode 0, 1, and 2 now receive
  independent bounded ring passes in the waveform composite, preserving the
  layered structure of presets that declare multiple wave programs. The next
  manual rotation is Aurora 257, ORB Ethereal Plain, and Crystal Ball Magical
  Reaction; each exercises a feature-bearing path for this batch.
- Feedback/effects test rotation: the next manual batch uses only presets with
  declared echo orientation, motion-vector, stereo, invert, solarize, or
  feedback features; neutral geometry-only presets are excluded.
- Feedback/effects A/B gate: echo orientation, mirror, red/blue stereo, blur,
  invert, solarize, brighten, and darken are now controlled by the `Latest
  MilkDrop features` switch, making this rotation produce a meaningful
  before/after comparison.
- Wave-mode A/B gate: explicit MilkDrop wave modes 1, 5, and 7, plus dotted,
  thick, additive, and spectrum waveform options, now follow the `Latest
  MilkDrop features` switch. The active test rotation uses one preset for each
  of those wave-mode families.
- Equation/shader A/B gate: per-pixel feedback deformation and translated
  compositing-shader fallback now follow the `Latest MilkDrop features` switch;
  the equation-heavy test rotation contains only presets that declare those
  paths.
- Vertex-equation A/B gate: CPU-evaluated `per_vertex_*` equations now follow
  the `Latest MilkDrop features` switch. The equation test rotation uses only
  the two built-in presets that declare those paths.
- 3D family rotation: the next manual test uses only Depth Tunnel, Primitive
  Mesh, and Volumetric Depth so the distinct depth/mesh pipelines can be
  compared without unrelated presets in the list.
- 3D family contrast repair: depth-family shaders now reduce inherited
  feedback history and amplify their native volumetric, primitive, and tunnel
  geometry so switching families produces an unmistakable visual change.
- Dedicated-family composition repair: the shared translated waveform pass no
  longer overwrites particle, tunnel, primitive, vector, volumetric, plasma,
  kaleidoscope, ribbon, starfield, or depth-mesh family output. Those families
  now present their native pipeline result directly.
- Dedicated-family A/B gate: Depth Tunnel, Primitive Mesh, and Volumetric Depth
  now scale their native geometry through `Latest MilkDrop features`, retaining
  a restrained family baseline when disabled and visibly strengthening the
  advanced depth/mesh detail when enabled.
- Particle/vector/plasma A/B gate: Particle Field, Vector Wave, and Plasma
  Field now scale their native particle, line, and plasma detail through the
  same switch. These three families are the next focused test rotation.
- The first Particle/Vector/Plasma A/B install exposed a uniform-layout
  regression: dedicated MilkDrop family pipelines were bound with the legacy
  fallback uniform block, so their advanced flag was undefined and Plasma
  could render black. The feedback pass now binds the full MilkDrop uniform
  block for every MilkDrop family, and the generic waveform overlay is skipped
  for dedicated families so it cannot mask their output.
- The focused rotation now advances to Kaleidoscope, Ribbon Field, and
  Starfield. Their native mirrored, ribbon, and depth-particle detail is gated
  by the same Latest MilkDrop features switch; only these three presets should
  be used for the next manual A/B check.
- Depth Mesh is now the final focused renderer-family test. Its mesh edge,
  face, and depth detail are gated by the same switch, and the active rotation
  contains only Depth Mesh for this manual A/B check.
- The active rotation now returns three visually distinct bundled Cream of the
  Crop files from wire-rising, automata, and glimmer-tunnel families: `14`,
  `never trust bdrv martin or flexi or amandio`, and `$$$ Royal - Mashup (461)`.
  This broadens catalog-family coverage while keeping the A/B comparison and
  visible list small.
- A catalog search found no bundled presets with exact `per_vertex_*` keys, so
  vertex-equation coverage remains limited to the built-in deterministic
  fixtures rather than being mislabeled as catalog validation.
- Exact continuation point: manually press Start and confirm the selected image
  is visible on presets 1, 7, 18, and 25, then remove the image and confirm the
  procedural rendering returns. Also test catalog wraparound, scalar/per-frame
  motion, and MP3/FLAC playback with
  Audio Diagnostic Mode enabled. Keep ProjectMD standalone until this behavior
  is proven; do not modify Resonance as part of this iteration.
- Latest verified simulator state: commit `05126a9` is installed and relaunched
  with the focused rotation `milfography designator trough nz+2`, `EVET -
  Responsive Acid Iris`, and `121`. The user confirmed this rotation works.
  Renderer checks and the unsigned iOS Simulator build passed before install;
  the default Holobiont FLAC was restored to simulator app data. The next
  session should continue by selecting the next three catalog families, keeping
  the active list at three and preserving the Latest MilkDrop A/B rule.
- Catalog-family diversity repair: standard Cream of the Crop paths now supply
  a deterministic render-family hint from their official taxonomy (Particles,
  Maze, Geometric, Waveform, Automata, Fractal/Cloudy, Dancer, Sparkle, or
  Rorschach). This prevents many unrelated catalog presets from collapsing into
  the same inferred visual effect; ProjectMD-native fixtures remain explicit.
- Workflow correction: once the user confirms a feature or renderer family,
  treat it as accepted and stop requesting more presets that exercise the same
  behavior. Future iterations must add genuinely new behavior and only expose
  presets needed for that new test; do not use catalog rotation as progress.
- New interaction under test: preset changes now capture the outgoing frame and
  fade through black into the incoming preset over approximately 1.5 seconds.
  The midpoint fade makes the temporal handoff visible even when adjacent
  presets share similar geometry or colors. This is independent of the
  MilkDrop A/B feature gate and should be tested with Auto-cycle once by
  observing one automatic handoff; no previously accepted preset families
  need to be retested.
- Latest simulator install: the corrected transition build was built with
  `Tools/RendererChecks.sh` and an unsigned iOS Simulator build, then
  installed and relaunched on the configured ProjectMD simulator. The
  physical device was not updated.
- Transition presentation repair: the prior fade-through-black overlay masked
  the hard swap but was not a true visual melt. The visualizer now keeps the
  outgoing preset renderer alive underneath the incoming renderer and fades
  the incoming view up over approximately 1.2 seconds. This is the only
  behavior needing manual confirmation in the next test.

## Latest checkpoint — 2026-08-03

- `git diff --check` passed and `Tools/RendererChecks.sh` passed.
- An unsigned Debug `iphonesimulator` build passed with Xcode 26.6. Xcode
  retained the known non-blocking empty supported-platforms destination
  warning; AppIntents metadata extraction was skipped because the target has
  no AppIntents dependency.
- The resulting `com.thnikkaman.ProjectMD` build 2 installed and launched on
  the configured iPhone 17 Pro simulator (`75BAB492-8B4C-4496-889C-020C7E746243`).
  The launch screenshot showed the Metal canvas, approximately 60 FPS overlay,
  active preset controls, texture controls, and audio controls. The physical
  device was not launched or updated.
- The user accepted the crossfade presentation after simulator review. Keep
  the outgoing-frame capture and incoming-renderer fade as accepted behavior;
  no more equivalent preset-rotation checks are required.
- An unsigned Debug `iphoneos` arm64 build also passed for
  `generic/platform=iOS` without signing or launching a physical device.
  This proves device-target compilation, not physical-device runtime, audio,
  or GPU acceptance.
- The upstream compatibility boundary is now a C-only `projectM-Eval` slice.
  The vendored `v4.1.7` CMake source still rejects `ENABLE_GLES=ON` for iOS,
  so the full OpenGL projectM renderer remains unlinked. A local CMake
  executable is not installed on this Mac; do not claim an iOS projectM
  library build from the upstream CMake tree.

## Latest implementation — 2026-08-03

- The first upstream compatibility slice is now linked into the app target:
  the C-only `projectM-Eval` sources from the vendored `v4.1.7` tree compile
  for both simulator and arm64 iPhone targets. The full OpenGL projectM
  renderer remains unlinked.
- `CProjectMBridge` registers `time`, `bass`, `mid`, and `treble`, compiles a
  persistent bounded sine expression, and evaluates it once per renderer
  frame. The setup probe uses zero inputs and requires the expected midpoint
  value. The bridge reports `projectm-eval-ready+metal-milkdrop-subset` when
  that probe passes; the existing translated Metal renderer remains the
  active visual path with the evaluator signal applied to its motion.
- Bridge startup diagnostics now record the bridge capability string, keeping
  evaluator readiness distinguishable from the renderer adaptation status.
- Validation passed: `git diff --check`, `Tools/RendererChecks.sh`, unsigned
  Debug simulator build, and unsigned Debug arm64 iPhone-target build.
  Xcode's only remaining warning is the known AppIntents metadata skip because
  the target has no AppIntents dependency. `Tools/RegressionChecks.sh` is not
  present in this repository and was not run.
- An initial integrated build failed because the API source was referenced as
  `projectm-eval.c` at the evaluator root; the actual path is
  `api/projectm-eval.c`. The project reference was corrected and both builds
  then passed. No physical device was installed or launched.
- The evaluator-to-Metal seam is complete for one bridge-owned bounded
  expression. The next implementation step is to expose parsed preset
  capability/state in the UI and add an explicit per-preset equation
  diagnostics view. Do not claim arbitrary projectM preset execution or full
  renderer parity from this evaluator slice.

## Latest implementation — 2026-08-03 (stateful MilkDrop frame variables)

- The existing `.milk` equation path now preserves arbitrary local frame
  variables across render frames, in addition to the existing `q1`–`q8`
  registers. Real patterns such as `vol=...`, `vol=vol`, `mtime=mtime+...`,
  and `q1=mtime` now execute in source order instead of silently dropping the
  local assignments.
- The new state is reset when the active preset changes, so imported presets
  cannot inherit equation variables from a previous preset. Values remain
  bounded at the existing frame-equation boundary before entering Metal.
- The representative bundled preset
  `Resources/Presets/CreamOfTheCrop/Reaction/Cloudy/cope - drove through ghosts to get here.milk`
  exercises the persistent `vol` and `mtime` path through the normal parser.
- Validation passed: `git diff --check`, `Tools/RendererChecks.sh`, unsigned
  Debug simulator build, and unsigned Debug arm64 iPhone-target build. The
  only build warning was the known AppIntents metadata skip; no simulator was
  relaunched and no physical device was installed or launched for this code
  change.
- The next feature boundary is to expose parsed preset capability/state in the
  UI and add an explicit per-preset equation diagnostics view, rather than
  repeating canvas startup checks.

## Latest implementation — 2026-08-03 (Fractal Bloom family)

- Added a genuinely separate visualization family, **Fractal Bloom**. It uses
  a dedicated Metal fragment pipeline with folded complex-plane iteration,
  audio-reactive iteration depth, petal count, feedback, and spectrum color.
  It is selected as style family 15 and is exposed as a built-in preset choice
  alongside the three focused downloaded presets.
- This is a new renderer path, not another scalar variation of the existing
  MilkDrop subset. The pipeline is guarded and falls back through the existing
  renderer selection if unavailable.
- `git diff --check`, `Tools/RendererChecks.sh`, and the clean unsigned Debug
  simulator build passed. Xcode retained only the known AppIntents metadata
  skip warning. The arm64 device-target build still needs to be rerun after
  this family addition; no physical device was installed or launched.
- Focused manual test: choose **Fractal Bloom**, then compare it directly with
  the existing feedback, downloaded, and depth families while changing bass,
  mid, and treble sources. The expected result is a folded fractal/petal field,
  not another ring or tunnel variation.

## Latest implementation — 2026-08-03 (feature fixtures and human catalog)

- The active test preset list contains only feature fixtures for wavecode,
  equations, shapes, particles, depth, vector, volumetric, plasma,
  kaleidoscope, ribbon, starfield, depth mesh, and Fractal Bloom. The complete
  bundled human-made `.milk` catalog remains available to the parser for later
  compatibility work but is excluded from test rotation. The controls remain
  proof-of-concept only; the renderer boundary is the deliverable and can later
  be hosted fullscreen.

## Latest implementation — 2026-08-03 (MilkDrop wavecode batch)

- Added a separate `ProjectMDWaveEquation` parser for standard
  `wavecode_0`–`wavecode_2` blocks. Wavecode assignments now execute in source
  order for every waveform sample, with local values such as `sample`, `x`,
  `r`, `ang`, and `time` available to the equation program. The result feeds
  the existing Metal waveform texture and preserves per-vertex overlays.
- Validation passed `git diff --check`, `Tools/RendererChecks.sh`, and unsigned
  Debug simulator compilation. The known AppIntents metadata-skip warning
  remains non-blocking. No UI runtime test was repeated.
- Next implementation batch: broaden the MilkDrop equation environment and
  complete warp/compositing shader translation so imported human presets use
  their source behavior rather than the current procedural fallback.

## Latest implementation — 2026-08-03 (meaningful A/B baseline)

- The `Latest MilkDrop features` toggle now controls visualization-family
  routing, not only input/equation features. Off forces the base translated
  MilkDrop subset pipeline; on enables the specialized particle, tunnel,
  primitive, vector, volumetric, plasma, kaleidoscope, ribbon, starfield,
  depth-mesh, and Fractal Bloom families.
- This fixes the reported A/B regression where both modes could select the
  same dedicated family and therefore look identical. The full human preset
  catalog remains available; this change affects only the feature comparison
  gate.
- Validation passed `git diff --check`, `Tools/RendererChecks.sh`, unsigned
  Debug simulator compilation, and unsigned Debug arm64 iPhone-target
  compilation. No UI runtime test was repeated and no physical device was
  installed or launched. The known AppIntents metadata-skip warning remains
  non-blocking.

## Project operating rule — 2026-08-03

- The acceptance loop is visual first: each new renderer feature or meaningful
  visualization batch must be installed and launched in the simulator for the
  user to inspect the colors, shapes, and motion. Backend-only checks do not
  replace that visual checkpoint. After the user confirms a feature works,
  proceed to the next new visualization feature and push that build for review.
- Test builds expose only the fixtures for the current feature batch. The
  approximately 9,000 bundled human presets remain importable for later
  compatibility work but are excluded from the test picker and rotation.

## Latest implementation — 2026-08-03 (focused visual repair batch)

- Tunnel Geometry now routes to the dedicated tunnel shader; its previous
  style-1 tag incorrectly sent it through the base renderer and produced a
  white overexposed field.
- Wavecode Layer, Dual Wavecode, Triple Wavecode, and Equation Motion now use
  a dedicated audio-reactive geometry shader with separate layered, opposing
  spiral, folded-triple, and equation-contour treatments instead of the base
  waveform overlay.
- This test build exposes only those five repaired fixtures. Older families
  are not in the picker or auto-cycle for this review.
- Dual Wavecode's first simulator check showed only a central blue glow when
  the analyzer bands were zero. Its two-arm path now has a strong
  audio-independent spiral baseline, with audio expanding the arms instead of
  being required to make them visible.
- Dual Wavecode's next visual check exposed a horizontal seam at the polar
  wrap boundary. Its waveform lookup now uses a continuous circular mapping,
  removing the hard texture-coordinate discontinuity.
- The seam persisted because the spiral itself used a fractional angular
  harmonic. That harmonic now uses an integer frequency so both sides of the
  `atan2` boundary meet continuously.

## ProjectMD visual-development rule — 2026-08-03

- Keep adding genuinely new visualization styles after each accepted batch.
  Every test build must contain only the styles currently under review, be
  installed and launched in the simulator, and be judged by visible colors,
  shapes, motion, and audio response. Backend checks support this loop but do
  not replace it.
- Polar visualizations must be seam-safe: angular lookup and harmonic functions
  must meet continuously at the `atan2` boundary. Use continuous circular
  sampling and integer angular harmonics; do not introduce fractional angular
  harmonics into wrapped polar fields.

## Latest implementation — 2026-08-03 (Liquid Ribbon)

- The next test batch replaces the prior five-item repair picker with one new
  **Liquid Ribbon** fixture. It uses a dedicated Metal family with seven broad
  audio-reactive ribbons, moving vortex drift, spectrum shimmer, and feedback
  trails; it is not a renamed existing Ribbon Field.
- Only Liquid Ribbon is exposed in this build so its colors, shape flow, and
  motion can be judged without older approved families mixed in.

## Latest implementation — 2026-08-03 (ten-style visual batch)

- The next simulator batch contains exactly ten new styles: Orbital Bloom,
  Neon Helix, Liquid Grid, Spectrum Comet, Vortex Petals, Crystal Shards,
  Aurora Threads, Pulse Rings, Ink Storm, and Solar Flare.
- They use a dedicated bounded Metal family with separate procedural geometry
  branches, audio-band response, spectrum shimmer, and feedback. Older
  fixtures and the human catalog are excluded from this test picker.
- `git diff --check`, `Tools/RendererChecks.sh`, unsigned Debug simulator
  build, unsigned Debug arm64 iPhone-target build, simulator installation,
  launch, and a launch screenshot passed. The simulator was observed running
  the focused build; manual per-fixture visual acceptance is pending.

## Latest implementation — 2026-08-03 (all built-in fixture review)

- At the user's request, the test picker now exposes all built-in renderer
  fixtures together—approximately 40 named styles—so remaining implemented
  families can be reviewed in one simulator build. The roughly 9,800 human
  presets remain excluded from this focused review list.

## Focused visual review batch — 2026-08-03

- The test picker is now limited to 14 styles: the four original fixtures that
  still appeared visually identical (Concentric Feedback, Aurora Pulse, Ember
  Spiral, and Wave Geometry), plus styles 31–40 (Prism Cascade through Solar
  Tides). Previously accepted styles remain implemented but are not included
  in this review build.
- Styles 31–40 had been falling through to the base renderer. The Swift
  pipeline selector now covers the full batch family through style 40, and the
  Metal shader clamps modes through 40 with an explicit Solar Flare mode 30
  branch, so each of the ten new styles reaches its own procedural branch.
- Exact continuation point: validate the 14-style simulator build. Compare
  only the four original fixtures and the ten repaired styles; do not rotate
  through the accepted styles unless a regression is reported.

## Latest implementation — 2026-08-03 (distinct geometry for styles 1–4)

- Desktop screenshots confirmed that the first four fixtures shared the same
  radial/base geometry and differed mainly by tint. They now select four
  visibly different procedural treatments within the existing base Metal
  renderer: tunnel bands/spokes, folded radial sectors, spiral contours, and a
  pulsing lattice/grid. This is a geometry/math correction, not four new Metal
  pipelines.
- The focused picker remains limited to the four repaired fixtures plus styles
  31–40. Renderer checks and the unsigned Debug simulator build passed. The
  rebuilt app was installed and launched on the iPhone 17 Pro simulator; the
  first style visibly showed the new spoke/tunnel treatment. The physical
  device was not touched.
- The first compile attempt caught and corrected one Swift argument-order error
  in Wave Geometry (`styleMode` must precede `echoAlpha`); the rerun succeeded.
- Exact continuation point: manually compare styles 1–4 in the simulator for
  distinct geometry and motion, then confirm styles 31–40 remain unchanged and
  working.

## MilkDrop3 archive test batch — 2026-08-03

- `/Users/brian/Downloads/milkdrop3.zip` contains 517 `.milk` presets and
  dependent resource groups: 127 textures, 80 sprites, 30 shapes, 12 waves,
  and 8 shader/include data files. The archive also contains `.milk2` files;
  this first batch intentionally uses ten standard `.milk` files.
- The simulator test build replaces the built-in fixture picker with ten
  asset-backed archive presets: Escargot 006f, Sand Rose 3, Sand Rose 7 BLACK,
  Early Universe Ring5, Glass Bead Game 004, Harmony of Colours rmx3, Space
  Debris, My Little Forest, Stahlregen Sprite, and R194. The selected preset
  files and all archive dependency groups are bundled under the local ignored
  `Resources/Presets/MilkDrop3Test` test resource generated from the zip.
- `Tools/PrepareMilkDrop3Test.sh` regenerates that local ignored resource folder
  from the archive before building; the 58 MB extracted assets are deliberately
  not committed to the repository.
- The build passed `Tools/RendererChecks.sh` and unsigned Debug simulator
  compilation, installed in place, and launched on the iPhone 17 Pro
  simulator. The UI reports `Active: 1 of 10 · Escargot 006f`.
- Important compatibility boundary: bundling the dependencies preserves them
  for the test, but the current parser/renderer applies the supported scalar
  and equation subset only. Custom sprite layers, textured shapes, arbitrary
  image sampling, and custom `warp`/`comp` shader bodies are not yet rendered
  automatically. This batch is therefore both a visual test and a direct way
  to identify the next missing asset/render feature; do not call it full
  MilkDrop3 compatibility.
- Exact continuation point: cycle through all ten archive presets in the
  simulator and record which produce distinct, usable visuals versus scalar
  fallback, missing asset behavior, or shader/shape omissions. Then implement
  asset reference resolution and the next renderer feature from that evidence.

## Follow-up repair — Wave Geometry overexposure — 2026-08-03

- The desktop screenshot of style 4 confirmed that its grid geometry was
  present but overpowered the entire frame with near-white lines. The grid was
  reduced in density and brightness, given audio-responsive strength, and
  blended with a blue field so the underlying motion remains visible.
- Exact continuation point: rebuild and visually check style 4 for a readable
  animated lattice without the washed-out white overlay; styles 1–3 and 31–40
  are unchanged.
