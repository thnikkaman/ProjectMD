# ProjectMD projectM Discrepancy Ledger

Status: active; no discrepancy is accepted as a full-parity result  
Last reviewed: 2026-08-10  
Contract: [`PROJECTM_COMPATIBILITY_CONTRACT.md`](PROJECTM_COMPATIBILITY_CONTRACT.md)

## Rules

- `OPEN` means the behavior is known or suspected to diverge and needs work.
- `BLOCKED` means an external prerequisite prevents the next measurement; it
  does not mean the implementation is complete.
- `XFAIL` is allowed only after product/engineering approval, with scope,
  impact, owner, and review date. No current row is an approved XFAIL.
- A visually plausible frame cannot close a semantic discrepancy.
- Every closed row must link a reproducible fixture, report, and source hash.

## Ledger

| ID | Area | Difference or missing proof | Severity | Status | Evidence / next action |
|---|---|---|---|---|---|
| DISC-001 | Renderer authority | The iOS target uses the translated Metal renderer; the upstream projectM OpenGL renderer is not linked as a production-equivalent implementation. | MUST | OPEN | `Sources/ProjectMDRenderer.metal`; close with render-graph differential coverage, not by relinking OpenGL. |
| DISC-002 | Render graph | Feedback orientation, warp mesh, blur, echo, filters, borders, motion vectors, and transitions are bounded approximations rather than a proven upstream pass graph. | MUST | OPEN | Compare pass snapshots and temporal frames through PQ-400…418. |
| DISC-003 | Expressions | ProjectM-Eval is now the production frame-evaluation authority; the Swift path remains only as an availability fallback, and semantic differential coverage for coercion, memory limits, and side-effect ordering is incomplete. | MUST | OPEN | `Tools/ProjectMBridgeChecks.sh`; close with PQ-200…224 and reference snapshots. |
| DISC-004 | Per-pixel | The C bridge compiles raw per-pixel assignments and uploads ten mutable fields, but mesh evaluation and frame/vertex differential coverage are incomplete. | MUST | OPEN | `Tools/ProjectMBridgeChecks.sh`; add reference state/mesh fixtures. |
| DISC-005 | Custom waves/shapes | Four bridge contexts exist for each feature, but geometry, batching, blend, texture, and source-order equivalence are not closed. | MUST | OPEN | Bridge checks are semantic-core evidence only; close through PQ-505 and PQ-509 fixtures. |
| DISC-006 | Shader translation | Arbitrary warp/composite shader parsing, typed translation, reflection, source mapping, and long-tail corpus coverage are incomplete. Unsupported bodies can still reach an explicitly labeled procedural fallback. | MUST | OPEN | PQ-600…616; every accepted source needs PASS or approved scope decision. |
| DISC-007 | Resources | The main Cream of the Crop corpus has no complete dependency texture set; MilkDrop3 resources are an ignored, provenance-dependent fixture. | MUST | OPEN | PQ-012 and PQ-620…625; no silent generated replacement. |
| DISC-008 | Audio | The 576/480/1024 analyzer and local PCM contracts pass, but reference differential, sample-rate coverage, route changes, and physical audio-to-visual latency remain open. | MUST | OPEN | `Tools/PCMLevelChecks.sh`; close with PQ-300…315 and PQ-1004. |
| DISC-009 | Visual evidence | No deterministic off-screen reference runner, golden manifest, temporal comparator, or full accepted-corpus visual verdict exists. | MUST | OPEN | PQ-001, PQ-006, PQ-700…716. |
| DISC-010 | Allocation/lifetime | The steady-state pass-descriptor allocation seam is removed, but Swift frame paths still allocate arrays and there is no complete bounded frames-in-flight ring for all CPU-written GPU data. | MUST | OPEN | `Sources/ProjectMDApp.swift:3076`; close PQ-111, PQ-112, PQ-807, PQ-912, PQ-917 with Instruments evidence. |
| DISC-011 | Performance authority | The current-source simulator-v32 run passes interim budgets, but simulator metrics cannot qualify physical cadence, energy, or thermal behavior. | MUST | OPEN | `tests/artifacts/qualification/simulator-v32/report.txt`; run physical matrix PQ-1000…1023. |
| DISC-012 | Physical signing | The latest signed-device build selected a valid identity/profile but failed CodeSign with `errSecInternalComponent` on `dan@macmini`. | MUST | BLOCKED | Unlock/repair the Mac mini keychain partition-list session, rebuild, install, and capture a fresh signed run. |
| DISC-013 | Thermal | No current-source unplugged 30/60/120-minute physical trace with controlled ambient, battery, brightness, energy, and thermal timeline exists. | MUST | OPEN | PQ-1000…1022; simulator thermal rows are explicitly non-authoritative. |
| DISC-014 | Claim language | The current simulator screenshot shows live Metal output and telemetry, but it does not prove parity, sustained physical 60 FPS, or thermal stability. | MUST | OPEN | `tests/artifacts/qualification/simulator-v32/screenshot.png`; keep `ProjectMD-iphone.png` labeled smoke evidence. |

## Closure template

When a discrepancy is resolved, append or update the row with:

```text
status: PASS | XFAIL | UNSUPPORTED
owner: <name or role>
review_date: <YYYY-MM-DD>
contract_rows: <requirement IDs>
source_hash: <hash>
fixtures: <manifest keys>
artifacts: <report/capture paths>
reproduction: <exact command>
residual_risk: <none or explicit>
```

The release gate must fail if a MUST row is `OPEN`, `BLOCKED`, `FAIL`,
`NOT MEASURED`, or an unapproved `XFAIL`.
