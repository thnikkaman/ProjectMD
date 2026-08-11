# ProjectM parity coverage matrix

This matrix is the contract behind the executable corpus inventory. A full
parity claim requires every MUST row to be PASS with no UNKNOWN rows.

| Requirement | Level | Current evidence | Status |
|---|---|---|---|
| Parse all `.milk` scalar fields without dropping sections | MUST | `Tools/CorpusConformance.sh`; runtime parser tests pending | IN_PROGRESS |
| Preserve source order for per-frame and per-point programs | MUST | upstream fixture corpus; parser implementation pending | IN_PROGRESS |
| Evaluate `q1..q32`, local memory, and global memory | MUST | projectM-eval is vendored; host integration incomplete | IN_PROGRESS |
| Evaluate four custom waveform slots | MUST | projectM-Eval bridge checks all four contexts; differential geometry integration incomplete | IN_PROGRESS |
| Evaluate four custom shape slots | MUST | projectM-Eval bridge checks all four contexts; differential geometry integration incomplete | IN_PROGRESS |
| Implement all built-in waveform modes | MUST | upstream mode list recorded in parity plan; Metal proof pending | IN_PROGRESS |
| Execute warp and composite shader contracts | MUST | shader inventory exists; translation/runtime proof pending | IN_PROGRESS |
| Match projectM audio frame data and attenuation | MUST | 576/480/1024 analyzer and local contracts pass; reference differential/latency evidence pending | IN_PROGRESS |
| Preserve feedback, blur, echo, borders, darken-center, and transitions | MUST | Metal subset exists; differential proof pending | IN_PROGRESS |
| No silent fallback for unsupported features | MUST | diagnostic contract drafted; enforcement pending | IN_PROGRESS |
| Golden/differential frame comparison | MUST | fixture schema pending | IN_PROGRESS |
| Negative, fuzz, and metamorphic coverage | SHOULD | plan defined; harness pending | IN_PROGRESS |
| Sustained performance/thermal qualification on device matrix | MUST | physical smoke evidence exists; long-run qualification pending | IN_PROGRESS |

`IN_PROGRESS` is an honest gate state, not a pass. The report generator must
fail closed when an unknown requirement is introduced.
