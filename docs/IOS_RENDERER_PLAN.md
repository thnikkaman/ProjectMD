# iOS renderer boundary

ProjectMD pins projectM `v4.1.7`, but that release's upstream CMake logic
rejects OpenGL ES when the platform is iOS. The app therefore keeps two
separate boundaries:

1. `ProjectMBridge` owns the future C-compatible projectM calls and PCM feed.
   The current `CProjectMBridge` now crosses the Swift/C boundary and reports
   `metal-adaptation-not-linked` without pretending that projectM is ready.
2. `MetalPreviewRenderer` currently validates the iOS display surface and
   reacts to the PCM adapter's lock-free level signal.

The next projectM integration work must inventory the upstream renderer's
OpenGL calls, shader assumptions, feedback textures, and framebuffer lifecycle
before selecting a platform strategy. A Metal implementation should be added
behind the same renderer ownership boundary and compared against fixed audio
fixtures. The current blue pulse is a diagnostic preview, not projectM output.
