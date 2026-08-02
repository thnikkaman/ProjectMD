# Pinned projectM dependency

- Release: `v4.1.7`
- Source archive SHA-256: `16e4610b4d58981f7a2351faa58d507d3f40163a7b26ba81e19aec928c66641f`
- Upstream: https://github.com/projectM-visualizer/projectm
- License: LGPL-2.1-or-later; retain the upstream license and notices.

The source is vendored under `libprojectM-4.1.7/`. The upstream CMake file
currently rejects OpenGL ES builds when `CMAKE_SYSTEM_NAME` is iOS, so this
release is recorded and inspected but is not falsely claimed to build for
iPhone. The iOS bridge and renderer require a deliberate platform adaptation.
