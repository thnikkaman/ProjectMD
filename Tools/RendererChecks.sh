#!/bin/zsh
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
metal_source="$repo_root/Sources/ProjectMDRenderer.metal"
swift_source="$repo_root/Sources/ProjectMDApp.swift"
temp_dir="$(mktemp -d /tmp/projectmd-renderer-check.XXXXXX)"
trap 'rm -rf "$temp_dir"' EXIT

[[ -f "$metal_source" ]] || { echo "missing Metal shader: $metal_source" >&2; exit 1; }
[[ -f "$swift_source" ]] || { echo "missing renderer source: $swift_source" >&2; exit 1; }

xcrun metal -c "$metal_source" -o "$temp_dir/ProjectMDRenderer.air"
xcrun metallib "$temp_dir/ProjectMDRenderer.air" -o "$temp_dir/ProjectMDRenderer.metallib"

for entry_point in \
    projectmd_fullscreen_vertex \
    projectmd_feedback_fragment \
    projectmd_present_fragment; do
    rg -q "(vertex|fragment)[[:space:]]+.*${entry_point}" "$metal_source" || {
        echo "missing Metal entry point: $entry_point" >&2
        exit 1
    }
done

rg -q 'feedbackTextures\.count == 2' "$swift_source" || {
    echo "feedback texture ping-pong contract is missing" >&2
    exit 1
}
rg -q 'readTextureIndex = 1 - readTextureIndex' "$swift_source" || {
    echo "feedback texture rotation contract is missing" >&2
    exit 1
}
rg -q 'drawableSizeWillChange' "$swift_source" || {
    echo "drawable resize contract is missing" >&2
    exit 1
}
rg -q 'currentRenderPassDescriptor' "$swift_source" || {
    echo "drawable/pipeline guard contract is missing" >&2
    exit 1
}
rg -q 'MemoryLayout<ProjectMDFrameUniforms>\.stride' "$swift_source" || {
    echo "Metal frame uniform buffer size contract is missing" >&2
    exit 1
}
rg -q 'float4 timing;' "$metal_source" && rg -q 'float4 motion;' "$metal_source" || {
    echo "Metal preset uniform layout contract is missing" >&2
    exit 1
}

echo "ProjectMD renderer checks passed"
