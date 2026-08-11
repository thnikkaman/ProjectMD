# ProjectMD Performance Budgets

Status: provisional engineering baseline; not ratified for release  
Revision: 0.3  
Plan: [`PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md`](PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md)

## Authority and interpretation

These budgets are measurement rules and initial targets, not a claim that the
current implementation has qualified. A budget becomes a release promise only
after it is ratified for a named device tier, quality, cadence, scenario,
ambient, and run duration. A simulator result cannot ratify a physical-device
thermal or energy budget.

All reports must preserve p50, p95, p99, max, sample count, valid duration,
warm-up rule, run fingerprint, and invalid/aborted events. Percentiles from
different device/configuration fingerprints must not be merged.

## Initial target framework

| Metric | Provisional target | Hard invariant |
|---|---:|---|
| Presentation interval at 60 FPS | p95 <= 20.833 ms during interim smoke; ratify tighter device target | Report misses and max; average FPS is insufficient |
| Presentation interval at 30 FPS | p95 <= 41.667 ms during interim smoke | No sustained cadence collapse |
| CPU encode time | p95 <= 4.0 ms for current simulator interim run; candidate physical target <= 25% of deadline | No normal GPU wait on render thread |
| GPU command time | p95 <= 11.667 ms for current simulator interim run; candidate physical target <= 70% of deadline | No command/API validation errors |
| Frame queue depth | <= 1 in steady state | No unbounded backlog or stale frame plan |
| Stable-frame renderer allocation | 0 renderer-owned heap allocations after warm-up | Any recurring allocation requires a trace and decision |
| Stable-frame resource churn | 0 size-stable pipeline/sampler/texture creations | In-flight resources remain alive until completion |
| Audio callback | Explicit headroom against the smallest I/O interval | 0 locks, allocations, I/O, FFT, parser, compiler, renderer, sync dispatch |
| Audio ring | 0 overrun/underrun | Every event is retained in telemetry |
| Memory slope | <= 10 MiB/minute for interim simulator smoke; candidate release target < 1 MiB/minute over 60 min | No warning/termination; ratify per memory class |
| Thermal state | Nominal/fair for standard fixed-quality run | Serious beyond grace interval and any critical state fail standard tier |
| Audio-to-visual latency | Candidate p95 <= 50 ms | Measure ingress, analysis, plan, GPU, display, and end-to-end markers |
| Warm preset switch | Candidate p95 <= 250 ms to a usable frame | Playback must not stall |
| Cold heavy preset | Candidate p95 <= 2 s or explicit loading state | No callback/display deadlock |
| Unplugged energy | No unexplained >10% regression against same-device baseline | Tethered traces are diagnostic only |

The 4/11.667/20.833/10 values are explicit interim simulator budgets used by
the qualification report. They do not replace the tighter candidate budgets
or the physical-device matrix.

## Current evidence

| Run | Platform | Samples / duration | CPU p95 | GPU p95 | Interval p95 | Memory slope | Thermal/errors | Verdict |
|---|---|---:|---:|---:|---:|---:|---|---|
| `simulator-v5-30s` | iPhone 17 simulator, iOS 26.5 | 2,775 / 46.248 s | 2.905 ms | 0.306 ms | 16.735 ms | 0.223 MiB/min | 0 serious/critical; 0 command errors | PASS interim simulator only |
| `simulator-v18-release-motion-60s` | iPhone simulator, iOS 26.5 | 4,290 post-warmup / 71.479 s | 1.785 ms | 0.357 ms | 16.715 ms | -0.394 MiB/min | 0 serious/critical; 0 command errors | PASS interim simulator only; MRT/motion path |
| `simulator-v20-release-blur-60s` | iPhone simulator, iOS 26.5 | 3,920 post-warmup / 65.309 s | 1.786 ms | 0.358 ms | 16.713 ms | -0.015 MiB/min | 0 serious/critical; 0 command errors | PASS interim simulator only; six-pass blur path |
| `simulator-v21-release-composite-grid-60s` | iPhone simulator, iOS 26.5 | 3,847 post-warmup / 64.102 s | 1.849 ms | 0.364 ms | 16.718 ms | -0.204 MiB/min | 0 serious/critical; 0 command errors | PASS interim simulator only; composite-grid path |
| physical smoke build 24 | iPhone 12 Pro Max | short capture | not a sustained distribution | not a qualified trace | not a qualified trace | not measured | visible launch only | smoke only |

Artifacts for the v5 row:

- `tests/artifacts/qualification/simulator-v5/telemetry.jsonl`
- `tests/artifacts/qualification/simulator-v5/report.txt`
- `tests/artifacts/qualification/simulator-v5/screenshot.png`

Artifacts for the v18 row:

- `tests/artifacts/qualification/simulator-v18-telemetry.jsonl`
- `tests/artifacts/qualification/simulator-v18-report.txt`
- `tests/artifacts/qualification/simulator-v18-screenshot.png`

Artifacts for the v20 row:

- `tests/artifacts/qualification/simulator-v20-telemetry.jsonl`
- `tests/artifacts/qualification/simulator-v20-report.txt`
- `tests/artifacts/qualification/simulator-v20-screenshot.png`

Artifacts for the v21 row:

- `tests/artifacts/qualification/simulator-v21-telemetry.jsonl`
- `tests/artifacts/qualification/simulator-v21-report.txt`
- `tests/artifacts/qualification/simulator-v21-screenshot.png`

## Ratification requirements

Before any value is marked `RATIFIED`, collect at least three valid repetitions
per device/scenario/configuration, use the approved preconditioning protocol,
record environment fingerprints, and retain the matching Instruments/Metal
trace when the metric depends on an external tool. Ratification must include:

1. minimum and worst supported device tiers;
2. 30/reduced, 30/native, 60/reduced, and 60/native where intended;
3. low, medium, high, and extreme complexity clusters;
4. cold and warm caches, transitions, textures, blur, audio, and lifecycle;
5. 30-minute standard, 60-minute high-complexity, 120-minute realistic, and
   four-hour endurance durations where required;
6. controlled ambient, unplugged energy, battery range, brightness, case, and
   Low Power Mode policy;
7. correctness fixture hash before timing and post-run discrepancy review.

## Statistical rules

- Warm-up exclusion is fixed in the scenario manifest before inspecting data.
- Report p50/p95/p99/max and p99.9 only when the sample count supports it.
- A same-device p95 change <=10% is noise until repeated or trace-attributed.
- A >10% drift triggers investigation; >20% or three consecutive >10% drifts
  fails the candidate pending explanation.
- Invalid samples are counted and categorized rather than silently removed.
- A performance pass never overrides a semantic, visual, audio, lifecycle,
  command-error, or thermal hard failure.

## Open ratification owners

| Decision | Package | Current state |
|---|---|---|
| Device tiers and physical availability | PQ-900 | OPEN; see `PROJECTM_DEVICE_MATRIX.md` |
| Exact per-tier budget values | PQ-901 | OPEN |
| Memory ceiling/slope | PQ-1003 | OPEN |
| Audio/display latency | PQ-1004 | OPEN |
| Fixed versus adaptive thermal service levels | PQ-1011/PQ-1012 | OPEN |
| Release matrix | PQ-1005 | OPEN |
