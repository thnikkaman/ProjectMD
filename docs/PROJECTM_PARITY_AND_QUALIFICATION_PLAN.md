# ProjectMD Full projectM Parity and Sustained Device Qualification Plan

Status: active execution; implementation is in progress and the full-parity claim remains open  
Plan revision: 1.3  
Plan date: 2026-08-10  
Repository baseline: `main` at `189e51e` plus the uncommitted Metal cutover  
Reference implementation: vendored projectM `4.1.7`  
Primary runtime: iPhone, iOS 17 or newer, Metal-only app target  
Primary validation host: `dan@macmini`, Xcode 26.6  
Current physical baseline: Daniel's iPhone 12 Pro Max, signed development build `24`

### Execution evidence ledger (2026-08-10)

The plan is now being executed against the repository rather than treated as a
design-only document. The following evidence exists and is intentionally not
equated with full parity or thermal qualification:

- Metal-only target cutover is implemented; the target no longer links GLKit,
  OpenGLES, or the deleted native OpenGL bridge files.
- The vendored projectM-Eval subset is compiled into the target through a C
  bridge with independent frame, four-wave, and four-shape contexts. Bridge
  checks cover q/t/register reset, wave point inputs, full shape state, and
  malformed-program errors.
- Corpus inventory and conformance checks pass for 9,833 files, 9,796
  resources, and 37 vendored tests. This is inventory/reference coverage, not
  a visual-parity verdict.
- The rebuilt typed shader translator now passes a reproducible bounded Apple
  Metal compiler gate for 1,000 generated stages (1,000/1,000, zero failures)
  on `dan@macmini` with the iPhone simulator Metal toolchain. The run covers
  the explicit helper ABI, volume/resource bindings, scalar/vector coercions,
  array initializers, and representative helper-heavy corpus entries. This is
  a bounded compile result; full-corpus compilation, runtime reflection,
  visual differential, and resource-complete rendering remain open.
- The PCM path now follows the vendored projectM audio boundaries: a 576-sample
  rolling input window, 480-sample aligned waveform, 1024-point MilkdropFFT
  with the projectM envelope/equalizer, multilevel waveform alignment, and
  current/attenuated loudness averages. The local PCM contract includes
  stereo separation, nonzero waveform/spectrum, and reset checks.
- The frame contract now carries the projectM wave, border, motion-vector,
  mesh/aspect, and three blur-level state groups through projectM-Eval into
  Metal. The MilkDrop stage consumes motion-vector color/alpha, requested blur
  ranges/edge darkening, and frame-edge borders. This is a bounded translated
  stage; it is not yet equivalent to the upstream multi-pass renderer.
- The per-pixel bridge now compiles raw `per_pixel_*` assignment blocks with
  projectM-Eval, supplies the upstream `x`, `y`, `rad`, `ang`, audio, frame,
  mesh, aspect, and q-register inputs, and returns the ten mutable warp fields
  into bounded RGBA32F value, transform, and scale fields consumed by Metal.
  Legacy scalar ProjectMD fixtures retain their Swift fallback; this is
  semantic-core progress, not arbitrary warp-shader parity.
- The simulator build and iOS-device arm64 build pass on `dan@macmini` with
  Xcode 26.6/iOS SDK 26.5. The optimized simulator soak produced 1,887 valid
  command-buffer samples over 31.433 seconds: frame-interval p95 16.735 ms,
  CPU p95 2.752 ms, GPU p95 0.304 ms, no command errors, and nominal thermal
  state. A separate XcodeBuildMCP run produced a live 60-FPS diagnostics
  screenshot and a 23-target UI snapshot. The soak uses explicit simulator
  budgets and is not physical thermal acceptance evidence.
- A fresh `simulator-v3-30s` run from the current source produced 2,886 valid
  command-buffer samples over 48.102 seconds: frame-interval p95 16.741 ms,
  CPU p95 2.928 ms, GPU p95 0.323 ms, memory slope 2.495 MB/min, zero command
  errors, and zero serious/critical thermal samples. It passes the current
  interim simulator gate (CPU p95 <= 4 ms, GPU p95 <= 11.667 ms, interval p95
  <= 20.833 ms, memory slope <= 10 MB/min); the default report’s tighter CPU
  and memory limits remain provisional until PQ-1001/PQ-1003 ratification.
  The raw JSONL and screenshot are in
  `tests/artifacts/qualification/simulator-v3/`.
- After the per-pixel bridge and PCM atomic publication changes, the clean
  current-source simulator build and arm64 iOS build both pass. The fresh
  `simulator-v4-30s` run produced 2,072 valid command-buffer samples over
  34.530 seconds: frame-interval p95 16.737 ms, CPU p95 2.925 ms, GPU p95
  0.314 ms, memory slope 2.334 MB/min, zero command errors, and zero
  serious/critical thermal samples under the same interim simulator budgets.
  Its raw JSONL, report, and screenshot are in
  `tests/artifacts/qualification/simulator-v4/`. The screenshot is a visual
  smoke artifact only; the selected imported preset still renders a largely
  flat field, so visual parity remains open.
- After the per-pixel scale-plane upload fix, the current-source simulator
  build and unsigned arm64 iOS build were rerun successfully on
  `dan@macmini` with Xcode 26.6/iOS SDK 26.5. The fresh
  `simulator-v5-30s` run produced 2,775 valid command-buffer samples over
  46.248 seconds: frame-interval p95 16.735 ms, CPU p95 2.905 ms, GPU p95
  0.306 ms, memory slope 0.223 MB/min, zero command errors, and zero
  serious/critical thermal samples under the explicit interim simulator
  budgets. Raw JSONL, report, and screenshot are in
  `tests/artifacts/qualification/simulator-v5/`. This remains simulator
  evidence only; the scale-plane change does not close the visual
  differential, physical-device, energy, or thermal gates.
- The per-pixel evaluator now has a reusable batch path. A three-point
  scalar-versus-batch bridge fixture passes for identical `ProjectMDPixelState`
  output, while the renderer uses one C call for the 65x49 semantic mesh
  instead of one Swift/C crossing per vertex. This closes a measurable
  allocation/call-overhead seam but does not close the full semantic
  differential requirement.
- The semantic warp path now emits a second RG32F render target containing the
  exact sampled UV at each mesh vertex. A bounded 64x48 line-list pass samples
  that map from the previous frame and applies the projectM motion-vector
  length/minimum-length rules before alpha blending into the previous feedback
  surface. Release v18 runtime qualification exercised this MRT and motion
  path successfully; full motion-vector image comparison remains open.
- Release v18 simulator qualification from the current source produced 4,290
  valid post-warmup command-buffer samples over 71.479 seconds: frame interval
  p95 16.715 ms, CPU encode p95 1.785 ms, GPU p95 0.357 ms, memory slope
  -0.394 MiB/min, zero command errors, and zero serious/critical thermal
  samples under the interim simulator budgets. Raw JSONL, report, and
  screenshot are in `tests/artifacts/qualification/`.
- The semantic renderer now owns the upstream blur resource contract: six
  reusable half/quarter/eighth-resolution surfaces, projectM's weighted
  separable horizontal/vertical passes, progressive min/max normalization,
  clamp-to-edge sampling, and first-pass edge darkening. The v20 Release
  simulator run exercised all six passes for 3,920 valid post-warmup samples
  over 65.309 seconds with CPU p95 1.786 ms, GPU p95 0.358 ms, interval p95
  16.713 ms, memory slope -0.015 MiB/min, zero command errors, and no
  serious/critical thermal rows.
- The final-composite path now uses the upstream 32x24 center-squished grid,
  seam-safe index topology, per-vertex radius/angle metadata, and stable
  four-corner hue interpolation. The v21 Release simulator run exercised this
  path together with motion and blur for 3,847 valid post-warmup samples over
  64.102 seconds with CPU p95 1.849 ms, GPU p95 0.364 ms, interval p95
  16.718 ms, memory slope -0.204 MiB/min, zero command errors, and no
  serious/critical thermal rows. These are simulator performance gates, not
  visual parity or physical-device evidence.
- The latest signed-device attempt (before the final v5 scale-plane source
  update) is blocked at CodeSign with
  `errSecInternalComponent` while using the valid Apple Development identity
  `Apple Development: dan.l.bradford@gmail.com (Q5878FX2N2)` and provisioning
  profile `iOS Team Provisioning Profile: com.thnikkaman.ProjectMD
  (d1eaa8d7-18fa-408f-9a45-602442caadba)`. The likely prerequisite is an
  unlocked/keychain partition-list session on the Mac mini. A newly signed
  v5 instrumented build is still required; no physical thermal claim is made
  until it is installed and traced.
- The current-source Release simulator build was rebuilt on `dan@macmini` from
  the lock-free Xcode mirror at `/tmp/projectmd-build-link` and completed with
  `** BUILD SUCCEEDED **` using Xcode 26.6/iOS SDK 26.5. The build includes the
  upstream `fWarpAnimSpeed` contract, authoritative projectM-Eval frame
  evaluation, reusable render-pass descriptors, and the explicit attenuated
  audio/warp uniform layout. The mirror is an Xcode-container workaround; the
  canonical source remains `/Users/macos/Documents/ProjectMD`.
- A clean current-source simulator-v32 run produced one run ID, 4,140 total
  rows and 4,079 valid post-warmup rows over 67.971 seconds. CPU encode p95 was
  1.640 ms, GPU p95 0.276 ms, frame interval p95 16.722 ms, memory slope
  -12.262 MB/min, command errors 0, and serious/critical thermal rows 0. It
  passes the explicit interim simulator budgets. This is not physical-device
  qualification.
- The bounded Apple Metal shader stream gate completed 2,600/2,600 stages with
  zero failures after fixing nested helper edits, scalar `half1` lowering,
  binary matrix subtraction, and per-stage pipe descriptor cleanup. The
  unbounded final corpus run is still executing; no full-corpus claim is made
  until its footer is captured.

## 0. How to use this plan

This document is the execution specification for taking ProjectMD from its
current translated Metal subset to defensible projectM 4.1.7 MilkDrop parity,
then qualifying that implementation for sustained use on physical iPhones.
It is intentionally more detailed than the cutover plan in
[`METAL_PORT_PLAN.md`](METAL_PORT_PLAN.md). The cutover plan explains how the
OpenGL target was removed; this plan defines the work that remains before the
Metal implementation can be called projectM-compatible and release-ready.

Every implementation change must map to one or more work-package IDs in this
document. A work package is complete only when its listed acceptance evidence
exists. Code landing without the corresponding fixtures, reports, or device
measurements does not close the package.

The plan uses these status words consistently:

- **PASS:** the requirement has reproducible evidence and no unexplained
  divergence.
- **XFAIL:** the behavior is a known, documented divergence with an owner,
  impact statement, and review date. XFAIL is not parity.
- **FAIL:** the implementation diverges unexpectedly, crashes, hangs, emits a
  validation error, or exceeds a ratified budget.
- **BLOCKED:** a named external prerequisite is unavailable. Missing
  implementation is FAIL or not-started, not BLOCKED.
- **UNSUPPORTED:** a deliberate product boundary approved in the compatibility
  contract. Unsupported features cannot appear in the accepted full-parity
  corpus.
- **NOT MEASURED:** no valid artifact exists. It must never be presented as a
  pass.

The execution order is dependency-driven. Teams may parallelize packages only
when the dependency graph permits it. The critical path is:

```text
reference oracle
  -> deterministic semantic core
  -> renderer-neutral frame contract
  -> faithful Metal render graph
  -> custom shader closure
  -> differential corpus closure
  -> instrumentation baseline
  -> profile-driven optimization
  -> sustained thermal qualification
  -> release claim
```

## 1. Executive outcome and non-negotiable claims

### 1.1 Product outcome

ProjectMD will render projectM 4.1.7-compatible MilkDrop presets through Metal
on iPhone while consuming an app-owned PCM stream. Preset parsing, expression
execution, audio analysis, draw ordering, texture lookup, custom shaders,
transitions, and error behavior will be mechanically compared with a pinned
projectM 4.1.7 OpenGL reference runner.

The release implementation must remain suitable for a future music-player
host. Rendering cannot block or allocate on the real-time audio callback, and
visualizer state cannot take ownership of playback lifecycle.

### 1.2 Meaning of “full projectM parity”

For this project, full parity means all of the following:

1. The accepted compatibility contract covers every MilkDrop behavior that
   projectM 4.1.7 itself implements and that is reachable through the accepted
   preset corpus.
2. ProjectMD parses the same preset fields, aliases, code blocks, shader
   versions, and resource references with the same defaults and source-order
   behavior.
3. projectM-Eval programs receive equivalent variables and preserve equivalent
   `q`, `t`, `reg`, `megabuf`, and `gmegabuf` state across init, frame, vertex,
   point, shape-instance, transition, and preset-reset boundaries.
4. Deterministic PCM produces equivalent waveform, spectrum, bass, mid,
   treble, volume, and attenuated values within ratified numeric tolerances.
5. The Metal render graph performs equivalent passes in equivalent order with
   equivalent coordinate, sampling, blend, color, feedback, and transition
   semantics.
6. Built-in waveforms, four custom wave slots, four custom shape slots,
   borders, motion vectors, darken-center, old-style filters, video echo,
   blur levels, textures, noise, warp shaders, composite shaders, and built-in
   transitions pass their isolated feature fixtures.
7. Every accepted corpus preset has a machine-readable verdict. There are no
   silent procedural substitutions, unknown parser drops, unknown shader
   drops, or uncategorized visual failures.
8. A calibrated visual comparison suite shows no unexplained material
   divergence from the reference output at required timestamps and audio
   inputs. Cross-API floating-point and rasterization noise may use approved
   tolerances; missing or semantically different content may not.
9. The app passes sustained physical-device cadence, memory, energy, thermal,
   latency, lifecycle, and stability gates at each supported quality tier.
10. The shipped binary and target remain Metal-only. The OpenGL reference is
    a test oracle outside the iOS product and is never linked into the app.

### 1.3 Claims that remain forbidden until completion

The following phrases must not appear in release notes, UI, README status, or
marketing until the corresponding gates close:

- “full projectM” before all MUST rows in the compliance matrix pass;
- “all MilkDrop presets” before all accepted corpus files have verdicts;
- “pixel perfect” because cross-API output is judged through calibrated
  semantic and perceptual metrics, not assumed byte identity;
- “60 FPS” without naming the device, drawable resolution, preset class,
  run duration, thermal condition, and percentile distribution;
- “thermally stable” without an unplugged sustained-device trace;
- “no dropped frames” based only on an on-screen average FPS counter;
- “optimized” without a before/after trace and unchanged conformance results.

### 1.4 Compatibility boundary

The required parity boundary is projectM 4.1.7's MilkDrop preset runtime and
visual output. The following are not part of the parity claim unless a later
product decision adds them:

- projectM playlist management and desktop UI behavior;
- SDL/window-system behavior;
- OpenGL API identity or exact shader compiler behavior;
- upstream source comments marked TODO, including song-title drawing and user
  sprites that projectM 4.1.7 does not render in `MilkdropPreset::RenderFrame`;
- operating-system-wide audio capture that iOS does not authorize;
- byte-identical images across different GPUs and graphics APIs;
- undocumented MilkDrop3 extensions absent from both projectM 4.1.7 and the
  approved extension contract.

Any excluded feature encountered in the corpus must still receive an explicit
`UNSUPPORTED` or upstream-not-implemented record. It cannot disappear silently.

## 2. Verified baseline

### 2.1 Current application and build state

The current working tree has already completed the target-level Metal cutover:

- `ContentView` hosts `MetalVisualizerView`, which owns an `MTKView`.
- `MetalPreviewRenderer` is the active renderer and implements `MTKViewDelegate`.
- `Sources/ProjectMDRenderer.metal` contains the main translated shader set.
- `Sources/ProjectMDRendererShapes.metal` contains shape vertex and fragment
  functions.
- The iOS target no longer links GLKit, OpenGLES, the native GL bridge, or the
  projectM GLES archive.
- `Tools/RendererChecks.sh` passes locally and on `dan@macmini`.
- A signed build is installed and running on Daniel's iPhone. The physical
  screen capture in `ProjectMD-iphone.png` showed 59.8 FPS, 4.56 ms reported
  frame time, and zero estimated misses for one short observation.

That physical observation proves launch and visible Metal output. It is not a
sustained performance, energy, thermal, or parity result.

### 2.2 Current source shape

The code audit at this plan revision found:

- `Sources/ProjectMDApp.swift`: 4,065 lines containing app state, UI, playback,
  diagnostics, PCM adapter, projectM bridge wrappers, renderer hosting, GPU
  resource ownership, pass encoding, and frame statistics.
- `Sources/ProjectMDPreset.swift`: 2,951 lines containing the preset data type,
  parsed defaults, equation extraction, a Swift expression parser/evaluator,
  frame state, and CPU/MSL uniform definitions.
- `Sources/ProjectMDPresetCatalog.swift`: 351 lines containing catalog and
  resource routing.
- `Sources/ProjectMDProjectMBridge.c`: 1,484 lines using projectM-Eval for
  frame, per-pixel, four-wave, and four-shape contexts.
- `Sources/ProjectMDRenderer.metal`: 1,537 lines with translated subset and
  procedural-family fragment functions.
- one app target and no XCTest target in `ProjectMD.xcodeproj`.

The monolith is a correctness and profiling hazard. Full parity work must not
continue by adding more conditionals to `ProjectMDApp.swift`.

### 2.3 Current feature scaffolding

The existing Swift model already carries many MilkDrop-like values, including
feedback motion, waveform settings, two shape records, fixed effects, echo,
wavecode settings, per-frame equations, pixel/vertex equations, and texture
inputs. The active renderer owns feedback textures, a transition texture,
waveform and spectrum textures, history textures, a pixel-equation texture,
shape buffers, multiple fixed procedural pipelines, and a present pipeline.

This is useful scaffolding, but field presence does not prove projectM
semantics. Several current routes select visually themed fragment functions
such as particle, tunnel, plasma, ribbon, starfield, and fractal families.
Those functions count as parity only when they implement the reference
program's semantics and pass the same fixture. Preset-name or style-family
approximation is not parity.

### 2.4 Known semantic gaps

The initial audit identifies at least these gaps:

- The bridge now exposes four custom wave slots, four custom shape slots, and
  a projectM-Eval per-pixel context, but its wave/shape field propagation and
  frame-to-pixel state still require differential coverage against the full
  upstream runtime.
- The Swift expression evaluator and projectM-Eval coexist, creating two
  potentially divergent semantics.
- Swift expression memory is clamped to 4,096 floats and values are clamped to
  `[-8, 8]`, which is not established as projectM behavior.
- The audio analyzer now follows the projectM 576/480/1024 FFT and
  alignment/loudness boundaries, but a reference-runner differential suite at
  all supported sample rates and a physical-device audio-latency budget remain
  open.
- Waveform and pixel-equation texture update paths allocate Swift arrays during
  frame rendering.
- `PCMAdapter` retains unused lock-protected waveform/spectrum arrays while the
  real-time callback intentionally avoids filling them.
- There is no bounded frames-in-flight ring protecting all CPU-written GPU
  data from reuse before command completion.
- Current dropped-frame accounting is an estimate based on callback cadence,
  not a display/GPU trace.
- There is no deterministic off-screen renderer, reference capture runner,
  fixture manifest, compliance matrix, discrepancy ledger, golden review flow,
  or corpus-wide report.
- Custom warp/composite shader translation is not complete.
- Texture dependency discovery and the ignored MilkDrop3 resource fixture are
  not a release-quality resource system.

### 2.5 Pinned upstream behavior

The vendored projectM 4.1.7 reference performs this frame sequence:

1. copy frame audio and render context into preset state;
2. resize feedback and motion-vector resources when needed;
3. run preset per-frame expressions;
4. draw motion vectors into the previous frame after the first frame;
5. vertically flip the previous frame into the main texture;
6. warp the previous frame through the per-pixel mesh and optional warp shader;
7. update requested blur textures from the warped image;
8. draw four custom shapes in source slot order;
9. draw four custom waves in source slot order;
10. draw the built-in waveform;
11. draw darken-center when enabled;
12. draw inner and outer borders;
13. vertically flip for final compositing;
14. run a custom composite shader or video echo plus old-style filters;
15. perform the final legacy flip when no composite shader exists;
16. swap feedback surfaces for the next frame.

The Metal render graph must preserve this ordering unless a differential test
proves that a pass fusion is behaviorally equivalent.

### 2.6 Corpus baseline

The repository currently contains 9,796 `.milk` files: the 9,795-preset Cream
of the Crop package plus `Resources/Presets/100-square.milk`.

Static presence counts collected at this plan revision include:

- 9,684 files with per-frame source keys;
- 6,049 files with per-pixel source keys;
- 7,924 files with warp shader source keys;
- 7,971 files with composite shader source keys;
- 4,257 files with custom wave slot 0 enabled;
- 3,187 with wave slot 1 enabled;
- 2,224 with wave slot 2 enabled;
- 1,821 with wave slot 3 enabled;
- 5,154 files with custom shape slot 0 enabled;
- 4,426 with shape slot 1 enabled;
- 3,459 with shape slot 2 enabled;
- 2,322 with shape slot 3 enabled.

These are raw static counts, not proof that all expressions are reachable or
valid. PQ-014 replaces ad hoc counts with a versioned corpus analyzer.

Observed shader-version declarations include PS versions 2 and 3 in the
majority of files and a small number of version 4 declarations. The capability
contract must decide version 4 behavior from the pinned reference runner, not
from assumptions.

The Cream of the Crop directory contains presets but no dependency textures.
`Tools/PrepareMilkDrop3Test.sh` can stage a separate ignored fixture with ten
presets and dependent textures/sprites/shapes/waves/data from a user-provided
archive. That fixture must remain provenance-recorded and must never be
silently replaced with generated assets.

## 3. Governing technical principles

### 3.1 One semantic implementation

ProjectMD must converge on one expression and state-transition implementation.
The preferred direction is to reuse projectM-Eval and port or adapt the pinned
projectM CPU-side context behavior behind a renderer-neutral C/C++ boundary.
The Swift evaluator may remain temporarily as a differential subject, but it
cannot remain a second production authority.

Why: a visually plausible renderer with different `q`, `t`, register, memory,
or evaluation-order behavior will drift on complex presets and be nearly
impossible to validate by screenshots alone.

### 3.2 Observable behavior over implementation identity

Conformance tests compare externally visible semantics: parsed values,
evaluation state, generated geometry, resource bindings, pass order, and
images. The Metal implementation does not need to preserve OpenGL object
types, state calls, or shader compiler internals.

### 3.3 Determinism before visual comparison

Every parity fixture must control preset bytes, resource bytes, initial random
seed, viewport, frame rate, frame index, timestamps, transition state, and PCM
input. A comparison with uncontrolled random textures, device time, or audio
is evidence of motion, not evidence of parity.

### 3.4 No silent fallback

Every parser key, expression block, texture symbol, shader construct, and draw
operation receives a capability verdict. A fixed procedural fallback may be a
temporary product behavior, but it must emit a structured `approximated` or
`unsupported` record and cannot pass a full-parity fixture.

### 3.5 Measurement before optimization

No optimization task begins without a named scenario, baseline artifact,
ranked hotspot, hypothesis, and unchanged correctness oracle. One performance
lever is changed per experiment. Every accepted optimization reruns the
relevant conformance and visual suites.

### 3.6 Physical devices are authoritative for sustained qualification

The simulator is useful for parser, lifecycle, UI, automation, and smoke tests.
It is not authoritative for GPU cost, memory bandwidth, display cadence,
battery use, audio latency, or thermal behavior.

### 3.7 The audio callback remains real-time safe

The callback may copy bounded PCM into a lock-free single-producer/
single-consumer buffer and publish atomics. It may not allocate, lock, parse,
compile, log to disk, dispatch synchronously, sort, FFT, build Swift arrays, or
wait for the renderer.

### 3.8 Test artifacts are immutable evidence

Reference outputs, approved goldens, fixture manifests, provenance records,
trace summaries, and qualification reports are versioned. Updating a golden
requires a reviewed diff and reason; an environment variable or command may
generate candidates but may not auto-approve them.

## 4. Target architecture

### 4.1 Component model

```text
SwiftUI / playback host
        |
        | control messages only
        v
ProjectMDSessionController
        |------------------------------+
        |                              |
        v                              v
AudioIngress                      PresetRepository
  SPSC PCM ring                     parser inputs
  callback-safe atomics             resource roots
        |                              |
        v                              v
ProjectMAudioAnalyzer          ProjectMPresetCompiler
  waveform alignment             PresetIR
  FFT/spectrum                    expression programs
  loudness/attenuation            shader AST/IR
        |                              |
        +---------------+--------------+
                        v
                 ProjectMPresetRuntime
                   persistent state
                   deterministic RNG
                   frame evaluation
                   geometry generation
                        |
                        v
                 ProjectMDFramePlan
                   immutable snapshot
                   pass/resource intents
                   diagnostics/capabilities
                        |
                        v
                 ProjectMDMetalRenderer
                   pipeline cache
                   texture repository
                   frame-resource ring
                   pass encoders
                   completion metrics
                        |
                        v
                      MTKView
```

### 4.2 Proposed source layout

The exact filenames may change during the isomorphic split, but ownership must
end in roughly this structure:

```text
Sources/
  App/
    ProjectMDApp.swift
    ContentView.swift
    ProjectMDAppModel.swift
  Playback/
    PlaybackController.swift
    AppOwnedPlaybackController.swift
  Audio/
    ProjectMDPCMIngress.c
    ProjectMDPCMIngress.h
    ProjectMDAudioAnalyzer.cpp
    ProjectMDAudioSnapshot.swift
  Presets/
    ProjectMDPresetRepository.swift
    ProjectMDPresetIR.swift
    ProjectMDPresetCompiler.cpp
    ProjectMDPresetRuntime.cpp
    ProjectMDPresetBridge.h
  ShaderTranslation/
    ProjectMDMilkDropShaderLexer.cpp
    ProjectMDMilkDropShaderParser.cpp
    ProjectMDShaderIR.cpp
    ProjectMDMSLEmitter.cpp
    ProjectMDShaderCache.swift
  Renderer/
    MetalVisualizerView.swift
    ProjectMDMetalRenderer.swift
    ProjectMDMetalRenderGraph.swift
    ProjectMDMetalPipelineLibrary.swift
    ProjectMDMetalFrameResources.swift
    ProjectMDMetalTextureRepository.swift
    ProjectMDMetalInstrumentation.swift
    Shaders/*.metal
  Diagnostics/
    ProjectMDDiagnostics.swift
    ProjectMDCapabilityReport.swift
Tests/
  Core/
  Conformance/
  Metal/
  Visual/
  Performance/
  Fixtures/
  Artifacts/
Tools/
  ReferenceRunner/
  CorpusAnalyzer/
  ConformanceReport/
  PerformanceReport/
```

### 4.3 Semantic-core boundary

The semantic core owns:

- preset parsing and aliases;
- source-order code block assembly;
- expression compilation and diagnostics;
- init/per-frame/per-pixel/per-point/per-instance execution order;
- persistent variable and memory lifetimes;
- deterministic random values and random texture selection;
- audio-frame values presented to expressions;
- generated warp mesh, custom wave, custom shape, border, and motion-vector
  data;
- requested texture/sampler/blur/shader capabilities;
- transition state at a logical level.

It does not own `MTLDevice`, `MTLTexture`, `MTLBuffer`, pipeline states,
command buffers, drawables, or SwiftUI state.

The boundary is a versioned immutable frame plan. The first version must have
an explicit schema version so tests can reject stale fixture snapshots.

### 4.4 Frame-plan contract

Each `ProjectMDFramePlan` must contain at least:

- schema version, preset identifier, normalized source hash, compiler version,
  frame index, logical time, delta time, FPS target, viewport, and random seed;
- immutable audio snapshot with left/right waveform, left/right spectrum,
  bass/mid/treble/volume and attenuated variants;
- evaluated preset scalars and `q`/register snapshots needed for diagnostics;
- warp mesh vertices/indices or a proven equivalent GPU-evaluation program;
- motion-vector geometry and color;
- up to four custom wave plans with geometry, primitive type, thickness,
  blend mode, and source slot;
- built-in waveform plan and selected waveform mode;
- up to four custom shape plans, including per-instance fill/border geometry,
  colors, texture transform, texture symbol, and blend mode;
- inner/outer borders and darken-center operations;
- blur level requests and per-level min/max/edge-darken values;
- texture symbols, normalized paths, sampler descriptors, color-space intent,
  and deterministic random-texture selections;
- warp and composite shader program IDs plus uniform/resource bindings;
- video-echo and old-style filter parameters when no composite shader is used;
- transition operation and outgoing/incoming preset references;
- ordered render operations with stable IDs for capture and profiling;
- capability records and source-located diagnostics.

Frame plans must be serializable in deterministic test builds. Production may
use a more compact in-memory representation, but the serialized test form must
round-trip without changing meaning.

### 4.5 Threading and queues

The required ownership model is:

- audio callback: single producer into the PCM ring; no renderer calls;
- audio analysis worker: single consumer of PCM ingress, producing immutable
  frame-audio snapshots at render demand or a bounded cadence;
- preset runtime queue: serial evaluation of one preset state; transition mode
  may evaluate outgoing and incoming states independently but never
  concurrently mutate one state;
- render queue: consumes one immutable frame plan and encodes Metal work;
- pipeline compile queue: serial or concurrency-limited, never the audio
  callback and never blocking an already-running compatible preset;
- diagnostics queue: bounded, loss-tolerant, and prohibited from retaining
  large pixel/PCM payloads;
- main actor: UI state and user-visible controls only.

Every cross-thread data structure must document producer, consumer, lifetime,
maximum size, drop/backpressure policy, and shutdown behavior.

### 4.6 Frames in flight

The Metal renderer will use a bounded ring, initially three slots unless device
profiling justifies another value. Each slot owns all CPU-written buffers and
argument data used by its command buffer. A semaphore or completion-index
mechanism prevents reuse before GPU completion.

Normal rendering must not call `waitUntilCompleted`. GPU timestamps are read
from completion handlers. Test-only deterministic capture may wait outside the
audio and display callbacks.

### 4.7 Render graph

The logical graph for one non-transition frame is:

```text
previous feedback
  -> motion-vector update
  -> orientation normalization
  -> warp mesh + optional custom warp shader
  -> blur chain as requested
  -> custom shapes 0...3
  -> custom waves 0...3
  -> built-in waveform
  -> darken center
  -> inner/outer borders
  -> orientation normalization
  -> custom composite shader
       OR video echo + old-style filters
  -> final orientation rule
  -> feedback swap
  -> drawable presentation
```

The implementation may fuse orientation or fixed-effect passes only when an
isolated conformance fixture proves equivalent sampling, precision, and blend
behavior. Render-graph capture must still report the logical operation IDs.

### 4.8 Pixel formats and color contract

PQ-414 ratifies the working formats. Until then:

- feedback and intermediate formats must preserve enough precision to avoid
  visible decay/banding divergence;
- imported texture sRGB intent must be explicit rather than inferred from one
  loader default;
- shader math color space must match the reference behavior;
- alpha convention must be recorded per pass;
- drawable conversion must happen exactly once;
- wide-color output is not enabled until SDR parity is closed and separately
  qualified.

Candidate formats must be evaluated for visual error, bandwidth, allocation
size, and supported-device availability. Format selection is a measured
decision, not a style preference.

### 4.9 Texture repository

The texture repository owns:

- normalized case-insensitive lookup compatible with preset expectations;
- preset-relative, configured-root, bundled, imported, and built-in resource
  search order;
- deterministic random texture groups and seeded selection;
- built-in noise textures with pinned bytes and provenance;
- wrap/clamp and filtering semantics;
- size and format validation;
- asynchronous decode/upload;
- deduplicated cache entries keyed by bytes plus decode options;
- per-device memory budget, LRU eviction, memory-warning response, and
  transition pinning;
- structured missing/ambiguous/unsupported resource diagnostics.

Texture decode cannot occur in `draw(in:)`. A missing texture cannot silently
become an unrelated procedural image in a parity run.

### 4.10 Shader translation architecture

MilkDrop warp/composite source must pass through:

```text
source blocks
  -> normalized source map
  -> lexer/parser compatible with projectM's accepted syntax
  -> typed shader IR
  -> semantic rewrites and resource binding plan
  -> MSL emission with line mapping
  -> Metal library compilation
  -> pipeline reflection validation
  -> persistent cache
```

The shader IR must represent scalar/vector types, swizzles, constructors,
operators, control flow, helper functions, sampler reads, blur/noise/random
texture symbols, standard MilkDrop uniforms, and source locations. Unsupported
syntax produces a compiler diagnostic; it does not disappear during emission.

Runtime cache keys include normalized source, shader kind, shader version,
translator version, Metal language version, binding-layout version, device GPU
family, pixel formats, and relevant compile options. Cache entries are
validated before use and invalidated by any key change.

### 4.11 Diagnostics and capability reporting

Every preset load produces a report with:

- source and resource hashes;
- parser keys recognized, unknown, malformed, defaulted, and duplicated;
- expression blocks compiled/failed with source locations;
- shader versions and translated/unsupported constructs;
- texture symbols resolved/missing/ambiguous;
- feature classes marked native, translated, approximated, unsupported, or
  failed;
- pipeline cache hit/miss and compile duration;
- first-frame preparation duration;
- runtime validation errors;
- performance-tier selection and any adaptive-quality event.

User diagnostics remain concise. Full reports are test/developer artifacts and
must not expose audio contents, credentials, or arbitrary user file paths.

### 4.12 Deterministic test mode

Deterministic mode must be available to test targets and the reference runner,
not as a normal user setting. It controls:

- monotonic time and frame index;
- exact delta time independent of wall clock;
- audio fixture offsets;
- random seed and random texture choice;
- transition start and duration;
- viewport and drawable scale;
- render quality;
- preset initial image;
- asynchronous pipeline/texture completion barriers;
- output pixel format and readback;
- animation pause points.

Deterministic mode may block for test readback after command submission. That
behavior must be compile-time or runtime isolated from production rendering.

## 5. Required deliverables and repository artifacts

The program is not complete until these artifacts exist:

```text
docs/
  PROJECTM_COMPATIBILITY_CONTRACT.md
  PROJECTM_DISCREPANCIES.md
  PROJECTM_PERFORMANCE_BUDGETS.md
  PROJECTM_DEVICE_MATRIX.md
  PROJECTM_RELEASE_QUALIFICATION.md
tests/fixtures/
  manifest.schema.json
  manifest.json
  PROVENANCE.md
  audio/
  presets/
  textures/
  reference/
tests/artifacts/
  conformance/<run-id>/
  visual/<run-id>/
  shaders/<run-id>/
  perf/<run-id>/
  thermal/<run-id>/
Tools/CorpusAnalyzer/
Tools/ReferenceRunner/
Tools/ConformanceReport/
Tools/PerformanceReport/
```

Generated artifacts that are too large for git must have a content-addressed
manifest, retention location, retrieval command, checksum, and expiration
policy. A dashboard link alone is not sufficient provenance.

## 6. Work-package contract

Each work package below contains:

- **Why:** the requirement or risk it addresses;
- **Work:** concrete implementation and test actions;
- **Acceptance:** objective evidence required to close it;
- **Depends:** blocking package IDs;
- **Artifacts:** durable outputs.

When a package changes public behavior, its pull request must update the
compatibility matrix and discrepancies ledger in the same change.

## 7. Phase PQ-0 — Freeze the oracle and compatibility contract

Purpose: create a reproducible definition of correct behavior before replacing
more approximations. This phase blocks every parity claim and every visual
golden.

### PQ-000 — Record immutable baselines

- **Why:** all later diffs are meaningless if source, tools, and fixtures can
  change underneath them.
- **Work:** record ProjectMD commit and dirty patch hash, projectM tag and
  vendored tree hash, preset corpus manifest hash, Xcode build/version, SDK,
  macOS version, reference-host GPU/driver, and physical-device OS/build.
- **Acceptance:** one machine-readable baseline JSON plus a human-readable
  summary can be regenerated and produces the same source/fixture hashes.
- **Depends:** none.
- **Artifacts:** `Tests/Fixtures/PROVENANCE.md`,
  `Tests/Artifacts/baseline/<run-id>/fingerprint.json`.

### PQ-001 — Build the desktop projectM 4.1.7 reference runner

- **Why:** projectM's OpenGL implementation is the behavioral oracle for
  parser, audio, evaluation, render order, and output.
- **Work:** build a minimal headless/off-screen runner around the vendored
  version on a pinned desktop environment. It loads one preset, configured
  texture roots, deterministic PCM, frame timestamps, seed, viewport, and
  transition request, then emits structured state and frame images.
- **Acceptance:** the runner renders the same fixture twice with identical
  semantic dumps and images under the same fingerprint; changed seed or PCM
  changes only the expected fields/output.
- **Depends:** PQ-000.
- **Artifacts:** `Tools/ReferenceRunner/`, build recipe, container/host
  fingerprint, smoke fixture output.

### PQ-002 — Instrument reference pass boundaries

- **Why:** image-only comparison cannot diagnose ordering, state, or resource
  errors.
- **Work:** add test-only hooks around per-frame update, motion vectors, flip,
  warp, blur, each shape slot, each wave slot, built-in waveform, darken-center,
  border, final composite, filters, feedback swap, and transition blend.
- **Acceptance:** every reference frame emits an ordered pass list with stable
  IDs, dimensions, blend/sampler state, input/output resource IDs, and shader
  IDs without changing final output.
- **Depends:** PQ-001.
- **Artifacts:** reference JSON schema and one fully annotated capture.

### PQ-003 — Export reference semantic state

- **Why:** CPU semantic divergence should fail before raster comparison.
- **Work:** export parsed scalars, defaults, aliases used, compiled block
  status, `q1...q32`, `t1...t8`, `reg00...reg99`, selected bounded memory
  probes, audio values, warp mesh vertices, wave vertices, shape instances,
  texture descriptors, blur requests, and transition state.
- **Acceptance:** exports are deterministic, source-located, versioned, and
  complete enough to explain every isolated fixture.
- **Depends:** PQ-001, PQ-002.
- **Artifacts:** `reference-state-v1.schema.json`, sample state dumps.

### PQ-004 — Define the compatibility contract

- **Why:** “projectM parity” must refer to a finite, reviewable requirement set.
- **Work:** enumerate every implemented projectM 4.1.7 MilkDrop field,
  expression context, waveform mode, custom primitive slot, texture symbol,
  effect, blur level, transition, shader version, lifecycle event, and error
  behavior. Mark each MUST, SHOULD, MAY, or excluded with rationale.
- **Acceptance:** every requirement has a stable `PM47-<category>-NNN` ID,
  source reference, level, fixture strategy, and owner.
- **Depends:** PQ-001 through PQ-003.
- **Artifacts:** `docs/PROJECTM_COMPATIBILITY_CONTRACT.md`.

### PQ-005 — Create the discrepancy ledger

- **Why:** known differences must remain visible and reviewable.
- **Work:** define entries with ID, reference behavior, ProjectMD behavior,
  impact, status (`ACCEPTED`, `INVESTIGATING`, `WILL-FIX`), affected cases,
  owner, approval, and review date.
- **Acceptance:** existing approximations and unsupported shader behavior are
  entered; tests use XFAIL rather than SKIP for accepted divergences.
- **Depends:** PQ-004.
- **Artifacts:** `docs/PROJECTM_DISCREPANCIES.md`.

### PQ-006 — Define fixture-manifest schema

- **Why:** preset filenames alone do not define reproducible tests.
- **Work:** specify fixture ID, preset/resource hashes, license/provenance,
  feature tags, reference version, seed, viewport, frame rate, timestamps,
  PCM fixture and offset, transition setup, expected capabilities, comparison
  masks, and required device tiers.
- **Acceptance:** schema validation rejects missing hashes, uncontrolled random
  state, absent provenance, or unbounded capture requests.
- **Depends:** PQ-000, PQ-004.
- **Artifacts:** `Tests/Fixtures/manifest.schema.json`.

### PQ-007 — Create deterministic PCM fixtures

- **Why:** audio-reactive state must be reproducible and independently
  attributable.
- **Work:** generate or legally source silence, impulses, single-frequency
  tones across bass/mid/treble, logarithmic sweeps, dual-channel phase tests,
  pink noise, white noise, transients, clipped samples, denormals, and a short
  music-like composite. Store float reference samples and metadata.
- **Acceptance:** each fixture has exact sample rate, channel layout, sample
  count, amplitude policy, SHA-256, generation command, and expected analysis
  invariants.
- **Depends:** PQ-006.
- **Artifacts:** `Tests/Fixtures/audio/`, generation tool, provenance.

### PQ-008 — Establish random determinism

- **Why:** random hue offsets and random texture selection otherwise invalidate
  frame comparison.
- **Work:** identify every random source in projectM 4.1.7, expose a test seed,
  record call order, and decide whether parity requires algorithm identity or
  only injected deterministic values.
- **Acceptance:** reference reruns produce identical random values and selected
  texture IDs; production randomness remains unaffected.
- **Depends:** PQ-003.
- **Artifacts:** random-source inventory and deterministic seed contract.

### PQ-009 — Calibrate reference repeatability

- **Why:** comparator tolerances must exceed reference self-noise but remain
  sensitive to actual regressions.
- **Work:** render each calibration fixture at least 20 times on the pinned
  reference host, including cold/warm shader and texture states. Compare exact
  pixels, per-channel error, perceptual color error, structural similarity,
  edge maps, and temporal deltas.
- **Acceptance:** a report separates deterministic bytes from known reference
  variance and proposes metric-specific thresholds with evidence.
- **Depends:** PQ-001, PQ-007, PQ-008.
- **Artifacts:** `Tests/Artifacts/visual/calibration-<run-id>/`.

### PQ-010 — Define golden approval workflow

- **Why:** automatic golden replacement can make regressions pass by fiat.
- **Work:** provide candidate generation, side-by-side/diff review, explicit
  approval metadata, reviewer identity, reason, reference fingerprint, and
  content hashes. Keep approval separate from generation.
- **Acceptance:** CI can create candidates but cannot overwrite approved
  goldens; an approval change is visible in git diff.
- **Depends:** PQ-006, PQ-009.
- **Artifacts:** golden tool and review instructions.

### PQ-011 — Select the conformance seed corpus

- **Why:** isolated features must close before a 9,796-file sweep is useful.
- **Work:** select minimal fixtures for every requirement plus paired
  combination fixtures for order-dependent features. Prefer tiny authored
  fixtures where licensing permits; include representative real presets for
  ecological validity.
- **Acceptance:** every MUST requirement maps to at least one positive fixture
  and one negative/error fixture where applicable; every fixture maps back to
  requirements.
- **Depends:** PQ-004, PQ-006.
- **Artifacts:** seed manifest and coverage matrix.

### PQ-012 — Secure texture-dependent fixtures

- **Why:** the main corpus lacks dependent textures, while important shader and
  shape semantics require them.
- **Work:** stage the user-provided MilkDrop3 test archive through
  `PrepareMilkDrop3Test.sh`, record archive and extracted-file hashes, verify
  redistribution restrictions, and identify a commit-safe minimal texture set
  or external artifact policy.
- **Acceptance:** every texture-dependent seed fixture is reproducible on the
  reference host and Mac without fabricated replacement assets.
- **Depends:** PQ-006.
- **Artifacts:** texture fixture provenance and retrieval/preparation command.

### PQ-013 — Add malformed and adversarial fixtures

- **Why:** parity includes safe, actionable failure behavior.
- **Work:** cover duplicate keys, malformed numbers, invalid section names,
  broken expressions, undefined variables, oversized code, recursive/complex
  expressions, invalid shader syntax, missing textures, path traversal,
  extreme shape counts, NaN/Inf production, and unsupported versions.
- **Acceptance:** both runners produce categorized verdicts; ProjectMD remains
  bounded and never crashes, hangs, escapes resource roots, or allocates
  unbounded memory.
- **Depends:** PQ-006.
- **Artifacts:** adversarial fixture set and expected-error catalog.

### PQ-014 — Build the corpus analyzer

- **Why:** raw grep counts cannot drive implementation priorities or prove
  coverage.
- **Work:** parse all preset files and emit key frequencies, non-default
  feature usage, block sizes, expression symbols/functions, shader versions,
  shader constructs, texture symbols, dependency names, malformed records,
  and feature combinations.
- **Acceptance:** analyzer output is deterministic, schema-versioned, and
  includes every file exactly once with a parse status.
- **Depends:** PQ-000, PQ-006.
- **Artifacts:** `Tools/CorpusAnalyzer/`, corpus report JSON/Markdown.

### PQ-015 — Stratify corpus complexity

- **Why:** parity and performance sampling must represent the long tail, not
  only popular or easy presets.
- **Work:** score parser complexity, expression operation count, per-pixel
  program size, shader AST size, texture count, blur level, shape/wave
  instances, mesh resolution needs, and observed reference GPU/CPU cost.
- **Acceptance:** each preset receives low/medium/high/extreme semantic and
  performance tags plus feature clusters.
- **Depends:** PQ-014, PQ-001.
- **Artifacts:** stratification table and sampling rationale.

### PQ-016 — Define corpus acceptance policy

- **Why:** “all presets” needs explicit treatment of malformed files, missing
  assets, upstream failures, and extensions.
- **Work:** define accepted, accepted-with-external-assets, upstream-XFAIL,
  unsupported-extension, invalid-input, and licensing-excluded categories.
- **Acceptance:** every corpus file can receive exactly one top-level policy
  category, and only accepted categories count toward parity denominator.
- The accepted denominator is frozen before ProjectMD corpus execution. It may
  shrink afterward only for newly proven invalid input, upstream-not-implemented
  behavior, legal/provenance exclusion, or an approved product-scope change
  supported by reference evidence. A ProjectMD failure is never by itself a
  reason to reclassify a preset out of the denominator.
- **Depends:** PQ-004, PQ-012 through PQ-015.
- **Artifacts:** compatibility contract corpus section.

### PQ-017 — Add baseline report generator

- **Why:** reviewers need one coherent view of oracle, fixtures, coverage, and
  discrepancies.
- **Work:** generate Markdown and JSON summaries of requirement counts,
  fixture mappings, corpus categories, reference success/failure, and missing
  evidence.
- **Acceptance:** report is reproducible and fails CI if any MUST requirement
  has no fixture strategy or any fixture lacks provenance.
- **Depends:** PQ-004 through PQ-016.
- **Artifacts:** `Tools/ConformanceReport/` baseline command.

### PQ-018 — Review legal and provenance boundaries

- **Why:** full corpus and texture tests may contain third-party material.
- **Work:** map source/license/provenance for presets, textures, noise assets,
  shader fixtures, and reference images; distinguish repository-safe artifacts
  from locally prepared test data.
- **Acceptance:** no test or release artifact has unknown provenance; external
  material has a documented preparation path and is excluded from distribution
  when required.
- **Depends:** PQ-006, PQ-012.
- **Artifacts:** updated `docs/LEGAL.md` and fixture provenance.

### PQ-019 — Phase-0 gate

- **Acceptance:** pinned reference runner, deterministic controls, compatibility
  contract, fixture schema, discrepancy ledger, conformance seed corpus,
  calibrated comparator proposal, and corpus policy are reviewed together.
- **Depends:** PQ-000 through PQ-018.
- **Unblocks:** PQ-1 through PQ-8.

## 8. Phase PQ-1 — Isomorphic modularization and test seams

Purpose: split ownership without changing visual behavior, then add the test
targets needed for semantic and Metal verification.

### PQ-100 — Freeze cutover behavior

- Capture simulator and physical smoke outputs, source checks, pipeline list,
  resource allocation summary, and current diagnostics before file movement.
- Acceptance requires byte-identical source assets and equivalent simulator
  frames after the split within the current renderer's own repeatability.
- Depends: PQ-000.

### PQ-101 — Add test targets

- Add `ProjectMDCoreTests`, `ProjectMDMetalTests`, and `ProjectMDUITests` or an
  equivalent split that keeps Metal-host requirements separate from pure
  semantic tests.
- Add deterministic fixture resource bundles without shipping test fixtures in
  the production app.
- Acceptance: empty smoke tests run on `dan@macmini` and CI command lines are
  documented; production bundle inspection shows no test resources.
- Depends: PQ-100.

### PQ-102 — Extract diagnostics

- Move `ProjectMDDiagnostics`, event schemas, bounded file handling, and report
  formatting into `Sources/Diagnostics/`.
- Define typed event names rather than ad hoc string dictionaries for parity
  and performance events.
- Acceptance: existing events remain available; malformed/oversized fields are
  bounded; diagnostics disabled mode has measured negligible frame-path work.
- Depends: PQ-100.

### PQ-103 — Extract playback and audio ingress

- Move playback interfaces/controller and PCM ingress ownership out of the app
  view/model file.
- Preserve callback thread, tap format, start/pause/resume/stop behavior, and
  route-change handling.
- Acceptance: UI and generated/file audio smoke tests behave identically; an
  audio-thread assertion detects forbidden work in test builds.
- Depends: PQ-100.

### PQ-104 — Extract preset repository and catalog

- Separate resource discovery, imported-file persistence, favorites, catalog
  metadata, and active selection from parser/runtime types.
- Acceptance: preset and texture import/persistence tests pass without a Metal
  device; repository emits normalized resource roots and never parses in
  `draw(in:)`.
- Depends: PQ-100.

### PQ-105 — Extract renderer host

- Move `MetalVisualizerView`, `MTKView` setup, lifecycle observation, drawable
  sizing, preferred FPS, pause state, and coordinator ownership into focused
  files.
- Acceptance: foreground/background, resize, reduced/native quality, 30/60
  FPS, and ScrollView visibility smoke tests match PQ-100.
- Depends: PQ-100.

### PQ-106 — Extract shared GPU types

- Move every CPU/MSL shared structure to a dedicated contract file mirrored by
  MSL headers or generated layout metadata.
- Add size, stride, alignment, offset, enum-value, and vertex-format tests.
- Acceptance: test output records layouts for arm64 and simulator; mismatch
  fails before pipeline execution.
- Depends: PQ-101, PQ-105.

### PQ-107 — Extract pipeline library

- Centralize function lookup, descriptors, blend state, vertex descriptors,
  reflection checks, binary archive strategy, and detailed errors.
- Acceptance: all existing pipelines build once per device/format key; missing
  functions or reflection mismatches are test failures with function names.
- Depends: PQ-105, PQ-106.

### PQ-108 — Extract frame resources

- Centralize feedback, transition, waveform, spectrum, history,
  pixel-equation, shape, staging, and readback resources.
- Document resize, invalidation, memory-warning, background, and deinit rules.
- Acceptance: allocation counters prove no size-stable frame recreates textures
  or buffers; resize tests release superseded resources after GPU completion.
- Depends: PQ-105, PQ-106.

### PQ-109 — Extract texture repository

- Move texture decode/load/cache and sampler creation out of the render loop.
- Preserve current imported texture behavior as a baseline while adding explicit
  async readiness and failure states.
- Acceptance: no file I/O or image decode occurs on a render callback in
  instrumented tests.
- Depends: PQ-104, PQ-108.

### PQ-110 — Extract pass encoders

- Split feedback/warp, primitives, waveform, shape, effects, transition, and
  present encoding behind a render-graph interface.
- Acceptance: logical pass order can be dumped and compared with PQ-100;
  encoder creation failure propagates a typed error.
- Depends: PQ-107, PQ-108.

### PQ-111 — Introduce frame-resource ring

- Create bounded per-frame slots for uniform, vertex, index, argument, and
  staging data; enforce completion before reuse.
- Acceptance: Metal API validation and thread sanitizer runs show no reuse race;
  normal rendering contains no `waitUntilCompleted`.
- Depends: PQ-108, PQ-110.

### PQ-112 — Remove per-frame Swift allocations from existing scaffold

- Replace temporary pixel-equation and waveform arrays with reusable storage or
  direct writes into the active frame slot. Reuse shape geometry storage and
  history buffers.
- Acceptance: an Allocations trace of a stable simple preset shows zero
  renderer-owned heap allocations after warm-up, excluding documented system
  framework activity.
- Depends: PQ-111.

### PQ-113 — Add renderer test seam

- Define an off-screen target abstraction that accepts a frame plan, encodes
  into textures, optionally readbacks after completion, and does not require a
  drawable.
- Acceptance: one frame renders in `ProjectMDMetalTests`; repeated frames have
  stable resource counts and deterministic output.
- Depends: PQ-107 through PQ-112.

### PQ-114 — Rename preview ownership

- Rename `MetalPreviewRenderer` only after the split proves it is the sole
  production backend; use `ProjectMDMetalRenderer` and remove “preview” claims
  from current diagnostics.
- Acceptance: no disconnected renderer remains and docs distinguish subset
  compatibility from backend identity.
- Depends: PQ-100 through PQ-113.

### PQ-115 — Phase-1 gate

- Acceptance: all cutover behavior remains green, source ownership matches the
  target architecture, pure semantic tests run without Metal, Metal tests run
  off-screen, no stable-frame renderer allocations remain, and API validation
  is clean.
- Depends: PQ-100 through PQ-114.
- Unblocks: full semantic and render implementation.

## 9. Phase PQ-2 — Pinned projectM semantic core

Purpose: reproduce projectM parsing, evaluation order, persistent state, and
geometry inputs independently from Metal.

### PQ-200 — Choose and document upstream-reuse boundary

- Prototype compiling the minimum non-OpenGL projectM files for parser,
  projectM-Eval contexts, audio, and geometry semantics.
- Compare three options: minimally patch upstream classes behind a neutral
  interface; extract CPU semantic classes with a maintained patch set; or
  reimplement from the compatibility contract using projectM-Eval.
- Score semantic reuse, patch burden, upstream updateability, iOS binary size,
  Objective-C++ boundary complexity, and testability.
- Acceptance: architecture decision record selects one path with prototype
  evidence. The default preference is maximum upstream semantic reuse.
- Depends: PQ-019, PQ-115.

### PQ-201 — Establish vendor patch discipline

- Keep pristine upstream source identifiable. Store modifications as focused
  patches, a fork commit reference, or isolated adapter files; never blend
  unrelated ProjectMD behavior into vendored files.
- Acceptance: a clean checkout can reproduce the patched semantic core, and
  `git diff` against projectM 4.1.7 is reviewable by subsystem.
- Depends: PQ-200.

### PQ-202 — Implement parser result IR

- Represent every scalar with source location, raw value, parsed value,
  default source, alias used, duplicate history, and validation diagnostics.
- Preserve code blocks as ordered source fragments with original line mapping.
- Acceptance: round-trip snapshots cover all PM47 parser requirements and
  malformed inputs without a Metal device.
- Depends: PQ-004, PQ-200.

### PQ-203 — Match preset defaults and aliases

- Port projectM 4.1.7 defaults for gamma, echo, decay, wave, warp, geometry,
  borders, motion vectors, blur, versions, colors, and flags.
- Test canonical and historical aliases, case behavior, numeric parsing, and
  absent keys.
- Acceptance: exact scalar comparison passes every isolated parser fixture.
- Depends: PQ-202.

### PQ-204 — Match code-block assembly

- Preserve section recognition, numeric suffix ordering, comments, line
  continuations, duplicate fragments, and source locations for init,
  per-frame, per-pixel, custom wave, custom shape, warp, and composite blocks.
- Acceptance: assembled source hashes and line maps match the reference runner.
- Depends: PQ-202.

### PQ-205 — Define expression context registry

- Enumerate variable names, mutability, initialization, type, lifetime, and
  copy direction for every expression context.
- Include time/frame/fps/progress, audio and attenuated audio, mesh coordinates,
  wave sample/value variables, shape instance variables, `q1...q32`,
  `t1...t8`, `reg00...reg99`, and memory functions.
- Acceptance: generated context tables match reference semantic exports.
- Depends: PQ-003, PQ-004.

### PQ-206 — Converge on projectM-Eval

- Move production expression execution to projectM-Eval or a proven identical
  upstream adapter. Keep the Swift parser only as temporary test scaffolding,
  then remove it from production.
- Acceptance: operator/function/error tests and reference differential cases
  pass; there is one production evaluator.
- Depends: PQ-200, PQ-205.

### PQ-207 — Implement memory semantics

- Match local/global memory allocation, index conversion, out-of-range
  behavior, reset rules, sharing among contexts, and host synchronization.
- Do not retain the current arbitrary 4,096-element/value-clamp behavior unless
  the reference proves it.
- Acceptance: deterministic read/write programs match reference state across
  presets, frames, slots, and transitions; memory remains bounded by an
  approved safety policy documented as a discrepancy if different.
- Depends: PQ-206.

### PQ-208 — Implement global register semantics

- Match `reg00...reg99` initialization, sharing, mutation order, and transition
  interaction.
- Acceptance: cross-context register fixtures match every exported frame.
- Depends: PQ-205 through PQ-207.

### PQ-209 — Implement q-variable semantics

- Match init-to-frame state, frame-to-per-pixel/wave propagation, outgoing/
  incoming transition isolation, and preset reset.
- Acceptance: `q1...q32` traces are exact for deterministic fixtures.
- Depends: PQ-205 through PQ-208.

### PQ-210 — Implement t-variable semantics

- Match four wave slots and four shape slots independently, including init
  capture and per-frame/per-point/per-instance propagation.
- Acceptance: `t1...t8` fixture traces match for all eight slot contexts.
- Depends: PQ-205 through PQ-209.

### PQ-211 — Implement preset per-frame evaluation

- Match variable loading, init execution, per-frame execution, read/write
  fields, NaN handling, clamping performed by the reference, and save-back
  order.
- Acceptance: scalar and state dumps match at first frame, steady frames,
  discontinuous delta, and preset reset.
- Depends: PQ-203 through PQ-210.

### PQ-212 — Implement per-pixel/per-vertex evaluation

- Match mesh coordinate derivation, aspect values, radius/angle sign, field
  initialization, serial execution order, register/memory side effects, and UV
  generation inputs.
- Acceptance: complete mesh state matches at multiple grid sizes, aspect
  ratios, and expressions with side effects.
- Depends: PQ-211.

### PQ-213 — Implement custom-wave contexts

- Support all four slots, init, per-frame, and per-point programs; samples,
  separation, spectrum/PCM selection, scaling, smoothing, dots, thickness,
  additive mode, colors, positions, q/t/register/memory behavior, and source
  order.
- Acceptance: per-slot scalar and vertex dumps match reference fixtures.
- Depends: PQ-210, PQ-211, PQ-308.

### PQ-214 — Implement custom-shape contexts

- Support all four slots, init and per-instance programs; enabled, sides,
  instances, position, radius, angle, primary/secondary/border colors,
  textured/additive/thick flags, texture angle/zoom/name, and state semantics.
- Remove the current two-slot limitation.
- Acceptance: per-instance plans and fill/border vertices match reference
  fixtures, including zero/one/large instance counts.
- Depends: PQ-210, PQ-211.

### PQ-215 — Implement built-in waveform math

- Port or reuse all projectM 4.1.7 modes: Circle, XY Oscillation Spiral,
  Centered Spiro, Centered Spiro Volume, Derivative Line, Explosive Hash, Line,
  Double Line, Spectrum Line, MilkDrop2077 Wave 9, Wave X, Wave 11, Skewed,
  Star, Flower, and Lasso.
- Match alpha modulation, color maximization, temporal alignment input,
  sample counts, aspect correction, and wrapping of out-of-range mode values.
- Acceptance: isolated geometry/color fixtures pass every mode.
- Depends: PQ-308, PQ-211.

### PQ-216 — Implement border and darken-center plans

- Match border sizes/colors/alpha and darken-center geometry/order.
- Acceptance: exact geometry and blend-intent snapshots match the reference.
- Depends: PQ-211.

### PQ-217 — Implement motion-vector plans

- Match grid dimensions, offsets, length, color, alpha, first-frame/resize
  suppression, and UV map update behavior.
- Acceptance: semantic and isolated image fixtures pass first, second, and
  resized frames.
- Depends: PQ-211, PQ-212.

### PQ-218 — Implement deterministic texture descriptors

- Parse texture symbols, sampler intent, random groups, blur requests, and
  path context without creating GPU resources.
- Acceptance: descriptor output and seeded random selection match reference.
- Depends: PQ-008, PQ-202 through PQ-211.

### PQ-219 — Implement shader program descriptors

- Preserve warp/composite source, version, kind, line map, standard symbol
  requirements, texture symbols, and blur-level inference.
- Acceptance: reference and ProjectMD descriptor snapshots match before shader
  translation begins.
- Depends: PQ-204, PQ-218.

### PQ-220 — Implement logical transition state

- Maintain outgoing and incoming runtimes independently, capture initial image,
  deterministic progress, duration, transition selection, and completion
  cleanup.
- Acceptance: semantic transition traces match for simple blend and every
  built-in transition at start, quarter, midpoint, three-quarter, completion,
  interruption, and replacement.
- Depends: PQ-008, PQ-211, PQ-218, PQ-219.

### PQ-221 — Serialize frame-plan snapshots

- Implement deterministic serialization for semantic tests with float encoding,
  stable map ordering, resource hashes, and schema version.
- Acceptance: serialize/deserialize identity and reference comparison tools
  cover every frame-plan operation.
- Depends: PQ-211 through PQ-220.

### PQ-222 — Add semantic differential runner

- Run one manifest fixture through reference and ProjectMD semantic cores,
  compare exact fields plus field-specific float tolerances, and emit focused
  diffs.
- Acceptance: seeded known-good cases pass; injected differences identify the
  correct context/field/frame.
- Depends: PQ-003, PQ-221.

### PQ-223 — Add semantic coverage report

- Map PM47 requirements to parser/evaluator/audio/geometry tests and aggregate
  PASS/FAIL/XFAIL/UNSUPPORTED counts by MUST/SHOULD/MAY.
- Acceptance: unknown and skipped requirements fail the report gate.
- Depends: PQ-004, PQ-222.

### PQ-224 — Phase-2 gate

- Acceptance: parser, expression contexts, four waves, four shapes, built-in
  waveform plans, motion vectors, borders, texture/shader descriptors, and
  transition state pass the seed semantic suite without Metal.
- Depends: PQ-200 through PQ-223 and PQ-308.
- Unblocks: final Metal feature closure.

## 10. Phase PQ-3 — projectM-equivalent audio analysis

Purpose: make visual inputs equivalent while preserving the app-owned,
real-time-safe audio boundary.

### PQ-300 — Specify audio ingress contract

- Define supported sample formats, channel layouts, sample rates, conversion
  ownership, maximum callback size, ring capacity, overflow policy, reset,
  discontinuity, underrun, and route-change behavior.
- Acceptance: header-level contract and tests cover mono, stereo, interleaved,
  planar, empty, oversized, and format-change input.
- Depends: PQ-103, PQ-007.

### PQ-301 — Prove SPSC ring correctness

- Replace or formally constrain the current atomics as a true single-producer/
  single-consumer ring. Ensure overrun cannot let producer and consumer race on
  the same sample storage.
- Acceptance: stress, Thread Sanitizer, wraparound, overflow, reset, and long-
  duration tests pass; callback operation count and memory writes are bounded.
- Depends: PQ-300.

### PQ-302 — Move analysis off the callback

- Build a dedicated analyzer consuming copied PCM. The callback publishes only
  samples and minimal atomics.
- Acceptance: audio-thread instrumentation observes no lock, allocation, FFT,
  sort, logging, synchronous dispatch, or renderer call.
- Depends: PQ-301.

### PQ-303 — Reuse or port projectM PCM buffering

- Match input buffer length, copy window, left/right behavior, sample
  conversion, frame-consumption semantics, and discontinuity handling.
- Acceptance: waveform input windows match reference for every PCM fixture and
  frame cadence.
- Depends: PQ-302.

### PQ-304 — Match waveform alignment

- Reuse or port `WaveformAligner` behavior for both channels, including prior-
  frame dependence and reset.
- Acceptance: aligned waveform arrays match reference tolerances across
  impulses, tones, noise, phase offsets, and cadence changes.
- Depends: PQ-303.

### PQ-305 — Match MilkDrop FFT

- Reuse or port `MilkdropFFT` configuration, windowing, bin count, scaling,
  channel separation, and output ordering.
- Acceptance: left/right spectrum arrays match reference numeric tolerances for
  every deterministic audio fixture.
- Depends: PQ-303.

### PQ-306 — Match loudness bands

- Reuse or port bass, middle, treble, and volume calculations, including sample
  rate assumptions and spectrum integration.
- Acceptance: raw values match reference across silence, tones, sweeps, noise,
  music-like input, clipping, and amplitude scaling.
- Depends: PQ-305.

### PQ-307 — Match attenuated values

- Match temporal smoothing for `bass_att`, `mid_att`, `treb_att`, and `vol_att`
  as a function of frame delta and history.
- Acceptance: complete time-series traces match under 30/60 FPS, jittered
  cadence, pause/resume, reset, and audio discontinuity.
- Depends: PQ-306.

### PQ-308 — Define immutable audio snapshot

- Store exact bounded arrays and scalar values required by one frame, with
  sequence number, sample interval, discontinuity flags, sample rate, and
  channel metadata.
- Acceptance: snapshots are immutable, reusable by outgoing/incoming
  transition runtimes, and contain no shared mutable array storage.
- Depends: PQ-304 through PQ-307.

### PQ-309 — Define analyzer/render synchronization

- Decide whether rendering requests one update per frame or consumes the newest
  analyzer snapshot. Preserve projectM's “update once per rendered frame”
  temporal behavior in deterministic and production modes.
- Acceptance: no snapshot is updated twice for one logical frame; dropped or
  delayed display callbacks have documented deterministic behavior.
- Depends: PQ-308.

### PQ-310 — Add audio differential suite

- Compare waveform, aligned waveform, spectrum, raw/attenuated bands, volume,
  reset, and history against reference output.
- Acceptance: all MUST audio requirements pass at supported sample rates and
  frame cadences.
- Depends: PQ-303 through PQ-309.

### PQ-311 — Measure audio callback budget

- Add signposts and an offline callback replay harness. Report p50/p95/p99/max,
  allocation count, lock count, and ring overruns under supported buffer sizes.
- Acceptance: callback time has ratified headroom relative to the smallest
  supported hardware I/O interval and zero forbidden operations.
- Depends: PQ-301, PQ-302.

### PQ-312 — Define audio-to-visual latency markers

- Define stable marker IDs for sample ingress, analyzer snapshot, frame-plan
  consumption, commit, GPU completion, and display presentation. Add a
  deterministic impulse/modulation test that verifies marker ordering and run/
  frame correlation without claiming physical latency.
- Acceptance: synthetic marker sequences are complete and correctly joined;
  PQ-1004 performs the physical distribution measurement and budget ratification.
- Depends: PQ-309.

### PQ-313 — Route-change and interruption tests

- Test sample-rate/channel changes, Bluetooth route changes, phone/audio
  interruption, pause/resume, background/foreground, and media reset.
- Acceptance: analyzer state resets or continues according to contract without
  stale PCM, crash, audio-thread blocking, or runaway visual values.
- Depends: PQ-300 through PQ-309.

### PQ-314 — Remove approximate production bands

- Delete RMS/transient approximations after the equivalent analyzer is active.
  Keep a diagnostic-only synthetic source only if labeled and isolated.
- Acceptance: production frame plans receive only projectM-equivalent audio
  snapshots; no duplicate analyzer path remains.
- Depends: PQ-310, PQ-311.

### PQ-315 — Phase-3 gate

- Acceptance: deterministic audio differential suite passes, callback safety is
  proven, and route/lifecycle tests are green.
- Depends: PQ-300 through PQ-314.
- Unblocks: PQ-213, PQ-215, physical latency qualification.

## 11. Phase PQ-4 — Faithful Metal render graph and resource model

Purpose: implement the pinned projectM pass graph using explicit Metal
resources and state, independent of individual preset names.

### PQ-399 — Freeze provisional Metal format contract

- Select conservative widely supported SDR feedback/intermediate formats and
  explicit color/orientation rules solely to unblock faithful implementation.
- Mark the selection provisional and prohibit format-specific optimizations.
- Acceptance: formats are supported on the minimum planned GPU-family class,
  pass ABI/resource tests, and have isolated conversion fixtures. PQ-414 later
  ratifies or replaces them using visual and performance evidence.
- Depends: PQ-009, PQ-113.

### PQ-400 — Define render-operation vocabulary

- Create typed operations for orientation copy, motion-vector update, warp,
  blur, primitive draw, border, darken-center, composite, filter, transition,
  feedback swap, readback, and present.
- Every operation records input/output resource roles, load/store actions,
  blend intent, sampler intent, viewport, shader/pipeline ID, and debug label.
- Acceptance: a serialized ProjectMD graph can be compared operation-by-
  operation with the logical reference pass list from PQ-002.
- Depends: PQ-110, PQ-221.

### PQ-401 — Implement feedback surface ownership

- Allocate two logical preset feedback surfaces with stable previous/current
  roles rather than relying on incidental array indices.
- Track first-frame initialization, resize, initial transition image, clear
  value, format, usage flags, and swap only after successful completion.
- Acceptance: tests prove no pass samples its active render target, failed
  frames do not corrupt role state, and first/second/resize frames match the
  reference sequence.
- Depends: PQ-108, PQ-400.

### PQ-402 — Normalize orientation explicitly

- Map every upstream vertical flip to a named operation or proven coordinate
  convention. Document source origins for decoded textures, generated textures,
  feedback, blur, readback, and drawables.
- Acceptance: asymmetric quadrant/numbered-corner fixtures pass through each
  isolated copy, warp, shape texture, composite, transition, and present path.
- Depends: PQ-400, PQ-401.

### PQ-403 — Implement warp mesh topology

- Match projectM grid dimension rules, aspect-dependent static values,
  quadrant index ordering, seam handling, UV generation, decay vertex color,
  and per-vertex fields.
- Use reusable buffers sized by approved grid limits. Evaluate CPU semantics
  first; a GPU evaluator is allowed only after exact semantic equivalence.
- Acceptance: vertex/index dumps and grid images match at portrait, landscape,
  square, odd, even, low, and high mesh sizes.
- Depends: PQ-212, PQ-400 through PQ-402.

### PQ-404 — Implement default warp shader

- Port zoom, zoom exponent, rotation about center, translation, stretch,
  animated warp factors, aspect correction, decay, and wrap/clamp sampling.
- Preserve arithmetic ordering/precision where it materially affects feedback.
- Acceptance: isolated parameter sweeps and multi-frame feedback captures pass
  semantic and visual comparison.
- Depends: PQ-399, PQ-403.

### PQ-405 — Implement motion-vector UV path

- Encode motion vectors into the UV resource at the same logical point as the
  reference, suppress on first frame/resize, and consume in warp.
- Match clear/load behavior, coordinate representation, filtering, and
  propagation.
- Acceptance: isolated vector direction, magnitude, grid, and feedback fixtures
  pass at first/second/steady/resize frames.
- Depends: PQ-217, PQ-401 through PQ-404.

### PQ-406 — Implement blur resource graph

- Create up to three requested blur levels with six reusable horizontal/
  vertical intermediates, reference dimensions, weight constants, scale/bias
  chain, edge darkening, orientation, and sampler behavior.
- Allocate only requested levels and retain them across frames while size and
  format remain stable.
- Acceptance: each level, min/max range, edge-darken value, combination, and
  resize fixture passes; no frame-time allocation occurs after warm-up.
- Depends: PQ-399, PQ-401, PQ-402.

### PQ-407 — Implement primitive render-state catalog

- Define canonical normal-alpha, additive, replace, line, dot, and thick-line
  pipeline states matching projectM blend factors and alpha conventions.
- Validate color write masks, sample count, pixel format, primitive topology,
  and vertex layout through pipeline reflection.
- Acceptance: tiny overlap fixtures produce approved channel values for every
  blend state and fail if a descriptor changes.
- Depends: PQ-106, PQ-107, PQ-399.

### PQ-408 — Implement ordered primitive encoding

- Consume custom shape 0...3, custom wave 0...3, built-in waveform,
  darken-center, and border operations in exact order.
- Preserve per-operation blend changes without leaking state between encoders
  or draw calls.
- Acceptance: colored-overlap order fixtures and graph dumps match reference.
- Depends: PQ-400, PQ-407, PQ-501, PQ-505, PQ-509 through PQ-512.

### PQ-409 — Implement final-composite mesh

- Match projectM composite grid dimensions, squish-to-center transform,
  half-texel offsets, radius/angle calculations, seam fix-ups, hue random
  offsets, color interpolation, and index order.
- Acceptance: semantic mesh dump and diagnostic UV/color images match the
  reference at multiple viewport sizes.
- Depends: PQ-008, PQ-399, PQ-402.

### PQ-410 — Implement legacy video echo

- Match echo zoom, alpha, orientation modes, sampling, blend, and interaction
  with gamma/random hue and feedback orientation when no composite shader is
  active.
- Acceptance: all orientation modes and alpha/zoom boundaries pass isolated and
  multi-frame tests.
- Depends: PQ-401, PQ-402, PQ-409.

### PQ-411 — Implement old-style filters

- Match brighten, darken, solarize, invert, and their reference order and
  combinations. Confirm whether flags are mutually exclusive or composable in
  projectM 4.1.7.
- Acceptance: exact color-ramp fixtures plus representative feedback sequences
  pass for every reachable combination.
- Depends: PQ-409, PQ-410.

### PQ-412 — Implement drawable presentation

- Encode final output into the drawable with explicit scaling, color
  conversion, orientation, load/store, and presentation timing.
- Handle missing drawable/render-pass descriptor as a skipped presentation,
  not a corrupted feedback swap.
- Acceptance: off-screen output and drawable screenshots agree within the
  calibrated presentation tolerance; visibility gaps do not inflate logical
  frame state incorrectly.
- Depends: PQ-399, PQ-401, PQ-402.

### PQ-413 — Implement transition render graph

- Keep outgoing/incoming feedback and runtime resources alive for the full
  transition, then combine through the selected transition operation.
- Avoid sharing mutable q/register/memory/audio-update state between presets.
- Release outgoing resources only after GPU completion of the final transition
  frame.
- Acceptance: resource lifetime, graph order, semantic progress, and image
  captures pass at required checkpoints and interruption cases.
- Depends: PQ-220, PQ-401, PQ-412.

### PQ-414 — Ratify formats and precision

- Compare candidate feedback/intermediate formats using reference fixtures,
  long decay sequences, dark gradients, additive waves, blur, shader math,
  memory bandwidth, resource size, and device support.
- Decide SDR color space, feedback format, blur formats, motion-vector format,
  waveform/geometry precision, and readback format by device tier.
- Acceptance: an architecture decision records visual error and measured cost;
  chosen formats pass low-end device availability checks.
- Depends: PQ-009, PQ-113, PQ-404, PQ-406, PQ-409.

### PQ-415 — Add Metal validation matrix

- Run API validation, shader validation, uninitialized-resource checks,
  enhanced command-buffer errors, pipeline reflection assertions, and GPU
  capture on isolated and combined fixtures.
- Acceptance: zero warnings/errors for accepted fixtures; test intentionally
  catches an injected out-of-bounds/binding mismatch before removal.
- Depends: PQ-107 through PQ-113, PQ-400 through PQ-414.

### PQ-416 — Handle lifecycle and memory pressure

- Define exact behavior for foreground/background, drawable unavailability,
  view resize, quality change, app memory warning, device loss/unavailability,
  interruption, and renderer teardown.
- Preserve semantic runtime where appropriate while safely releasing
  recreatable GPU resources.
- Acceptance: automated lifecycle sequences show no stale resource use,
  deadlock, unbounded allocation, invalid frame-plan reuse, or preset reset not
  required by the contract.
- Depends: PQ-105, PQ-108, PQ-111, PQ-401 through PQ-414.

### PQ-417 — Add GPU completion and error telemetry

- Record commit, schedule, GPU start, GPU end, completion, status, error,
  logical operations, frame slot, and presented frame ID from completion
  handlers.
- Never mutate UI-observable state directly from a Metal completion callback;
  publish bounded aggregates.
- Acceptance: injected command failure is attributed to the frame/operations;
  stable runs produce p50/p95/p99 GPU and queue-delay summaries.
- Depends: PQ-111, PQ-400.

### PQ-418 — Phase-4 gate

- Acceptance: default warp, feedback, motion vectors, blur, primitive order,
  final composite, echo, filters, transitions, and presentation pass isolated
  Metal tests with clean validation and stable resource counts.
- Depends: PQ-399 through PQ-417, PQ-516, PQ-640.
- Unblocks: corpus visual closure and performance baselines.

## 12. Phase PQ-5 — Waves, shapes, fixed effects, and geometry parity

Purpose: render every non-custom-shader primitive emitted by the semantic core.

### PQ-500 — Define reusable primitive vertex contract

- Support position, primary/secondary color, UV, point/line metadata, and any
  instance data required by waves/shapes/borders.
- Use explicit fixed-width fields and validated Swift/C++/MSL layouts.
- Acceptance: ABI tests pass on simulator and arm64 device; no implicit Swift
  padding is assumed.
- Depends: PQ-106, PQ-407.

### PQ-501 — Render built-in waveform lines

- Consume exact semantic-core vertices/colors and match line strip topology,
  clipping, aspect behavior, alpha, additive/normal blend, and color
  maximization.
- Acceptance: all 16 waveform-mode isolated fixtures pass in normal line mode.
- Depends: PQ-215, PQ-500.

### PQ-502 — Render waveform dots

- Match point size, sample count, clipping, alpha, and additive behavior.
- If Metal point rasterization differs materially, implement reference-sized
  quads with a documented equivalence test.
- Acceptance: dot density/size and overlap fixtures pass on at least two GPU
  families.
- Depends: PQ-501.

### PQ-503 — Render thick waveforms

- Reproduce projectM's thick-line behavior, including device-independent
  apparent thickness and edge treatment.
- Do not depend on unsupported wide-line API behavior; expand geometry if
  required.
- Acceptance: horizontal, vertical, diagonal, curved, clipped, and high-DPI
  fixtures pass at reduced/native drawable quality.
- Depends: PQ-501.

### PQ-504 — Match waveform smoothing

- Port projectM's better-than-linear smoothing and point expansion exactly for
  built-in/custom waves where used.
- Acceptance: output point arrays match reference before rasterization, and
  images pass for smoothing boundaries.
- Depends: PQ-213, PQ-215.

### PQ-505 — Render four custom waves

- Draw slots 0...3 with independent PCM/spectrum source, sample count,
  separation, scaling, smoothing, x/y, RGBA, dots/lines, thickness, additive
  mode, and per-point evaluated geometry.
- Acceptance: every slot passes alone and in overlapping source order; disabled
  slots issue no draw or resource upload.
- Depends: PQ-213, PQ-500 through PQ-504.

### PQ-506 — Build shape fill geometry

- Match side-count normalization, center vertex, radial vertices, closing
  vertex, angle convention, aspect correction, primary/secondary color
  interpolation, and per-instance values.
- Acceptance: CPU vertex snapshots and fill images pass for triangles through
  approved maximum sides, multiple angles/aspects, and alpha boundaries.
- Depends: PQ-214, PQ-500.

### PQ-507 — Build shape border geometry

- Match border point order, closure, RGBA, thin/thick outline, clipping, and
  blend mode.
- Acceptance: borders align with fills across side counts, sizes, rotations,
  and native/reduced quality.
- Depends: PQ-506.

### PQ-508 — Render textured shapes

- Match texture lookup, UV generation, `tex_ang`, `tex_zoom`, origin, sampler,
  wrap/clamp, alpha, primary/secondary color modulation, and additive behavior.
- Acceptance: asymmetric numbered texture fixtures pass every transform and
  blend combination.
- Depends: PQ-506, PQ-620 through PQ-624.

### PQ-509 — Render four shape slots and instances

- Support slots 0...3 and bounded reference-valid instance counts without the
  current two-slot limit or fixture-specific routing.
- Batch only adjacent draws with identical state; preserve source and instance
  ordering.
- Acceptance: semantic draw count, vertex count, order, and images pass; extreme
  valid instances remain within ratified memory/time budgets.
- Depends: PQ-214, PQ-506 through PQ-508.

### PQ-510 — Render inner and outer borders

- Match size interpretation, position, colors, alpha, ordering, and blend.
- Acceptance: isolated and overlap fixtures pass at odd/even viewport sizes and
  both quality modes.
- Depends: PQ-216, PQ-500.

### PQ-511 — Render darken-center

- Match upstream geometry, gradient/color, blend, and position in the graph.
- Acceptance: isolated image and overlap-order fixtures pass.
- Depends: PQ-216, PQ-500.

### PQ-512 — Render visible motion-vector field

- Match point/line representation, color, alpha, length, grid, and offset for
  the user-visible field in addition to the UV propagation resource.
- Acceptance: isolated geometry/image fixtures pass and first-frame suppression
  matches reference.
- Depends: PQ-217, PQ-405, PQ-500.

### PQ-513 — Render red/blue stereo effect

- Determine exact projectM 4.1.7 behavior and ordering from isolated reference
  captures, then implement it without relying on color-channel assumptions.
- Acceptance: left/right displacement/channel fixtures pass; unsupported
  upstream behavior is recorded rather than approximated.
- Depends: PQ-004, PQ-400, PQ-414.

### PQ-514 — Match alpha and color edge cases

- Test negative, zero, one, and over-one values; NaN/Inf; maximize-wave-color;
  additive saturation; premultiplication; and color-space conversion.
- Acceptance: semantic sanitization and pixel output match reference or an
  approved safety discrepancy.
- Depends: PQ-407, PQ-414, PQ-501 through PQ-513.

### PQ-515 — Primitive combination suite

- Create paired and dense fixtures combining shapes, waves, borders, motion
  vectors, blur, echo, filters, and feedback to expose state/order leakage.
- Acceptance: graph and image comparisons pass; running one fixture after
  another produces the same output as a fresh process.
- Depends: PQ-501 through PQ-514, PQ-406, PQ-410, PQ-411.

### PQ-516 — Phase-5 gate

- Acceptance: all built-in waveform modes, four custom waves, four custom
  shapes, textured/untextured fills, borders, darken-center, motion vectors,
  stereo effect, and combinations pass semantic and Metal tests.
- Depends: PQ-500 through PQ-515.
- Unblocks: full seed visual suite.

## 13. Phase PQ-6 — Shader translation, textures, blur symbols, and transitions

Purpose: close the largest compatibility boundary: arbitrary accepted warp and
composite shader programs and their resource semantics.

### PQ-600 — Inventory shader language from the corpus

- Tokenize all warp/composite source blocks and report operators, scalar/vector
  types, declarations, control flow, functions, swizzles, constructors,
  matrices, sampler symbols, preprocessor-like patterns, comments, and invalid
  constructs by PS version.
- Acceptance: every source block receives a parse-inventory verdict and unknown
  token list; frequencies drive implementation priority.
- Depends: PQ-014, PQ-204, PQ-219.

### PQ-601 — Pin projectM shader preprocessing

- Document source concatenation, comments, line behavior, headers, aliases,
  default bodies, shader kind differences, version rules, and texture symbol
  discovery performed by projectM 4.1.7.
- Acceptance: normalized source and symbol tables match reference exports.
- Depends: PQ-003, PQ-600.

### PQ-602 — Define typed shader IR

- Represent source spans, scalar/vector/matrix types, lvalues, swizzles,
  constructors, unary/binary/ternary operations, declarations, assignment,
  blocks, conditionals, loops if accepted, function calls, returns, sampler
  reads, and intrinsic semantics.
- Acceptance: IR schema round-trips normalized fixture ASTs and rejects
  unsupported constructs with source locations.
- Depends: PQ-600, PQ-601.

### PQ-603 — Implement lexer

- Preserve source offsets/lines, comments, numeric forms, identifiers,
  punctuation, operators, and version-specific tokens with bounded input.
- Acceptance: corpus tokenization has zero unknown tokens for accepted syntax;
  malformed fixtures produce finite diagnostics.
- Depends: PQ-600.

### PQ-604 — Implement parser and type checker

- Parse accepted grammar into typed IR, resolve scopes/overloads, validate
  swizzles and assignments, and apply reference-compatible coercions.
- Acceptance: isolated grammar tests and corpus parse coverage meet the
  ratified MUST threshold with every failure categorized.
- Depends: PQ-602, PQ-603.

### PQ-605 — Implement standard variable bindings

- Map time, frame, fps, aspect, audio, q/register values, mesh UV/radius/angle,
  hue values, texture sizes, and shader constants to versioned Metal binding
  layouts.
- Acceptance: reflection confirms every required symbol has the expected type,
  slot, and stage; isolated variable-color fixtures pass.
- Depends: PQ-205, PQ-602, PQ-604.

### PQ-606 — Implement intrinsic compatibility

- Map arithmetic, trig, comparison, selection, vector, normalization, dot,
  cross if used, interpolation, fractional, clamp/saturate, derivative or other
  corpus intrinsics with projectM-compatible edge behavior.
- Acceptance: shader unit fixtures encode results into pixels/buffers and match
  reference tolerances over boundary/random inputs.
- Depends: PQ-604.

### PQ-607 — Implement sampler and texture functions

- Map `sampler_main`, explicit textures, random textures, built-in noise,
  blur1/2/3, texture-size metadata, wrap/clamp, filter intent, and coordinate
  conventions.
- Acceptance: numbered/asymmetric texture fixtures and blur-symbol fixtures
  pass every shader kind and sampler mode.
- Depends: PQ-218, PQ-602, PQ-620 through PQ-624.

### PQ-608 — Implement warp-shader emission

- Emit MSL for warp bodies with the correct entry contract, mesh inputs,
  standard uniforms, texture bindings, return semantics, and source maps.
- Acceptance: default, isolated-symbol, and representative real warp shaders
  compile and pass reference captures.
- Depends: PQ-604 through PQ-607, PQ-403.

### PQ-609 — Implement composite-shader emission

- Emit MSL for composite bodies with composite mesh inputs, hue/random values,
  standard uniforms, main/blur/noise/resource bindings, and return semantics.
- Acceptance: default, isolated-symbol, and representative real composite
  shaders compile and pass reference captures.
- Depends: PQ-604 through PQ-607, PQ-409.

### PQ-610 — Preserve source mapping and diagnostics

- Map lexer/parser/type/emitter/Metal compiler errors back to original preset
  file, block, and line; include unsupported symbol and generated-source
  context without dumping huge sources into logs.
- Acceptance: injected failures identify the correct original line and stage;
  UI receives a concise actionable summary.
- Depends: PQ-603 through PQ-609.

### PQ-611 — Validate generated binding reflection

- Use pipeline reflection in tests to verify buffer, texture, sampler, type,
  stage, and access contracts before rendering.
- Acceptance: deliberately altered binding layouts fail with a targeted report.
- Depends: PQ-605, PQ-608, PQ-609.

### PQ-612 — Implement bounded compilation service

- Compile off the render/audio callbacks with concurrency and source-size
  limits, cancellation, timeout/watchdog policy, duplicate coalescing, and
  explicit ready/failed states.
- Preserve current preset output until a newly requested preset is ready or
  show an explicit loading state; never stall audio.
- Acceptance: compile storms and malformed shaders remain bounded; first-frame
  latency and queue depth are measured.
- Depends: PQ-608 through PQ-611.

### PQ-613 — Implement persistent shader cache

- Key by source, translator/binding versions, device family, formats, Metal
  language version, and compile options. Use atomic writes and validation.
- Acceptance: cold/warm cache tests prove correctness, invalidation, corruption
  recovery, bounded disk size, and no cross-device misuse.
- Depends: PQ-612.

### PQ-614 — Add shader security/resource limits

- Bound source length, token count, AST depth/node count, loop behavior,
  generated code size, texture count, function count, compile concurrency,
  cache size, and diagnostic size.
- Acceptance: adversarial fixtures terminate within budgets without crash,
  unbounded memory, path escape, or UI/audio starvation.
- Depends: PQ-013, PQ-603 through PQ-613.

### PQ-615 — Add shader differential suite

- Cover individual syntax/intrinsics, version behavior, warp/composite bindings,
  texture symbols, errors, and representative real programs.
- Compare compile verdict, semantic probes, and rendered output.
- Acceptance: every MUST shader requirement has PASS evidence; known gaps are
  XFAIL with discrepancy IDs.
- Depends: PQ-608 through PQ-614.

### PQ-616 — Run full shader corpus compile sweep

- Translate and compile every accepted warp and composite block on each
  supported GPU-family class or representative compilation target.
- Record parse, type, emission, Metal compile, reflection, cache, and time.
- Acceptance: 100% of accepted MUST programs compile; failures are policy-
  categorized with no unknown bucket.
- Depends: PQ-016, PQ-615.

### PQ-620 — Implement texture path resolver

- Match preset-relative and configured search roots, extension inference, case
  behavior, path normalization, duplicate resolution, and safe root
  containment.
- Acceptance: reference descriptor/path fixtures pass on case-sensitive and
  case-insensitive test layouts; traversal attempts fail safely.
- Depends: PQ-109, PQ-218, PQ-012.

### PQ-621 — Implement image decode and upload

- Define supported formats, alpha handling, color profile behavior,
  orientation metadata, mipmap policy, maximum dimensions/bytes, and staged
  Metal upload.
- Acceptance: image matrix fixtures produce approved pixels and metadata;
  malformed/oversized images fail without memory spikes.
- Depends: PQ-620.

### PQ-622 — Implement built-in noise resources

- Reproduce projectM noise texture dimensions, format, content/seed, sampler,
  and symbol names. Record asset provenance.
- Acceptance: bytes or deterministic generation and shader samples match the
  reference contract.
- Depends: PQ-008, PQ-621.

### PQ-623 — Implement random texture groups

- Match group discovery, ordering, seeded choice, persistence across warp/
  composite stages, and transition preset isolation.
- Acceptance: selected resource IDs and output match reference over a seed
  matrix.
- Depends: PQ-008, PQ-620 through PQ-622.

### PQ-624 — Implement sampler cache

- Cache wrap/clamp and filter descriptors by value; do not create samplers per
  frame or texture.
- Acceptance: descriptor tests pass and stable rendering creates no new
  samplers after warm-up.
- Depends: PQ-620.

### PQ-625 — Implement texture residency budget

- Track decoded bytes, GPU allocated size, last use, preset/transition pins,
  and eviction. Set per-device-tier budgets from measured headroom.
- Use a conservative temporary cap derived from tracked resource sizes to keep
  implementation bounded; PQ-1003 later ratifies per-device memory budgets.
- Acceptance: stress tests show bounded memory, deterministic reloading, and no
  eviction of in-flight resources.
- Depends: PQ-621 through PQ-624.

### PQ-630 — Port simple-blend transition

- Match progress curve, outgoing/incoming sampling, alpha/color behavior,
  initial image, and completion semantics.
- Acceptance: checkpoint images and state pass at start/quarter/mid/three-
  quarter/end.
- Depends: PQ-220, PQ-413, PQ-607.

### PQ-631 — Port circle transition

- Match mask center/radius/softness/direction and coordinate convention.
- Acceptance: isolated mask and full transition captures pass.
- Depends: PQ-630.

### PQ-632 — Port sweep transition

- Match sweep direction, edge, timing, aspect, and blending.
- Acceptance: isolated mask and full transition captures pass.
- Depends: PQ-630.

### PQ-633 — Port warp transition

- Match distortion field, timing, sampling, and outgoing/incoming use.
- Acceptance: temporal capture sequence passes.
- Depends: PQ-630.

### PQ-634 — Port plasma transition

- Match procedural mask/color math, seed/time, and blend semantics.
- Acceptance: deterministic temporal sequence passes.
- Depends: PQ-630.

### PQ-635 — Port zoom-blur transition

- Match sample pattern, zoom curve, blur strength, edge sampling, and blend.
- Acceptance: quality and temporal fixtures pass within calibrated tolerance.
- Depends: PQ-630.

### PQ-636 — Transition interruption and lifecycle

- Handle selecting another preset mid-transition, app background/foreground,
  resize, memory warning, shader failure, and texture delay without leaking or
  sharing state.
- Acceptance: state graph, resource lifetime, and output tests pass every
  interruption sequence.
- Depends: PQ-630 through PQ-635, PQ-416.

### PQ-640 — Phase-6 gate

- Acceptance: accepted shader corpus compiles with no unknown failures;
  texture/noise/random/blur bindings pass; all built-in transitions pass; cache
  and resource limits are bounded; diagnostics are source-located.
- Depends: PQ-600 through PQ-636.
- Unblocks: full visual corpus closure.

## 14. Phase PQ-7 — Automated conformance, visual regression, and corpus closure

Purpose: turn parity into a repeatable verdict rather than expert impression.

### PQ-700 — Implement conformance runner

- Load one or more manifest cases, invoke reference and ProjectMD semantic/
  render paths, collect artifacts, compare, and emit structured verdicts.
- Support local reference generation, previously approved reference artifacts,
  simulator Metal, and physical-device subsets.
- Acceptance: injected parser, geometry, shader, resource, and image differences
  produce the expected requirement-level failures.
- Depends: PQ-017, PQ-222, PQ-418, PQ-516, PQ-640.

### PQ-701 — Implement comparator stack

- Exact compare for enums, integers, IDs, pass order, shader compile verdicts,
  and resource hashes.
- Field-specific absolute/relative/ULP tolerances for floats and arrays.
- Geometry compare with vertex/index correspondence and topology checks.
- Image compare with exact pixels where deterministic, per-channel error,
  perceptual color difference, structural metric, edge metric, alpha mask, and
  temporal motion metric.
- Acceptance: calibrated self-runs pass and seeded semantic/visual regressions
  fail without excessive false positives.
- Depends: PQ-009, PQ-700.

### PQ-702 — Define visual masks and regions

- Allow only source-controlled masks for known nondeterministic or excluded UI
  regions. Masks must not cover primary visual content or grow automatically.
- Acceptance: every mask has rationale, owner, requirement links, area
  percentage, and review date; CI flags mask growth.
- Depends: PQ-701.

### PQ-703 — Implement temporal comparison

- Compare selected frame sequences, feedback evolution, transition progress,
  motion direction, and frame-to-frame energy rather than isolated stills only.
- Acceptance: frozen, reversed, phase-shifted, and wrong-transition sequences
  fail known test injections.
- Depends: PQ-701.

### PQ-704 — Add parser/evaluator requirement tests

- Create table-driven tests for every PM47 parser and expression requirement,
  including errors and persistence.
- Acceptance: MUST coverage is 100%; SHOULD coverage is at least 95% with all
  remainder XFAIL and owned.
- Depends: PQ-223, PQ-700.

### PQ-705 — Add audio requirement tests

- Integrate PQ-310 outputs into the compliance matrix and visual fixture runs.
- Acceptance: all accepted sample formats/rates/cadences pass numeric and
  audio-reactive visual cases.
- Depends: PQ-315, PQ-700.

### PQ-706 — Add render-graph requirement tests

- Verify operation order, resources, blend/sampler states, formats, first-frame,
  resize, feedback swap, and transition lifetimes.
- Acceptance: every graph MUST has exact structured evidence.
- Depends: PQ-418, PQ-700.

### PQ-707 — Add feature-isolation visual suite

- Run one or more minimal fixtures for every waveform mode, custom wave/shape
  option, effect, blur level, texture mode, shader symbol, filter, echo mode,
  transition, and coordinate/color boundary.
- Acceptance: all seed-corpus MUST fixtures pass approved visual thresholds.
- Depends: PQ-516, PQ-640, PQ-701 through PQ-703.

### PQ-708 — Add negative/error suite

- Run malformed/adversarial fixtures and compare error category, source
  location, fallback/abort policy, and resource bounds.
- Acceptance: no crash/hang/validation error/path escape/unbounded work; all
  cases have expected verdicts.
- Depends: PQ-013, PQ-614, PQ-700.

### PQ-709 — Add metamorphic tests

- Verify invariants where exact reference images are insufficient: silence
  remains finite, disabled features issue no draw, identical seed/input repeats,
  resolution scaling preserves normalized geometry, source-order permutation
  changes only order-sensitive features, and color-only changes preserve
  geometry.
- Acceptance: each invariant catches a seeded violation.
- Depends: PQ-700.

### PQ-710 — Add parser/shader fuzzing

- Feed bounded generated/mutated preset and shader inputs to parser/compiler;
  retain minimized crashes, hangs, memory spikes, and diagnostic bugs.
- Differentially run valid minimized cases against the reference when safe.
- Acceptance: scheduled sanitizer run completes its input/time budget with no
  unresolved crash/hang and stores the exact corpus seed.
- Depends: PQ-202, PQ-603, PQ-614.

### PQ-711 — Run seed corpus closure

- Execute all semantic, audio, graph, shader, resource, and visual seed cases.
- Acceptance: every MUST case PASS; no FAIL/unknown; XFAIL count and affected
  compatibility claim explicitly approved before proceeding.
- Depends: PQ-704 through PQ-710.

### PQ-712 — Run all-preset parse/evaluate sweep

- Parse and compile all accepted presets, evaluate bounded deterministic frames,
  and record capability, timing, memory, diagnostics, and semantic verdicts.
- Acceptance: every file has one verdict; no unknown parser keys/compile errors
  in the accepted denominator; no unbounded runtime.
- Depends: PQ-016, PQ-711.

### PQ-713 — Run all-preset shader compile sweep

- Aggregate PQ-616 by preset and device compilation class.
- Acceptance: every accepted shader has PASS; duplicate source cache behavior
  is reported; no unknown failure bucket.
- Depends: PQ-616, PQ-712.

### PQ-714 — Run stratified visual sweep

- Render 100% of high/extreme and rare-feature clusters plus statistically
  justified samples from common low/medium clusters. Expand any failing cluster
  until its boundary is known.
- Acceptance: sampling method, confidence, cluster coverage, and every verdict
  are reported; no cluster relies solely on one fixture.
- Depends: PQ-015, PQ-711 through PQ-713.

### PQ-715 — Run full accepted visual corpus

- Before the full-parity release claim, render every accepted corpus preset at
  required timestamps and deterministic audio. This may be sharded and store
  content-addressed artifacts externally.
- Acceptance: every accepted file PASS; XFAIL/UNSUPPORTED files are outside the
  accepted denominator by an approved policy, not silently omitted.
- Depends: PQ-714 and stable artifact infrastructure.

### PQ-716 — Generate compliance matrix

- Report by requirement category and level: total, tested, passing, failing,
  XFAIL, unsupported, score, corpus impact, and linked artifacts.
- Acceptance: MUST score is 100% for the full-parity claim; SHOULD score is at
  least 95%, with every remainder explicitly approved and non-MUST.
- Depends: PQ-704 through PQ-715.

The generated report must include at least this accounting shape:

| Category | MUST total | MUST tested | MUST pass | SHOULD total | SHOULD tested | SHOULD pass | XFAIL | Unsupported | Unknown |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Parser/defaults | generated | generated | generated | generated | generated | generated | generated | generated | must be 0 |
| Expression/runtime | generated | generated | generated | generated | generated | generated | generated | generated | must be 0 |
| Audio analysis | generated | generated | generated | generated | generated | generated | generated | generated | must be 0 |
| Render graph/primitives | generated | generated | generated | generated | generated | generated | generated | generated | must be 0 |
| Shaders/resources | generated | generated | generated | generated | generated | generated | generated | generated | must be 0 |
| Transitions/lifecycle | generated | generated | generated | generated | generated | generated | generated | generated | must be 0 |

### PQ-717 — Add PR regression gates

- Select fast semantic/shader/Metal seed suites for every PR; schedule broader
  visual and corpus shards nightly; require full suite for release candidates.
- Acceptance: changed requirement/source mapping selects relevant tests, and a
  seeded regression blocks the appropriate gate.
- Depends: PQ-716.

### PQ-718 — Phase-7 gate

- Acceptance: compliance report has no unknowns, all MUST requirements pass,
  full accepted corpus has verdicts, discrepancies are current, and CI
  regression tiers are operational.
- Depends: PQ-700 through PQ-717.
- Unblocks: performance optimization and release qualification.

## 15. Phase PQ-8 — Performance, energy, and thermal instrumentation

Purpose: make every important cost attributable before optimization or device
qualification. Instrumentation must be low-overhead, bounded, and disableable.

### PQ-800 — Define performance run identity

- Every run receives a UUID and records ProjectMD source hash, dirty patch hash,
  app/product hash, fixture manifest hash, device model/identifier class, OS
  build, Xcode/SDK, build configuration, Metal GPU family, drawable format/
  dimensions, target FPS, quality, battery state, low-power state, thermal
  start state, ambient conditions, and timestamps.
- Acceptance: reports reject comparison when required fingerprint fields differ
  without an explicit “comparison dimension” annotation.
- Depends: PQ-000.

### PQ-801 — Add profiling build configuration

- Create `Profiling` configuration derived from optimized Release behavior with
  symbols and line tables retained, Metal source/debug metadata appropriate for
  Instruments, assertions chosen deliberately, and production optimization
  settings otherwise preserved.
- Keep Debug validation builds separate from performance builds because API/
  shader validation changes timing.
- Acceptance: symbols resolve in Time Profiler and Metal tools; behavior and
  conformance match Release; product differences are documented.
- Depends: PQ-101, PQ-107.

### PQ-802 — Define signpost taxonomy

- Add `os_signpost` intervals/events for frame plan, audio snapshot, per-frame
  evaluation, per-pixel evaluation, geometry build, texture readiness, shader
  compile, pipeline creation, command encoding, each logical render pass,
  commit, completion, presentation request, preset switch, transition, resize,
  memory warning, and thermal/adaptive action.
- Use stable category/name strings and numeric IDs that join CPU events to one
  frame/preset/run without logging large payloads.
- Acceptance: Points of Interest aligns with Metal/System/Display tracks in an
  Instruments capture and adds less than the ratified instrumentation overhead.
- Depends: PQ-102, PQ-400.

### PQ-803 — Instrument frame CPU stages

- Record wall and CPU duration for audio snapshot acquisition, semantic frame
  evaluation, mesh generation, wave/shape generation, resource lookup,
  buffer population, encoder creation, each encoder, commit, and main-thread
  publication.
- Aggregate p50/p95/p99/max, count, and total without allocating per frame.
- Acceptance: stage sums and overlaps are explainable against Time Profiler;
  disabled instrumentation does no file I/O or dictionary allocation per frame.
- Depends: PQ-802, PQ-221.

### PQ-804 — Instrument GPU timings

- Read command-buffer GPU start/end times in completion handlers and record
  queue delay, GPU duration, completion status, and operation labels.
- Use Metal counter sampling or performance HUD/trace counters only on supported
  devices and outside normal production by default.
- Acceptance: app aggregates agree directionally with Metal System Trace; zero
  timestamps before completion are never treated as measurements.
- Depends: PQ-417, PQ-802.

### PQ-805 — Instrument display cadence

- Record requested target, MTKView callback time, drawable acquisition, commit,
  presentation request, command completion, display/vsync evidence from
  Instruments, visibility gaps, and app lifecycle.
- Separate callback gaps caused by hidden/background/no drawable from true
  missed visible presentation deadlines.
- Acceptance: an injected CPU/GPU delay creates a detected miss, while
  backgrounding does not inflate visible miss rate.
- Depends: PQ-105, PQ-412, PQ-802.

### PQ-806 — Instrument frame-plan queueing and backpressure

- Record producer/consumer sequence numbers, queue depth, overwritten/skipped
  plans, wait time, and whether renderer uses latest or ordered delivery.
- Acceptance: no unbounded queue exists; overload behavior is deterministic and
  visible in reports.
- Depends: PQ-111, PQ-221, PQ-802.

### PQ-807 — Instrument allocations and resource churn

- Maintain counters for buffers, textures, heaps if used, samplers, pipelines,
  libraries, argument encoders, decoded images, cache entries, staging bytes,
  readbacks, and frame-owned heap allocations.
- Record both logical requested bytes and `allocatedSize` where available.
- Acceptance: counters reconcile with Metal Resource Events/Allocations within
  documented framework overhead; stable scenarios show no unexpected growth.
- Depends: PQ-107 through PQ-112, PQ-621 through PQ-625.

### PQ-808 — Instrument memory footprint

- Sample app footprint/RSS-equivalent available through supported tooling,
  resident/dirty memory from Instruments, GPU resource allocated size, cache
  bytes, and memory-warning events at bounded intervals.
- Avoid private APIs in production. Use test tooling for deeper per-process
  values when required.
- Acceptance: report distinguishes app memory, tracked Metal resources, decoded
  texture cache, shader cache on disk, and unexplained remainder.
- Depends: PQ-807.

### PQ-809 — Instrument audio callback and analyzer

- Record callback interval, duration histogram, frame count, format changes,
  ring occupancy/overrun/underrun, analyzer duration, snapshot age, and reset/
  discontinuity events using callback-safe atomics and deferred aggregation.
- Acceptance: instrumentation itself performs no callback allocation/lock/log;
  offline replay and device trace agree.
- Depends: PQ-311, PQ-802.

### PQ-810 — Instrument shader and texture readiness

- Record cold/warm parse, translation, Metal compile, pipeline creation, disk
  cache, texture resolve, decode, upload, and first-usable-frame durations plus
  cache hit/miss/eviction.
- Acceptance: preset-switch latency decomposes into named stages and repeated
  warm loads show expected cache hits.
- Depends: PQ-612, PQ-613, PQ-620 through PQ-625, PQ-802.

### PQ-811 — Observe thermal state

- Read `ProcessInfo.processInfo.thermalState` at run start and observe thermal
  state change notifications. Record nominal/fair/serious/critical transitions
  with run time, frame, quality, preset, battery, and adaptive action.
- Correlate with Instruments' Thermal State track during qualification.
- Acceptance: test hooks can simulate policy reactions without falsifying the
  recorded real device state; unknown values remain unknown.
- Depends: PQ-102, PQ-802.

### PQ-812 — Observe power and low-power state

- Record battery level/state at bounded intervals, low-power-mode changes,
  display brightness test setting, and whether the device is tethered/charging.
- Production telemetry must not poll excessively; qualification harness may
  collect richer data through Instruments.
- Acceptance: reports reject unplugged-energy comparison if charging state or
  brightness policy differs unexpectedly.
- Depends: PQ-800.

### PQ-813 — Integrate MetricKit across deployment range

- For iOS 17 through iOS 26, use the supported `MXMetricManager` path behind an
  adapter to collect daily CPU, GPU, display, memory, hang, and energy-related
  payloads available to the app.
- Add a future conditional implementation for the newer `MetricManager`
  asynchronous-report API when the deployment/toolchain range includes it;
  do not raise the current iOS 17 deployment target merely for measurement.
- Store payloads in a bounded developer export and strip user-identifying data.
- Acceptance: physical-device test receives or retrieves a test payload where
  the OS permits; absence of daily delivery is reported as NOT MEASURED, not
  PASS.
- Depends: PQ-102, PQ-800.

### PQ-814 — Define performance event schema

- Emit versioned JSONL or Codable records for run start/end, stage summaries,
  frame samples, resource events, hypothesis evaluations, thermal transitions,
  and artifact links.
- Keep raw per-frame output opt-in and bounded; sustained runs may sample raw
  frames while always retaining histograms and anomalies.
- Acceptance: report tool validates schema and refuses mixed incompatible
  versions.
- Depends: PQ-800 through PQ-813.

### PQ-815 — Build performance report generator

- Produce scenario fingerprint, p50/p95/p99/p99.9/max where sample count
  supports it, visible miss rate, FPS distribution, CPU/GPU overlap, frame-plan
  queueing, audio callback stats, memory high-water/slope, cache metrics,
  thermal timeline, energy observations, and anomalies.
- Flag p99.9 as conservative/insufficient when fewer than 1,000 valid samples
  exist.
- Acceptance: seeded synthetic records generate known summaries and gate
  verdicts.
- Depends: PQ-814.

### PQ-816 — Measure instrumentation overhead

- Run identical stable scenarios with instrumentation off, aggregate-only,
  sampled raw frames, signposts, and full validation/trace modes.
- Acceptance: production-default instrumentation overhead is ratified and
  below the noise/budget threshold; heavy modes are explicitly test-only.
- Depends: PQ-801 through PQ-815.

### PQ-817 — Automate Instruments capture

- Provide documented `xctrace` or Xcode workflows for Game Performance, Metal
  System Trace, Time Profiler, Allocations/VM, and Energy diagnostics on the
  selected physical device.
- Game Performance captures must include Points of Interest, System Load,
  thread/system-call/VM traces, Time Profiler, Thermal State, Metal Resource
  Events, Metal Application, GPU, and Display tracks where available.
- Acceptance: one command/workflow produces a trace and exported summary linked
  to the same run ID as app telemetry.
- Depends: PQ-801, PQ-802, PQ-814.

### PQ-818 — Define GPU capture protocol

- Specify when to capture one representative frame, required debug labels,
  resource inspection, shader timing/heatmap review, dependency graph review,
  validation state, and artifact retention.
- Acceptance: low, high, and anomalous fixtures each have a navigable GPU
  capture with matching frame-plan/pass IDs.
- Depends: PQ-400, PQ-415, PQ-817.

### PQ-819 — Phase-8 gate

- Acceptance: app, signpost, Metal, display, memory, audio, thermal, energy, and
  external trace data share one run identity; overhead is measured; reports
  distinguish valid samples and unknowns.
- Depends: PQ-800 through PQ-818.
- Unblocks: baseline profiling and qualification.

## 16. Performance scenario matrix

Every profiling and qualification run selects a scenario ID from this section.
Ad hoc runs may diagnose a problem but cannot satisfy a release gate.

### 16.1 Core scenarios

| ID | Scenario | Purpose | Minimum steady sample |
|---|---|---|---|
| PERF-00 | Empty Metal/control frame | Measure hosting, drawable, and present floor | 5 minutes |
| PERF-01 | Simple feedback, silence | Baseline feedback bandwidth and CPU floor | 10 minutes |
| PERF-02 | Simple feedback, deterministic PCM | Audio snapshot and basic reactive cost | 10 minutes |
| PERF-03 | Per-frame-heavy preset | Expression/runtime CPU pressure | 10 minutes |
| PERF-04 | Per-pixel-heavy preset | Mesh evaluation and upload pressure | 10 minutes |
| PERF-05 | Four custom waves at max accepted samples | Wave eval/geometry/raster pressure | 10 minutes |
| PERF-06 | Four shapes with high valid instances/sides | Shape eval/geometry/batching pressure | 10 minutes |
| PERF-07 | Texture-heavy custom shaders | Texture residency and shader bandwidth | 10 minutes |
| PERF-08 | Blur level 3 plus composite shader | Multi-pass GPU/bandwidth pressure | 10 minutes |
| PERF-09 | High-complexity warp/composite shader | ALU, sampling, divergence pressure | 10 minutes |
| PERF-10 | Transition between two heavy presets | Dual runtime/resource peak | 10 minutes or 60 transitions |
| PERF-11 | Cold shader/texture preset switch | First-use latency and compile/decode | 30 independent cold runs |
| PERF-12 | Warm cached preset switch | Interactive switch latency | 100 switches |
| PERF-13 | Auto-cycle representative corpus | Resource churn and long-tail spikes | 60 minutes |
| PERF-14 | Background/foreground and resize loop | Lifecycle resource stability | 100 cycles |
| PERF-15 | Audio route/interruption sequence | Callback/analyzer resilience | 50 events |
| PERF-16 | Missing/malformed resource stress | Failure-path bounds | 100 cases |
| PERF-17 | Thermal high-complexity soak | Sustained CPU/GPU/energy behavior | 60 minutes |
| PERF-18 | Mixed music-player-like session | Realistic playback, controls, transitions | 120 minutes |
| PERF-19 | Endurance auto-cycle | Leak/cache/lifetime detection | 4 hours |

### 16.2 Required configuration dimensions

The relevant scenarios run across:

- target cadence: 30 and 60 FPS;
- drawable quality: reduced and native;
- audio: silence and deterministic active PCM;
- complexity: low, medium, high, and extreme clusters from PQ-015;
- cache: cold and warm where preparation matters;
- lifecycle: fresh launch and long-lived session;
- device tier: minimum-supported, baseline A14, mid-tier current, high-tier
  current, and a smaller thermal-envelope device where available;
- power: unplugged standard qualification; tethered only for traces that
  require it and are not used as energy/thermal acceptance evidence.

The full Cartesian product is not required for every PR. PQ-1005 defines a
pairwise/critical matrix for release while preserving all high-risk
combinations.

### 16.3 Scenario fingerprint controls

Each comparable run fixes or records:

- exact preset/resource/audio bytes and seed;
- viewport and drawable pixel size, orientation, refresh behavior, and screen
  brightness;
- target FPS/quality and adaptive-quality enabled state;
- build/product hash and cache preparation;
- device case removed/present, charging, battery range, low-power mode, radios,
  network activity, foreground app, and ambient temperature range;
- warm-up duration and valid measurement interval;
- whether validation, signposts, Instruments, GPU counters, or screen recording
  were active.

Any difference not designated as the experiment variable invalidates direct
before/after comparison or must be normalized in analysis.

## 17. Phase PQ-9 — Baseline, profiling, and profile-driven optimization

Purpose: produce ranked evidence, then improve one measured bottleneck at a
time without changing parity.

### PQ-900 — Publish device matrix

- Define actual device models for minimum supported hardware, Daniel's iPhone
  12 Pro Max/A14 baseline, mid-tier current hardware, high-tier current
  hardware, and small thermal-envelope coverage.
- Record GPU family, memory class, display refresh behavior, battery health,
  OS version, and ownership/availability.
- Acceptance: no release claim relies on simulator or one phone only; missing
  required tier is a release blocker.
- Depends: PQ-800.
- Artifact: `docs/PROJECTM_DEVICE_MATRIX.md`.

### PQ-901 — Create performance budgets document

- Define metric, scenario, device tier, configuration, statistical rule,
  provisional target, ratification evidence, hard/soft gate, and owner.
- Do not convert one short physical screenshot into a budget.
- Acceptance: every release metric in section 18 has a ratified value or an
  explicit NOT MEASURED blocker.
- Depends: PQ-819, PQ-900.
- Artifact: `docs/PROJECTM_PERFORMANCE_BUDGETS.md`.

### PQ-902 — Capture environment baseline

- Cool and prepare each device according to section 19, then run PERF-00 to
  measure framework/display floor and instrumentation modes.
- Acceptance: three valid repetitions per configuration fall inside the
  variance envelope or the cause of variance is resolved before app profiling.
- Depends: PQ-816, PQ-900.

### PQ-903 — Capture unoptimized scenario baselines

- Run PERF-01 through PERF-19 as applicable on the A14 baseline first, then
  required device tiers. Preserve raw telemetry, summaries, traces, and output
  correctness hashes.
- Acceptance: every scenario has at least three valid runs, required sample
  count/duration, and no unexplained environment mismatch.
- Depends: PQ-718, PQ-819, PQ-902.

### PQ-904 — Profile CPU hot paths

- Use Time Profiler and signpost spans to rank semantic evaluation, per-pixel
  loops, wave/shape generation, source/resource lookup, buffer copies,
  encoder setup, diagnostics, and main-thread publication by cumulative and
  tail cost.
- Acceptance: top costs cite trace/run/frame IDs and distinguish CPU execution
  from scheduler/off-CPU wait.
- Depends: PQ-903.

### PQ-905 — Profile GPU hot paths

- Use Game Performance/Metal System Trace, GPU counters where available, and
  targeted GPU captures to rank passes by duration, bandwidth, occupancy,
  shader cost, overdraw, tile/store behavior, resource hazards, and gaps.
- Acceptance: top pass/shader costs cite artifacts and correlate with app GPU
  completion metrics.
- Depends: PQ-903, PQ-818.

### PQ-906 — Profile memory and allocation hot paths

- Use Allocations, VM/Metal Resource Events, app counters, and long-run slopes
  to attribute transient allocations, high-water resources, texture cache,
  shader cache, transition peaks, and leaks.
- Acceptance: retained growth is categorized as required cache, bounded cache,
  in-flight lifetime, framework overhead, or defect.
- Depends: PQ-903.

### PQ-907 — Profile audio and synchronization

- Correlate callback duration, ring occupancy, analyzer work, frame snapshot
  age, runtime queueing, render waits, GPU completion, and display.
- Acceptance: audio underruns/overruns and latency tails have an attributed
  timeline; no renderer work appears on the callback.
- Depends: PQ-903, PQ-312.

### PQ-908 — Build ranked hotspot table

- Rank at least the top five opportunities across CPU, GPU, allocation, memory
  bandwidth, synchronization, preparation, and energy. Record metric, value,
  scenario, device, artifact, confidence, and affected parity fixtures.
- Acceptance: no row lacks an artifact; “expected” hot paths without evidence
  remain hypotheses, not targets.
- Depends: PQ-904 through PQ-907.

### PQ-909 — Build hypothesis ledger

- For each candidate explanation, record supporting/rejecting evidence and the
  next discriminating experiment. Examples include per-pixel evaluator cost,
  per-frame uploads, pass count, texture bandwidth, shader divergence,
  transition double residency, cache churn, diagnostics, and main-thread work.
- Acceptance: each optimization PR links one supported hypothesis.
- Depends: PQ-908.

### PQ-910 — Score optimization opportunities

- Score impact, confidence, effort, parity risk, device coverage, and energy/
  thermal benefit. Prefer high-impact low-risk work that preserves exact
  behavior.
- Acceptance: selected work has an approved before scenario and predicted
  metric; speculative rewrites do not preempt measured bottlenecks.
- Depends: PQ-908, PQ-909.

### PQ-911 — Optimize CPU semantic runtime

- Candidate levers, only when profiled: compile once, pre-resolve variables,
  compact state arrays, remove dictionary/string lookup per evaluation,
  preallocate geometry, vectorize pure operations, move safe independent work,
  and avoid repeated conversions.
- Preserve serial side-effect order for reg/memory expressions.
- Acceptance: one lever per experiment, target metric improves beyond noise,
  and semantic/full relevant visual suites remain unchanged.
- Depends: PQ-910 and evidence selecting this category.

### PQ-912 — Optimize buffer uploads and frames in flight

- Candidate levers: persistent mapped ring buffers, batched copies, dirty-range
  tracking, private buffers with staged blits when measured beneficial, and
  argument-buffer consolidation where supported/justified.
- Acceptance: reduced CPU copy/encoder cost or bandwidth with unchanged ABI,
  no hazards, and cross-device support.
- Depends: PQ-910 and evidence selecting this category.

### PQ-913 — Optimize Metal pass graph

- Candidate levers: eliminate redundant flips through proven conventions,
  fuse compatible fixed passes, use memoryless attachments where correct,
  tune load/store actions, reuse encoders when valid, and skip disabled passes.
- No fusion may change sampling precision/order or obscure logical diagnostics.
- Acceptance: GPU trace shows reduced target cost and full relevant visual
  sequence remains within approved thresholds.
- Depends: PQ-910 and evidence selecting this category.

### PQ-914 — Optimize shaders

- Candidate levers: remove redundant calculations, hoist frame constants,
  reduce unnecessary texture reads, control precision only where visually
  proven, reduce divergence, and specialize by capability flags.
- Acceptance: shader cost/trace improves, generated-source mapping remains
  valid, and full shader/visual corpus has no regressions.
- Depends: PQ-910 and evidence selecting this category.

### PQ-915 — Optimize texture and blur bandwidth

- Candidate levers: ratified lower formats, correctly sized blur levels,
  mipmaps where reference-compatible, resource aliasing/heaps where beneficial,
  cache eviction tuning, and skipping unused levels.
- Acceptance: memory/GPU/energy metrics improve with unchanged blur/texture
  conformance and no increased churn.
- Depends: PQ-910 and evidence selecting this category.

### PQ-916 — Optimize preparation latency

- Candidate levers: background translation, binary archives, persistent shader
  cache, prewarming likely presets, async texture decode/upload, and duplicate
  work coalescing.
- Do not move unbounded work to launch or block playback.
- Acceptance: cold/warm switch percentiles improve, launch remains within
  budget, cache correctness tests pass, and energy cost is measured.
- Depends: PQ-910 and evidence selecting this category.

### PQ-917 — Optimize memory lifetime

- Candidate levers: release outgoing transition resources at completion,
  cap history, deduplicate textures, bound caches, reuse staging/readback, and
  eliminate retained diagnostic payloads.
- Acceptance: high-water/slope improves, no in-flight eviction, and lifecycle/
  memory-warning tests remain green.
- Depends: PQ-910 and evidence selecting this category.

### PQ-918 — Rebaseline after every accepted lever

- Run the exact before scenario at least three times, compute delta and
  confidence/variance, rerun affected conformance plus seed suite, and update
  hotspot/hypothesis ledgers.
- Acceptance: changes below the noise envelope are not credited; regressions in
  another hard metric reject or explicitly trade off the lever.
- Depends: each PQ-911 through PQ-917 experiment.

### PQ-919 — Phase-9 gate

- Acceptance: ratified budgets are met on the development matrix before thermal
  soak; top remaining hotspots are below budget or explicitly accepted; all
  optimizations retain full parity evidence.
- Depends: PQ-900 through PQ-918.
- Unblocks: sustained thermal qualification.

## 18. Budget framework

No numeric value becomes a release promise until PQ-901 ratifies it on named
devices and scenarios. The following are initial engineering targets and hard
invariants used to design the measurement program.

### 18.1 Mathematical frame deadlines

- 60 FPS target interval: 16.667 ms.
- 30 FPS target interval: 33.333 ms.
- CPU evaluation/encoding and GPU work may overlap, so their durations are
  reported separately and on a display timeline; they are not naively summed.
- Averages cannot pass cadence. Visible miss rate and p95/p99 tails are primary.

### 18.2 Provisional engineering targets

| Metric | Initial target before ratification | Hard rule |
|---|---|---|
| Visible presentation misses | No sustained miss pattern; candidate ≤0.5% after warm-up | Report denominator and visibility |
| Frame CPU plan/evaluation | Candidate p95 ≤25% of target interval on accepted tier | No audio callback work |
| CPU command encoding | Candidate p95 ≤15% of target interval | No normal `waitUntilCompleted` |
| GPU command duration | Candidate p95 ≤70% of target interval | No validation/command errors |
| Frame-plan queue | Bounded; candidate depth ≤1 in steady state | No unbounded backlog |
| Renderer allocations | Zero renderer-owned heap allocations per stable frame after warm-up | Any recurring allocation is investigated |
| Resource churn | Zero pipeline/sampler/size-stable texture creation per stable frame | In-flight lifetime must be safe |
| Audio callback | Sized against smallest supported I/O interval with explicit headroom | Zero locks/allocations/I/O |
| Audio ring | Zero overrun/underrun in standard qualification | Every event is counted |
| Memory | Stable post-warm slope; candidate <1 MiB/min over 60 min | No memory warning/termination in standard run |
| Thermal | Nominal/fair during standard sustained tier | Critical is always FAIL |
| Energy | No >10% regression versus ratified same-device baseline without approval | Unplugged, fixed brightness |
| Audio-to-visual latency | Candidate p95 ≤50 ms for local playback | Full distribution and method required |
| Warm preset switch | Candidate p95 ≤250 ms to usable frame | Existing playback cannot stall |
| Cold heavy preset | Candidate p95 ≤2 s or explicit loading state | No callback/display deadlock |

These candidates may tighten or loosen only through `PROJECTM_PERFORMANCE_BUDGETS.md`
with trace evidence, product rationale, and named device/configuration. Hard
safety and correctness rules do not loosen to make a benchmark pass.

### 18.3 Statistical rules

- Performance baselines use at least three complete valid runs per
  device/scenario/configuration; micro/preparation latency uses at least 20
  independent observations and 30 where specified.
- Report p50, p95, p99, max, and p99.9 only when sample count supports it.
- Compare identical fingerprints except the named experimental variable.
- A same-host/device p95 delta at or below 10% is presumed noise until repeated
  or supported by trace attribution.
- More than 10% drift triggers investigation; more than 20% or three
  consecutive >10% regressions fail the candidate pending explanation.
- Use median absolute deviation or bootstrap confidence intervals for noisy
  preparation/latency metrics; do not discard outliers without a recorded
  environmental cause.
- Warm-up frames are excluded by a fixed scenario rule, not by visual inspection
  after seeing results.
- Invalid samples such as background/no-drawable intervals are counted and
  categorized, never silently deleted.

## 19. Phase PQ-10 — Sustained physical performance and thermal qualification

Purpose: prove that parity remains usable over realistic sessions and adverse
conditions on supported physical hardware.

### PQ-1000 — Define controlled physical environment

- Standard qualification target: ambient 20–25 °C, recorded actual value,
  device out of direct sun, case removed unless “with case” is the scenario,
  dry device, stable surface/airflow, and no external cooling.
- Device begins unplugged, Low Power Mode off, auto-brightness off, brightness
  fixed to the documented level, local fixture playback, stable radio policy,
  and battery within the ratified start range (candidate 40–80%).
- Acceptance: run fingerprint records every control; deviations invalidate or
  reclassify the run.
- Depends: PQ-900.

### PQ-1001 — Define cool-start and preconditioning

- Before a standard run, stop heavy apps, allow device to return to nominal
  thermal state for a fixed minimum interval, verify battery/charging/brightness,
  clear or intentionally warm caches, and launch the correct product hash.
- Do not chill the device below ambient or use artificial cooling.
- Acceptance: preflight tool/checklist emits PASS and run starts nominal unless
  the scenario explicitly tests a warm start.
- Depends: PQ-1000, PQ-811, PQ-812.

### PQ-1002 — Ratify run durations

- Smoke: 5 minutes, used only to catch immediate failure.
- Steady performance: 10 minutes after fixed warm-up.
- Standard sustained: 30 minutes at one accepted configuration.
- High-complexity thermal soak: 60 minutes.
- Realistic mixed session: 120 minutes.
- Endurance/leak auto-cycle: 4 hours, scheduled and not required on every PR.
- Acceptance: budget document maps each metric/gate to a duration and minimum
  valid frame count.
- Depends: PQ-901, PQ-903.

### PQ-1003 — Ratify memory budgets

- Measure launch floor, warm simple/high preset, texture/shader cache, heavy
  transition peak, memory warning response, post-transition release, 60-minute
  slope, and 4-hour slope on each tier.
- Define tracked GPU/cache budgets and a total footprint ceiling with enough
  device headroom; no universal number is guessed across memory classes.
- Acceptance: standard runs have no warning/termination and bounded slope;
  forced warning releases recreatable resources and recovers correctly.
- Depends: PQ-906, PQ-917, PQ-1002.

### PQ-1004 — Ratify latency budgets

- Measure audio ingress-to-analysis, analysis-to-frame plan, plan-to-commit,
  GPU, display, end-to-end audio-to-visual, cold/warm preset switch, transition
  start, foreground resume, and texture/shader readiness.
- Acceptance: per-device/config p50/p95/p99 budgets and measurement uncertainty
  are approved; display evidence anchors end-to-end timing.
- Depends: PQ-312, PQ-903, PQ-1002.

### PQ-1005 — Define release qualification matrix

- Preserve all high-risk combinations: 60/native/high shader, 60/native/
  shapes, 60/native/blur3, transitions, texture pressure, 30/reduced minimum
  tier, audio active, cold/warm caches, and lifecycle.
- Use pairwise selection only for low-risk dimensions; every device tier runs
  standard plus worst observed scenario.
- Acceptance: matrix has no uncovered risk from requirement, hotspot, device,
  or discrepancy mappings.
- Depends: PQ-015, PQ-900, PQ-919.

### PQ-1006 — Run fixed-quality sustained tests

- Disable adaptive quality and run accepted 30/reduced, 30/native, 60/reduced,
  and 60/native tiers only where each is intended to ship.
- Acceptance: each intended tier meets cadence, memory, audio, thermal, energy,
  and correctness budgets for its required duration; unsupported tier/device
  combinations are explicitly unavailable in product policy.
- Depends: PQ-1000 through PQ-1005.

### PQ-1007 — Run complexity-cluster soaks

- Run representative low, medium, high, extreme, rare-shader, blur, wave,
  shape, texture, and transition clusters with deterministic PCM.
- Acceptance: no cluster has unmeasured sustained behavior; any outlier expands
  the cluster sample and updates complexity classification.
- Depends: PQ-015, PQ-1006.

### PQ-1008 — Run transition-churn soak

- Alternate heavy presets at the shortest accepted transition/cycle interval,
  including repeated cancellation/replacement and texture/shader cache churn.
- Acceptance: no memory slope, in-flight resource error, stale state, compile
  storm, cadence collapse, or thermal-policy oscillation.
- Depends: PQ-636, PQ-1006.

### PQ-1009 — Run realistic mixed session

- Play local app-owned audio, interact with preset controls, favorite/shuffle,
  import prepared resources, switch quality/FPS at controlled points, pause/
  resume, background/foreground, and auto-cycle for 120 minutes.
- Acceptance: all controls preserve audio/renderer state, budgets remain met,
  and final diagnostics/caches are bounded.
- Depends: PQ-1006, PQ-1008.

### PQ-1010 — Run endurance session

- Auto-cycle a stratified set for four hours with periodic transitions and
  deterministic or local playback audio; sample raw telemetry and retain every
  anomaly.
- Acceptance: no crash/hang, monotonic resource growth, cache escape, callback
  failure, serious/critical thermal persistence, or widening latency tails.
- Depends: PQ-1007 through PQ-1009.

### PQ-1011 — Define thermal acceptance policy

- Standard fixed-quality run: starts nominal; nominal/fair are acceptable;
  serious is a failure for that fixed tier if sustained beyond the ratified
  grace interval; critical is immediate FAIL.
- Stress run: serious may be intentionally reached only to verify adaptive
  safety; critical, shutdown, app termination, or unbounded oscillation fails.
- Every transition records duration in state, workload, cadence, GPU/CPU cost,
  battery, and action. A final state alone is insufficient.
- `ProcessInfo.thermalState` is a coarse state signal, not an internal
  temperature measurement. Reports must not convert nominal/fair/serious/
  critical into invented degrees or compare state-onset times across different
  uncontrolled ambients as if they were temperatures.
- Acceptance: policy is encoded in the report tool and approved per device
  tier/configuration.
- Depends: PQ-811, PQ-901, PQ-1002.

### PQ-1012 — Implement adaptive quality policy if required

- If fixed tiers cannot remain within thermal/cadence budgets across supported
  devices, define deterministic steps such as native→reduced, 60→30, lower
  optional mesh/blur quality only where parity contract permits, and recovery
  hysteresis.
- Never alter expression state, preset selection, audio semantics, or silently
  replace shader behavior. Record every adaptation and expose current quality.
- Acceptance: synthetic state tests and real stress tests prove prompt
  mitigation, hysteresis, no oscillation, no critical state, and visual
  semantic correctness.
- Depends: PQ-1011 and measured need.

### PQ-1013 — Run adaptive thermal stress

- Precondition with approved high workload or warm-start scenario, drive into
  serious state where safe, and verify policy action/recovery without external
  cooling.
- Stop immediately on critical state or unsafe device behavior.
- Acceptance: adaptation meets response/recovery budgets and leaves app/audio/
  renderer state healthy.
- Depends: PQ-1012.

### PQ-1014 — Measure unplugged energy

- Run same-device, same-brightness, same-battery-range, local-audio scenarios
  unplugged. Use Instruments/MetricKit where available and battery percentage
  only as a coarse corroborating measure.
- Compare approved baseline and candidate over sufficient duration; do not use
  tethered traces as energy acceptance.
- Acceptance: energy regression budget passes or an explicit performance/
  quality tradeoff is approved with user impact.
- Depends: PQ-812, PQ-813, PQ-1006.

### PQ-1015 — Run Low Power Mode qualification

- Verify product policy under Low Power Mode: retained target, automatic
  quality cap, or explicit unsupported high tier.
- Acceptance: no audio underrun, severe cadence instability, compile storm, or
  misleading UI; policy is deterministic and documented.
- Depends: PQ-1012 if adaptive, otherwise PQ-1006.

### PQ-1016 — Run warm-ambient qualification

- Repeat the worst accepted standard scenario at the upper approved ambient
  range without artificial heating. If broader ambient support is claimed,
  define safe controlled facilities/protocol separately.
- Acceptance: intended tier passes or adaptive policy maintains the documented
  service level without critical state.
- Depends: PQ-1011 through PQ-1013.

### PQ-1017 — Run device-case scenario

- On at least one representative device, repeat the high sustained scenario
  with a common non-powered case if real users are expected to use one.
- Acceptance: result informs default/adaptive tier policy; it does not replace
  controlled no-case baseline.
- Depends: PQ-1006.

### PQ-1018 — Run charging scenario

- Test plugged-in/charging thermal interaction as a separate stress case.
- Acceptance: app remains safe and adaptive policy responds; charging data is
  not mixed with unplugged energy acceptance.
- Depends: PQ-1011, PQ-1012 if adaptive.

### PQ-1019 — Run lifecycle/adverse-condition matrix

- During active rendering test incoming interruption, background/foreground,
  screen lock/unlock, route change, memory warning, orientation/resize if
  supported, missing drawable, low battery, Low Power Mode change, thermal
  transition, and repeated preset switch.
- Acceptance: no deadlock/crash/stale drawable/resource hazard/audio callback
  violation; state follows the lifecycle contract and recovers within latency
  budget.
- Depends: PQ-313, PQ-416, PQ-1006.

### PQ-1020 — Validate simulator/device separation

- Compare semantic outputs across simulator/device where expected, while
  explicitly excluding simulator cadence/GPU/thermal numbers from device
  budgets.
- Acceptance: reports label platform authority and cannot merge simulator
  samples into physical performance percentiles.
- Depends: PQ-815.

### PQ-1021 — Repeat after OS/Xcode/device changes

- Define invalidation triggers: Xcode/SDK update, iOS update, device repair/
  battery change, Metal language/compiler change, pixel format, translator,
  render graph, audio analyzer, performance policy, or major corpus change.
- Acceptance: release qualification report lists which prior evidence remains
  valid and which matrix cells rerun.
- Depends: PQ-1005.

### PQ-1022 — Generate qualification report

- Summarize each device/config/scenario with product hash, environment,
  correctness verdict, cadence distributions, misses, CPU/GPU, memory,
  callback, latency, energy, thermal timeline, adaptive events, anomalies,
  traces, and approval.
- Acceptance: report has no blank/implicit pass cells and is reviewable without
  opening raw traces for normal cases.
- Depends: PQ-1006 through PQ-1021.
- Artifact: `docs/PROJECTM_RELEASE_QUALIFICATION.md` plus run artifacts.

### PQ-1023 — Phase-10 gate

- Acceptance: every required device/configuration passes fixed or documented
  adaptive service level for cadence, memory, audio, latency, energy, thermal,
  lifecycle, and endurance; no critical thermal event; no unknown gate.
- Depends: PQ-1000 through PQ-1022.
- Unblocks: release candidate sign-off.

## 20. Phase PQ-11 — CI, release candidate, and ongoing field qualification

Purpose: preserve parity and sustained-device evidence after the initial
qualification instead of treating it as a one-time lab exercise.

### PQ-1100 — Define verification tiers

- Tier A, every change: source checks, pure parser/evaluator/audio tests,
  fixture schema/provenance, shader lexer/parser unit tests, ABI checks, and
  forbidden OpenGL target scan.
- Tier B, every renderer/shader change: simulator build/run, off-screen Metal
  seed suite, API/shader validation subset, and relevant visual fixtures.
- Tier C, nightly: full semantic seed, shader corpus compile shards, stratified
  visual shards, fuzz budget, and 10-minute performance scenarios.
- Tier D, scheduled physical: device matrix smoke, 30-minute sustained
  scenarios, latency, memory, and thermal tracking.
- Tier E, release candidate: full accepted corpus, all required device/config
  qualification, 60/120-minute soaks, and 4-hour endurance.
- Acceptance: each package/changed file maps to minimum tiers; manual labels
  cannot weaken required selection without recorded approval.
- Depends: PQ-717, PQ-1023.

### PQ-1101 — Add deterministic CI profiles

- Pin Xcode/SDK, simulator runtime, fixture manifests, locale, time zone,
  language, drawable size, seed, and concurrency for comparable CI output.
- Acceptance: two clean CI reruns produce identical semantic artifacts and
  calibrated visual output.
- Depends: PQ-700, PQ-800.

### PQ-1102 — Add shader corpus sharding

- Shard by normalized source hash and complexity, balance historical duration,
  retain per-source diagnostics, and merge without losing failures.
- Acceptance: all accepted shader sources are represented exactly once in the
  merged report and retry does not hide an initial failure.
- Depends: PQ-616, PQ-1101.

### PQ-1103 — Add visual corpus sharding

- Shard deterministic visual cases by estimated cost and artifact size, use
  content-addressed outputs, and merge exact verdict counts.
- Acceptance: every accepted preset/capture key appears exactly once; missing or
  duplicate shard entries fail report generation.
- Depends: PQ-715, PQ-1101.

### PQ-1104 — Establish physical-device runner discipline

- Reserve named devices, verify battery/thermal/brightness/preflight, prevent
  concurrent heavy jobs, install exact signed product, collect run IDs, cool
  between runs, and quarantine devices with OS/battery changes.
- Acceptance: invalid environment aborts/requeues instead of publishing a
  misleading failure/pass.
- Depends: PQ-900, PQ-1000 through PQ-1002.

### PQ-1105 — Implement regression comparator

- Compare candidate versus ratified same-device/scenario baseline using metric-
  specific thresholds and variance rules. Correctness failures always block;
  performance soft warnings cannot override hard cadence/audio/thermal rules.
- Acceptance: synthetic regressions at, below, and above thresholds produce
  expected results; incomparable fingerprints are rejected.
- Depends: PQ-815, PQ-901, PQ-1104.

### PQ-1106 — Manage artifact retention

- Keep compact JSON/Markdown reports and approved goldens permanently; retain
  raw traces/captures for release candidates and anomalies according to a
  documented period; use hashes and retrieval metadata for external storage.
- Acceptance: every report link resolves or has a reproducible regeneration
  command; expired artifacts are marked, not silently missing.
- Depends: PQ-017, PQ-814, PQ-1022.

### PQ-1107 — Inspect release products

- Build Debug/Profiling/Release simulator and device products; verify signatures,
  entitlements, deployment target, metallib, resources, architectures, size,
  and absence of GLKit/OpenGLES/projectM OpenGL symbols or reference fixtures.
- Acceptance: automated product-inspection report passes for the exact release
  archive.
- Depends: PQ-640, PQ-1023.

### PQ-1108 — Validate cache and first-install behavior

- Test clean install, upgrade from previous release, corrupted cache, cache
  version migration, no network, missing external texture, low storage, and
  first cold heavy preset.
- Acceptance: no crash/stall/data loss outside documented cache reset; playback
  remains available and diagnostics are actionable.
- Depends: PQ-613, PQ-625, PQ-916, PQ-1107.

### PQ-1109 — Validate accessibility and control regression

- Confirm visualizer rendering work does not block VoiceOver/control response,
  Dynamic Type layout where supported, Reduce Motion policy, switch labels,
  file import, and diagnostics access.
- Acceptance: UI automation and manual accessibility checklist pass while a
  high-complexity preset runs.
- Depends: PQ-1009, PQ-1107.

### PQ-1110 — Freeze release candidate inputs

- Freeze product source hash, translator/cache versions, accepted corpus and
  fixture manifests, goldens, device matrix, budgets, discrepancies, Xcode/SDK,
  signing identity/team, and qualification protocol before final runs.
- Acceptance: any change after freeze invalidates only the mapped evidence via
  PQ-1021 and triggers required reruns.
- Depends: PQ-718, PQ-919, PQ-1023.

### PQ-1111 — Execute full release candidate gauntlet

- Run Tier E from clean environments, including full compliance/corpus,
  product inspection, all required physical matrix cells, standard and stress
  thermal/energy, realistic session, and endurance.
- Acceptance: merged report contains no FAIL, unknown, expired evidence, or
  unapproved XFAIL affecting a MUST requirement.
- Depends: PQ-1110.

### PQ-1112 — Conduct discrepancy review

- Re-evaluate every XFAIL/UNSUPPORTED entry for impact, staleness, corpus
  denominator, user messaging, and whether it blocks the “full parity” claim.
- Acceptance: full parity has zero MUST XFAIL and no unknown; approved non-MUST
  differences are disclosed at the correct product/documentation level.
- Depends: PQ-1111.

### PQ-1113 — Approve compatibility claim

- Review compliance matrix, full accepted corpus, product inspection, device
  qualification, budgets, anomalies, discrepancies, and legal provenance.
- Acceptance: named engineering/product reviewers sign the report and exact
  allowed claim text; absence of sign-off blocks release wording.
- Depends: PQ-1111, PQ-1112.

### PQ-1114 — Tag and archive evidence

- Tag the release, store source/product/manifest/report hashes, archive signed
  product and retained artifacts, and record regeneration commands.
- Acceptance: a fresh operator can retrieve or regenerate every required
  compact artifact from the tag and documented external storage.
- Depends: PQ-1113.

### PQ-1115 — Establish post-release monitoring

- Aggregate privacy-preserving MetricKit/performance reports by app version,
  device class, OS, renderer quality, and app-defined scenario where available.
- Alert on crash/hang, GPU/CPU/energy, memory, launch, thermal/adaptive, and
  latency regressions while respecting daily-report delivery limitations.
- Acceptance: field data cannot falsely claim absence when payloads have not
  arrived; regressions map back to lab scenarios and owners.
- Depends: PQ-813, PQ-1114.

### PQ-1116 — Define update requalification

- Classify changes as semantic, shader translator, renderer graph, resource,
  audio, performance-only, UI-only, toolchain/OS, corpus, or dependency update.
- Map each class to required tiers and invalidated baselines.
- Acceptance: pull-request template and release checklist automatically expose
  required requalification.
- Depends: PQ-1021, PQ-1100.

### PQ-1117 — Phase-11 gate

- Acceptance: exact release product has signed parity and qualification
  evidence, approved claim text, archived artifacts, and monitoring/retest
  policy.
- Depends: PQ-1100 through PQ-1116.
- Unblocks: release as full projectM-compatible Metal renderer.

## 21. Detailed acceptance protocols

### 21.1 Parser and semantic protocol

For each semantic fixture:

1. Validate fixture schema and hashes.
2. Start both semantic runtimes from a clean process or explicitly defined
   warm state.
3. Load identical preset/resource bytes and seed.
4. Record parser diagnostics and normalized code hashes.
5. Feed identical frame timestamps and audio snapshots.
6. Export state at init, first frame, a steady frame, and feature-specific
   checkpoints.
7. Compare exact fields first; apply field-specific numeric tolerances only
   where the contract authorizes them.
8. Record PASS/FAIL/XFAIL per requirement, not only per file.
9. On failure, preserve smallest state diff and source location.
10. Rerun once only to classify determinism; a flaky pass remains FAIL/flaky.

### 21.2 Visual protocol

For each visual fixture:

1. Verify semantic prerequisites PASS. A semantic FAIL cannot be waived by a
   visually similar frame.
2. Render reference self-repeat calibration for any new environment.
3. Render exact viewport/format/seed/audio/timestamps in deterministic mode.
4. Capture required logical pass intermediates for isolated fixtures.
5. Capture final frames at manifest checkpoints, including temporal sequences
   for feedback/transitions.
6. Normalize only contract-approved file encoding; do not resize, blur, or
   color-correct output to improve similarity.
7. Run exact/per-channel/perceptual/structural/edge/temporal comparators.
8. Apply only source-controlled masks, report masked area, and fail mask growth.
9. Generate reference/candidate/difference/heatmap/contact-sheet artifacts.
10. Require reviewer approval for new or changed goldens.

### 21.3 Performance protocol

For each comparable performance run:

1. Select scenario/configuration/device and exact product.
2. Execute environment preflight and cool-start/warm-start policy.
3. Confirm correctness fixture hash before timing.
4. Apply fixed warm-up and valid measurement windows.
5. Collect app aggregates and required external trace; avoid combining heavy
   profilers unless the scenario specifies them.
   Screen recording, QuickTime mirroring, GPU capture, and validation modes are
   separate measurement dimensions because each can alter cadence, GPU, power,
   or thermal behavior.
6. Preserve every deadline miss, thermal transition, callback overrun, command
   error, memory warning, and lifecycle event.
7. Validate minimum sample count/duration and fingerprint.
8. Generate distribution, timeline, hotspot, and anomaly summaries.
9. Repeat required run count and apply variance rules.
10. Compare only against ratified same-device/config baseline.

### 21.4 Thermal protocol

For each sustained thermal run:

1. Record ambient/device/case/power/brightness/battery/radio controls.
2. Begin only after required nominal preconditioning unless warm-start is the
   named experiment.
3. Run the exact fixed or adaptive policy and preset schedule.
4. Observe ProcessInfo thermal transitions and Instruments Thermal State when
   the capture mode permits.
5. Record cadence, CPU/GPU, memory, audio, battery/energy, and adaptations
   throughout—not only at start/end.
6. Stop immediately on critical state, unsafe physical condition, or device
   shutdown behavior.
7. Continue through the required duration when safe; do not cool externally.
8. Record recovery interval after workload ends for diagnostic value.
9. Cool fully before the next comparable run.
10. Publish timeline and gate verdict with all invalid/aborted reasons.

### 21.5 Optimization protocol

Every optimization change must include:

- one supported hypothesis and ranked-hotspot reference;
- exact before scenario/product/artifact;
- one principal implementation lever;
- after runs with identical fingerprint except source/product;
- statistical delta beyond noise or a rejection result;
- conformance, visual, API/shader validation, and affected lifecycle results;
- secondary metrics to expose tradeoffs;
- hotspot/hypothesis ledger update;
- revertability when result is neutral or harmful.

## 22. Dependency graph and parallel execution

### 22.1 High-level DAG

```text
PQ-0 oracle/contract
  +--> PQ-1 modularization/test seams
  |       +--> PQ-4 Metal render graph
  |       +--> PQ-8 instrumentation
  |
  +--> PQ-2 semantic core <---- PQ-3 audio
  |       +--> PQ-5 primitive geometry/rendering
  |       +--> PQ-6 shader descriptors
  |
  +--> PQ-6 shader/texture/transition implementation
  |
  +------------------------------+
                                 v
                           PQ-7 conformance
                                 |
                                 v
                    PQ-9 profiling/optimization
                                 |
                                 v
                    PQ-10 sustained qualification
                                 |
                                 v
                         PQ-11 release/monitoring
```

### 22.2 Parallel lanes after PQ-019/PQ-115

- **Semantic lane:** PQ-200 through PQ-224.
- **Audio lane:** PQ-300 through PQ-315.
- **Metal foundation lane:** PQ-400 through PQ-418.
- **Primitive lane:** PQ-500 through PQ-516 after semantic geometry contracts.
- **Shader lane:** PQ-600 through PQ-616 after source/descriptor contracts.
- **Texture lane:** PQ-620 through PQ-625 after repository extraction.
- **Transition lane:** PQ-630 through PQ-636 after runtime/resource contracts.
- **Harness lane:** PQ-700 infrastructure can begin early, but closure waits
  for feature implementations.
- **Instrumentation lane:** PQ-800 infrastructure can proceed with the cutover
  renderer, then adopt stable frame/pass IDs.

No lane may approve its own golden or performance tradeoff without an
independent review role defined in section 24.

### 22.3 Critical-path uncertainties

The largest schedule uncertainties are intentionally front-loaded:

1. upstream CPU semantic-core reuse boundary (PQ-200);
2. reference runner determinism and capture (PQ-001 through PQ-009);
3. custom shader grammar/coverage (PQ-600 through PQ-616);
4. texture fixture provenance/availability (PQ-012);
5. device matrix availability (PQ-900);
6. high-complexity fixed-quality thermal viability (PQ-1006/PQ-1011).

Do not publish a calendar estimate for full parity until PQ-200, PQ-600/604,
and PQ-900 complete. Before those spikes, estimates must be labeled low
confidence and expressed as relative size, not commitments.

## 23. Recommended pull-request sequence

1. Baseline/provenance and compatibility-contract scaffolding (PQ-000...019).
2. Test targets and behavior-preserving source split (PQ-100...115).
3. Upstream reuse ADR plus parser IR/defaults/block assembly (PQ-200...204).
4. Expression contexts, state, and semantic snapshots (PQ-205...212).
5. Callback-safe PCM and equivalent audio analyzer (PQ-300...315).
6. Four waves/four shapes/built-in waveform semantic plans (PQ-213...219).
7. Transition runtime and semantic differential runner (PQ-220...224).
8. Metal feedback/orientation/warp/motion foundation (PQ-400...405).
9. Blur, formats, composite, echo, filters, presentation (PQ-406...418).
10. Primitive ABI and built-in/custom wave rendering (PQ-500...505).
11. Shape/border/effects rendering and combinations (PQ-506...516).
12. Shader inventory/grammar/IR/parser (PQ-600...604).
13. Shader bindings/intrinsics/emission/diagnostics (PQ-605...611).
14. Bounded compile/cache/security and seed suite (PQ-612...615).
15. Texture/noise/random/sampler/residency (PQ-620...625).
16. Built-in transitions and interruption (PQ-630...636).
17. Full shader corpus compile and Phase-6 gate (PQ-616/PQ-640).
18. Conformance/comparator/feature suites (PQ-700...711).
19. Corpus semantic/shader/visual closure and CI tiers (PQ-712...718).
20. Instrumentation and report infrastructure (PQ-800...819), landing in
    smaller behavior-neutral PRs as early as stable IDs allow.
21. Device matrix/budgets/baselines/profiles (PQ-900...910).
22. One measured optimization per PR (PQ-911...918).
23. Fixed-quality sustained and adverse-device qualification (PQ-1000...1023).
24. Release automation, final gauntlet, sign-off, and monitoring
    (PQ-1100...1117).

Every PR must state work-package IDs, behavior change, fixtures, artifacts,
OpenGL-target scan result, performance impact or NOT MEASURED, and evidence
invalidated by the change.

## 24. Review and ownership model

At minimum, assign these roles even if one person holds multiple roles:

- **Semantic owner:** parser/evaluator/audio/context and reference agreement.
- **Metal owner:** render graph, resources, shaders, validation, and GPU tools.
- **Harness owner:** fixture provenance, comparator, goldens, coverage, and
  discrepancy accounting.
- **Performance owner:** fingerprints, traces, hotspot/hypothesis ledgers,
  budgets, and optimization experiment integrity.
- **Device qualification owner:** preconditioning, device health, thermal/
  energy runs, invalid-run decisions, and reports.
- **Product claim approver:** compatibility scope and acceptable non-MUST
  discrepancies.
- **Legal/provenance reviewer:** preset/texture/shader/reference artifacts.

Golden approval should include someone other than the implementation author.
Performance tradeoffs that reduce quality or cadence require product approval,
not only engineering approval.

## 25. Risk register

| Risk | Early signal | Prevention/mitigation | Release effect |
|---|---|---|---|
| Swift and projectM-Eval semantics diverge | State diffs before image diffs | One production evaluator; differential contexts | Blocks MUST parity |
| Upstream CPU code remains entangled with GL | PQ-200 prototype requires broad renderer patch | Isolate semantic adapter; maintain reviewable patch set | Blocks architecture gate |
| Procedural family appears plausible but wrong | Visual similarity with different semantic graph | No silent fallback; requirement/graph/state tests | Cannot count as pass |
| Reference output is nondeterministic | Self-runs exceed comparator thresholds | Seed all random sources; fingerprint/calibrate | Blocks golden approval |
| Missing texture assets hide failures | Shader compiles but image substitutes fallback | Provenance/resource policy; explicit missing verdict | Excludes/blocks fixture |
| Shader long tail defeats translator | Unknown parse/compile cluster | Corpus inventory early; typed IR; no unknown bucket | Blocks accepted corpus |
| PS version 4 behavior is unclear | Small corpus cluster fails | Reference-derived contract and policy | Explicit scope decision |
| Shader compile stalls rendering | Frame/preset-switch spikes | Bounded async service/cache/loading state | Blocks latency/cadence |
| Cache returns incompatible pipelines | OS/device/format change artifacts | Complete cache key/reflection/corruption recovery | Blocks correctness |
| GPU reads reused CPU buffers | Intermittent corruption/validation errors | Per-frame ring and completion ownership | Blocks all release |
| Feedback orientation is tuned per fixture | Quadrant fixtures disagree across passes | Explicit coordinate contract and asymmetric tests | Blocks visual parity |
| Pixel format saves cost but changes decay | Long feedback sequence diverges | Format ADR with temporal visual tests | Blocks format adoption |
| Per-pixel CPU evaluation dominates | Time Profiler high cumulative/tails | Profile, preserve side effects, compact/pre-resolve | May constrain quality tier |
| Shape/wave geometry allocates per frame | Allocation trace/resource churn | Preallocated bounded buffers and frame slots | Blocks stable-frame gate |
| Texture/blur bandwidth overheats device | GPU/thermal trace correlates with passes | Requested levels only; profile-driven formats/passes | May constrain native tier |
| Transition doubles memory beyond headroom | Memory peak/warning during PERF-10 | Pin only required resources; release on completion | Blocks transition tier |
| Audio callback competes with renderer | Callback tails/underruns | SPSC ingress; analyzer worker; callback assertions | Hard release blocker |
| One phone overstates support | A14 passes, older/small device unknown | Required device matrix | Blocks broad support claim |
| Tethering masks energy/thermal behavior | Better traces while charging | Unplugged acceptance runs; separate tethered traces | Invalidates run |
| Ambient/case variation causes noise | Non-repeatable thermal onset | Controlled preflight, record/repeat, separate scenarios | Invalidates comparison |
| Average FPS hides stutter | 60 average with long tails | Display timeline, miss rate, p95/p99/max | Blocks cadence gate |
| Instrumentation changes workload | Full trace slower than no trace | Overhead matrix; separate acceptance/profile modes | Invalidates raw numbers |
| Optimization changes visuals | Faster but comparator fails | Conformance oracle on every lever | Reject optimization |
| Golden updates normalize bugs | Large unexplained approval diff | Separate candidate/approval and independent reviewer | Blocks merge |
| Huge artifact set becomes unusable | Broken links/storage pressure | Content addressing, retention, compact reports | Blocks auditable claim |
| MetricKit payload is delayed/absent | No daily report during lab window | Lab tools remain primary; report NOT MEASURED | Never infer pass |
| Thermal adaptation oscillates | Frequent quality toggles | Hysteresis/cooldown/state tests | Blocks adaptive policy |
| Serious/critical state is normalized | “Expected under load” without policy | Explicit fixed/stress gates and immediate critical fail | Blocks tier/release |
| OS/Xcode update invalidates evidence | Compiler/runtime behavior changes | Invalidation matrix and reruns | Blocks release until remapped |
| Preset corpus licensing is unclear | Unknown asset provenance | Legal review and external fixture policy | Exclude until resolved |

## 26. Definition of done

The full parity and sustained qualification program is complete only when all
of the following are true:

### 26.1 Architecture and binary

- The production iOS target is Metal-only and product inspection finds no
  GLKit, OpenGLES, GL host, or projectM OpenGL symbols.
- Parser/evaluator/audio/runtime semantics have one production authority tied
  to the pinned projectM 4.1.7 contract.
- SwiftUI, playback, audio ingress/analysis, preset repository/compiler/runtime,
  shader translation, Metal rendering, resources, and diagnostics have explicit
  ownership and test seams.
- No normal frame blocks for GPU completion or performs file/decode/compile work.
- All CPU-written GPU data is protected by bounded frames-in-flight ownership.

### 26.2 Semantic and visual parity

- Compatibility contract enumerates every MUST/SHOULD/MAY/excluded behavior.
- MUST requirement coverage and pass score are 100%.
- Every accepted corpus preset has semantic, shader, resource, and visual
  verdicts; there is no unknown bucket.
- All four custom waves, all four custom shapes, all 16 built-in waveform modes,
  effects, blur, textures/noise, warp/composite shaders, and transitions pass.
- No accepted preset uses an unlabeled procedural substitute.
- Discrepancy ledger has no MUST XFAIL and all remaining entries are current,
  approved, and accurately reflected in claim wording.
- Goldens and reference fixtures have complete provenance and approved diffs.

### 26.3 Correctness and safety

- Parser/shader adversarial suites and fuzz budget have no unresolved crash,
  hang, unbounded allocation, path escape, or unsafe compiler case.
- Metal API and shader validation are clean for seed and representative complex
  fixtures.
- Audio callback has zero locks, allocations, disk/network I/O, synchronous
  dispatch, FFT, parser, compiler, or renderer work.
- Standard runs have no audio ring overrun/underrun, command-buffer failure,
  memory warning, crash, or hang.
- Lifecycle and memory-pressure sequences recover without stale GPU/audio state.

### 26.4 Performance and sustained physical behavior

- Budgets are ratified by scenario, device tier, cadence, and quality.
- Every required device/configuration cell passes cadence tails/miss rate, CPU,
  GPU, memory, audio callback, queueing, preparation, and latency gates.
- Stable frames have zero renderer-owned recurring heap allocation and no
  pipeline/sampler/size-stable texture churn.
- Standard fixed-quality 30/60-minute runs remain nominal/fair according to the
  approved thermal policy; critical thermal state never occurs.
- Any adaptive policy is deterministic, visible, hysteretic, preserves semantic
  output, prevents unsafe persistence, and meets its service-level gates.
- Unplugged energy shows no unapproved regression against ratified same-device
  baselines.
- 120-minute realistic and 4-hour endurance runs have no widening tails,
  monotonic memory/resource growth, callback failure, or stability issue.

### 26.5 Release evidence

- Exact signed release product passes source/product/OpenGL inspection.
- Full Tier-E gauntlet report contains no FAIL, unknown, or expired required
  evidence.
- Device, toolchain, corpus, product, goldens, budgets, and reports are frozen
  and content-hashed.
- Compatibility claim text is explicitly approved.
- Evidence is archived and field monitoring/requalification policy is active.

## 27. Plan review protocol

Before converting this document into execution issues, perform four complete
review rounds. Each round reads the whole plan and integrates findings rather
than appending an unowned comment list.

### Review round 1 — self-containment and baseline grounding

Questions:

- Can an engineer unfamiliar with ProjectMD identify the current renderer,
  reference implementation, corpus, target behavior, and required artifacts?
- Does every load-bearing codebase claim map to inspected source or a work
  package that verifies it?
- Are all ambiguous meanings of “full parity” resolved?
- Are external assets and physical devices explicit prerequisites?

Exit: no implementation package requires an unstated human decision except
named architecture/budget gates with decision criteria.

### Review round 2 — dependency and test-oracle integrity

Questions:

- Is the DAG acyclic and does every implementation task have a correctness
  oracle before optimization?
- Are semantic, shader, image, performance, and thermal evidence kept distinct?
- Can any unsupported behavior accidentally count as PASS?
- Are first-frame, temporal, transition, error, and lifecycle cases represented?

Exit: every phase has explicit dependencies, acceptance, and unblocks; no
orphan MUST requirement exists.

### Review round 3 — performance and thermal honesty

Questions:

- Are scenario, environment, fingerprint, sample count, percentiles, variance,
  and artifacts sufficient to reproduce every budget?
- Does the plan avoid simulator/tethered/average-FPS shortcuts?
- Are optimization tasks blocked on ranked evidence and correctness reruns?
- Are fixed-quality capability and adaptive safety measured separately?

Exit: no performance/thermal claim can be made from one run, one number, or an
uncontrolled environment.

### Review round 4 — implementability and steady-state

Questions:

- Can the most obscure tasks—memory semantics, shader source mapping, random
  textures, transition interruption, thermal recovery—be implemented from
  their package text and linked contracts?
- Are package sizes suitable for one focused PR or clearly decomposable?
- Are release gates machine-readable where practical?
- Does the latest revision require only local clarification rather than
  structural redesign?

Exit: review changes are marginal, task IDs and dependencies are stable, and
the plan is ready for issue/bead conversion if requested.

### Completed review record — 2026-08-09

- **Round 1, self-containment:** verified the current source sizes, one-target/
  no-XCTest baseline, 9,796-preset corpus, projectM 4.1.7 frame order, four
  custom waves/four shapes, 16 built-in waveform modes, physical A14 smoke
  evidence, and Apple measurement APIs. Corrected the stale format-package
  reference and replaced vague audio dependencies with exact package IDs.
- **Round 2, dependency/oracle integrity:** found and removed cycles between
  format implementation and final format ratification, and between texture
  residency implementation and later physical memory budgets. Split generic
  transition graph ownership from transition shader packages, locked the
  corpus denominator before ProjectMD results, and added mandatory coverage
  accounting.
- **Round 3, performance/thermal honesty:** verified that simulator data,
  tethered energy runs, average FPS, one device, one run, delayed MetricKit
  absence, or short screen captures cannot satisfy release gates. Added explicit
  profiler/screen-mirroring workload classification and clarified that OS
  thermal states are not temperature measurements.
- **Round 4, implementability/steady state:** validated 246 unique work-package
  IDs, 12 phase gates, zero undefined exact package references, zero duplicate
  IDs, one acceptance statement per package, clean whitespace, and detailed
  execution text for sampled obscure tasks. The final round required local
  clarification only, not structural redesign.

## 28. Apple tooling and API references

The implementation must verify availability against the active deployment and
Xcode versions. Primary references at this plan revision:

- Apple, “Analyzing the performance of your Metal app”: Game Performance,
  Metal, GPU, Display, resource, and Thermal State instrumentation.  
  <https://developer.apple.com/documentation/xcode/analyzing-the-performance-of-your-metal-app/>
- Apple, “Metal developer workflows”: API/shader validation, performance HUD,
  Metal System Trace, and GPU debugging.  
  <https://developer.apple.com/documentation/Xcode/Metal-developer-workflows>
- Apple, Metal developer tools: Metal debugger, System Trace, command-line GPU
  capture/performance tooling available in the installed Xcode generation.  
  <https://developer.apple.com/metal/tools/>
- Apple, `MTLCommandBuffer.gpuStartTime` and `gpuEndTime`: completion-time GPU
  duration measurement.  
  <https://developer.apple.com/documentation/metal/mtlcommandbuffer/gpustarttime>
- Apple, `ProcessInfo.ThermalState` and `thermalState`: nominal, fair, serious,
  critical state and current value.  
  <https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.enum>  
  <https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.property>
- Apple, MetricKit and MetricKit updates: physical-device performance/diagnostic
  reports, legacy `MXMetricManager`, and newer `MetricManager` evolution.  
  <https://developer.apple.com/documentation/metrickit>  
  <https://developer.apple.com/documentation/updates/metrickit>
- Apple, Energy Efficiency Guide for iOS Apps: unplugged device logging,
  Energy Diagnostics, and Metal System Trace context.  
  <https://developer.apple.com/library/archive/documentation/Performance/Conceptual/EnergyGuide-iOS/MonitorEnergyWithInstruments.html>

## 29. Immediate execution-ready next actions

The first implementation batch should contain only:

1. PQ-000 baseline fingerprints and hashes.
2. PQ-001 minimal deterministic projectM 4.1.7 reference runner spike.
3. PQ-004 compatibility-contract skeleton with generated requirement IDs.
4. PQ-006 fixture manifest schema and provenance requirements.
5. PQ-014 corpus analyzer using the pinned preset tree.
6. PQ-100 cutover behavior captures.
7. PQ-101 empty test targets.
8. PQ-200 upstream semantic-reuse spike after the reference runner can export
   enough state to judge it.

Do not begin broad custom shader emission, optimize the current procedural
families, or tune thermal thresholds before these foundations exist. Those
activities would create fast but unverifiable behavior and make later parity
closure harder.
