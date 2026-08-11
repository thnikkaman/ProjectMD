#!/bin/zsh
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
translator_source="$repo_root/Sources/ProjectMDShaderTranslation.swift"
resource_source="$repo_root/Sources/ProjectMDTextureResource.swift"
check_source="$repo_root/Tools/ShaderTranslationChecks.swift"

[[ -f "$translator_source" ]] || { echo "shader translator is missing" >&2; exit 1; }
[[ -f "$resource_source" ]] || { echo "shader resource resolver is missing" >&2; exit 1; }
[[ -f "$check_source" ]] || { echo "shader translator checks are missing" >&2; exit 1; }

if ! command -v swiftc >/dev/null 2>&1; then
    # Linux development hosts in this repository do not necessarily carry
    # Apple's Swift toolchain. The Xcode/Metal gate runs this executable on
    # the Mac; retain a source-level gate locally instead of pretending it ran.
    rg -q 'static func translate' "$translator_source"
    rg -q 'PMD-SHADER-TEX3D' "$translator_source"
    rg -q 'ProjectMDTextureResourceResolver' "$resource_source"
    echo "Shader translation source checks passed (swiftc unavailable)"
    exit 0
fi

check_binary="/tmp/projectmd-shader-translation-checks"
swiftc "$translator_source" "$resource_source" "$check_source" -o "$check_binary"
metal_source="/tmp/projectmd-shader-translation-fixture.metal"
metal_air="/tmp/projectmd-shader-translation-fixture.air"
"$check_binary" "$metal_source"
if command -v xcrun >/dev/null 2>&1; then
    xcrun -sdk iphonesimulator metal -c "$metal_source" -o "$metal_air"
fi
