#!/bin/zsh
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
if ! command -v xcrun >/dev/null 2>&1; then
    echo "Shader corpus checks require Xcode's xcrun/swiftc on macOS" >&2
    exit 2
fi

tool_dir="${TMPDIR:-/tmp}/projectmd-shader-corpus"
mkdir -p "$tool_dir"
tool="$tool_dir/ShaderCorpusChecks"
output_dir="${PROJECTMD_SHADER_CORPUS_OUT:-$repo_root/tests/artifacts/conformance/shaders}"
mkdir -p "$output_dir"

xcrun swiftc -O \
    "$repo_root/Sources/ProjectMDShaderTranslation.swift" \
    "$repo_root/Sources/ProjectMDTextureResource.swift" \
    "$repo_root/Tools/ShaderCorpusChecks.swift" \
    -o "$tool"

"$tool" \
    "$repo_root" \
    "$output_dir/shader-corpus.json" \
    "$output_dir/shader-corpus.md"
