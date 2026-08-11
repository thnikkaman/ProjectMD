# ProjectMD OpenGL ES to Metal Port Plan

Status: active — Metal cutover implemented; physical smoke passed; parity and full device acceptance pending  
Baseline: `main` at `189e51e`  
Primary platform: iPhone, iOS 17 or newer  
Validation host: `dan@macmini`, Xcode 26.6, iOS 26.5 SDK

## Verification checkpoint — 2026-08-09

The initial Metal cutover is implemented in the working tree and has passed
source, simulator, unsigned device-target, signed-install, and physical launch
smoke checks. This checkpoint does not claim full projectM compatibility or
complete physical-device performance/thermal acceptance.

Completed in this iteration:

- Restored the historical `Sources/ProjectMDRenderer.metal` and added the
  missing shape vertex/fragment entry points in
  `Sources/ProjectMDRendererShapes.metal`.
- Routed `ContentView` through `MetalVisualizerView`/`MTKView` and preserved
  the preset, texture, PCM, diagnostics, and shape-runtime inputs.
- Removed the native OpenGL host, bridge, GLES archive build phase, OpenGLES
  linker settings, and obsolete native build script from the iOS target.
- Replaced the renderer contract check with a Metal-only check that also
  works on the validation Mac without `rg`.

Evidence:

- `Tools/RendererChecks.sh`: passed locally and on `dan@macmini`.
- XcodeBuildMCP simulator build/run: passed for the iPhone 17 Pro simulator;
  the UI snapshot reported the Metal diagnostics overlay at about 60 FPS and
  the active `Escargot 006f` feature fixture. One-second-separated simulator
  screenshots had different SHA-256 hashes.
- Generic arm64 iOS Debug build with `CODE_SIGNING_ALLOWED=NO`: passed.
- Product inspection of the unsigned arm64 app found `Metal.framework`,
  `MetalKit.framework`, and the compiled `default.metallib`, with no
  OpenGLES/GLKit linkage or `projectm_opengl_` symbols.
- The project now selects Daniel's personal team `GKR8ZY2KBN` with automatic
  signing. Xcode GUI built and installed bundle version `24` on Daniel's
  iPhone; `codesign --verify --deep --strict` passed and the embedded profile
  matches `GKR8ZY2KBN.com.thnikkaman.ProjectMD`.
- After the one-time Developer App trust action, `xcrun devicectl device
  process launch` returned `RC:0`; `device info apps` reports version `0.2.0`,
  bundle version `24`, and the process remained alive on Daniel's paired iPhone.
- A QuickTime capture of the physical screen produced
  [`ProjectMD-iphone.png`](../ProjectMD-iphone.png). The frame shows the Metal
  canvas and diagnostics at `59.8 FPS`, `4.56 ms`, and `Estimated misses: 0`.
  Appium WebDriverAgent preparation was attempted but its SSH-side codesign
  step returned `errSecInternalComponent`; the direct Xcode/devicectl launch
  and QuickTime screen capture are the authoritative physical smoke evidence.

Remaining gates are the dedicated pipeline/ABI/off-screen tests, feature
parity corpus, and physical-device performance, memory, thermal, latency, and
broader interaction validation.

The execution-level specification for those remaining gates is
[`PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md`](PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md).
It defines the pinned projectM 4.1.7 oracle, 9,796-preset corpus closure,
shader/resource conformance, profiling artifacts, device matrix, sustained
thermal protocol, and release claim criteria.

## 1. Outcome

ProjectMD will ship an iOS target whose rendering path is Metal-only while
preserving the useful projectM/MilkDrop behavior that the current OpenGL ES
path provides.

This port has two distinct completion levels:

1. **Metal cutover:** the app renders through `MTKView`, the release target no
   longer imports GLKit or links OpenGLES, and the existing translated Metal
   feature set is usable on simulator and physical iPhone targets.
2. **projectM parity:** the Metal path handles the projectM features exercised
   by the accepted preset corpus, including equations, feedback, waveforms,
   shapes, textures, blur, transitions, and supported custom shader bodies.

The first level is a necessary milestone, not permission to claim full
projectM compatibility. Diagnostics and documentation must continue to say
which feature classes are translated, unsupported, or falling back until the
parity gates are complete.

## 2. Baseline before this implementation

The repository did not start from zero. At the `189e51e` baseline it contained
both a connected OpenGL runtime path and a disconnected Metal implementation:

- `ContentView` currently instantiates `ProjectMDNativeVisualizerView`, which
  creates an `EAGLContext`, hosts a `GLKView`, and calls the native projectM
  OpenGL renderer.
- `ProjectMDNativeProjectMBridge.mm` owns the projectM 4.1.7 handle and calls
  `projectm_opengl_render_frame` and
  `projectm_opengl_set_target_framebuffer`.
- `ProjectMD.xcodeproj` runs `Tools/BuildProjectMNativeIOS.sh`, links the
  generated `libprojectM-ios.a`, and explicitly links `OpenGLES`.
- `Sources/ProjectMDApp.swift` still contains `MetalVisualizerView` and a large
  `MetalPreviewRenderer` with feedback textures, render-family pipelines,
  waveform/shape passes, imported textures, transitions, and render
  diagnostics.
- The latest commit removed `Sources/ProjectMDRenderer.metal`, but the Swift
  renderer still asks the default Metal library for its entry points. The
  previous revision contains 1,483 lines of recoverable MSL for the main
  renderer functions. It does not contain the new `projectmd_shape_vertex` or
  `projectmd_shape_fragment` functions that the same commit added to the Swift
  pipeline contract. Reconnecting the Swift renderer requires both restoring
  the historical MSL and implementing/reconciling those missing shape entry
  points; otherwise pipeline creation will fail.
- `ProjectMDProjectMBridge.c` and the vendored projectM-Eval sources are
  renderer-independent. They evaluate expressions and shape state and should
  remain available to the Metal path.
- The project has no XCTest target. At baseline,
  `Tools/RendererChecks.sh` was a static contract check for the native OpenGL
  bridge; the implementation replaces it with Metal source/target checks and
  a forbidden-dependency gate.
- The vendored projectM renderer contains OpenGL operations in framebuffer,
  texture, sampler, shader, transition, copy, blur, waveform, shape, mesh,
  filter, echo, border, and final-composite code. Merely changing the hosting
  view does not port those semantics.

## 3. Scope

### In scope

- Restore and reconnect the existing Metal renderer as the initial backend.
- Make the iOS application target compile and link without GLKit or OpenGLES.
- Preserve the app-owned PCM boundary and real-time audio safety.
- Preserve preset selection, imported presets/textures, transitions,
  favorites, auto-cycle, frame-rate/quality controls, and diagnostics.
- Establish a renderer-neutral preset/frame representation so parser and
  equation work are not embedded in SwiftUI or Metal command encoding.
- Port projectM render behavior by feature class, with OpenGL reference output
  and deterministic audio fixtures.
- Define and implement a supported strategy for MilkDrop custom shader bodies.
- Add automated core, shader, renderer-contract, and visual-regression tests.
- Validate simulator and generic arm64 iPhone builds on `dan@macmini`, followed
  by physical-device performance and thermal testing.

### Out of scope for the initial cutover

- Pixel-identical output between OpenGL and Metal. The APIs differ in sampling,
  precision, coordinate conventions, and color handling; parity is semantic
  and visual, measured with calibrated tolerances.
- Supporting every arbitrary MilkDrop shader in the first Metal release.
- Replacing the audio player, changing the PCM ownership boundary, or adding
  system-wide audio capture.
- Removing the vendored upstream projectM source tree. OpenGL source may remain
  under `vendor/` for provenance and reference, but it must not compile or link
  into the Metal-only iOS target.
- Broad UI redesign unrelated to the renderer migration.

## 4. Target architecture

```text
SwiftUI controls
      |
      v
MetalVisualizerView (MTKView ownership and lifecycle)
      |
      v
ProjectMDMetalRenderer
  |-- MetalPipelineLibrary
  |-- Feedback/transition texture set
  |-- Draw-pass encoders
  |-- Frame resources and diagnostics
      ^
      |
MetalFramePlan
  |-- evaluated frame parameters
  |-- waveform/shape geometry
  |-- texture and sampler bindings
  |-- blend/filter/transition operations
      ^
      |
ProjectMDPresetRuntime
  |-- preset parser and typed PresetIR
  |-- projectM-Eval expression programs
  |-- persistent q/reg/megabuf state
      ^
      |
PCMAdapter -> immutable AudioFrameSnapshot
```

The key architectural rule is that preset parsing and equation evaluation
produce a typed frame plan; they do not issue Metal commands. The Metal
renderer consumes that plan on its rendering thread and owns all GPU objects.
This separation makes behavior testable without a drawable and prevents
graphics details from leaking into SwiftUI.

## 5. Core decisions

### 5.1 Use the existing Metal implementation as the cutover scaffold

The disconnected Metal renderer already covers feedback, several procedural
families, waveform and shape overlays, textures, transitions, and diagnostics.
Restoring it gives the project a fast path to a Metal-only binary and preserves
work already present in git history.

It is not treated as complete projectM output. Feature parity remains a
separate workstream with explicit fixtures and acceptance evidence.

### 5.2 Keep projectM-Eval, remove the OpenGL renderer from the app target

The expression engine is independent of OpenGL and already crosses a narrow C
boundary. It should continue to evaluate supported per-frame and shape
expressions. The projectM OpenGL static archive, GLKView host, and native GL
bridge are removed from the iOS target after Metal launch stability is proven.

### 5.3 Introduce a typed intermediate representation before expanding parity

`ProjectMDPreset` currently mixes parsed source data, fallback defaults,
render-family routing, equation state, and Metal-facing values. Adding more
feature classes directly to that type and to the 2,686-line app file would make
the port increasingly fragile.

The port will introduce:

- `PresetIR`: immutable parsed preset data and source diagnostics.
- `PresetProgram`: compiled projectM-Eval programs and persistent state.
- `AudioFrameSnapshot`: immutable, bounded audio inputs for one frame.
- `MetalFramePlan`: evaluated scalar values, geometry, draw operations,
  resources, and transition state for one render.
- `RendererCapabilities`: an explicit list of supported feature classes.

Unsupported syntax must produce structured diagnostics and a defined fallback;
it must not silently select an unrelated visual family.

### 5.4 Treat custom shader translation as a measured design decision

MilkDrop custom warp/composite shaders are the hardest compatibility boundary.
The implementation must begin with a bounded spike comparing two approaches:

1. Extend the vendored HLSL parser with an MSL generator and compile generated
   MSL through Metal.
2. Translate the parser AST to a project-owned shader IR, then emit MSL from
   that IR.

A SPIR-V/SPIRV-Cross route may be prototyped only if it can be built for iOS,
fits the distribution and licensing constraints, preserves the required
semantics, and does not create unacceptable binary/runtime overhead.

The choice is made from corpus results: compile coverage, visual behavior,
diagnostic quality, app size, cold compilation time, and maintainability. The
plan does not assume that arbitrary GLSL-to-MSL text replacement is safe.

## 6. Work breakdown and dependencies

### Phase 0 — Freeze the OpenGL reference

Purpose: preserve evidence before removing the only currently connected
reference renderer.

Tasks:

- **MP-000 — Record the baseline.** Save the commit, Xcode/SDK versions,
  simulator/device model, build commands, and known warnings.
- **MP-001 — Define the fixture corpus.** Include at minimum:
  `100-square.milk`, the checked-in curated presets, the ten MilkDrop3 archive
  fixtures when the local archive is available, generated 220/880/3520 Hz
  tones, sweep audio, silence, and a deterministic stereo PCM file.
- **MP-002 — Capture OpenGL references.** For every fixture, capture the first
  stable frame, a later frame, transition frames, diagnostics, and any load or
  shader errors. Store metadata beside each image rather than relying on file
  names alone.
- **MP-003 — Calibrate visual comparison.** Re-run the same OpenGL fixture
  several times to measure natural nondeterminism. Derive image-comparison
  tolerances from that data instead of choosing an arbitrary threshold.
- **MP-004 — Add a feature matrix.** Classify each fixture by equations,
  waveform modes, custom waves, shapes, textures, blur, filters, echo,
  transitions, warp shader, and composite shader usage.

Dependencies: none.  
Unblocks: every parity claim and the deletion of the OpenGL app path.  
Exit gate: reference artifacts are reproducible and each accepted fixture maps
to explicit feature classes.

### Phase 1 — Restore a buildable Metal renderer

Purpose: make the existing Metal code a real, testable target again.

Tasks:

- **MP-100 — Recover and reconcile the MSL source.** Restore
  `Sources/ProjectMDRenderer.metal` from the parent of `189e51e`, preserving
  provenance in the commit message. Do not reconstruct the 1,483-line shader
  manually. Then implement the missing `projectmd_shape_vertex` and
  `projectmd_shape_fragment` contract introduced by `189e51e`, matching
  `ProjectMDShapeGeometryVertex` and the normal/additive shape pipelines.
- **MP-101 — Re-add MSL to the Xcode target.** Verify it appears in Compile
  Sources and is present in the built default Metal library for Debug and
  Release configurations.
- **MP-102 — Add pipeline-contract tests.** Enumerate every function requested
  by `MetalPreviewRenderer` and fail if the default library lacks one or a
  pipeline cannot be created for the target pixel format.
- **MP-103 — Validate CPU/MSL ABI layouts.** Give every shared uniform and
  vertex structure an explicit layout contract. Assert size, alignment, and
  field offsets in host tests; mirror those contracts in MSL comments or
  generated declarations.
- **MP-104 — Make failures observable.** Replace silent `try?` pipeline
  creation with errors that identify the function, pixel format, and compiler
  message. Render a stable error surface instead of returning a black frame.
- **MP-105 — Prove a standalone frame.** Render feedback and presentation into
  an off-screen texture without SwiftUI, then verify non-empty output and
  feedback rotation across two frames.

Dependencies: MP-000.  
Unblocks: UI cutover and all later Metal feature work.  
Exit gate: clean builds create all required pipelines and the off-screen smoke
test produces changing frames.

### Phase 2 — Route the application through Metal

Purpose: connect the existing controls and runtime state to the Metal host.

Tasks:

- **MP-200 — Replace the visualizer host.** Change `ContentView` from
  `ProjectMDNativeVisualizerView` to `MetalVisualizerView` and pass the active
  preset, imported texture, frame rate, drawable quality, advanced-feature
  flag, expression evaluator, shape evaluator, PCM provider, diagnostics, and
  render statistics.
- **MP-201 — Match lifecycle semantics.** Define `isPaused`, app foreground/
  background handling, resize behavior, ScrollView visibility gaps, frame-rate
  changes, and resource recreation. The renderer must not encode against an
  invalid drawable.
- **MP-202 — Preserve controls.** Verify previous/next, imported presets,
  imported textures, favorites, shuffle, auto-cycle, 30/60 FPS, reduced/native
  resolution, playback start/pause/resume/stop, and diagnostics.
- **MP-203 — Preserve transition ownership.** Preset changes must reset
  expression state once, snapshot the outgoing texture once, and complete the
  transition without recreating playback or PCM state.
- **MP-204 — Add a Debug-only comparison switch.** Until MP-302 completes,
  allow developers to choose OpenGL reference or Metal in Debug builds. The
  Release configuration must not expose a user-facing backend selector.
- **MP-205 — Run launch and motion smoke tests.** Install on the iPhone
  simulator, launch, take two separated screenshots, and verify differing frame
  hashes plus nonzero frame counters.

Dependencies: MP-100 through MP-105.  
Unblocks: OpenGL target removal.  
Exit gate: the normal app UI runs through `MTKView`, controls remain functional,
and the accepted cutover fixtures do not crash or render a permanent black
surface.

### Phase 3 — Remove OpenGL from the iOS target

Purpose: make “Metal-only” a build fact rather than a runtime preference.

Tasks:

- **MP-300 — Decouple PCM headers.** Remove
  `ProjectMDNativeProjectMBridge.h` from `ProjectMDPCMLevel.h`. PCM transport
  must not expose a graphics backend.
- **MP-301 — Remove native GL sources from the target.** Delete target
  references to `ProjectMDNativeVisualizerView.swift` and
  `ProjectMDNativeProjectMBridge.mm/.h`. Remove the files after the final GL
  reference artifacts are secured.
- **MP-302 — Remove the GLES build phase.** Delete “Build native projectM GLES
  archive,” its generated-header search path, `libprojectM-ios.a`, `OpenGLES`,
  and the redundant C++ linker flag from Debug and Release settings.
- **MP-303 — Retire the build script.** Remove
  `Tools/BuildProjectMNativeIOS.sh` once no supported target invokes it. Keep
  upstream source and legal notices under `vendor/`.
- **MP-304 — Replace renderer checks.** Change `Tools/RendererChecks.sh` from
  checking GL bridge symbols to checking Metal source membership, shader entry
  points, feedback texture contracts, present-pass wiring, diagnostics, and
  absence of target-level GL dependencies.
- **MP-305 — Add forbidden-dependency gates.** Fail CI when non-vendored app
  code or Xcode build settings contain `GLKit`, `OpenGLES`, `EAGLContext`,
  `GLKView`, `projectm_opengl_`, or the GLES archive.
- **MP-306 — Inspect the product.** Check the built app’s linked frameworks and
  symbols. The release product must contain Metal/MetalKit and no OpenGLES or
  projectM OpenGL entry points.

Dependencies: MP-002 and MP-200 through MP-205.  
Unblocks: Metal-only release qualification.  
Exit gate: simulator and generic arm64 iPhone Debug/Release builds pass, the
app launches through Metal, and product inspection proves OpenGL is absent.

### Phase 4 — Modularize and harden the Metal backend

Purpose: establish maintainable ownership before adding more compatibility
logic.

Tasks:

- **MP-400 — Split the app monolith.** Move Metal hosting, renderer state,
  pipeline creation, frame resources, pass encoding, diagnostics, and shared
  GPU types out of `ProjectMDApp.swift` into focused files. Preserve behavior
  during the split.
- **MP-401 — Introduce `MetalPipelineLibrary`.** Create immutable pipeline
  state objects once per device/pixel-format combination and surface detailed
  construction errors.
- **MP-402 — Introduce `MetalFrameResources`.** Own feedback, transition,
  waveform, spectrum, shape, pixel-equation, and imported textures with clear
  resize and lifetime rules.
- **MP-403 — Bound frames in flight.** Use a semaphore/ring of per-frame
  buffers so CPU writes cannot race GPU reads. Avoid `waitUntilCompleted` in
  normal rendering.
- **MP-404 — Normalize coordinates and color.** Document and test Y direction,
  clip space, texture origin, half-texel behavior, sRGB/linear handling, alpha,
  and premultiplication.
- **MP-405 — Handle memory pressure.** Bound drawable resolution, history
  textures, imported texture dimensions, and transition allocations. Recreate
  resources safely after memory warnings or device changes.

Dependencies: MP-300 through MP-306.  
Unblocks: reliable feature-by-feature parity work.  
Exit gate: ownership is explicit, no per-frame pipeline creation occurs, GPU
resources survive resize/background cycles, and behavior matches the cutover
baseline.

### Phase 5 — Renderer-neutral preset runtime

Purpose: separate projectM semantics from Metal encoding.

Tasks:

- **MP-500 — Define `PresetIR`.** Represent parsed scalars, equations,
  waveforms, custom waves, custom shapes, texture references, filter flags,
  blur levels, echo, borders, motion vectors, warp/composite shader source,
  and source locations.
- **MP-501 — Define capability reporting.** A loaded preset records which
  features are native, translated, approximated, unsupported, or failed. Show
  this in diagnostics and fixture reports.
- **MP-502 — Extract equation compilation.** Move projectM-Eval program setup,
  variable registration, q/reg persistence, shape programs, and errors out of
  UI/controller code into `PresetProgram`.
- **MP-503 — Define `AudioFrameSnapshot`.** Copy only bounded level, spectrum,
  and waveform data needed by one frame. Rendering must never mutate the
  real-time audio store.
- **MP-504 — Define `MetalFramePlan`.** Evaluate one frame into immutable
  uniforms, waveform/shape geometry, texture bindings, blend modes, filters,
  and transition information.
- **MP-505 — Add parser/runtime tests.** Test standard aliases, source order,
  persistent variables, malformed values, unsupported code, multiple shapes
  and waves, imported paths, and reset-on-preset-change behavior.

Dependencies: MP-400 through MP-405.  
Unblocks: systematic feature parity.  
Exit gate: fixture parsing and frame evaluation run without a Metal device,
produce stable snapshots for deterministic inputs, and report unsupported
features explicitly.

### Phase 6 — Port projectM rendering semantics by feature class

Purpose: close parity in an order that respects render-pass dependencies.

#### 6A — Core feedback, warp, and final composite

- Port per-pixel mesh/warp behavior, decay, zoom, rotation, translation,
  wrapping, gamma, inversion, solarization, brighten/darken, and final
  composite ordering.
- Validate feedback read/write rotation and prevent sampling the active render
  target.
- Match projectM blend and sampler semantics rather than tuning each fixture by
  name.

#### 6B — Built-in waveforms and custom waves

- Port every accepted waveform mode and spectrum/wave smoothing behavior.
- Port custom wave init/per-frame/per-point programs, dots/lines/thickness,
  additive blending, scaling, separation, and color behavior.
- Generate bounded geometry in the frame plan and upload through reusable
  buffers.

#### 6C — Shapes and untextured primitives

- Port inner/outer borders, custom shapes, shape instances, textured shapes,
  thick outlines, additive blending, and per-instance equations.
- Preserve source ordering and blend ordering relative to waves and composite
  passes.

#### 6D — Fixed effects

- Port darken-center, motion vectors, video echo, borders, color filters, and
  any accepted stereo effect.
- Give each effect an isolated fixture before validating combinations.

#### 6E — Textures, noise, and blur

- Port texture search paths, built-in noise textures, imported textures,
  sampler modes, wrap/clamp behavior, and missing-resource diagnostics.
- Implement the projectM blur chain with explicit Metal passes and reusable
  intermediate textures.
- Validate texture orientation and color space independently of preset logic.

#### 6F — Preset transitions

- Port simple blend first, then circle, sweep, warp, plasma, and zoom-blur
  transitions used by the accepted corpus.
- Preserve outgoing and incoming preset state for the full transition and
  release temporary textures on completion.

#### 6G — Custom warp and composite shaders

- Complete the shader-translation spike described in section 5.4.
- Build a typed symbol/function compatibility table before code generation.
- Cache compiled Metal libraries by normalized source plus translator version.
- Bound generated source size and compilation work; never compile on the audio
  callback.
- Surface source line, translated line, unsupported symbol, and Metal compiler
  message in diagnostics.
- Fall back to the closest fixed-function path only when the capability report
  identifies the fallback; do not silently substitute a procedural style.

Dependencies: MP-500 through MP-505. Within Phase 6, core feedback precedes
effects and transitions; textures precede textured shapes and texture-using
custom shaders.  
Unblocks: projectM parity qualification.  
Exit gate: every feature row in the accepted corpus is either passing or has an
explicit, user-approved unsupported classification. No accepted preset crashes,
hangs, leaks unbounded resources, or silently changes render family.

### Phase 7 — Automated conformance and visual regression

Purpose: make parity repeatable and prevent the Metal path from drifting.

Tasks:

- **MP-700 — Add `ProjectMDCoreTests`.** Cover parsing, equation state, frame
  plans, audio snapshots, capability reports, and transition state machines.
- **MP-701 — Add Metal contract tests.** On a Metal-capable test host, create
  every pipeline, allocate every texture class, encode each pass, and assert
  command-buffer completion without validation errors.
- **MP-702 — Add golden renderer tests.** Render fixed timestamps and PCM into
  off-screen textures. Compare against approved Metal goldens and, during the
  port, the calibrated OpenGL references.
- **MP-703 — Add shader corpus tests.** Parse/translate/compile every custom
  shader in the accepted corpus and produce a coverage report grouped by
  unsupported syntax.
- **MP-704 — Add transition sequence tests.** Capture beginning, midpoint, and
  completion frames and verify state cleanup.
- **MP-705 — Add runtime smoke automation.** Build, boot simulator, install,
  launch, confirm the process remains alive, capture separated frames, verify
  motion, and collect diagnostics.
- **MP-706 — Add CI gates.** Run source checks and core tests everywhere; run
  Xcode, Metal pipeline, simulator, and golden tests on a pinned macOS/Xcode
  worker.

Dependencies: starts with MP-100 and expands with every later phase.  
Unblocks: release confidence and safe refactoring.  
Exit gate: every supported feature has a deterministic automated test or a
documented physical-device-only test with recorded evidence.

### Phase 8 — Performance and physical-device acceptance

Purpose: verify that the port is suitable for sustained music visualization,
not merely correct in a simulator.

Tasks:

- Measure CPU frame-plan time, CPU command-encoding time, GPU time, present
  cadence, memory, texture allocation churn, dropped frames, audio-to-visual
  latency, battery use, and thermal state.
- Profile representative low-, medium-, and high-complexity presets at 30/60
  FPS and reduced/native drawable quality.
- Establish budgets from the supported physical device matrix and measured
  OpenGL baseline. Do not invent universal performance numbers before data is
  collected.
- Remove per-frame allocations, redundant texture uploads, synchronous GPU
  waits, and repeated parser/shader work found by profiling.
- Verify pause/resume, app background/foreground, audio interruptions, route
  changes, repeated preset changes, long auto-cycle sessions, and memory
  warnings.

Dependencies: Metal-only cutover plus representative Phase 6 coverage.  
Unblocks: release.  
Exit gate: accepted devices sustain the chosen quality presets without thermal
failure, unbounded memory growth, audio underruns, or unacceptable latency;
results are recorded separately by device and quality setting.

### Phase 9 — Cleanup, documentation, and release

Purpose: make the architectural result clear and supportable.

Tasks:

- Rename `MetalPreviewRenderer` to `ProjectMDMetalRenderer` once it is the sole
  backend and no longer a preview.
- Remove obsolete backend toggles, diagnostics, comments, and handoff text.
- Update `README.md`, `ARCHITECTURE.md`, `IOS_RENDERER_PLAN.md`, and
  `ROADMAP.md` to describe the Metal-only target and the exact compatibility
  level.
- Preserve LGPL notices and document any modifications retained in vendored
  projectM components.
- Publish a feature/corpus compatibility report with known unsupported shader
  constructs and fallback behavior.
- Tag the first Metal-only release only after Debug and Release simulator,
  generic device, runtime, conformance, and physical-device gates pass.

Dependencies: MP-300 through MP-306 and all release-required Phase 6–8 gates.  
Exit gate: documentation matches the binary, support diagnostics identify
renderer/capability failures, and release artifacts contain no OpenGL linkage.

## 7. Dependency graph

```text
MP-000 baseline
  +--> MP-001 fixture corpus --> MP-002 GL captures --> MP-003 calibration
  |                               +---------------> MP-004 feature matrix
  |
  +--> MP-100 restore MSL --> MP-101 target membership --> MP-102 pipelines
                                +--> MP-103 ABI checks
                                +--> MP-104 errors
                                +--> MP-105 off-screen frame
                                           |
                                           v
                                      MP-200 UI cutover
                                           |
                          MP-201..205 lifecycle/controls/smoke
                                           |
                MP-002 --------------------+
                                           v
                              MP-300..306 remove OpenGL
                                           |
                                           v
                              MP-400..405 harden backend
                                           |
                                           v
                              MP-500..505 preset runtime
                                           |
                                           v
                              Phase 6 feature parity
                                           |
                 MP-700..706 tests <-------+-------> Phase 8 profiling
                                           |
                                           v
                                  Phase 9 release
```

## 8. Recommended pull-request sequence

1. **Reference harness and fixture matrix** — MP-000 through MP-004.
2. **Restore Metal source and pipeline tests** — MP-100 through MP-105.
3. **Connect Metal in Debug and validate controls** — MP-200 through MP-205.
4. **Remove OpenGL from the iOS target** — MP-300 through MP-306.
5. **Modularize renderer ownership** — MP-400 through MP-405.
6. **Extract preset runtime and frame plan** — MP-500 through MP-505.
7. **Land parity slices** — one feature class and its fixtures/tests per PR.
8. **Land shader translation** — spike/decision first, implementation second,
   corpus expansion in bounded follow-ups.
9. **Performance and release qualification** — Phase 8 and Phase 9.

Each PR must be behavior-preserving outside its named feature class, include
its validation evidence, and leave simulator and generic-device builds green.

## 9. Verification commands and evidence

The exact simulator UUID may change; resolve an available iPhone destination
before running these commands.

```sh
xcodebuild -list -project ProjectMD.xcodeproj

xcodebuild \
  -project ProjectMD.xcodeproj \
  -scheme ProjectMD \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/ProjectMDMetalSimulator \
  CODE_SIGNING_ALLOWED=NO \
  build

xcodebuild \
  -project ProjectMD.xcodeproj \
  -scheme ProjectMD \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/ProjectMDMetalDevice \
  CODE_SIGNING_ALLOWED=NO \
  build

ssh dan@macmini \
  'xcrun devicectl device info apps \
    --device C767193C-C430-5767-8DCE-F68B7CCF3370 \
    --bundle-id com.thnikkaman.ProjectMD'

ssh dan@macmini \
  'xcrun devicectl device process launch \
    --device C767193C-C430-5767-8DCE-F68B7CCF3370 \
    com.thnikkaman.ProjectMD'

./Tools/RendererChecks.sh

rg -n 'GLKit|OpenGLES|EAGLContext|GLKView|projectm_opengl_|libprojectM-ios' \
  Sources Tools ProjectMD.xcodeproj --glob '!Tools/RendererChecks.sh'
```

Expected final result of the last command: no matches. The separate vendored
upstream source and historical documentation may still contain OpenGL terms.

For every release candidate, retain:

- build logs for Debug and Release simulator/device targets;
- renderer contract and unit-test results;
- shader corpus coverage report;
- visual comparison report and approved diffs;
- simulator launch/motion evidence;
- physical-device performance, memory, thermal, and latency measurements;
- linked-framework/symbol inspection proving OpenGL is absent.

## 10. Risks and mitigations

| Risk | Consequence | Mitigation |
|---|---|---|
| Reconnecting Swift before restoring MSL | Black output and nil pipelines | MP-100 through MP-105 precede UI cutover |
| Calling the translated subset a full port | Compatibility regressions hidden by procedural fallbacks | Separate cutover/parity gates and capability reports |
| Deleting GL before capturing references | No trustworthy visual oracle | MP-002 blocks MP-301/302 |
| Growing `ProjectMDApp.swift` further | Renderer changes become unsafe and hard to test | MP-400 modularization before broad parity work |
| CPU and MSL layouts diverge | Corrupt uniforms/vertices and device-specific artifacts | Explicit ABI contracts and tests in MP-103 |
| Runtime shader translation is incomplete | Imported presets fail or render incorrectly | Corpus-driven translator spike and structured failures |
| GPU reads buffers while CPU rewrites them | Flicker, corruption, intermittent device failures | Bounded frames in flight and per-frame resources |
| Texture orientation/color mismatch | Visually wrong presets despite correct math | Isolated coordinate/color tests in MP-404 |
| Simulator-only validation | Device thermal, memory, and cadence failures ship | Mandatory Phase 8 physical-device gate |
| Missing ignored MilkDrop3 archive | False sense of corpus coverage | Treat the archive as an explicit test prerequisite, never replace it silently |
| Vendor modifications become unmaintainable | Upstream updates become difficult | Keep changes isolated, documented, and covered by conformance tests |

## 11. Definition of done

The OpenGL-to-Metal port is complete only when all of the following are true:

- The iOS Debug and Release products use `MTKView` and Metal command buffers.
- App/Xcode target sources and build settings contain no GLKit/OpenGLES host,
  GLES archive phase, or projectM OpenGL bridge.
- Product inspection confirms no OpenGLES framework or `projectm_opengl_`
  symbols are linked.
- App-owned PCM reaches the preset runtime and Metal frame plan without work
  being added to the real-time audio callback.
- Preset selection, imports, textures, transitions, playback lifecycle,
  favorites, shuffle, auto-cycle, quality controls, and diagnostics work on the
  Metal path.
- Every supported feature class has automated parser/runtime/render coverage.
- Every fixture in the accepted corpus has a recorded result and no silent
  procedural substitution.
- Custom shader support has a documented syntax/capability contract and
  actionable translation/compiler diagnostics.
- Simulator and generic arm64 device builds, runtime motion smoke tests,
  visual regressions, and physical-device performance gates pass.
- Documentation states the actual compatibility level and remaining known
  limitations without describing the disconnected OpenGL path as current.
