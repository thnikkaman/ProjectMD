#!/bin/zsh
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
native_build="$repo_root/Tools/BuildProjectMNativeIOS.sh"
native_bridge="$repo_root/Sources/ProjectMDNativeProjectMBridge.mm"
native_view="$repo_root/Sources/ProjectMDNativeVisualizerView.swift"
pcm_level="$repo_root/Sources/ProjectMDPCMLevel.c"

[[ -x "$native_build" ]] || { echo "native projectM build script is not executable" >&2; exit 1; }
[[ -f "$native_bridge" ]] || { echo "native projectM bridge is missing" >&2; exit 1; }
[[ -f "$native_view" ]] || { echo "native projectM view is missing" >&2; exit 1; }
[[ -f "$pcm_level" ]] || { echo "PCM transport is missing" >&2; exit 1; }
[[ ! -e "$repo_root/Sources/ProjectMDRenderer.metal" ]] || { echo "legacy Metal renderer still exists" >&2; exit 1; }

rg -q 'projectmd_native_projectm_render' "$native_bridge"
rg -q 'projectm_load_preset_file' "$native_bridge"
rg -q 'projectmd_native_projectm_add_stereo_pcm' "$native_bridge"
rg -q 'readNativePCM' "$native_view"
rg -q 'projectmd_pcm_level_write_stereo_planar' "$pcm_level"
rg -q 'ProjectMDNativeVisualizerView' "$native_view"
rg -q 'UIViewRepresentable, Equatable' "$native_view"
rg -q 'targetFramebuffer: UInt32\?' "$native_view"
rg -q 'drawableResized' "$native_view"
rg -q 'GL_FRAMEBUFFER_BINDING' "$native_view"
! rg -q 'var targetFramebuffer: GLint = 0' "$native_view"
! rg -q 'glIsEnabled|GL_VIEWPORT|GL_VERTEX_ARRAY_BINDING|glGetError' "$native_view"
! rg -q 'renderer\.transition\.frame|renderer\.transition\.telemetry\.end' "$native_view"
rg -q 'renderer.transition.begin' "$native_view"
rg -q 'Build native projectM GLES archive' "$repo_root/ProjectMD.xcodeproj/project.pbxproj"

echo "native projectM renderer contracts passed"
