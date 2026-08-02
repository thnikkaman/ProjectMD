# Source layout placeholder

The first Mac-side implementation should add these targets:

- `ProjectMDApp`: SwiftUI/UIKit application and user interface.
- `ProjectMBridge`: Objective-C++/C wrapper around the projectM C API.
- `ProjectMRenderer`: renderer backend and iOS display-surface integration.
- `ProjectMAudio`: PCM buffering and audio-session adapter.

This placeholder is intentional until the target platform can be compiled with
Xcode; it prevents a non-buildable desktop scaffold from being mistaken for a
validated iOS application.
