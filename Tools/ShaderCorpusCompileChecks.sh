#!/usr/bin/env bash
set -euo pipefail

if ! command -v swiftc >/dev/null 2>&1 || ! command -v xcrun >/dev/null 2>&1; then
    echo "Shader corpus compile checks require the Xcode Swift and Metal toolchains" >&2
    exit 2
fi

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
corpus_root="${1:-$repo_root}"
report_path="${2:-$repo_root/tests/artifacts/conformance/shaders/shader-corpus-compile.txt}"
compile_limit="${PROJECTMD_SHADER_COMPILE_LIMIT:-0}"
compile_stage="${PROJECTMD_SHADER_COMPILE_STAGE:-all}"
corpus_limit="${PROJECTMD_SHADER_CORPUS_LIMIT:-0}"

# The stream compiler reuses one source and one AIR path for the entire run.
# This is deliberately separate from ShaderCorpusChecks.swift, whose emitted
# source directory remains useful for inventory/debugging but is not safe for
# a full compile sweep on a constrained development volume.
temp_dir="$(mktemp -d "${TMPDIR:-/tmp}/projectmd-shader-stream.XXXXXX")"
cleanup() {
    find "$temp_dir" -type f -exec rm -f -- {} + 2>/dev/null || true
    rmdir "$temp_dir" 2>/dev/null || true
}
trap cleanup EXIT

swiftc \
    "$repo_root/Sources/ProjectMDShaderTranslation.swift" \
    "$repo_root/Sources/ProjectMDTextureResource.swift" \
    "$repo_root/Tools/ShaderCorpusStreamCompile.swift" \
    -o "$temp_dir/ShaderCorpusStreamCompile"

PROJECTMD_SHADER_COMPILE_LIMIT="$compile_limit" \
PROJECTMD_SHADER_COMPILE_STAGE="$compile_stage" \
PROJECTMD_SHADER_CORPUS_LIMIT="$corpus_limit" \
    "$temp_dir/ShaderCorpusStreamCompile" \
    "$corpus_root" \
    "$report_path" \
    "$temp_dir/work"
