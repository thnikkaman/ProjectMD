# ProjectMD development handoff

## Current state

- Project: ProjectMD
- Purpose: iPhone MilkDrop/projectM visualizer that can later live inside a
  music player.
- Host used for scaffold: SaiyanServer, Windows.
- Mac checkout: `/Users/brian/ProjectMD` on `main`, cloned from
  `https://github.com/thnikkaman/ProjectMD.git`.
- Repository state: first local iOS app target added in local commit
  `7798e63` (`Create buildable iOS visualizer shell`); the commit is not yet
  pushed.
- Toolchain evidence: Xcode 26.6 (17F113), Swift 6.3.3, deployment target
  iOS 17.0, Swift language mode 5.0.
- Validation evidence: `xcodebuild -list` succeeded; unsigned Debug builds
  succeeded for both `iphonesimulator` and `iphoneos` arm64 targets.
- Build warnings: Xcode reports the existing empty supported-platforms
  destination warning; AppIntents metadata extraction is skipped because the
  target has no AppIntents dependency. Neither blocked compilation.
- Runtime state: no simulator launch, physical-device install, or visual/audio
  acceptance has been performed.
- Canonical engine candidate: projectM, not the original Windows/DirectX
  MilkDrop plugin.

## Decisions recorded

- Start with app-owned playback and PCM feeding. Do not promise capture of
  arbitrary audio produced by unrelated iPhone apps.
- Keep the visualizer behind a bridge and renderer interface.
- Use the shortest viable graphics path for the proof of concept, then plan a
  Metal backend for a durable App Store implementation.

## Exact next continuation point

1. Commit the verified iOS shell, then push it only when explicitly requested.
2. Select and record a specific projectM release/commit, including its
   iOS-compatible build and licensing constraints.
3. Add the narrow C-compatible `ProjectMBridge` target and build projectM
   without its desktop SDL frontend.
4. Add a legally cleared bundled preset and verify one preset renders.
5. Add an app-owned audio file and feed its PCM into projectM.
6. Run on a physical iPhone and record measured frame rate and latency.

## Not yet verified

- Xcode compilation
- projectM iOS static-library build
- OpenGL ES or Metal rendering on iPhone
- audio-session behavior
- preset licensing for redistribution
- App Store compliance
