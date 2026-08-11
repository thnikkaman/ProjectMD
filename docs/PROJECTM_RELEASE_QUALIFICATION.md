# ProjectMD Release Qualification Record

Status: NOT READY; active qualification record  
Record revision: 0.3  
Date: 2026-08-10  
Plan: [`PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md`](PROJECTM_PARITY_AND_QUALIFICATION_PLAN.md)

## Release claim

No full projectM parity, pixel-perfect, sustained-60-FPS, thermally stable, or
all-presets claim is approved by this record. The current product is a Metal
port with a bounded translated subset and active parity work.

## Current gate summary

| Gate | Result | Evidence / blocker |
|---|---|---|
| Local source/whitespace checks | PASS | `git diff --check` |
| Corpus inventory | PASS | 9,833 files, 9,796 resources, 37 vendor tests; `Tools/CorpusConformance.sh` |
| PCM contract | PASS | `Tools/PCMLevelChecks.sh`; differential/latency coverage remains open |
| ProjectM-Eval bridge contract | PASS | `Tools/ProjectMBridgeChecks.sh`; full semantic differential remains open |
| Metal source contracts | PASS | `Tools/RendererChecks.sh`; arbitrary shader/render-graph parity remains open |
| Simulator build | PASS | Current-source Release build on `dan@macmini`, Xcode 26.6/iOS SDK 26.5; `tests/artifacts/qualification/simulator-v32/` |
| Unsigned arm64 iOS target build | PASS | Current-source Xcode build completed from `/tmp/projectmd-build-link` with `CODE_SIGNING_ALLOWED=NO` |
| Simulator interim soak | PASS | v32 report: 4,079 post-warmup samples / 67.971 s; CPU p95 1.640 ms, GPU p95 0.276 ms, cadence p95 16.722 ms, memory slope -12.262 MB/min |
| Physical signed build | BLOCKED | Latest attempt hit CodeSign `errSecInternalComponent`; keychain session repair required before a fresh v5 build |
| Physical sustained performance | NOT MEASURED | No accepted current-source physical trace; signing remains blocked |
| Physical thermal qualification | NOT MEASURED | No controlled unplugged 30/60/120-minute trace |
| Semantic differential | OPEN | Reference runner and frame-state comparison not complete |
| Visual/golden corpus | OPEN | No accepted full-corpus visual verdict |
| Shader/texture closure | OPEN | Arbitrary translator and dependency fixture closure pending |
| Release sign-off | BLOCKED | MUST rows remain OPEN/NOT MEASURED |

## Current simulator evidence

Run: `simulator-v21-release-composite-grid-60s`  
Platform: iPhone 17 Pro simulator, iOS 26.5  
Configuration: Release; semantic warp, motion-vector feedback, six-pass blur, and 32×24 composite grid  
Samples: 3,847 valid post-warmup command-buffer rows (4,145 total)  
Duration: 64.102 seconds  
CPU encode p95: 1.849 ms  
GPU p95: 0.364 ms  
Frame interval p95: 16.718 ms  
Memory slope: -0.204 MiB/min  
Thermal: zero serious/critical rows  
Command errors: 0  
Verdict: PASS against explicit interim simulator budgets; not a physical gate

Artifacts:

- [`simulator-v21-telemetry.jsonl`](../tests/artifacts/qualification/simulator-v21-telemetry.jsonl)
- [`simulator-v21-report.txt`](../tests/artifacts/qualification/simulator-v21-report.txt)
- [`simulator-v21-screenshot.png`](../tests/artifacts/qualification/simulator-v21-screenshot.png)

The v21 run exercises the MRT warp-coordinate output, motion-vector line pass,
six-pass blur pyramid, and composite-grid vertex/index path. The screenshot is
still a UI/diagnostics smoke artifact—not an accepted visual golden; semantic
differential, full-corpus visual comparison, and physical-device qualification
remain open.

The screenshot is a visual smoke artifact. The largely flat imported-preset
field is not approved as projectM visual parity.

## Current-source simulator-v32 evidence

The v32 run was launched with `PROJECTMD_QUALIFICATION_SCENARIO=simulator-v32-final-clean`
after deleting only the app-owned `ProjectMD-Qualification.jsonl` from the
simulator data container. It produced one run ID, 4,140 total rows, and 4,079
valid post-warmup rows over 67.971 seconds. Thermal state remained nominal;
there were no serious/critical thermal rows or command errors. This evidence
is a simulator interim gate and cannot close the physical performance or
thermal MUST rows.

Artifacts:

- [`simulator-v32 telemetry`](../tests/artifacts/qualification/simulator-v32/telemetry.jsonl)
- [`simulator-v32 report`](../tests/artifacts/qualification/simulator-v32/report.txt)
- [`simulator-v32 screenshot`](../tests/artifacts/qualification/simulator-v32/screenshot.png)

## Required release-candidate evidence

Before approval, attach the exact signed release product and content hashes for:

1. compatibility contract and discrepancy ledger with zero unresolved MUST
   discrepancies;
2. accepted corpus manifest, provenance, parser/evaluator reports, and no
   unknown preset verdicts;
3. reference/candidate semantic snapshots and visual temporal goldens;
4. shader translation/compile/reflection sweep and texture dependency report;
5. API/shader validation and product inspection showing no OpenGL target
   dependency;
6. per-device 30/60 quality and complexity-cluster runs;
7. memory, callback, latency, energy, and thermal timelines;
8. transition, lifecycle, interruption, memory-warning, and endurance results;
9. approved discrepancy review, legal/provenance review, and claim wording.

## Sign-off block

| Role | Name | Decision | Date | Evidence reviewed |
|---|---|---|---|---|
| Semantic owner | — | Pending | — | — |
| Metal owner | — | Pending | — | — |
| Harness/golden owner | — | Pending | — | — |
| Performance owner | — | Pending | — | — |
| Device qualification owner | — | Pending | — | — |
| Product claim approver | — | Pending | — | — |
| Legal/provenance reviewer | — | Pending | — | — |

## Requalification triggers

Invalidate mapped evidence after any change to the evaluator, parser, audio
analyzer, render graph, Metal source/compiler, pixel formats, resource
resolver, shader translator/cache, performance policy, Xcode/SDK/iOS, device
battery/repair, accepted corpus, fixture/golden, or signing product. The next
run must identify which prior matrix cells remain valid and which rerun.
