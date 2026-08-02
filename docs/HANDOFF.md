# ProjectMD development handoff

## Current state

- Project: ProjectMD
- Purpose: iPhone MilkDrop/projectM visualizer that can later live inside a
  music player.
- Host used for scaffold: SaiyanServer, Windows.
- Repository state: initial scaffold; Xcode/device build not yet performed.
- Canonical engine candidate: projectM, not the original Windows/DirectX
  MilkDrop plugin.

## Decisions recorded

- Start with app-owned playback and PCM feeding. Do not promise capture of
  arbitrary audio produced by unrelated iPhone apps.
- Keep the visualizer behind a bridge and renderer interface.
- Use the shortest viable graphics path for the proof of concept, then plan a
  Metal backend for a durable App Store implementation.

## Exact next continuation point

1. On the Mac, clone this repository and create the iOS Xcode target.
2. Select and record a specific projectM release/commit.
3. Build the smallest projectM bridge and verify one bundled preset renders.
4. Add an app-owned audio file and feed its PCM into projectM.
5. Run on a physical iPhone and record measured frame rate and latency.

## Not yet verified

- Xcode compilation
- projectM iOS static-library build
- OpenGL ES or Metal rendering on iPhone
- audio-session behavior
- preset licensing for redistribution
- App Store compliance
