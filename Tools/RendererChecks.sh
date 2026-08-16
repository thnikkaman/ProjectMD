#!/bin/zsh
set -euo pipefail
export LC_ALL=C

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
metal_source="$repo_root/Sources/ProjectMDRenderer.metal"
shape_source="$repo_root/Sources/ProjectMDRendererShapes.metal"
app_source="$repo_root/Sources/ProjectMDApp.swift"
project_file="$repo_root/ProjectMD.xcodeproj/project.pbxproj"
pcm_level="$repo_root/Sources/ProjectMDPCMLevel.c"

if command -v rg >/dev/null 2>&1; then
    search() { rg -q "$@"; }
else
    search() { grep -Eq "$1" "$2"; }
fi

[[ -f "$metal_source" ]] || { echo "Metal renderer source is missing" >&2; exit 1; }
[[ -f "$shape_source" ]] || { echo "Metal shape renderer source is missing" >&2; exit 1; }
[[ -f "$pcm_level" ]] || { echo "PCM transport is missing" >&2; exit 1; }
[[ -x "$repo_root/Tools/CorpusConformance.sh" ]] || { echo "Corpus conformance harness is missing" >&2; exit 1; }
[[ -x "$repo_root/Tools/PCMLevelChecks.sh" ]] || { echo "PCM checks are missing" >&2; exit 1; }
[[ -x "$repo_root/Tools/ProjectMBridgeChecks.sh" ]] || { echo "projectM bridge checks are missing" >&2; exit 1; }
[[ -x "$repo_root/Tools/ProjectMReferenceChecks.sh" ]] || { echo "projectM reference checks are missing" >&2; exit 1; }
[[ -x "$repo_root/Tools/ShaderTranslationChecks.sh" ]] || { echo "shader translation checks are missing" >&2; exit 1; }
[[ -x "$repo_root/Tools/QualificationReport.sh" ]] || { echo "qualification report tool is missing" >&2; exit 1; }
[[ -x "$repo_root/Tools/QualificationReportChecks.sh" ]] || { echo "qualification report checks are missing" >&2; exit 1; }

search 'struct MetalVisualizerView: UIViewRepresentable' "$app_source"
search 'MetalVisualizerView\(' "$app_source"
search 'MTKView\(' "$app_source"
search 'device\.makeDefaultLibrary' "$app_source"
search 'ProjectMDRenderer\.metal in Sources' "$project_file"
search 'ProjectMDRendererShapes\.metal in Sources' "$project_file"
search 'projectmd_fullscreen_vertex' "$metal_source"
search 'projectmd_present_fragment' "$metal_source"
search 'projectmd_warp_fragment' "$metal_source"
search 'projectmd_motion_vector_vertex' "$metal_source"
search 'projectmd_motion_vector_fragment' "$metal_source"
search 'projectmd_semantic_composite_fragment' "$metal_source"
search 'projectmd_shape_vertex' "$shape_source"
search 'projectmd_shape_fragment' "$shape_source"
search 'projectmd_pcm_level_write_stereo_planar' "$pcm_level"
search 'evaluate_pixels' "$repo_root/Sources/ProjectMDProjectMBridge.h"
search 'warpShaderSource' "$repo_root/Sources/ProjectMDPreset.swift"
search 'compositeShaderVersion' "$repo_root/Sources/ProjectMDPreset.swift"
search 'ProjectMDTextureResourceResolver' "$repo_root/Sources/ProjectMDTextureResource.swift"
search 'let builtInChoices' "$repo_root/Sources/ProjectMDPresetCatalog.swift"
search 'return builtInChoices \+ bundledFixtures' "$repo_root/Sources/ProjectMDPresetCatalog.swift"
search 'creamOfTheCropChoices' "$repo_root/Sources/ProjectMDPresetCatalog.swift"
search 'Bundle.main.url\(forResource: "CreamOfTheCrop"' "$repo_root/Sources/ProjectMDPresetCatalog.swift"
search 'CreamOfTheCrop in Resources' "$project_file"
cream_preset_count="$(find "$repo_root/Resources/Presets/CreamOfTheCrop" -type f -name '*.milk' | wc -l | tr -d ' ')"
[[ "$cream_preset_count" -gt 0 ]] || {
    echo "bundled Cream of the Crop preset collection is missing" >&2
    exit 1
}
if rg -q 'MilkDrop3Test.*in Resources|path = Resources/Presets/MilkDrop3Test' "$project_file"; then
    echo "optional MilkDrop3Test resource must not be a required Xcode input" >&2
    exit 1
fi
search 'shaderResourcesAreBindable' "$app_source"
search 'renderer\.shader\.resources' "$app_source"
search 'frameEvaluation' "$app_source"
search 'reusablePassDescriptor' "$app_source"
search 'attenuatedAudio' "$app_source"
search 'warpAnimSpeed' "$repo_root/Sources/ProjectMDPreset.swift"
search 'warpAnimSpeed' "$metal_source"
search 'projectmd\.reviewPresetIDs' "$app_source"
search 'projectmd\.markForReview' "$app_source"
search 'renderer\.preset\.review_status' "$app_source"
search 'standardizedFileURL\.path' "$app_source"
search 'processed = 1\.0 - \(1\.0 - processed\)' "$metal_source"
search 'processed = clamp\(2\.0 \* processed \* \(1\.0 - processed\)' "$metal_source"
search 'float3 solarized = clamp\(2\.0 \* color \* \(1\.0 - color\), 0\.0, 1\.0\)' "$metal_source"
solarize_line="$(rg -n 'color = mix\(color, solarized' "$metal_source" | head -n 1 | cut -d: -f1)"
invert_line="$(rg -n 'color = mix\(color, 1\.0 - color' "$metal_source" | head -n 1 | cut -d: -f1)"
[[ -n "$solarize_line" && -n "$invert_line" && "$solarize_line" -lt "$invert_line" ]] || {
    echo "semantic composite filter order is not projectM source order" >&2
    exit 1
}
search 'colorAttachments\[1\]\.pixelFormat' "$repo_root/Sources/ProjectMDApp.swift"

forbidden='GLKit|OpenGLES|EAGLContext|GLKView|projectm_opengl_|libprojectM-ios|NativeProjectM|NativeVisualizer|Build native projectM'
if command -v rg >/dev/null 2>&1; then
    forbidden_matches="$(rg -n -i "$forbidden" "$repo_root/Sources" "$project_file" "$repo_root/Tools" --glob '!RendererChecks.sh' || true)"
else
    forbidden_matches="$(
        grep -Ein "$forbidden" "$project_file" || true
        find "$repo_root/Sources" "$repo_root/Tools" -type f ! -name RendererChecks.sh -exec grep -Ein "$forbidden" {} + || true
    )"
fi
if [[ -n "$forbidden_matches" ]]; then
    print -r -- "$forbidden_matches"
    echo "OpenGL dependency remains in the iOS target" >&2
    exit 1
fi

if command -v rg >/dev/null 2>&1; then
    synthetic_evaluator_matches="$(rg -n 'expressionEvaluator|evaluateProjectMExpression|projectm_projectm_bridge_evaluate' "$repo_root/Sources" "$project_file" "$repo_root/Tools" --glob '!RendererChecks.sh' || true)"
else
    synthetic_evaluator_matches="$(
        grep -Ein 'expressionEvaluator|evaluateProjectMExpression|projectm_projectm_bridge_evaluate' "$project_file" || true
        find "$repo_root/Sources" "$repo_root/Tools" -type f ! -name RendererChecks.sh -exec grep -Ein 'expressionEvaluator|evaluateProjectMExpression|projectm_projectm_bridge_evaluate' {} + || true
    )"
fi
if [[ -n "$synthetic_evaluator_matches" ]]; then
    print -r -- "$synthetic_evaluator_matches"
    echo "synthetic expression evaluator remains in the render path" >&2
    exit 1
fi

bash "$repo_root/Tools/CorpusConformance.sh"
bash "$repo_root/Tools/PCMLevelChecks.sh"
bash "$repo_root/Tools/ProjectMBridgeChecks.sh"
bash "$repo_root/Tools/ProjectMReferenceChecks.sh"
bash "$repo_root/Tools/ShaderTranslationChecks.sh"
bash -n "$repo_root/Tools/QualificationReport.sh"
bash "$repo_root/Tools/QualificationReportChecks.sh"
echo "Metal renderer contracts passed"
