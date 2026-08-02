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
    projectmd_milkdrop_subset_fragment \
    projectmd_waveform_fragment \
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
rg -q 'float4 timeAudio;' "$metal_source" && rg -q 'float4 stages;' "$metal_source" && rg -q 'ProjectMDMilkdropFrameUniforms' "$swift_source" || {
    echo "MilkDrop subset uniform layout contract is missing" >&2
    exit 1
}
rg -q 'waveformTexture = device.makeTexture' "$swift_source" && rg -q 'setRenderPipelineState\(waveformPipeline\)' "$swift_source" || {
    echo "waveform texture lifecycle contract is missing" >&2
    exit 1
}
rg -q 'goertzelLevel' "$swift_source" && rg -q 'projectmd_pcm_level_write_bands' "$swift_source" || {
    echo "three-band PCM analysis contract is missing" >&2
    exit 1
}
rg -q 'ProjectMDTestTone' "$swift_source" && rg -q 'frequency_hz' "$swift_source" || {
  echo "selectable test-tone contract is missing" >&2
  exit 1
}
rg -q 'generated-sweep' "$swift_source" && rg -q 'sweepProgress' "$swift_source" || {
  echo "frequency-sweep contract is missing" >&2
  exit 1
}
rg -q 'struct AudioBandMeter' "$swift_source" && rg -q 'AudioBandMeter\(label: "Treble"' "$swift_source" || {
  echo "audio meter presentation contract is missing" >&2
  exit 1
}
rg -q 'AVAudioPlayerNode' "$swift_source" && rg -q 'fileImporter' "$swift_source" || {
  echo "app-owned audio-file playback contract is missing" >&2
  exit 1
}
rg -q 'playback.completed' "$swift_source" && rg -q 'scheduleFile\(file, at: nil\)' "$swift_source" && rg -q 'onPlaybackEnded' "$swift_source" || {
  echo "audio-file completion contract is missing" >&2
  exit 1
}
rg -q 'loopSelectedFile' "$swift_source" && rg -q 'self.loopFile' "$swift_source" || {
  echo "audio-file loop contract is missing" >&2
  exit 1
}
rg -q 'ProgressView\(value: progress\)' "$swift_source" && rg -q 'currentFileProgress' "$swift_source" || {
  echo "audio-file progress contract is missing" >&2
  exit 1
}
rg -q 'auroraPulse' "$swift_source" && rg -q 'emberSpiral' "$swift_source" && rg -q 'ProjectMDPresetChoice' "$swift_source" || {
  echo "preset-selection contract is missing" >&2
  exit 1
}
rg -q 'projectmd.selectedPreset' "$swift_source" && rg -q '@AppStorage' "$swift_source" || {
  echo "preset-persistence contract is missing" >&2
  exit 1
}

rg -q 'Receiving PCM' "$swift_source" && rg -q 'PCM idle' "$swift_source" || {
  echo "pcm-health presentation contract is missing" >&2
  exit 1
}

rg -q 'favoritePresetIDsRawValue' "$swift_source" && rg -q 'shufflePreset' "$swift_source" || {
  echo "preset-favorites contract is missing" >&2
  exit 1
}

rg -q 'autoCyclePresets' "$swift_source" && rg -q 'advancePreset' "$swift_source" && rg -q 'every: 20' "$swift_source" || {
  echo "preset-auto-cycle contract is missing" >&2
  exit 1
}

rg -q 'ProjectMDFrameRate' "$swift_source" && rg -q 'preferredFramesPerSecond = frameRate.rawValue' "$swift_source" && rg -q 'ProjectMDRenderQuality' "$swift_source" || {
  echo "render-settings contract is missing" >&2
  exit 1
}

rg -q 'ProjectMDRenderStats' "$swift_source" && rg -q 'cumulative' "$swift_source" && rg -q 'estimatedDroppedFrames' "$swift_source" || {
  echo "renderer-diagnostics contract is missing" >&2
  exit 1
}

rg -q 'projectmd.visualizerWithDiagnostics' "$swift_source" && rg -q 'cumulative' "$swift_source" || {
  echo "inline renderer-diagnostics contract is missing" >&2
  exit 1
}

rg -q 'visibilityGapCount' "$swift_source" && rg -q 'frameInterval >= 0.5' "$swift_source" || {
  echo "offscreen-gap diagnostics contract is missing" >&2
  exit 1
}

rg -q 'ScrollView\(\.vertical\)' "$swift_source" && rg -q 'projectmd.mainScrollView' "$swift_source" || {
  echo "main content scrolling contract is missing" >&2
  exit 1
}
rg -q 'func stopProofOfConcept' "$swift_source" && rg -q 'projectmd_pcm_level_reset' "$swift_source" || {
  echo "audio stop/reset contract is missing" >&2
  exit 1
}
rg -q 'func pauseProofOfConcept' "$swift_source" && rg -q 'func resumeProofOfConcept' "$swift_source" || {
  echo "audio pause/resume contract is missing" >&2
  exit 1
}
rg -q 'useMilkdropSubset \? milkdropPipeline : feedbackPipeline' "$swift_source" || {
    echo "Metal subset fallback selection contract is missing" >&2
    exit 1
}

rg -q 'ProjectMDPresetCatalog' "$swift_source" && rg -q 'Bundle.main.url' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && [[ -f "$repo_root/Resources/Presets/concentric-feedback.milk" ]] || {
    echo "bundled preset catalog contract is missing" >&2
    exit 1
}

rg -q 'preset00' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && rg -q 'fDecay' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'wave_r' "$repo_root/Sources/ProjectMDPreset.swift" || {
    echo "MilkDrop scalar alias contract is missing" >&2
    exit 1
}

echo "ProjectMD renderer checks passed"
