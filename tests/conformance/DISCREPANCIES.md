# Known conformance divergences

No divergence is accepted as a parity result yet.

While the port is under construction, known gaps are tracked as failing
requirements in the coverage matrix rather than hidden as skipped tests:

1. The Metal renderer is not yet a complete projectM render-graph replacement.
2. The C bridge now has four custom wave and four custom shape contexts plus a
   projectM-Eval per-pixel context, but complete state/geometry differentials
   against the upstream renderer are still missing.
3. Warp/composite shader execution is not yet proven against upstream output;
   unsupported shader bodies still use an explicitly labeled procedural
   fallback in the translated Metal stage.
4. The projectM-compatible 576/480/1024 audio analyzer is implemented and
   locally checked, but reference differential fixtures, route/latency tests,
   and physical-device qualification remain open.
5. The simulator smoke canvas can remain visually flat for imported presets;
   no visual golden has approved that output as projectM parity.

When a deliberate deviation is approved, add a sequential `DISC-NNN` entry
with status, impact, affected fixtures, owner, and review date. Accepted
divergences must remain visible as XFAILs in the report; they must never be
silently skipped.
