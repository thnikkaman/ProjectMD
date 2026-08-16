# Item 14 Metal differential capture

This is a DEBUG-only simulator capture of the exact imported fixture
`ProjectMD-Matched-14.milk` on iPhone 17e simulator
`59E22729-6408-47C5-9348-B8FFB0BDC2EC`.

- Fixture SHA-256: `47dd7a418dd51994432554bfac05924587fe752c3b7174f2f6c248357785b394`
- Generated MSL SHA-256: `fec62e282f53a72609b9bf3f198f9e5439a3eea3ac41c53207e1a51dcda1e918`
- Probe target: 64×64 `rgba32Float`
- Frame captured: 54, phase approximately 1.238, viewport 1074×660
- Checkpoints: 40; all compiled and completed

The JSONL file contains per-channel min/max/mean/percentiles, signed-range
fractions, NaN/Infinity counts, and center/quarter samples. The texture hash
file records the RGBA8 bytes copied from the bound Metal textures. The
production-target file records the normal target that the presentation pass
sampled. This is Metal-only evidence; it is not a native OpenGL numeric
comparison and does not name a first cross-renderer divergence.
