# Reference fixture layout

Runtime fixtures will use this shape:

```text
fixtures/
  projectm-4.1.7/
    scalar/
    equations/
    waveforms/
    shapes/
    shaders/
    audio/
    transitions/
  manifest.json
```

Each fixture records the source preset path, upstream version, frame index,
drawable size, pixel format, audio input hash, random seed, and expected
numeric/image output. The upstream files in
`vendor/projectm/libprojectM-4.1.7/presets/tests/` are the initial source
fixtures; they are not copied or modified by the generator.
