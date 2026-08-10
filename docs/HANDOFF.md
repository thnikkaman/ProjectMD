# ProjectMD development handoff

## Fullscreen controls — 2026-08-08

- A single tap in fullscreen reveals animated edge-origin controls; double tap still returns to the regular page.
- Repeated single taps now toggle those controls in and out, with each group returning toward the edge it entered from.
- Lyrics is a persisted toggle backed by the native projectM lyric renderer; selected local audio uses asynchronous
  LRCLIB lookup for synced or timed plain lyrics. Favorite persists the active preset in the existing favorite pool
  used by shuffle/auto-cycle. Banish persists a preset exclusion and prevents the catalog from becoming empty.
- Controls use bold white labels, black outlines, and edge-specific slide transitions for contrast over the visualization.
- Exact continuation point: manually test single tap, control animation, Lyrics On/Off, Favorite/Favorited, Banish, fullscreen swipe navigation, double-tap exit, and persistence after relaunch. Do not launch automatically.

Last updated: 2026-08-08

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

## Escargot Windows comparison — 2026-08-03

- The user's Windows reference is `/Users/brian/Downloads/milkdrop.png`. The
  iOS comparison captures are `/Users/brian/Desktop/Simulator Screenshot - iPhone 17 Pro - 2026-08-03 at 20.23.51.png`
  and `/Users/brian/Desktop/ProjectMD-Escargot-shape-instances-3.png`.
- The first iOS result was conclusively a scalar/procedural fallback: pale
  radial color with no repeated shapes, sprites, or custom shader structure.
  Bundling the ten presets and 257 dependent resources did not make them
  execute.
- The follow-up pass parses Escargot's `shapecode_0_num_inst=444` and
  `shapecode_1_num_inst=1`, resolves `SpriteName=sprites\\lazer2.jpg`, and
  renders a bounded procedural approximation. Simulator evidence now shows
  `lazer2.jpg` loaded and a ring-texture field, but it still does not resemble
  the Windows reference. This is not accepted as MilkDrop compatibility.
- Confirmed boundary: the Escargot look depends on `shape_0_init`/
  `shape_0_per_frame` megabuf execution and custom `warp_1`/`comp_1` shader
  bodies. Scalar parsing plus cosmetic instance math cannot reproduce it. The
  next real phase must add a MilkDrop equation/megabuf execution layer and
  translate relevant warp/comp operations to Metal, or adopt a separately
  validated native projectM-compatible runtime. Do not move to the other nine
  human presets until this exact comparison materially improves.
- Latest checks: `git diff --check`, `Tools/RendererChecks.sh`, unsigned Debug
  simulator build, install, clean relaunch, and screenshot capture passed. The
  physical device was not launched or updated.
- End-of-session repository state: the asset-reference resolver, shape-instance
  uniform, procedural instance approximation, automatic preset texture wiring,
  and this handoff update are intentional uncommitted changes in
  `Sources/ProjectMDApp.swift`, `Sources/ProjectMDPreset.swift`,
  `Sources/ProjectMDPresetCatalog.swift`, and `Sources/ProjectMDRenderer.metal`.
- Tomorrow's first action: inspect this diff, preserve or revise the current
  asset/instance work, then implement the real equation/megabuf execution
  boundary for Escargot before adding more preset-specific visual tests.

## Latest implementation — 2026-08-04 (bounded megabuf execution)

- The existing bounded MilkDrop equation interpreter now owns persistent
  local and global memory windows for `megabuf(index)` and `gmegabuf(index)`.
  Frame and shape equation assignments such as `megabuf(0)=value` execute in
  source order, and reads see values written by earlier frames. Memory is
  clamped to 4,096 slots per window and values are bounded to the existing
  equation range, so malformed presets cannot allocate unbounded state.
- Equation memory resets whenever the active preset changes. This keeps an
  imported preset from inheriting state from a previous preset while allowing
  Escargot-style shape initialization and per-frame code to share state.
- Validation passed `git diff --check`, `Tools/RendererChecks.sh`, and an
  unsigned Debug simulator build. The build emitted the known empty
  supported-platforms destination warning, the harmless AppIntents
  metadata-skip warning, and existing vendored projectM-Eval documentation
  warnings; none blocked compilation.
- Build `com.thnikkaman.ProjectMD` version `0.2.0`, build `2` was installed
  and launched on simulator `75BAB492-8B4C-4496-889C-020C7E746243`. A fresh
  screenshot confirmed the Metal canvas and Escargot asset texture render,
  but the horizontal seam and procedural ring approximation remain visible;
  this is not yet accepted as a match for `/Users/brian/Downloads/milkdrop.png`.
- Exact continuation point: use the new persistent memory path to implement
  the Escargot `shape_0_init`/`shape_0_per_frame` behavior and translate the
  relevant `warp_1`/`comp_1` operations. Keep the visual checkpoint focused on
  Escargot and do not move to the other nine archive presets until the seam and
  major Windows-reference structure improve.

## Latest investigation — 2026-08-04 (Escargot Eval boundary and GPU handoff)

- Upstream research confirms that the reference projectM implementation treats
  instanced custom shapes, persistent shape init/per-frame variable pools,
  textured shapes, and comp/warp shader parsing as separate compatibility
  requirements. MilkDrop authoring documentation specifies up to 1,024 shape
  instances and persistent shape variables; projectM's release notes call out
  instanced shapes, textured-shape coordinates, comp/warp parsing, and
  `megabuf`/`loop` support as compatibility fixes.
- The first projectM-Eval bridge failed because the preset parser removed each
  numbered value's terminal semicolon, then the source assembler concatenated
  fragments directly. CRLF normalization alone was insufficient. The source
  assembler now restores semicolons between statements while preserving
  continuation fragments ending in commas; shape 0's loop/if blocks and shape
  1's per-frame program both compile.
- Fresh simulator diagnostics now report Escargot shape 0 as
  `init=present per_frame=present ready=true` and shape 1 as
  `init=absent per_frame=present ready=true`. The CPU evaluator returns bounded
  instance data; a 256-instance upload reports approximately 52 in-frame
  coordinates while maintaining approximately 60 FPS.
- The renderer now uploads up to 256 evaluated instances using an exact
  `rgba32Float` texel-read path, and presets with active shape programs are
  routed through the shape-compositing decision. These changes are diagnostic
  progress only: the captured iOS image still does not materially resemble
  `/Users/brian/Downloads/milkdrop.png`.
- A controlled GPU probe showed that the displayed image did not change even
  when the shape compositor was forced to a centered/high-alpha marker or when
  its output was forced red. Therefore the remaining blocker is the actual
  Metal command/output handoff (or a different presentation path), not the
  projectM-Eval parser or shape coordinates. All temporary probes were removed.
- Validation after this investigation: `git diff --check`,
  `Tools/RendererChecks.sh`, repeated unsigned Debug simulator builds,
  simulator installs, clean relaunches, diagnostics review, and screenshot
  capture passed. The physical device was not launched or updated. Known
  non-blocking Xcode warnings remain the empty supported-platforms destination
  warning and AppIntents metadata extraction being skipped because the target
  has no AppIntents dependency.
- Exact continuation point: trace the Metal command encoder and presentation
  path for the Escargot shape-compositing pass, proving which texture reaches
  `presentEncoder` before changing shape math again. Then restore a real
  instance-data draw path, implement the relevant `warp_1`/`comp_1` operations,
  and compare a fresh screenshot against the Windows reference. Keep all
  changes focused on Escargot; do not move to the other nine archive presets.

## Latest repair — 2026-08-04 (simulator lockup during audio start)

- Simulator diagnostics showed the renderer holding approximately 5–7 ms
  frame time at 60 FPS while idle, then degrading to approximately 50 ms and
  18–20 FPS immediately after the proof-of-concept audio path started. The
  audio path recorded `audio.engine.started`; no ProjectMD crash, Metal/GPU
  fault, watchdog, jetsam, or exception was reported. The simulator was later
  manually shut down after becoming unresponsive.
- Root cause identified in `PCMAdapter.receive`: every 512-frame audio tap
  callback performed a 64-bin DFT with `sin`/`cos`, alongside callback-time
  array allocation and locking. This competed with the Metal renderer and
  made audio start the trigger for the apparent host lockup.
- The repair replaces the callback DFT with a bounded 64-bin time-domain
  energy envelope. Atomic RMS/bass/mid/treble publication remains unchanged;
  the envelope only preserves the renderer's spectrum texture contract.
- The Escargot fragment approximation is also capped at 96 evaluated/rendered
  instances instead of 256, and the unavailable `photo.badge.minus`/`photo.badge.xmark`
  symbols were replaced with the available `trash` symbol.
- `Tools/RendererChecks.sh`, `git diff --check`, and unsigned Debug simulator
  compilation passed. The repaired build was installed in place and launched
  on simulator `75BAB492-8B4C-4496-889C-020C7E746243`; its idle diagnostics
  remained near 60 FPS with approximately 5.5–6.8 ms frame times and no recent
  ProjectMD fault log entries.
- Exact continuation point: manually press **Start proof of concept** on the
  newly installed build and observe audio-start frame time, host responsiveness,
  and the PCM meters. Confirm that generated tone and the selected file path
  both remain usable. If audio still causes a stall, isolate the next suspect
  from the measured start-time trace before changing renderer math again.

## Latest repair — 2026-08-05 (generated-audio render-thread stall)

- Manual simulator validation of the previous build reproduced the reported
  failure: the Metal visualization was visible, but starting audio locked the
  simulator almost immediately and required closing it. Diagnostics recorded
  `audio.engine.started` and continued renderer frame events, with no
  ProjectMD crash, Metal fault, or exception evidence. The existing callback
  repair had removed the 64-bin DFT, but generated tones still used an
  `AVAudioSourceNode` that performed per-sample `sin`, pulse, sweep, and phase
  work on the real-time audio render thread.
- The generated tone path now precomputes a one-second PCM loop for fixed tones
  or an eight-second PCM sweep, then schedules it on `AVAudioPlayerNode` with
  looping. File playback and the mixer PCM tap remain unchanged; stopping
  still detaches and clears the player node. This moves transcendental math
  out of the real-time render callback while preserving the test-tone and
  sweep behavior.
- `git diff --check`, `Tools/RendererChecks.sh`, and unsigned Debug simulator
  compilation passed. The known empty supported-platforms destination warning
  and harmless AppIntents metadata-skip warning remain non-blocking. The
  repaired build was installed in place and launched on simulator
  `75BAB492-8B4C-4496-889C-020C7E746243`; audio was not started automatically.
- Exact continuation point: manually press **Start proof of concept** on the
  newly installed build. Observe whether the simulator remains responsive,
  whether the renderer stays near its target cadence, and whether the PCM
  meters respond. Then test **Stop and reset audio**, the other generated tone
  selections, and the selected-file path. Do not touch a physical device.

## Latest repair — 2026-08-05 (selected-file mixer-tap stall)

- The generated-buffer repair did not affect the user's reproduced failure:
  the simulator diagnostics identified the active source as
  `app-owned-audio-file` for the selected FLAC. Renderer frames continued
  after `audio.engine.started`, but the simulator became unresponsive. The
  failing path was therefore the mixer tap, not the generated-tone source.
- `PCMAdapter.receive` no longer allocates waveform, stereo, or spectrum
  arrays, takes locks, sorts values, or performs logarithmic frequency math in
  the 512-frame tap callback. It now performs one allocation-free scalar pass
  for RMS and a bounded transient envelope, then publishes the three reactive
  levels through the existing C atomic adapter. Detailed waveform/spectrum
  analysis remains deferred until it can run away from the audio callback.
- `Tools/RendererChecks.sh` was updated to validate the new allocation-free
  analyzer contract. `git diff --check`, the renderer checks, and the unsigned
  Debug simulator build passed. The build was installed in place and launched
  on simulator `75BAB492-8B4C-4496-889C-020C7E746243`; no physical device was
  used.
- Exact continuation point: with the selected FLAC still available, manually
  press **Start proof of concept** and observe simulator responsiveness,
  renderer cadence, and PCM meters. If stable, test Stop/reset and generated
  tones afterward. Do not touch a physical device.

## Latest isolation — 2026-08-05 (selected-file AVAudioPlayer path)

- Removing the selected-file mixer tap did not resolve the simulator stall, so
  the remaining selected-file `AVAudioEngine` path was isolated as the next
  suspect. Selected files now use `AVAudioPlayer` directly with a prepared
  player, optional looping, pause/resume, stop cleanup, and delegate-backed
  completion. They do not attach an engine node, start the engine, or install
  a mixer tap. Generated tones retain the AVAudioEngine path for separate
  testing.
- `git diff --check`, `Tools/RendererChecks.sh`, and unsigned Debug simulator
  compilation passed. The AVAudioPlayer isolation build was installed in place
  and launched on simulator `75BAB492-8B4C-4496-889C-020C7E746243`; no
  physical device was used.
- Exact continuation point: with the selected FLAC, manually press **Start
  proof of concept**. If the simulator remains responsive, test pause/resume,
  stop/reset, looping, and natural completion. If it still stalls, the likely
  boundary is the simulator's audio session/decoder service or an interaction
  outside the ProjectMD engine/tap implementation. Do not touch a physical
  device.

## Latest isolation — 2026-08-05 (advanced renderer transition)

- Selected-file playback through `AVAudioPlayer` still reproduced the stall,
  eliminating the selected-file AVAudioEngine, mixer tap, and engine-node
  paths. Diagnostics showed idle Metal frames near 6 ms, followed after the
  proof-of-concept action by `renderer.backend.ready` and approximately
  12–24 ms frames. The shared transition was `visualizerController.start()`,
  which activates the projectM evaluator and advanced waveform/shape path.
- The current isolation build leaves the base Metal preview active when
  **Start proof of concept** is pressed and records
  `renderer.start.deferred`; playback still starts. This is diagnostic and
  temporary, not an accepted final renderer behavior.
- `git diff --check`, `Tools/RendererChecks.sh`, and unsigned Debug simulator
  compilation passed. The build was installed in place and launched on
  simulator `75BAB492-8B4C-4496-889C-020C7E746243`; no physical device was
  used.
- Exact continuation point: manually press **Start proof of concept** with
  the selected FLAC. If the simulator remains stable, profile and reduce the
  projectM/advanced renderer path, especially per-frame shape evaluation and
  equation texture generation, before re-enabling it. If it still stalls,
  inspect the simulator's audio service independently.

## Latest repair — 2026-08-05 (bounded advanced shape workload)

- The base-renderer isolation was stable but removed the projectM
  visualization, confirming that the advanced renderer transition was the
  failing workload. The advanced renderer is re-enabled.
- Escargot's shape compositor now uses a 16-instance budget instead of 96.
  This bounds both CPU shape evaluation and the fragment shader's per-pixel
  instance loop while retaining visible repeated-shape structure. The
  selected-file path remains on `AVAudioPlayer` during this checkpoint.
- `git diff --check`, `Tools/RendererChecks.sh`, and unsigned Debug simulator
  compilation passed. The build was installed in place and launched on
  simulator `75BAB492-8B4C-4496-889C-020C7E746243`; no physical device was
  used.
- Exact continuation point: manually press **Start proof of concept** with
  the selected FLAC. Confirm that the visualization remains visible and the
  simulator stays responsive. Observe the renderer metrics; if stable, test
  a larger shape budget incrementally rather than restoring 96 at once.

## Latest implementation — 2026-08-05 (geometry-based authored shape rendering)

- The fullscreen `projectmd_waveform_fragment` instance loop was removed. It
  previously tested every shape against every output pixel and could read past
  the temporary 16-record texture when the preset still advertised 444
  instances. Custom shapes now execute their per-instance equations on the CPU,
  generate triangle geometry, and render through separate alpha and additive
  Metal pipelines over the waveform/composite target.
- The geometry path accepts authored counts through the existing parser limit
  of 4,096 instances, supports both parsed custom-shape slots, raises polygon
  sides to the upstream-compatible 100 maximum, and preserves the existing
  projectM-Eval megabuf/per-frame execution boundary. This is a stable shape
  rendering path, not yet a complete projectM compatibility implementation:
  dynamic per-instance colors, borders/thick outlines, textured-shape UV
  parameters, and exact custom warp/comp shader semantics remain future work.
- Simulator validation used the configured iPhone 17 Pro, build compiled with
  Xcode and installed in place, and Escargot 006f was started with the selected
  FLAC. The process remained alive for approximately 20 seconds at roughly
  60 FPS; recorded frame time held between 9.3 and 9.9 ms after playback
  started. A screenshot at
  `/Users/brian/ProjectMD/projectmd-geometry-running.png` showed the active
  visualization. No physical device was used.
- `Tools/RendererChecks.sh` and `git diff --check` passed. The simulator build
  passed after correcting one Swift protocol signature and one Metal reserved
  identifier. Xcode retained the known empty-supported-platforms warning and
  harmless AppIntents metadata-skip warning; neither blocked the build.
- The selected-file diagnostic run still uses the temporary `AVAudioPlayer`
  isolation path and reports zero PCM bands. Generated-tone playback retains
  the mixer-tap PCM path. The next audio task is to restore a safe same-file
  PCM path after the geometry workload is accepted; do not claim audio-reactive
  FLAC acceptance from this run.
- Exact continuation point: manually repeat the Escargot run on the simulator
  with generated low/mid/high tones and verify the PCM meters respond while
  geometry remains at the stable cadence. Then test the selected FLAC through a
  non-blocking PCM analysis path, compare the repeated-shape structure against
  `/Users/brian/Downloads/milkdrop.png`, and only afterward add complete
  border/color/texture semantics and custom warp/comp translation. Do not
  launch or update a physical device automatically.

## Cross-project requirement — Resonance audio processing boundary

- ProjectMD is a visualizer validation harness for the future Resonance audio
  path. Its accepted final playback architecture must feed the visualizer from
  the same safe, app-owned PCM processing boundary used by Resonance, with no
  player-only path that leaves visualizer PCM empty.
- The current selected-file `AVAudioPlayer` route is retained only as a stall
  isolation diagnostic. It must not become the integration design. The next
  audio implementation must restore file playback plus non-blocking PCM
  delivery to the visualizer and preserve Resonance's callback-safety rules.

## Latest implementation — 2026-08-05 (selected-file PCM restoration)

- Selected files now use `AVAudioFile` plus `AVAudioPlayerNode` attached to
  `AVAudioEngine.mainMixerNode`. The same mixer tap used by generated tones is
  installed for both sources, so selected-file PCM reaches `PCMAdapter` and
  therefore the visualizer's atomic audio-level boundary.
- The tap remains callback-safe: it performs one scalar RMS/transient pass and
  publishes bounded Bass/Mid/Treble values without allocating waveform or
  spectrum arrays, locking, sorting, or running a DFT on the audio callback.
  File pause/resume, looping schedule, progress timing, completion, and cleanup
  remain on the engine/player-node path.
- The simulator build passed `git diff --check`, `Tools/RendererChecks.sh`,
  and Xcode simulator compilation. After installation on the configured iPhone
  17 Pro simulator, the selected FLAC started through the restored engine path;
  the screenshot showed nonzero PCM meters (`Bass 0.187`, `Mid 0.256`,
  `Treble 0.018`) and the active visualization. Diagnostics then held roughly
  60 FPS with 9.3–10.0 ms frame times for an extended run. No physical device
  was used.
- Xcode retained the known empty-supported-platforms destination warning and
  harmless AppIntents metadata-skip warning; neither blocked the build.
- Exact continuation point: manually test selected-file pause/resume, stop and
  reset, looping, and natural completion while watching PCM meters and
  renderer cadence. Then compare the same PCM boundary with Resonance's actual
  audio-processing adapter and preserve the callback-safety contract during
  integration. Do not launch or update a physical device automatically.

## Latest implementation — 2026-08-06 (authored MilkDrop routing repair)

- The Escargot preset was being classified as the generic volumetric-depth
  family and routed through the procedural ray-marched fallback, which caused
  the rendered result to collapse into a large blue/teal blur even though the
  selected-file PCM path was healthy. Authored `projectmd.milkdrop3.*` presets
  now use the MilkDrop compositing pipeline while retaining the CPU-generated
  custom-shape geometry pass.
- The rebuilt simulator run displayed Escargot's authored-looking radial
  beams, colored structures, and star field rather than the prior uniform
  volumetric blur. Selected-file PCM remained nonzero (`Bass 0.195`, `Mid
  0.268`, `Treble 0.022`), and diagnostics held approximately 60 FPS at
  9.3–10.0 ms/frame. Screenshot:
  `/Users/brian/ProjectMD/projectmd-authored-route.png`. No physical device was
  used.
- The preset metadata still records its source style as `volumetric-depth`;
  that describes the imported preset classification, while the new route is
  the rendering decision for authored MilkDrop3 content. Complete projectM
  custom warp/comp semantics and exact texture/shape compatibility remain
  future work.
- Exact continuation point: compare the repaired Escargot output against the
  supplied reference image, then test additional authored MilkDrop3 presets
  for recognizable structure and stability before expanding compatibility.

## Latest implementation — 2026-08-06 (warp texture and instance boundary)

- Escargot's bundled `warp_1` sampler is now resolved as the preset background
  texture (`Pattern_045.jpg`) instead of reusing its `SpriteName` laser image
  for the entire frame. The simulator canvas now shows the same spiral/fractal
  material family as the supplied Windows reference, while selected-file PCM
  remains active.
- Evaluated custom-shape instances outside normalized view coordinates are
  discarded rather than clamped to the frame edge. This removes the invalid
  edge-streak amplification caused by expired depth particles.
- The simulator build passed `git diff --check`, `Tools/RendererChecks.sh`,
  and unsigned Debug compilation. The installed run held approximately 60 FPS
  at 9.5–9.8 ms/frame with nonzero PCM levels. Screenshot:
  `/Users/brian/ProjectMD/projectmd-warp-texture.png`. No physical device was
  used.
- This is an intermediate fidelity improvement, not acceptance against
  `/Users/brian/Downloads/milkdrop.png`. The remaining mismatch is the native
  instanced-shape depth distribution and the `warp_1`/`comp_1` shader behavior;
  the next continuation point is to correct those evaluator/render-state
  semantics before testing other presets.

## Follow-up — 2026-08-06 (UV regression rollback)

- A trial that explicitly clamped authored warp UVs produced a tiled/green
  frame and was rejected. That change was reverted. The verified current
  path retains the resolved `Pattern_045.jpg` background, the authored
  per-pixel rotational warp approximation, and the evaluated-shape boundary
  filtering.
- After rollback, `git diff --check`, `Tools/RendererChecks.sh`, and unsigned
  simulator compilation passed. The simulator again showed the prior warped
  fractal composition at approximately 60 FPS and 9.5 ms/frame with active
  PCM levels. Screenshot:
  `/Users/brian/ProjectMD/projectmd-reverted-uv.png`.
- Exact continuation point: keep the sampler addressing behavior unchanged
  while implementing a separate native-style warp texture sampler or a
  dedicated Metal texture path; do not reintroduce the rejected global UV
  clamp.

## Latest implementation — 2026-08-06 (authored ellipse geometry)

- Escargot's evaluated shape-0 instances now preserve the landscape aspect
  correction as flattened horizontal ellipses, while the single shape-1
  center remains circular. This makes the depth-particle layer visibly closer
  to the Windows reference without changing the stable PCM or texture path.
- The simulator build passed `git diff --check`,
  `Tools/RendererChecks.sh`, and unsigned Debug compilation. The installed
  run showed the ellipse layer, active PCM levels, and approximately 60 FPS at
  9.7–9.8 ms/frame. Screenshot:
  `/Users/brian/ProjectMD/projectmd-ellipse-pass.png`.
- The geometry summary recorded 445 evaluated instances and 89 valid
  normalized in-frame positions. This confirms the evaluator state is being
  transferred to the renderer; remaining differences are authored density,
  depth scaling, textured-shape compositing, and full `warp_1`/`comp_1`
  semantics. No physical device was used.

## Direction correction — 2026-08-06 (shared renderer behavior only)

- Preset-specific Escargot center-light behavior was withdrawn. The renderer
  must not use visualization-name conditionals to decide shape appearance;
  shape rendering belongs in the shared native-compatible preset semantics.
- Future work is constrained to common infrastructure: native libprojectM
  renderer integration, untouched `.milk` parsing/loading, referenced asset
  resolution, equation/megabuf execution, warp/comp shader handling,
  transitions, and the shared safe PCM input boundary.
- After removing the special-case point-light branch,
  `git diff --check`, `Tools/RendererChecks.sh`, and unsigned simulator
  compilation passed. No physical device was used.

## Latest implementation — 2026-08-06 (single-renderer preset transitions)

- Preset changes no longer create two concurrent `MetalVisualizerView`
  instances and fade them in SwiftUI. That duplicated the full renderer,
  audio/PCM observation, feedback textures, and transition state, so the
  outgoing and incoming visualizations could invalidate or obscure each
  other.
- The app now keeps one renderer alive. `MetalVisualizerRenderer.updatePreset`
  captures the current feedback frame into its transition texture, resets the
  shared evaluator state, and crossfades that frame into the new preset over
  approximately 1.5 seconds. The transition is generic and does not inspect
  preset names. The artificial fade-through-black was removed so adjacent
  visualizations transition continuously.
- Diagnostics now record `renderer.transition.begin` and
  `renderer.transition.complete`. A simulator run confirmed preset changes
  remained responsive, maintained approximately 60 FPS, and produced visible
  incoming frames after Next/Previous changes. No physical device was used.
- `git diff --check`, `Tools/RendererChecks.sh`, and unsigned Debug simulator
  compilation passed. The exact next validation is to exercise several
  untouched presets in sequence, including rapid Next/Previous changes, and
  confirm every transition completes without a black frame or duplicate
  renderer diagnostics.

## Latest implementation — 2026-08-06 (preset-identity independence)

- Removed the remaining renderer decisions keyed to the `projectmd.milkdrop3`
  identifier. Pipeline selection now follows the shared renderer family and
  parsed shape state; authored custom-shape geometry is marked from non-empty
  evaluated shape programs, and texture wrapping uses the preset's parsed
  `bTexWrap` value for every preset.
- The Metal shader and C evaluator bridge comments and branches now describe
  generic MilkDrop semantics rather than Escargot-specific behavior. The
  catalog still names the archive fixtures only as test inputs; the renderer
  does not inspect those names.
- `git diff --check`, `Tools/RendererChecks.sh`, and unsigned Debug simulator
  compilation passed. The installed simulator run showed both Sand Rose and
  Stahlregen-family archive presets rendering while the renderer remained
  responsive. A rapid preset sequence produced approximately 60 FPS for
  normal frames, with heavier presets measured separately rather than causing
  a lockup. No physical device was used.
- Exact continuation point: add the native projectM OpenGL ES backend build
  boundary. The current app still uses the Metal compatibility backend; the
  vendored upstream renderer remains unlinked because its CMake port rejects
  iOS and its OpenGL context cannot draw directly into the MTKView drawable.

## Native framework preparation — 2026-08-06

- The vendored upstream platform boundary now recognizes iOS as an OpenGL ES
  3 target. `projectM-opengl.h` selects the iOS `OpenGLES/ES3` headers instead
  of desktop `OpenGL/gl3.h`, and the upstream CMake GLES branch now exposes an
  iOS `OpenGL::GLES3` interface target linked to the OpenGLES framework.
- A temporary arm64 iPhone-simulator compile probe reached upstream
  `Renderer/Shader.cpp` successfully after this change. The probe emitted no
  compile errors; it was not committed as a build artifact and did not link
  the app.
- This is framework preparation, not native-renderer acceptance. The next
  implementation step is to build the complete upstream static library with
  generated shader resources, then host it in a dedicated OpenGL ES view and
  keep the existing Metal view as an explicit fallback until the native path
  has independent runtime evidence.

## Latest implementation — 2026-08-05 (native projectM renderer boundary)

- `Tools/BuildProjectMNativeIOS.sh` now builds the vendored projectM 4.1.7
  OpenGL ES sources, generated MilkDrop/transition shader resources, and SOIL2
  into an app-local arm64 static archive during the Xcode build. The script
  excludes projectm-eval because that C component is already compiled by the
  app target.
- `ProjectMDNativeProjectMBridge.mm` wraps projectM creation, window sizing,
  preset-file loading, smooth transitions, stereo PCM submission, and frame
  rendering. `ProjectMDNativeVisualizerView.swift` hosts it in an OpenGL ES 3
  `GLKView` with a display-link cadence.
- The active SwiftUI visualizer now instantiates the native projectM view, and
  preset catalog entries retain their source URLs so transitions are performed
  by projectM rather than by compatibility-family selection.
- `Sources/ProjectMDRenderer.metal` and its Xcode build-phase reference are
  removed. `Tools/RendererChecks.sh` now verifies native bridge contracts and
  fails if the legacy shader source returns.
- Simulator compilation passed after linking the native archive. The build
  still emits the known empty supported-platforms destination warning and
  duplicate `-lc++` linker warning; neither prevented compilation. Runtime
  smoke evidence now records `renderer.native.ready`, native preset loading,
  and `renderer.native.frame.begin/end` while the SwiftUI shell remains
  responsive. The first visible native frame is magenta, indicating the next
  issue is projectM shader/texture-resource setup rather than the old Metal
  path. The raw PCM ring is not yet wired into projectM's audio API, and no
  physical device was launched.

## Exact continuation point

1. Install and launch the current simulator build manually; confirm the
   native view creates an OpenGL ES projectM instance and loads the first
   bundled `.milk` file without a black or stale Metal frame.
2. Add a bounded, non-blocking stereo PCM handoff from the AVAudioEngine tap to
   `projectmd_native_projectm_add_stereo_pcm`, then verify generated tones and
   user-selected audio drive native projectM.
3. Exercise Next/Previous across multiple untouched MilkDrop3 presets and
   verify projectM-owned smooth transitions, textures, shapes, and shader
   behavior. Only after this runtime evidence should the dormant Metal
   coordinator code in `ProjectMDApp.swift` be deleted.

## Latest implementation — 2026-08-06 (native framebuffer and texture fix)

- Corrected the generated shader-resource contract so `.inc` fragments use
  `DECLARE_SHADER_ACCESSOR_NO_HEADER`, matching upstream projectM generation.
- The native view now supplies the selected texture directory plus bundled
  MilkDrop3 textures to projectM. Preset-load failures are captured through
  the projectM callback and written to diagnostics.
- Added the missing embedding boundary for projectM 4.1.7: the host supplies
  the `GLKView` drawable framebuffer, and projectM composites into that target
  instead of hardcoding framebuffer 0. GLES draw-buffer selection now matches
  the target type.
- `Tools/RendererChecks.sh`, `git diff --check`, and unsigned simulator build
  passed. A fresh iPhone 17 Pro simulator run displayed a real native
  projectM textured MilkDrop frame rather than the solid magenta frame. The
  run remained responsive and recorded `renderer.native.ready` plus native
  frame begin/end diagnostics. The physical device was not launched.

## Exact continuation point

1. Wire the bounded stereo PCM handoff from the audio engine into
   `projectmd_native_projectm_add_stereo_pcm`, then verify generated tones and
   user-selected audio drive the native projectM frame.
2. Exercise Next/Previous across multiple untouched MilkDrop3 presets and
   verify projectM-owned smooth transitions, textures, shapes, and shader
   behavior. Watch for any preset whose dependent assets are not bundled.
3. Only after those runtime checks should the dormant Metal coordinator code
   in `ProjectMDApp.swift` be deleted.

## Latest implementation — 2026-08-06 (native PCM transport)

- The existing AVAudioEngine main-mixer tap now feeds a bounded single-producer/
  single-consumer stereo PCM ring in `ProjectMDPCMLevel.c`. The native projectM
  view drains at most its 480-frame waveform window per render and submits it
  through `projectmd_native_projectm_add_stereo_pcm`; the audio callback does
  not allocate or lock.
- Renderer contracts, `git diff --check`, and unsigned simulator Debug and
  generic iPhoneOS Release compilation passed. The simulator still shows a
  responsive native projectM frame with the textured first visualization.
- A signed physical-device build could not be produced because
  `com.thnikkaman.ProjectMD` is not registered to development team
  `98CWMFS26R` and no matching provisioning profile exists. The target
  `SaiyanDenwa` was also unavailable; no physical app was installed or
  launched.
- The visible first-preset output still contains a horizontal mid-frame seam
  in simulator evidence. It is now isolated to native projectM output rather
  than the removed Metal path; physical-device comparison is still required
  before deciding whether it is preset-authored or a remaining shared GL
  state/feedback issue.

## Exact continuation point

1. Resolve the bundle-ID/team provisioning choice, then produce an in-place
   signed device build for manual visualization coverage without launching it.
2. Compare the seam on the physical phone across the first preset and several
   untouched presets. If it reproduces broadly, inspect projectM feedback FBO
   state and texture coordinates; if only the first preset shows it, preserve
   native semantics and treat it as preset-authored until confirmed otherwise.
3. Verify that generated tones and selected audio alter native projectM after
   the phone build, then test projectM-owned transitions before deleting the
   dormant Metal coordinator.

## Tomorrow’s continuation — 2026-08-06

Current state:

- Native projectM 4.1.7 OpenGL ES rendering is active in the SwiftUI
  visualizer. The old Metal shader source is removed from the target.
- The native framebuffer handoff is fixed: projectM composites into the
  `GLKView` drawable instead of framebuffer 0. Bundled and selected texture
  directories are supplied to projectM.
- The existing AVAudioEngine mixer tap now feeds native projectM through a
  bounded lock-free stereo PCM ring. The simulator visualizer remains
  responsive and renders a real textured MilkDrop frame.
- `Tools/RendererChecks.sh`, `git diff --check`, unsigned simulator Debug,
  and unsigned generic iPhoneOS Release compilation passed.
- The first visible preset still shows a horizontal seam near the center in
  simulator screenshots. Do not apply a preset-specific workaround until the
  same preset and several others are compared on a physical phone.
- No physical app was installed or launched. The target `SaiyanDenwa` was
  unavailable, and the signed build is blocked because bundle identifier
  `com.thnikkaman.ProjectMD` is not registered to development team
  `98CWMFS26R` and has no matching provisioning profile.

Tomorrow’s exact sequence:

1. Recheck the active Apple team and provisioning choice. Use the project’s
   correct registered bundle identifier/profile, or explicitly decide that
   the ProjectMD bundle identifier should be registered to team `98CWMFS26R`.
   Do not silently change the identifier.
2. Run the signed generic iPhoneOS Release build and verify its signature.
   Install in place only after a physical target becomes available; do not
   launch the phone app automatically.
3. On the phone, test the first visualization and at least three additional
   untouched presets. Record whether the seam is universal, preset-specific,
   or absent on device. Test Next/Previous transitions and confirm the app
   stays responsive.
4. Start generated audio and a selected audio file. Confirm the visualization
   reacts to the same audio path used by the PCM adapter, then stop playback
   and confirm rendering remains stable.
5. If the seam reproduces across presets, inspect shared projectM feedback
   framebuffer state, viewport/scissor state, and texture-coordinate handling.
   If it appears only in the first preset, preserve native preset semantics
   and document it as preset behavior pending further evidence.
6. Do not delete the dormant Metal coordinator until physical native
   rendering, PCM response, and projectM-owned transitions have passed.

Useful validation commands:

```sh
cd /Users/brian/ProjectMD
Tools/RendererChecks.sh
git diff --check
xcodebuild -project ProjectMD.xcodeproj -scheme ProjectMD -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath .deriveddata-device \
  DEVELOPMENT_TEAM=98CWMFS26R \
  -configuration Release build
xcrun devicectl list devices
```

## Push retry — 2026-08-05

- A physical-device push retry was attempted from the current dirty checkout
  without changing source files. `SaiyanDenwa` remained paired but unavailable;
  `devicectl` reported `tunnelState: unavailable`, so no install or launch was
  attempted.
- The signed Debug build with `DEVELOPMENT_TEAM=98CWMFS26R` failed during
  provisioning input collection because no iOS development profile matches
  `com.thnikkaman.ProjectMD`.
- A second attempt with `CODE_SIGN_STYLE=Automatic` and
  `-allowProvisioningUpdates` failed because the bundle identifier is not
  available to team `98CWMFS26R`; Xcode could not register it or create a
  matching profile. The only local profile is for
  `com.chaseatron.Resonance` under another team.
- Exact next continuation point: decide the registered ProjectMD bundle ID and
  Apple development team/profile, then wait for `SaiyanDenwa` to report an
  available tunnel before running a signed build and in-place install. Do not
  silently change the identifier or launch the phone app automatically.

## Tailscale push retry — 2026-08-05

- The Mac's Tailscale client is active and sees the phone as `iphone181` at
  `100.91.140.96`; ICMP and `tailscale ping` both succeeded. This proves IP
  reachability only, not Apple developer-device transport.
- `xcrun devicectl manage pair --device 100.91.140.96` could not find the
  device, and `devicectl` continued to report the paired `SaiyanDenwa` device
  with an unavailable tunnel. A direct install by the known device identifier
  failed with CoreDevice error 1011 because CoreDevice could not locate it.
- The original bundle ID remains unavailable to team `98CWMFS26R`. A build-time
  override using the unique bundle ID `com.thnikkaman.ProjectMD.dev`, team
  `98CWMFS26R`, automatic signing, and `-allowProvisioningUpdates` succeeded.
  The resulting app was signed by the Brian development certificate and its
  embedded profile identified team `98CWMFS26R`; the source project was not
  changed.
- Exact next continuation point: establish an Apple-supported CoreDevice
  connection to `SaiyanDenwa` (USB or Xcode-supported local network pairing),
  then install the already proven unique-bundle Debug build or repeat the
  signed build. Tailscale alone is insufficient for `devicectl` discovery and
  device installation. Do not launch automatically.

## Physical push — 2026-08-07

- The connected phone already contained ProjectMD as
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `2`.
- The current local checkout built successfully as a signed arm64 Release
  artifact using that installed bundle ID and development team `98CWMFS26R`.
  Deep strict code-signature verification passed.
- The signed app installed in place on `SaiyanDenawa` without uninstalling or
  launching. `devicectl` verified version `0.2.0`, build `2`, and bundle
  `com.briangarcia.ProjectMD.saiyandenwa`.
- The known non-blocking Xcode empty-supported-platforms warning and vendored
  hlslparser deprecation/format warnings remained. Physical runtime,
  visualization, audio, and seam acceptance remain manual follow-up tests.

## Native renderer scrolling fix — 2026-08-07

- The physical-device report showed the on-screen `0.0 FPS` counter was stale:
  the active native projectM view did not publish the old Metal renderer's
  `ProjectMDRenderStats`. The native view now publishes measured frame rate,
  frame time, and estimated misses from its actual render callback.
- The native `CADisplayLink` is now scheduled in the default run-loop mode,
  allowing UIKit/SwiftUI scroll tracking to take priority instead of running
  the expensive OpenGL ES frame synchronously during scroll gestures. The
  native view also skips frames when its surface is off-screen. New installs
  default to 30 FPS; the existing 30/60 FPS preference remains available.
- `Tools/RendererChecks.sh`, `git diff --check`, signed arm64 Release build,
  strict deep code-signature verification, and in-place installation passed.
  The repaired app remains `com.briangarcia.ProjectMD.saiyandenwa`, version
  `0.2.0`, build `2`; it was not launched.
- Exact next continuation point: manually launch ProjectMD on SaiyanDenwa,
  verify the native counter reports nonzero measured FPS, scroll through the
  complete interface while audio/rendering is active, and compare 30 FPS and
  60 FPS settings. Confirm that the visualizer resumes after scrolling and
  that phone-wide responsiveness is restored. If 60 FPS remains expensive,
  profile the native projectM callback on the physical device before changing
  its rendering quality or moving the GL surface to a dedicated render path.

## Native renderer Release optimization — 2026-08-07

- The previous physical result was not an inherent iPhone-versus-S25
  limitation. The custom `Tools/BuildProjectMNativeIOS.sh` script compiled the
  vendored projectM C/C++ renderer directly with clang but supplied no
  configuration-specific optimization flags, so its Release objects were
  effectively unoptimized. This explains the 4–18 FPS native render timings
  despite no audio workload.
- Release native projectM builds now use `-O3 -DNDEBUG`; non-Release builds
  retain `-O0 -g` for debugging. The app target remains its normal optimized
  Release build. The native FPS counter now measures wall-clock display
  cadence separately from average render-call duration, so a 30 FPS target is
  not confused with a 30 ms render cost.
- The native display link target is restored to 60 FPS by default and remains
  in common run-loop modes so scrolling and continuous visualization can
  coexist after the renderer is optimized. Off-screen rendering is still
  skipped. ProjectMD build 3 (`0.2.0`) passed renderer checks, signed arm64
  Release compilation, strict deep code-signature verification, and in-place
  installation on `SaiyanDenwa` as
  `com.briangarcia.ProjectMD.saiyandenwa`. The app was not launched.
- Exact next continuation point: manually launch build 3, select 60 FPS if an
  older saved 30 FPS preference remains, and compare simple and demanding
  presets with and without audio. Verify measured FPS, visual quality,
  scrolling, phone-wide responsiveness, and thermal behavior. Runtime FPS
  improvement is not yet device-confirmed by Codex.

## Heavy custom-shape optimization — 2026-08-07

- The physical preset comparison confirmed that the remaining slow group is
  workload-specific: presets 1, 5, 6, 7, 8, and 9 use large warp/composite
  shaders, high motion-vector meshes, hundreds to over 1,500 custom-shape
  instances, or combinations of those features. Presets 2, 3, 4, and 10 use
  substantially smaller workloads.
- `CustomShape::Draw` no longer allocates a `TexturedPoint` vector and border
  vector for every instance. Each custom shape now reuses bounded storage
  across instances and frames, and redundant VAO unbinds inside the instance
  loop were removed. Rendering semantics, shape geometry, blending, and
  texture behavior are unchanged.
- Build 4 (`0.2.0`) passed `Tools/RendererChecks.sh`, `git diff --check`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenwa` as
  `com.briangarcia.ProjectMD.saiyandenwa`. The app was not launched.
- Exact next continuation point: manually compare presets 1–10 at 60 FPS,
  with special attention to 1, 5, 6, 7, 8, and 9. Confirm that the visuals
  are unchanged, the FPS counter reports wall-clock cadence, scrolling stays
  responsive, and phone temperature/overall responsiveness remain normal.
  If the heavy group still misses 60 FPS, the next optimization is draw-call
  batching/instancing for compatible custom shapes; do not add `.milk`
  complexity limits before that measurement.

## Custom-shape fill batching — 2026-08-07

- Build 5 extends the heavy-preset optimization by batching compatible
  borderless, untextured custom-shape fills into a reusable triangle buffer.
  The batch flushes at blend-mode changes, textured shapes, and bordered
  shapes, preserving original instance order and compositing behavior while
  replacing repeated per-instance fill uploads/draw calls with a small number
  of batched draws.
- Build 5 (`0.2.0`) passed `git diff --check`,
  `Tools/RendererChecks.sh`, signed arm64 Release compilation, strict deep
  code-signature verification, and in-place installation on `SaiyanDenwa` as
  `com.briangarcia.ProjectMD.saiyandenwa`. The app was not launched.
- Exact next continuation point: manually compare presets 1–10 at 60 FPS,
  especially 1, 5, 6, 7, 8, and 9. Verify visual identity, FPS, scrolling,
  and device thermals. If the remaining lag is concentrated in presets 6–9,
  profile their multi-sample warp/composite shaders and high-resolution
  motion-vector meshes next; do not lower `.milk` complexity globally.

## GL state cleanup after batching — 2026-08-07

- After the fill-batching change, the user reported that visualization 9 did
  not work and that returning from visualization 2 to visualization 1 could
  break the visualization. The source review found that the new batched path
  left reusable batch/state data and VAO bindings live across draw boundaries.
- `CustomShape::Draw` now clears the per-frame fill batch at entry, unbinds the
  VAO after batched triangle draws, and restores the prior unbind behavior after
  direct textured and untextured fan draws. This is a state-isolation repair;
  it does not change `.milk` complexity or intentionally reduce visual quality.
- Build 6 (`0.2.0`) passed `git diff --check`,
  `Tools/RendererChecks.sh`, signed arm64 Release compilation, and strict deep
  code-signature verification. It was installed in place on `SaiyanDenwa` and
  `devicectl` verified `com.briangarcia.ProjectMD.saiyandenwa` version `0.2.0`,
  build `6`. The app was not launched.
- Exact next continuation point: manually launch build 6 and test the
  2 → 1 transition repeatedly, then test visualization 9 from a cold launch
  and after visiting several other presets. Record whether 9 is blank,
  frozen, or rejected, and whether any native preset-load error is shown.
  Compare presets 1–10 at 60 FPS and verify scrolling/phone responsiveness.
  If 2 → 1 remains broken, isolate smooth-transition rendering from the
  batching path before changing transition behavior. If 9 still fails,
  capture the native shader/load error before altering the preset or imposing
  `.milk` complexity limits.

## Preset 9 load failure and texture-root repair — 2026-08-07

- Device diagnostics from build 6 confirmed that visualization 9 is rejected
  during native projectM preset creation. The callback reported the preset
  path followed by only `std::exception`; projectM's `ShaderException` stored
  its useful message in a custom accessor but did not override `what()`, so
  the iOS diagnostic lost the shader compiler error and the prior preset
  remained on screen.
- `Renderer::ShaderException::what()` now returns its stored message. The
  native bridge clears stale errors, returns an explicit preset-load success
  value, and records a transition only after a successful load.
- Preset changes were also rebuilding projectM's texture manager with a
  preset-specific folder pair. That discarded cached texture objects between
  changes and explained the user's 2 → 1 transition losing most textures.
  Bundled MilkDrop presets now use stable `textures` and `sprites` search
  roots; external texture folders remain supported as an additional primary
  search path.
- Build 7 (`0.2.0`) passed `git diff --check`,
  `Tools/RendererChecks.sh`, signed arm64 Release compilation, strict deep
  code-signature verification, and in-place installation on `SaiyanDenwa`.
  `devicectl` verified `com.briangarcia.ProjectMD.saiyandenwa` version
  `0.2.0`, build `7`. The app was not launched.
- Exact next continuation point: manually launch build 7. Confirm that
  2 → 1 preserves the textured content during and after transition. Select
  visualization 9 and retrieve the new diagnostics log if it still fails;
  the log should now contain the actual shader translation or OpenGL compile
  message. Do not lower `.milk` complexity until that message is reviewed.

## Native exception diagnostics — 2026-08-07

- Build 7 still reported only `std::exception` for the failed Stahlregen
  Sprite load. The vendored projectM code has three additional custom
  exception classes that also lacked `what()`: `PresetFactoryException`,
  `MilkdropPresetLoadException`, and `MilkdropCompileException`.
- Build 8 adds `what()` overrides to those classes and makes the bridge return
  failure whenever either the native callback or the cleared error string
  indicates a failed load. This keeps failed preset requests from being
  mislabeled as successful transitions and should expose the precise shader
  translation/compile or preset-load message.
- Build 8 (`0.2.0`) passed `git diff --check`,
  `Tools/RendererChecks.sh`, signed arm64 Release compilation, strict deep
  code-signature verification, and in-place installation on `SaiyanDenwa`.
  `devicectl` verified `com.briangarcia.ProjectMD.saiyandenwa` version
  `0.2.0`, build `8`. The app was not launched.
- Known non-blocking warnings remain the empty supported-platform destination,
  deprecated OpenGLES/GLKit APIs, vendored hlslparser documentation and
  `sprintf` warnings, duplicate `-lc++`, and AppIntents metadata being skipped
  because the target has no AppIntents dependency.
- Exact next continuation point: manually launch build 8, select
  visualization 9 once, then retrieve `Documents/ProjectMD-Diagnostics.log`.
  Use the new `renderer.native.preset.failed` message to implement the actual
  Stahlregen compatibility fix. Confirm 2 → 1 remains intact before changing
  any transition or texture code.

## Stahlregen Sprite preset-data repair — 2026-08-07

- Build 8 diagnostics exposed the actual failure: `Could not compile per-frame
  code`. The bundled preset split one equation across two numbered entries:
  `per_frame_22=k1 = is_` and `per_frame_23=beat*equal(index%2,0);`.
  projectM therefore received invalid per-frame source and rejected preset 9,
  leaving the previous visualization visible from either direction.
- The preset now contains the complete equation on `per_frame_22` and an
  empty `per_frame_23`. This preserves the original intended logic and does
  not reduce motion-vector, shader, shape, or sample complexity.
- Build 9 (`0.2.0`) passed `git diff --check`,
  `Tools/RendererChecks.sh`, signed arm64 Release compilation, strict deep
  code-signature verification, and in-place installation on `SaiyanDenwa`.
  `devicectl` verified `com.briangarcia.ProjectMD.saiyandenwa` version
  `0.2.0`, build `9`. The app was not launched.
- Exact next continuation point: manually launch build 9 and select 9 from
  both 8 and 10. Verify it renders the Stahlregen Sprite preset, then verify
  2 → 1 texture preservation and compare 9's frame rate/thermals with the
  other demanding presets. If it still fails, retrieve a fresh diagnostics
  log; the malformed per-frame source is now repaired.

## Transition shader fallback hardening — 2026-08-07

- The transferred iPhone screenshot showed a transition compositor defect:
  the new visualization appeared in slanted/horizontal clipped bands while
  the transition was active, then arrived fully when the transition ended.
  This is distinct from the repaired preset-9 load failure.
- `TransitionShaderManager` previously kept failed built-in shader compilations
  as null entries in its random-selection array. A random transition could
  therefore select an unusable shader, leaving the transition compositor with
  no valid draw path. The manager now filters failed shaders and retains a
  valid fallback shader whenever one compiled successfully.
- Build 10 (`0.2.0`) passed `git diff --check`,
  `Tools/RendererChecks.sh`, signed arm64 Release compilation, strict deep
  code-signature verification, and in-place installation on `SaiyanDenwa`.
  `devicectl` verified `com.briangarcia.ProjectMD.saiyandenwa` version
  `0.2.0`, build `10`. The app was not launched.
- Exact next continuation point: manually exercise many transitions on build
  10, including 8 → 9, 9 → 10, and repeated transitions with textured
  presets. Confirm no clipped/slanted bands, no full-frame pop at transition
  completion, and stable 60 FPS. If corruption remains with a valid shader,
  capture the next frame and inspect GL state around `PresetTransition::Draw`.

## Preset 9 repair confirmed — 2026-08-07

- The user confirmed that visualization 9 renders correctly and transitions
  into preset 9 now work properly. The malformed per-frame equation repair is
  therefore accepted as complete.
- The intermittent clipped/slanted transition-compositor artifact remains a
  separate open issue. Do not reopen preset-9 parsing or texture-root work
  unless new evidence specifically implicates those paths.

## Transition telemetry — 2026-08-07

- Build 11 adds bounded, opt-in transition diagnostics to the native OpenGL ES
  view. For the first 180 frames after each smooth preset request, the log
  records the transition request and sampled transition frames.
- Each sampled frame records the target/current framebuffer, VAO, viewport,
  blend and scissor enable state before and after native projectM rendering,
  and `glGetError()` values before and after rendering. Samples are written
  every 10 frames, with immediate records whenever a GL error is observed.
  The telemetry ends with the number of captured frames and contains no
  credentials, URLs, paths, audio data, or user content.
- Build 11 (`0.2.0`) passed `git diff --check`,
  `Tools/RendererChecks.sh`, signed arm64 Release compilation, strict deep
  code-signature verification, and in-place installation on `SaiyanDenwa`.
  `devicectl` verified `com.briangarcia.ProjectMD.saiyandenwa` version
  `0.2.0`, build `11`. The app was not launched.
- Exact next continuation point: manually enable diagnostics, reproduce the
  intermittent clipped transition, then retrieve
  `Documents/ProjectMD-Diagnostics.log`. Correlate the transition request,
  sampled state, GL errors, and telemetry end event with the screenshot.

## Transition framebuffer repair — 2026-08-07

- Build-11 telemetry reproduced `GL_INVALID_FRAMEBUFFER_OPERATION` (`1286`)
  on the first frame of repeated transitions. Framebuffer/viewport/VAO,
  blend, and scissor state remained stable, ruling out the suspected external
  GLKView state leak.
- The native source review found the internal cause in
  `Renderer::Framebuffer::RemoveAttachment`: it detached an attachment,
  called `UpdateDrawBuffers` while the internal attachment map still listed
  the detached target, and only then erased the map entry. The resulting draw
  buffer list referenced an invalid attachment and could corrupt the first
  transition composite.
- `RemoveAttachment` now erases the attachment from the map before rebuilding
  the draw-buffer list. This preserves the intended framebuffer attachments
  and removes the invalid draw-buffer reference.
- Build 12 (`0.2.0`) passed `git diff --check`,
  `Tools/RendererChecks.sh`, signed arm64 Release compilation, strict deep
  code-signature verification, and in-place installation on `SaiyanDenwa`.
  `devicectl` verified `com.briangarcia.ProjectMD.saiyandenwa` version
  `0.2.0`, build `12`. The app was not launched.
- Exact next continuation point: manually enable diagnostics and exercise
  repeated transitions, including textured presets and 8 → 9 → 10. Confirm
  the clipped/slanted artifact is gone, transitions do not pop at completion,
  and build-12 telemetry no longer reports `gl_error_after=1286`.

## Startup and first-frame transition recovery — 2026-08-07

- The build-12 diagnostics confirmed the user's launch report: the app logged
  a placeholder launch, loaded the native default preset, rendered one frame,
  and immediately requested a smooth transition to the persisted selection.
  The coordinator now hard-cuts the first SwiftUI preset synchronization after
  native attach, so the default visualization is not shown as an unintended
  transition source at launch. Normal later user-selected changes remain
  smooth transitions.
- Build 13 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `13`.
  The app was not launched.
- Build-12 telemetry also showed `GL_INVALID_FRAMEBUFFER_OPERATION` (`1286`)
  on the first frame of ordinary transitions, including transitions unrelated
  to preset 9. The prior `Framebuffer::RemoveAttachment` ordering repair did
  not eliminate that error and is not considered the complete fix.
- Build 14 adds a GLES transition safety path in native `ProjectM::RenderFrame`:
  if a transition frame leaves a GL error, the compositor discards that blend
  and copies the already-rendered new preset to the target for that frame,
  preventing a slanted/partial image from reaching the screen. The transition
  can resume on the following frame. This is a behavior-preserving recovery
  for faulty frames, not a preset-complexity limit.
- Build 14 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `14`.
  The app was not launched; physical runtime acceptance remains pending.
- Exact next continuation point: manually launch build 14. Confirm startup
  opens directly on the persisted visualization without a glimpse of preset 1.
  Repeat 8 → 7, 8 → 9, 8 → 10, and several textured transitions. Confirm no
  slanted region or completion pop, preset 9 remains visible, and normal
  transitions retain their visual quality. If diagnostics remain enabled,
  retrieve the log and confirm the first transition frame no longer exposes
  `gl_error_after=1286`. Do not uninstall first, and Codex must not launch the
  physical app automatically.

## Deterministic iOS transition compositor — 2026-08-07

- The build-14 device log showed the GLES error recovery was working, but the
  intermittent visual artifact could still occur with clean sampled GL state.
  This separates the remaining issue from framebuffer errors: a randomized
  built-in transition shader can produce the slanted/partial composite without
  raising a GL error.
- On GLES/iOS, `TransitionShaderManager::RandomTransition()` now selects the
  deterministic built-in simple crossfade. The full native MilkDrop preset
  renderer, textures, motion vectors, shapes, waveforms, and output quality
  remain unchanged; only the unreliable randomized transition effects are
  excluded from the iOS compositor.
- Build 15 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `15`.
  The app was not launched.
- Exact next continuation point: manually launch build 15 and repeatedly test
  startup plus 8 → 7, 8 → 9, 8 → 10, 10 → 1, and rapid consecutive changes.
  Confirm every transition is a clean, full-frame crossfade with no slanted
  region, stale prior visualization, or completion pop. If this passes, the
  random transition shader path can be treated as the confirmed cause and
  remains disabled for iOS. Do not uninstall first, and Codex must not launch
  the physical app automatically.

## Transition first-sample clamp — 2026-08-07

- After the randomized effects were disabled, the user reported one remaining
  frame of the incoming visualization at transition start. `PresetTransition`
  now forces its first compositor sample to exactly 0% progress, ensuring the
  outgoing visualization is displayed for the first transition sample before
  the crossfade advances.
- Build 16 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `16`.
  The app was not launched.
- Exact next continuation point: manually test startup and repeated 8 → 7,
  8 → 9, 8 → 10, and 10 → 1 changes. Confirm the first visible transition
  frame is the outgoing visualization, followed by a clean crossfade, with no
  incoming-frame flash or completion pop. Do not uninstall first, and Codex
  must not launch the physical app automatically.

## Render-target first-frame hold — 2026-08-07

- Build 16's shader-level first-sample clamp did not change the user's device
  behavior, proving the flash occurs before or outside the transition shader.
- Build 17 moves the guard to `ProjectM::RenderFrame`: after a smooth preset
  load, the first display frame copies the active/outgoing preset directly to
  the target. The incoming preset is not rendered or sampled for that frame;
  the crossfade begins on the following frame. The previous GLES recovery,
  deterministic iOS crossfade, and shader clamp remain in place.
- Build 17 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `17`.
  The app was not launched.
- Exact next continuation point: manually test a single transition while
  watching the first frame closely, then repeat 8 → 7, 8 → 9, and 10 → 1.
  Confirm the outgoing image remains visible for one frame and the incoming
  image first appears only as the crossfade begins. Do not uninstall first,
  and Codex must not launch the physical app automatically.

## Single-owner GLKView presentation — 2026-08-07

- The transferred recording `/Users/brian/Downloads/ScreenRecording_08-07-2026 20-01-40_1.MP4`
  changed the diagnosis. During the intermittent transition artifact, the
  visualizer and controls below it were both sliced and horizontally displaced
  in bands. That is whole-screen presentation corruption, not only a malformed
  projectM transition frame.
- The native visualizer was manually driven by a `CADisplayLink` while its
  `GLKView` still had `enableSetNeedsDisplay = true`. Because the view is
  embedded inside the SwiftUI scrolling interface, UIKit/SwiftUI could schedule
  a competing display/presentation during a preset change. Build 18 sets
  `enableSetNeedsDisplay = false`, making the existing display link the sole
  display owner. No preset complexity, render quality, or audio path was changed.
- Build 18 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `18`.
  The app was not launched.
- Exact next continuation point: manually launch build 18 and reproduce the
  recorded sequence, including startup on a non-default preset and rapid
  transitions. Verify that the visualizer, controls, and scrollable content
  remain whole and aligned during every transition. Repeat 8 → 7, 8 → 9,
  10 → 1, and a transition while scrolling. If the banding persists, capture
  another short recording and correlate it with the existing transition
  telemetry before changing projectM rendering again. Do not uninstall first,
  and Codex must not launch the physical app automatically.

## Offscreen transition composite — 2026-08-07

- Build 18 telemetry showed clean framebuffer bindings and no GL errors while
  the recorded artifact still occurred. The native renderer was therefore
  changed at the presentation boundary: projectM now renders the complete
  active/transition frame into an app-owned color framebuffer, then performs
  one full-frame copy into the `GLKView` drawable. Preset rendering, transition
  duration, visual quality, and audio input are unchanged. The existing first
  frame hold and single-owner display link remain in place.
- Build 19 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `19`.
  The app was not launched.
- Exact next continuation point: manually launch build 19 and reproduce the
  original recording sequence. Test startup on a non-default preset, rapid
  transitions, 8 → 7, 8 → 9, 10 → 1, and a transition while scrolling. Verify
  that the visualization and all controls below it remain whole and aligned.
  If the artifact persists, retrieve the build-19 diagnostics and capture a
  new short recording; do not make another renderer change until those are
  correlated. Do not uninstall first, and Codex must not launch the physical
  app automatically.

## Build 19 device result — 2026-08-07

- The user reports that startup is now clean, scrolling works, and the
  controls remain visible. The offscreen composite therefore repaired the
  whole-screen/presentation corruption identified in the recording.
- The remaining issue is specifically a brief incoming-visualization flash at
  the beginning of transitions. Button disappearance is not part of the
  remaining problem and should not drive further changes.
- The next diagnosis must focus on the first transition-visible frame and the
  lifetime/order of the outgoing texture, incoming preset initialization, and
  first compositor draw. Do not change scrolling or UI presentation code.

## Deferred transition clock — 2026-08-07

- Build 19 removed the screen-wide corruption but the user still saw an
  incoming-preset flash at transition start. Build 20 keeps the outgoing frame
  in the offscreen composite, then resets the `PresetTransition` clock only
  after that complete frame has been rendered. This prevents preset-load time
  and SwiftUI button-update time from consuming the first transition interval.
  The compositor's first sample is reset to outgoing at the same boundary.
- Build 20 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `20`.
  The app was not launched.
- Exact next continuation point: manually test build 20 for startup, 8 → 7,
  8 → 9, 10 → 1, rapid transitions, and a transition while scrolling. The
  expected result is no incoming-preset flash before the outgoing frame begins
  the crossfade. Buttons and scrolling are already accepted from build 19 and
  should not be changed. Do not uninstall first, and Codex must not launch the
  physical app automatically.

## Transition pixel-boundary diagnostics — 2026-08-07

- Build 20 did not remove the first-frame flash, so build 21 adds bounded,
  privacy-safe pixel signatures for the first eight frames of each smooth
  transition. It records signatures for the active/outgoing texture, incoming
  texture, offscreen composite, and final `GLKView` drawable, including a
  center-pixel sample. Rendering behavior is otherwise unchanged.
- Build 21 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `21`.
  The app was not launched.
- Exact next continuation point: manually reproduce one or more transition
  flashes on build 21, then retrieve `Documents/ProjectMD-Diagnostics.log`.
  Correlate `renderer.transition.pixels` entries with the recording before
  making any further renderer change. Do not uninstall first, and Codex must
  not launch the physical app automatically.

## Diagnostic logger correction — 2026-08-07

- The first build-21 retrieval exposed a diagnostic-only bug: the Swift layer
  logged the native signature repeatedly because the native string remained
  cached after its one capture. The repeated build-21 entries cannot be used
  as a frame sequence and no renderer conclusion was drawn from them.
- Build 22 clears each native signature immediately after it is consumed, so
  each `renderer.transition.pixels` event represents one actual captured frame.
  Rendering behavior is unchanged from build 21.
- Build 22 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `22`.
  The app was not launched.
- Exact next continuation point: reproduce the transition flash on build 22,
  then retrieve `Documents/ProjectMD-Diagnostics.log`. Analyze the ordered
  pixel signatures before changing the renderer. Do not uninstall first, and
  Codex must not launch the physical app automatically.

## Confirmed transition flash root cause — 2026-08-07

- Build-22 ordered signatures provide the decisive evidence. The first
  post-request frame has an outgoing-matching composite and drawable. On the
  next frame, several reproduced transitions have a composite and drawable
  byte-for-byte equal to the incoming texture, while the outgoing texture is
  different. The drawable matches the composite, so the presentation layer is
  not introducing the flash.
- This matches the existing GLES recovery branch in `ProjectM::RenderFrame`:
  when a transient transition GL error occurs, it cleared the error and copied
  the incoming preset directly into the output. Build 22's later Swift GL
  check therefore appeared clean and could not expose that consumed error.
- Build 23 changes that recovery fallback to copy the outgoing texture instead,
  preserving the last valid image until the transition can render a clean
  blend. It records the consumed fallback error in the bounded diagnostic for
  confirmation. No scrolling, UI, preset quality, or frame-rate path changed.
- Build 23 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `23`.
  The app was not launched.
- Exact next continuation point: manually test build 23 with startup, repeated
  8 → 7, 8 → 9, 10 → 1, rapid transitions, and a transition while scrolling.
  Confirm no incoming image appears as an unblended first transition frame;
  the outgoing image may remain for one extra frame if recovery is needed.
  Do not uninstall first, and Codex must not launch the physical app
  automatically.

## Build 23 device result — 2026-08-07

- The user reports the incoming flash is substantially improved and believes
  the fallback fix resolved it. A slight initial transition lag remains.
- Build 23 still performs eight diagnostic captures of four full-size GPU
  surfaces per transition. Those synchronous readbacks are expected to stall
  the first transition frames and are the leading explanation for the new
  lag; remove or disable that diagnostic capture before judging production
  transition performance.

## Production transition cleanup — 2026-08-07

- Build 24 removes the temporary full-frame pixel-readback instrumentation from
  the native projectM bridge and renderer. The confirmed fix remains: if a
  transient GLES transition error occurs, the compositor copies the outgoing
  preset texture rather than the incoming texture, preventing the visible
  one-frame flash. The complete offscreen composite and single presentation
  copy remain in place.
- Build 24 (`0.2.0`) passed `git diff --check`, `Tools/RendererChecks.sh`,
  signed arm64 Release compilation, strict deep code-signature verification,
  and in-place installation on `SaiyanDenawa`. `devicectl` verified bundle
  `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `24`.
  The app was not launched.
- Exact next continuation point: manually test build 24 for startup, repeated
  transitions including 8 → 7, 8 → 9, and 10 → 1, rapid transitions, and a
  transition while scrolling. Confirm the incoming image never appears as an
  unblended first frame and that the initial transition lag is gone or reduced
  without sacrificing visual quality. Do not uninstall first, and Codex must
  not launch the physical app automatically.

## Fullscreen visualization — 2026-08-07

- Build 25 adds tap-to-fullscreen behavior to the native visualization. The
  regular page keeps its scrollable controls; tapping the visualization opens
  an opaque, edge-to-edge fullscreen surface. The regular renderer is paused
  while the fullscreen renderer is active so two display drivers do not compete.
- A double tap on the fullscreen visualization dismisses it and returns to the
  regular page. Interactive swipe dismissal is disabled so the documented
  double-tap gesture remains the return path. Playback, preset selection,
  transitions, diagnostics, and renderer settings are shared unchanged.
- Exact next continuation point: manually test a single tap from the regular
  page, edge-to-edge rendering in portrait, scrolling no longer being involved
  while fullscreen, double tap to return, and a second tap/fullscreen cycle.
  Also verify that audio and preset transitions continue across the mode
  change. Do not uninstall first, and Codex must not launch the physical app
  automatically.

## Fullscreen crash diagnosis — 2026-08-08

- The first physical-device test of build 25 froze and crashed after a preset
  transition while fullscreen. The retrieved diagnostics end during a
  transition at 03:57:35 UTC; the next recorded event is a fresh
  `app.launch` at 03:57:37 UTC, confirming that the app restarted.
- Immediately before the restart, the renderer reported GLES errors `1281`
  (`GL_INVALID_VALUE`) and `1286` (`GL_INVALID_FRAMEBUFFER_OPERATION`) during
  transition frames. This is distinct from the earlier incoming-frame flash
  and is not a normal transition completion.
- The build-25 implementation leaves the regular page's `GLKView`, display
  link, EAGL context, and native projectM handle in the SwiftUI hierarchy while
  a second `ProjectMDNativeVisualizerView` creates another renderer/context in
  `fullScreenCover`. Setting the first coordinator inactive stops its draw
  calls but does not release those GL resources. Preset changes can therefore
  reach two native renderers while the fullscreen transition is active.
- Do not accept build 25 as stable. The next fix must ensure that only one
  native projectM renderer and one EAGL context exist during fullscreen and
  normal-page transitions, then reproduce the transition on the physical phone
  before updating the release state.

## Fullscreen renderer lifecycle repair — 2026-08-08

- Build 27 tears down the inactive regular-page renderer completely: its
  `CADisplayLink` is invalidated, its native projectM handle is destroyed while
  its EAGL context is current, and its renderer state is cleared. Reactivating
  the page creates a fresh renderer and loads the current preset as a hard cut.
- This preserves the fullscreen interaction while ensuring that only one
  native projectM renderer and one EAGL context remain live across the
  regular/fullscreen handoff. It does not change the outgoing-frame fallback
  or transition compositor.
- Fullscreen horizontal swipes use the existing wrapped preset navigation:
  swipe left advances to the next visualization and swipe right returns to the
  previous visualization, using the normal smooth transition path.
- Fullscreen orientation is now mode-specific: the app root advertises both
  landscape orientations, while a custom orientation container enforces
  portrait-only on the regular page and requests portrait plus landscape in
  fullscreen. Leaving fullscreen requests portrait again.
- Build 26's first-launch test exposed a second regression: its custom root
  orientation-container replacement allowed renderer initialization but then
  crashed before the first frame. The launch log stopped after
  `renderer.native.ready`. Build 27 removes that root replacement and uses the
  `UIApplicationDelegate` orientation callback plus scene geometry requests,
  leaving SwiftUI's original root controller intact.
- Exact next continuation point: build and install build 27, then manually
  test regular → fullscreen, several preset transitions in fullscreen, and
  fullscreen → regular by double tap. Confirm there is no freeze, crash, or
  GL context error and that audio/preset state survives the mode change. Do
  not uninstall first, and Codex must not launch the physical app
  automatically.

## Full Cream of the Crop catalog — 2026-08-08

- The repository already contains the downloaded human-made catalog under
  `Resources/Presets/CreamOfTheCrop`; the built app contains 9,806 `.milk`
  files. Build 28 exposes those files after the focused MilkDrop3 fixtures in
  the existing Previous/Next, favorites, Shuffle, and optional Auto-cycle
  controls.
- Catalog discovery enumerates paths only. Preset contents are still parsed
  lazily for the active selection and cached by URL, so launch does not read or
  instantiate all 9,806 presets. The existing compatibility boundary remains:
  supported scalar/equation fields feed ProjectMD's translated renderer, while
  arbitrary MilkDrop shaders and unsupported assets do not become magically
  supported merely by being bundled.
- Build 28 exposed the catalog with non-unique interpolation literals in the
  generated IDs, so navigation could remain in the focused first entries and
  Shuffle could select the same effective identity. Build 29 corrects those
  IDs to use each relative path and makes Shuffle explicitly avoid the current
  entry when more than one candidate is available.
- Build 30 changes Shuffle from an immediate action into a persisted mode
  toggle. Enabling it does not change the current visualization; Next and
  Auto-cycle choose a different random entry from the active catalog or
  favorites pool. Previous remains ordered navigation.
- Exact next continuation point: build and install build 30, confirm the
  active position reports the full catalog count, navigate across the focused
  fixtures into several `CreamOfTheCrop` categories, test favorites and
  Shuffle, and verify an active catalog transition in fullscreen. Do not
  uninstall first, and Codex must not launch the physical app automatically.
## Shorter preset transitions — 2026-08-08

- The active native projectM renderer previously used its 3.0-second default soft-cut transition. The Metal fallback used a separate 1.5-second transition.
- Build 31 standardizes both render paths at 1.0 second. Native transition telemetry now reports the selected frame-rate-based expected frame count instead of the old fixed 180-frame window.
- Exact continuation point: manually compare transitions on SaiyanDenawa at normal and fullscreen sizes, including Next, Previous, Shuffle, and auto-cycle. Watch for improved transition-time FPS and verify no flash, freeze, or crash. Do not launch automatically.

## Fullscreen visualization controls — 2026-08-08

- Build 32 adds a single-tap fullscreen control overlay with bold, high-contrast Lyrics, Favorite, and Banish controls. Controls enter from their nearest screen edges; double tap still exits fullscreen.
- Favorite uses the persisted favorite pool already consumed by Shuffle and Auto-cycle. Banish persists an exclusion by preset ID and keeps at least one visualization available in the rotation. Lyrics is a persisted placeholder toggle for the upcoming lyrics feature.
- Build 33 changes single-tap behavior to toggle the overlay: the first tap slides controls in, and the second tap slides them back out toward their originating edges. Build 33 passed `Tools/RendererChecks.sh`, signed arm64 Release compilation, strict code-signature verification, and in-place installation on SaiyanDenawa. Device verification reported version `0.2.0`, build `33`; the app was not launched.
- Known non-blocking build warnings remain the vendored projectM documentation warnings, duplicate `-lc++` linker warning, and AppIntents metadata skip because the target has no AppIntents dependency.
- Exact continuation point: manually test single-tap show/hide animation, Lyrics On/Off, Favorite/Favorited, Banish persistence, fullscreen swipes, double-tap exit, and relaunch persistence. Do not uninstall first, and Codex must not launch the physical app automatically.

## Weighted favorite shuffle repair — 2026-08-08

- The previous Shuffle implementation restricted candidates to favorites, so a single favorite could trap Next/swipe on that visualization. Build 34 samples the full unbanished catalog instead.
- Each favorite receives ten random-selection tickets and each ordinary visualization receives one, giving favorites a 10x selection weight without preventing navigation away from them. Ordered Previous/Next behavior is unchanged when Shuffle is off.
- Exact continuation point: with one and several favorites, test fullscreen swipe-left, Next, Shuffle, and Auto-cycle; confirm favorites recur more often over a sample and never trap navigation. Do not launch automatically.

## Sustained low-FPS auto-banish — 2026-08-08

- Build 35 monitors the existing renderer FPS publication on the main actor without adding work to the render callback. If a built-in visualization remains below 30 FPS continuously for at least 5 seconds, it is persisted as banished and the next available visualization is selected.
- Short transition stalls, zero/uninitialized metrics, recovered FPS, imported one-off presets, and background/renderer handoff gaps do not trigger the guard. The banish action records only the preset ID, measured FPS, and duration.
- Exact continuation point: manually exercise a known heavy visualization at 60 FPS, verify that short dips do not banish it, and validate the 5-second low-FPS behavior with diagnostics enabled. Confirm the next visualization loads and that the banished preset stays out of Shuffle/Next/Auto-cycle after relaunch. Do not launch automatically.

## Banish persistence confirmation — 2026-08-08

- Banish exclusions are stored in the `projectmd.banishedPresetIDs` AppStorage/UserDefaults value, keyed by each catalog preset's stable ID. Manual and automatic banishment therefore survive relaunch and in-place updates and remain excluded from Next, Shuffle, and Auto-cycle.
- Clearing app data or uninstalling ProjectMD removes the stored exclusions. Imported one-off presets remain outside the automatic catalog banish guard because they are not part of the rotation catalog.

## Thermal/performance continuation — 2026-08-08

- ProjectMD build 36 was signed and installed in place on SaiyanDenawa; Resonance build 271 was subsequently installed
  in place; the device was not launched by Codex.
- Resonance device evidence shows fullscreen projectM rendering at 1206×2622 can fall to roughly 14–29 FPS on heavy
  presets and trigger repeated 1.0↔0.75 drawable-scale changes. Treat fullscreen rendering as the current thermal
  hotspot until a physical Energy Log disproves it.
- Resonance now gates its shared PCM staging buffer to native renderer lifetime; ProjectMD's standalone renderer
  still owns its own display loop and audio path.
- Next continuation point: add privacy-safe renderer lifecycle diagnostics, confirm display-link teardown after
  fullscreen dismissal, then compare a fixed light/heavy preset workload before and after one rendering optimization.

## Standalone Resonance-parity hitch repair — 2026-08-08

- The standalone app now carries the Resonance projectM visualizer additions: native MilkDrop lyric text prepared
  off the GL draw path, LRCLIB synced/plain lyric lookup for selected local audio, fullscreen Play/Pause, Lyrics,
  Shuffle, Favorite, and Banish controls, persistent renderer lifetime across banish/transition changes, and a fixed
  half-resolution native drawable for the shared main-run-loop budget.
- The exact Resonance hitch repairs from commits `348a5d6` and `d066f67` are now applied to ProjectMD. The native GL
  view is `Equatable`, so unrelated SwiftUI updates do not re-enter `updateUIView`; the current drawable framebuffer
  is reacquired inside every draw callback because GLKView can recreate it during SwiftUI hierarchy updates; all
  remaining per-frame viewport/VAO/blend/scissor/GL-error probes and transition-frame telemetry were removed;
  fullscreen renderer-stat publications no longer invalidate SwiftUI; the hidden embedded renderer overlay is removed
  during fullscreen; and unchanged texture search paths are not reset.
- The standalone lyrics feed now lives inside the fullscreen renderer, receives its enabled state before display-link
  startup, loads selected security-scoped audio URLs in the feed task, and uses all available AVAsset metadata with
  identifier fallbacks so LRCLIB can match the same local song metadata used by the player.
- `Tools/RendererChecks.sh`, `git diff --check`, and an unsigned Debug simulator build passed after the hitch repair.
  The signed arm64 Release build used the registered standalone bundle override
  `com.briangarcia.ProjectMD.saiyandenwa`, development team `98CWMFS26R`, and build `40`; strict deep code-signature
  verification passed. It installed in place on SaiyanDenawa and `devicectl` verified version `0.2.0`, build `40`.
  The physical app was not launched by Codex. The user reported that build 40 still hitched, so build 40 is not an
  accepted runtime fix.
- Build/install warnings remain the existing empty supported-platforms scheme warning, deprecated OpenGLES/GLKView
  APIs retained by the native renderer, vendored hlslparser/documentation warnings, duplicate `-lc++`, and the
  harmless AppIntents metadata-skip warning. The new lyrics metadata path no longer emits AVFoundation deprecation
  warnings.
- Build 41 reapplies the final Resonance draw-loop behavior: it reacquires the current GLKView drawable framebuffer
  inside every draw callback because SwiftUI can recreate that framebuffer without changing its size, removes the
  remaining transition-frame diagnostic writes, disables the hidden embedded renderer overlay during fullscreen, and
  keeps renderer activation tied to the active scene phase. The standalone lyrics host now resides inside the
  fullscreen surface, receives lyric state before display-link startup, retains access to security-scoped imported
  files during metadata/lyrics lookup, and searches all available AVAsset metadata with identifier fallbacks.
- Build 41 passed `Tools/RendererChecks.sh`, `git diff --check`, unsigned Debug simulator compilation, signed arm64
  Release compilation, strict deep code-signature verification, and in-place installation on SaiyanDenawa.
  `devicectl` verified `com.briangarcia.ProjectMD.saiyandenwa`, version `0.2.0`, build `41`; Resonance remained
  installed at version `2.1`, build `287`. The physical app was not launched by Codex. Known warnings remain the
  empty supported-platforms scheme warning, deprecated OpenGLES/GLKView APIs, vendored documentation warnings,
  duplicate `-lc++`, and harmless AppIntents metadata-skip warning.
- Exact continuation point: manually launch standalone ProjectMD build 41 and select the same local audio file whose
  lyrics appeared in Resonance. Enter fullscreen, leave Lyrics On, wait for the lookup to complete, and verify lyric
  text appears over the visualization while paused and playing. Then test the prior hitch workload for several
  minutes: tap once/twice to show and hide controls, tap Play/Pause, Lyrics, Favorite, and Banish, swipe between
  presets, use Next/Previous, and allow a transition. Retrieve the fresh credential-free diagnostics log afterward
  if the hitch remains; do not uninstall first.

## Native preset workload reduction — 2026-08-08

- Build 41's diagnostics file was stale pre-build-40 data, so it did not provide
  fresh runtime evidence for the installed binary. It did, however, show the
  native renderer reaching approximately 5–20 FPS on several heavy presets.
- Source history identified the direct workload expansion: commit `1196918`
  changed the standalone live rotation from the ten focused MilkDrop3 fixtures
  to all 9,806 bundled Cream of the Crop presets. Native projectM evaluates
  those presets on the phone; this is materially different from the earlier
  smooth Metal subset and from the focused native baseline.
- The live catalog now returns only the focused fixtures again. The Cream of the
  Crop files remain bundled and individually importable, so this change reduces
  the default render workload without removing compatibility or test access.
- The next build must be tested on SaiyanDenawa with a fresh diagnostics log.
  Verify startup, fullscreen controls, lyrics, pause/play, favorite, banish,
  and several focused-preset transitions. If the focused native workload still
  hitches, the next decision is to restore the pre-native Metal renderer as the
  standalone default rather than adding more GL instrumentation.

## Build 42 focused native workload — 2026-08-08

- Build 42 changes only the live preset catalog selection: normal rotation now
  returns the ten focused MilkDrop3 fixtures. The 9,795 additional Cream of the
  Crop presets remain bundled and individually importable, but are no longer
  reachable through ordinary Previous/Next, Shuffle, or auto-cycle rotation.
- `git diff --check` and `Tools/RendererChecks.sh` passed. This checkout does
  not contain `Tools/RegressionChecks.sh`; attempting that path was a harness
  error, not an application failure. The unsigned Debug simulator build passed
  for the configured iPhone 17 Pro simulator.
- The signed arm64 Release build used bundle override
  `com.briangarcia.ProjectMD.saiyandenwa`, development team `98CWMFS26R`, and
  build `42`; strict deep code-signature verification passed. It installed in
  place on SaiyanDenawa, and a successful retry of `devicectl device info apps`
  verified ProjectMD version `0.2.0`, build `42`, alongside Resonance `2.1`,
  build `287`. The first inventory query timed out while establishing the
  device tunnel and was retried successfully. The physical app was not
  launched by Codex.
- Known warnings remain the empty supported-platforms scheme warning,
  deprecated OpenGLES/GLKView APIs, vendored documentation warnings,
  duplicate `-lc++`, and harmless AppIntents metadata skipping.
- Exact continuation point: manually launch build 42 and verify the live
  position is the ten-entry focused catalog, then test the previous build-41
  hitch workload with a fresh diagnostics log: enter fullscreen, show/hide
  controls, tap Play/Pause, Lyrics, Favorite, and Banish, swipe between
  focused presets, use Next/Previous, and allow a transition. If this still
  hitches, restore the pre-native Metal renderer as the standalone default.

## Public GitHub publication — 2026-08-10

- ProjectMD is now public at https://github.com/thnikkaman/ProjectMD. The
  public default branch is `main`, currently at commit `e0be152`.
- The current renderer, lyrics, preset-catalog, and documentation changes
  were committed and pushed to both `main` and
  `agent/projectmd-renderer-shell-and-preset-catalog`.
- Local build products, DerivedData directories, diagnostics, logs, and debug
  screenshots are excluded by `.gitignore` and were not published. A scan of
  the tracked tree found no credential files, signing files, or authenticated
  URLs.
- `git diff --check`, `Tools/RendererChecks.sh`, shell syntax validation, and
  a clean unsigned Debug build for the generic iOS Simulator destination
  passed. The build script now produces separate arm64/x86_64 projectM
  archives and combines them for simulator builds.
- Exact continuation point: clone the public repository or pull `main` when
  sharing the source, then continue the manual ProjectMD build-42 runtime
  checklist above. Do not publish local diagnostics or private music.
