# Metal port preparation

## Purpose

This branch prepares a Metal rendering boundary while leaving the working
projectM OpenGL ES renderer unchanged. The Metal surface is intentionally a
small diagnostic renderer; it proves device creation, default-library loading,
pipeline creation, drawable presentation, resize handling, and a lock-free
audio-level handoff before projectM's real render passes are moved.

## Current boundary

```text
PlaybackController -> PCMAdapter -> ProjectMDMetalRenderer.submitAudioLevel
                                      |
                                      v
                              MTKView / Metal pipeline
```

The existing OpenGL path remains:

```text
PlaybackController -> PCMAdapter -> CProjectMBridge -> projectM 4.1.7 GLES
                                      |
                                      v
                                  GLKView
```

## What remains for the Mac

1. Compile the branch with Xcode and fix any SDK or project-file issues.
2. Mount the Metal surface in a debug-only renderer choice without changing
   the default OpenGL path.
3. Port projectM's render-target and feedback-texture ownership.
4. Port the preset shader translation and transition recovery behavior.
5. Feed the full stereo PCM window and frequency bands into Metal uniforms.
6. Compare Metal and OpenGL using the same presets, audio fixtures, and
   transition sequences on the simulator and a physical iPhone.

This is preparation, not a claim that projectM itself already renders through
Metal. The working GLES implementation remains the behavioral reference.
