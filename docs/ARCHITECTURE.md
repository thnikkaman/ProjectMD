# Initial architecture

```text
SwiftUI/UIKit interface
        │
        ├── PlaybackController ── app-owned audio source
        │                              │
        │                              └── PCM stream
        │                                      │
        └── VisualizerController ── AudioAdapter ── projectM bridge
                                                   │
                                      RendererBackend (OpenGL prototype)
                                                   │
                                             iOS display surface
```

## Ownership rules

- `PlaybackController` owns playback state and the audio session.
- `AudioAdapter` owns buffering and format conversion, not playback.
- `VisualizerController` owns preset selection and frame timing.
- The renderer owns graphics resources and must only be called on its graphics
  thread/context.
- Swift calls a small C API wrapper. C++ implementation details stay inside the
  bridge target.

The important boundary is the PCM stream: the visualizer should not need to
know whether future audio came from a bundled file, a local-library item, or a
network player.
