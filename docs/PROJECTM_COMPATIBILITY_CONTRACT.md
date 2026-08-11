# ProjectMD projectM Compatibility Contract

Status: draft execution contract; not a full-parity approval  
Contract revision: 0.1  
Reference: vendored projectM `4.1.7` and
[`PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md`](PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md)

## Purpose

This document defines what ProjectMD may call projectM-compatible. It separates
the product boundary from the implementation status. A feature being present
in a Swift model, C bridge, or Metal shader is not evidence that the feature
passes this contract.

## Claim levels

| Level | Meaning | Release treatment |
|---|---|---|
| MUST | Required for the full projectM parity claim | Any unresolved row blocks the claim |
| SHOULD | Required for a high-quality release but may be scoped by product decision | Must have an approved exception |
| MAY | Optional extension or optimization | Must not change MUST behavior |
| EXCLUDED | Outside the approved product boundary | Must be reported as unsupported, never silently dropped |

## Pinned inputs

- Reference source: vendored projectM `4.1.7`.
- Preset input: the content-addressed accepted corpus and its provenance
  manifest; files without provenance are not accepted by default.
- Audio input: deterministic PCM fixtures with sample rate, channel layout,
  sample bytes, timestamps, and reset boundaries recorded in the manifest.
- Randomness: explicit seed and deterministic texture/random-stream state.
- Runtime: iPhone/iOS 17 or newer with Metal as the production graphics API.
- Oracle: a separately built reference runner; its OpenGL implementation is a
  test oracle only and is never linked into the iOS product.

## MUST semantic contract

1. Parse accepted `.milk` fields, aliases, sections, continuations, code-block
   source order, shader-version declarations, and defaults without silent
   drops.
2. Preserve the initialization and per-frame ordering of projectM expressions,
   including `q1..q32`, `reg`, `megabuf`, `gmegabuf`, `t`, audio values, and
   reset/transition boundaries.
3. Evaluate per-pixel and per-vertex inputs using the projectM coordinate and
   state contract. The ten mutable warp fields are `zoom`, `zoomexp`, `rot`,
   `warp`, `cx`, `cy`, `dx`, `dy`, `sx`, and `sy`.
4. Evaluate four custom-wave slots and four custom-shape slots with the same
   init/frame/point or instance state lifetime and source order.
5. Produce projectM-compatible waveform, spectrum, loudness, attenuation,
   alignment, and audio timing values from the same deterministic PCM input.
6. Preserve explicit error behavior for malformed expressions, unsupported
   resources, invalid shader sources, and resource-load failures.

## MUST render contract

The logical pass sequence is the compatibility ABI:

1. snapshot audio and frame context;
2. resize feedback/motion resources;
3. run per-frame expressions;
4. draw motion vectors after the first frame;
5. orient previous feedback into the main surface;
6. evaluate the per-pixel mesh and warp shader;
7. update requested blur levels;
8. draw custom shapes in slot order;
9. draw custom waves in slot order;
10. draw the built-in waveform;
11. draw darken-center and borders;
12. orient the compositing input;
13. run composite shader or video echo and old-style filters;
14. present and swap feedback surfaces.

Pass fusion is allowed only when a differential fixture proves equivalent
sampling, precision, blend state, ordering, and feedback behavior.

The contract covers feedback, orientation, mesh topology, warp/composite
shaders, blur levels, video echo, old-style filters, borders, darken-center,
motion vectors, built-in waveforms, all four custom waves, all four custom
shapes, textures, noise/random resources, and built-in transitions.

## MUST resource and shader contract

- Resource paths resolve relative to the approved preset/resource root and may
  not escape it.
- Missing, malformed, or unsupported resources receive a machine-readable
  verdict with source path and reason.
- Shader translation is typed, bounded, source-mapped, cache-keyed by source,
  capability, format, and toolchain, and reflected before pipeline creation.
- No unsupported shader body may be replaced by a visually themed procedural
  function while being reported as supported.
- Compile/decode work is bounded and asynchronous with an explicit loading or
  failure state; it cannot block the audio callback or create an unbounded
  render queue.

## MUST numerical and visual contract

- Exact equality is used for categorical state, source hashes, pass order,
  slot order, errors, and resource identity.
- Field-specific tolerances are approved in the fixture manifest; a global
  epsilon is not sufficient.
- Visual fixtures compare reference and candidate at fixed viewport, seed,
  audio, timestamps, pixel format, and capture points. Temporal feedback and
  transitions require sequence comparisons.
- Masks are source-controlled, bounded, reported by area, and cannot grow to
  hide a regression.
- Cross-API rasterization noise may be tolerated only after reference
  repeatability calibration; missing content or a different render graph is a
  failure, not noise.

## MUST performance and safety contract

- The audio callback performs no lock, allocation, I/O, parser, FFT, compiler,
  renderer, or synchronous dispatch work.
- CPU-written GPU data has bounded frames-in-flight ownership.
- Stable frames do not create pipelines, samplers, size-stable textures, or
  renderer-owned heap allocations.
- Cadence, CPU/GPU tails, memory, audio, latency, energy, lifecycle, and
  thermal evidence are measured on named physical devices using the approved
  qualification protocol.
- Simulator and tethered runs are clearly labeled and cannot satisfy physical
  device thermal or unplugged-energy gates.

## Explicit boundary and exclusions

The contract excludes projectM desktop playlist/UI behavior, SDL/window-system
behavior, operating-system audio capture, byte-identical cross-GPU images, and
upstream features that projectM `4.1.7` does not implement. Each excluded or
unimplemented corpus feature must appear in the discrepancy ledger with an
owner and review date.

## Current decision

This contract is not ratified. The current Metal target is a bounded translated
subset; the accepted MUST set has open semantic, shader, resource, differential,
and physical qualification work. Until the release qualification report is
approved, ProjectMD must describe itself as a Metal port in progress rather
than a full projectM renderer.
