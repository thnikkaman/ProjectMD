# ProjectMD renderer comparison — 2026-08-15

This directory is a small visual review set for the native OpenGL reference and
the production Metal renderer. It is evidence for the active investigation, not
an acceptance claim that the renderers are already equivalent.

## Matched exact-fixture pair

| Renderer | Screenshot | Interpretation |
| --- | --- | --- |
| Native OpenGL | [`native-opengl-item14-reference.png`](native-opengl-item14-reference.png) | Valid same-simulator native reference for the restored item-14 fixture. The fullscreen frame shows the expected bright teal tunnel and white detail. |
| Metal | [`metal-item14-canonical.png`](metal-item14-canonical.png) | Valid canonical production Metal frame for the same restored item-14 fixture. The renderer reaches the panel at about 60 FPS, but the visualization is nearly black with only faint detail. |

The native reference was captured on the iPhone 17e simulator
(`59E22729-6408-47C5-9348-B8FFB0BDC2EC`). The fixture is
`diagnostics/metal-legacy-main-item14/ProjectMD-Matched-14.milk` with SHA-256
`47dd7a418dd51994432554bfac05924587fe752c3b7174f2f6c248357785b394`.

## Marked visualizations for review

These pairs are representative marked-preset captures from the existing
OpenGL exact-v3 sweep and Metal isolated sweep. They are useful for deciding
which structural features should survive translation, but they are from
separate capture runs and are not pixel-aligned fixtures.

| Preset capture | Native OpenGL | Metal | Review focus |
| --- | --- | --- | --- |
| 01 | [`review-01-opengl.png`](review-01-opengl.png) | [`review-01-metal.png`](review-01-metal.png) | dark geometric field vs. Metal loss of visible structure |
| 08 | [`review-08-opengl.png`](review-08-opengl.png) | [`review-08-metal.png`](review-08-metal.png) | thin line geometry and contrast |
| 14 | [`review-14-opengl.png`](review-14-opengl.png) | [`review-14-metal.png`](review-14-metal.png) | teal tunnel/radial detail |
| 18 | [`review-18-opengl.png`](review-18-opengl.png) | [`review-18-metal.png`](review-18-metal.png) | warm circular composition and low-FPS behavior |
| 19 | [`review-19-opengl.png`](review-19-opengl.png) | [`review-19-metal.png`](review-19-metal.png) | high-saturation radial color structure |

The screenshots retain the app diagnostics overlay and source-selection UI so
future agents can identify the capture mode. Probe-only native images whose
external-fixture path fell back to a blank or sparse frame are intentionally
not included here.

## Review questions

1. Why does the exact item-14 Metal path lose the native field after the
   translated composite while the earlier Metal cell field remains visible?
2. Which coordinate, blur-level, and scalar-broadcast contracts explain the
   repeated Metal behavior across the marked set?
3. Can a shared intermediate readback compare native and Metal values before
   another preset-specific rewrite is attempted?

See [`docs/HANDOFF.md`](../../HANDOFF.md) for the full continuation state,
validation history, and the next investigation point.
