# ProjectMD

ProjectMD is an iPhone music visualizer based on the MilkDrop-compatible
[projectM](https://github.com/projectM-visualizer/projectm) rendering engine.

The first milestone is intentionally small: launch the app, obtain audio that
the app is allowed to process, feed PCM samples to projectM, and display moving
visualizations. The audio player will be kept behind an interface so the same
visualizer can later be embedded in a full music-player experience.

## Current status

This repository is the initial planning and integration scaffold. No iOS build
has been claimed yet because Xcode and an iPhone build environment are required.
See [docs/ROADMAP.md](docs/ROADMAP.md) for the staged implementation plan and
[docs/HANDOFF.md](docs/HANDOFF.md) for the authoritative continuation point.

## First technical target

The first working app should:

1. Start with a bundled or user-selected audio file owned by ProjectMD.
2. Play that audio through an iOS audio engine.
3. Copy the same PCM stream into a projectM audio adapter.
4. Render one selected `.milk` preset at a stable display cadence.
5. Allow the user to pause, resume, and choose another preset.

System-wide audio capture from unrelated apps is not assumed. iOS sandboxing
and media APIs make app-owned playback the reliable first target; microphone or
other approved audio sources can be added later.

## License

ProjectMD will need to preserve projectM's LGPL-2.1-or-later obligations and
audit every preset and texture pack before redistribution. See
[docs/LEGAL.md](docs/LEGAL.md).
