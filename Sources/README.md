# Source layout

The iOS target is a SwiftUI/UIKit application with a Metal renderer:

- `ProjectMDApp.swift`: SwiftUI/UIKit controls, preset runtime, Metal host,
  and renderer coordination.
- `ProjectMDProjectMBridge.c/.h`: C projectM-Eval frame, per-pixel, wave, and
  shape bridge used by the translated Metal path.
- `ProjectMDPCMLevel.c/.h`: app-owned PCM transport and projectM-shaped audio
  analysis: 576-sample rolling window, 480-sample waveform, 512-bin spectrum,
  MilkdropFFT envelope/equalization, waveform alignment, and loudness averages.
- `ProjectMDRenderer.metal`: fullscreen, feedback, procedural-family,
  waveform, and presentation shaders.
- `ProjectMDRendererShapes.metal`: shape geometry and texture overlay shaders.

The target no longer links the upstream OpenGL renderer. Vendored upstream
sources remain available for provenance and future semantic-parity work.
