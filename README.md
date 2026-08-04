# ProjectMD

Current release: `0.2.0` (build `2`).

ProjectMD is an iPhone music visualizer based on the MilkDrop-compatible
[projectM](https://github.com/projectM-visualizer/projectm) rendering engine.

The first milestone is intentionally small: launch the app, obtain audio that
the app is allowed to process, feed PCM samples to projectM, and display moving
visualizations. The audio player will be kept behind an interface so the same
visualizer can later be embedded in a full music-player experience.

## Current status

The repository now contains a buildable SwiftUI iOS shell, a real upstream
projectM-Eval expression component, and the first translated Metal MilkDrop
subset. It does not yet include the upstream OpenGL projectM renderer or
physical-device runtime acceptance. See
[docs/ROADMAP.md](docs/ROADMAP.md) for the staged implementation plan and
[docs/HANDOFF.md](docs/HANDOFF.md) for the authoritative continuation point.

## First technical target

The first working app should:

1. Start with a bundled or user-selected audio file owned by ProjectMD.
2. Play that audio through an iOS audio engine.
3. Copy the same PCM stream into a projectM audio adapter.
4. Render one selected `.milk` preset at a stable display cadence.
5. Allow the user to pause, resume, and choose another preset.

The current Metal subset evaluates a deliberately small expression surface:
time/audio level, zoom, rotation, decay, warp, center/translation, and color.
It now eases into the translated stage and adds a procedural waveform overlay
driven by bounded three-band PCM analysis.
It is rendered through the bridge as an adaptation stage; it must not be
described as full projectM output or a general-purpose FFT implementation.

The bridge now links the C-only `projectM-Eval` component from the vendored
projectM `v4.1.7` source. A persistent evaluator program combines time and
the three analyzed audio bands, and feeds one bounded expression signal into
the translated Metal renderer on every frame. This proves a live upstream
expression-to-Metal data path; arbitrary preset equation blocks and the
upstream OpenGL engine remain separate future work.

Audio Diagnostic Mode freezes synthetic animation and displays the live PCM
RMS and three band measurements, making the audio-to-visualizer control path
inspectable during development.

The diagnostic screen also offers selectable generated test tones at 220 Hz,
880 Hz, and 3520 Hz so each analyzer band can be exercised deliberately.
Stop and reset audio clears the PCM levels and releases the audio engine, so
the tone can be changed without relaunching the app.
Pause and Resume preserve the active generated tone and expose the basic
playback lifecycle needed before replacing the test source with a file player.
The **Sweep** source moves continuously from 220 Hz to 3520 Hz over eight
seconds, making analyzer handoff visible in one run.
Three live vertical meters now mirror the numeric Bass/Mid/Treble readouts.
Choose audio file opens the iOS document picker and routes a selected,
app-authorized audio file through AVAudioPlayerNode and the same PCM tap.
When a selected file reaches its end, the playback state returns to stopped,
the PCM levels clear, and the completion is recorded diagnostically.
Selected files can optionally loop for continuous visualization sessions.
Selected-file playback also exposes a determinate progress bar that follows
elapsed duration, pauses with playback, and resets at loop boundaries.
The renderer bundles the projectM preset catalog, but test builds present only
the feature fixtures currently under review. The full bundled human-made
catalog remains importable for later compatibility work and is not included in
test rotation. It presents curated
built-in major styles—Concentric Feedback, Aurora Pulse, and Ember Spiral—plus
incremental feature fixtures, beginning with Offset Wave and the restored
100 Square projectM parser test. It now also includes Fractal Bloom, a
dedicated complex-plane iteration family with folded petals, audio-reactive
iteration depth, and feedback color. Each new renderer capability gets one
representative preset added to this list. Any individual `.milk` file can still
be imported for testing.
The shell also shows whether active playback is delivering PCM to the analyzer,
including a paused/held state.
Preset favorites persist locally, and Shuffle chooses from favorites when any
have been saved or from the full preset set otherwise.
An optional Auto-cycle visualizations toggle advances through the selected
preset set every 20 seconds without changing playback.
Persisted render settings provide 30/60 FPS and Reduced/Native drawable
quality choices.
Renderer diagnostics expose measured FPS, CPU encode time, frame count, and
cumulative drops in a compact overlay on the visualizer.
Long gaps caused by scrolling the visualizer off-screen are excluded from the
dropped-frame count.
The current adaptation presets are loaded from bundled `.milk`-style metadata
through a catalog service with safe fallback values. The loader now accepts
standard MilkDrop scalar aliases such as `fDecay`, `rot`, `wave_r`, `fWaveScale`,
and `fVideoEchoAlpha`; shader programs are not yet interpreted. Standard wave
and echo values also derive ring/orbit motion in the translated subset so the
catalog remains visually varied during this incremental implementation. A
bounded expression subset now evaluates common `per_frame_*` assignments for
time/audio-driven zoom, rotation, warp, decay, center/translation, and wave
color, including persistent local variables such as `vol` and `mtime` used by
real MilkDrop presets. Standard `wavecode_0`–`wavecode_2` equation blocks are
now parsed and applied per waveform sample, alongside the existing per-vertex
equations.
An external `.milk` file can also be imported; supported scalar fields apply
immediately, while unsupported equations and shaders safely fall back to the
translated subset.
Audio-file and preset importing share one routed picker so either button remains
usable. Imported presets stay active in the renderer and temporarily pause
auto-cycling until **Use built-in** is selected. The imported file is copied to
app-owned storage and restored after relaunch.
The PCM tap follows Resonance's channel-safe RMS convention for interleaved and
non-interleaved buffers while retaining ProjectMD's three Goertzel visualization
bands. ProjectMD remains a standalone validation harness until this path is
accepted for Resonance integration.
The complete control surface is vertically scrollable so the visualizer and
diagnostics remain reachable on shorter screens.

Imported textures persist by app-owned filename across simulator/device
container changes and are visibly composited in the final render pass for all
translated visualization families, not only shader-mode presets.

System-wide audio capture from unrelated apps is not assumed. iOS sandboxing
and media APIs make app-owned playback the reliable first target; microphone or
other approved audio sources can be added later.

## License

ProjectMD will need to preserve projectM's LGPL-2.1-or-later obligations and
audit every preset and texture pack before redistribution. See
[docs/LEGAL.md](docs/LEGAL.md).
