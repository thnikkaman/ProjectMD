# Current architecture — Metal cutover

```text
SwiftUI/UIKit interface
        │
        ├── PlaybackController ── app-owned audio source
        │                              │
        │                              └── PCM stream
        │                                      │
        └── VisualizerController ── AudioAdapter ── projectM-Eval bridge
                                      │                    │
                                      │              Metal frame inputs
                                      v                    │
                              MetalVisualizerView (MTKView)
                                      │
                                      v
                              MetalPreviewRenderer
                                      │
                                      v
                              Metal command buffers / MSL
```

## Ownership rules

- `PlaybackController` owns playback state and the audio session.
- `AudioAdapter` owns buffering and format conversion, not playback.
- `VisualizerController` owns preset selection and frame timing.
- The renderer owns graphics resources and must only be called on its graphics
  thread/context.
- Swift calls a small C API wrapper. Evaluator implementation details stay
  inside the bridge translation unit; Metal resource ownership stays inside
  the renderer.

The important boundary is the PCM stream: the visualizer should not need to
know whether future audio came from a bundled file, a local-library item, or a
network player.
