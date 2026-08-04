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
    projectmd_particle_fragment \
    projectmd_tunnel_fragment \
    projectmd_primitives_fragment \
    projectmd_vector_fragment \
    projectmd_volumetric_fragment \
    projectmd_plasma_fragment \
    projectmd_kaleidoscope_fragment \
    projectmd_ribbon_fragment \
    projectmd_starfield_fragment \
    projectmd_depth_mesh_fragment \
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
rg -q 'float4 timeAudio;' "$metal_source" && rg -q 'float4 wave;' "$metal_source" && rg -q 'float4 stages;' "$metal_source" && rg -q 'ProjectMDMilkdropFrameUniforms' "$swift_source" || {
    echo "MilkDrop subset uniform layout contract is missing" >&2
    exit 1
}
rg -q 'waveformTexture = device.makeTexture' "$swift_source" && rg -q 'setRenderPipelineState\(waveformPipeline\)' "$swift_source" || {
    echo "waveform texture lifecycle contract is missing" >&2
    exit 1
}
rg -q 'particlePipeline' "$swift_source" && rg -q 'usesParticleFamily' "$swift_source" || {
  echo "particle render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'tunnelPipeline' "$swift_source" && rg -q 'usesTunnelFamily' "$swift_source" || {
  echo "tunnel render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'primitivePipeline' "$swift_source" && rg -q 'usesPrimitiveFamily' "$swift_source" || {
  echo "primitive render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'vectorPipeline' "$swift_source" && rg -q 'usesVectorFamily' "$swift_source" || {
  echo "vector render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'volumetricPipeline' "$swift_source" && rg -q 'usesVolumetricFamily' "$swift_source" || {
  echo "volumetric render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'plasmaPipeline' "$swift_source" && rg -q 'usesPlasmaFamily' "$swift_source" || {
  echo "plasma render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'kaleidoscopePipeline' "$swift_source" && rg -q 'usesKaleidoscopeFamily' "$swift_source" || {
  echo "kaleidoscope render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'ribbonPipeline' "$swift_source" && rg -q 'usesRibbonFamily' "$swift_source" || {
  echo "ribbon render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'starfieldPipeline' "$swift_source" && rg -q 'usesStarfieldFamily' "$swift_source" || {
  echo "starfield render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'depthMeshPipeline' "$swift_source" && rg -q 'usesDepthMeshFamily' "$swift_source" && rg -q 'styleMode = 14' "$repo_root/Sources/ProjectMDPreset.swift" || {
  echo "depth-mesh render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'fractalPipeline' "$swift_source" && rg -q 'projectmd_fractal_bloom_fragment' "$metal_source" && rg -q 'styleMode: 15' "$repo_root/Sources/ProjectMDPreset.swift" || {
  echo "fractal-bloom render-family pipeline contract is missing" >&2
  exit 1
}
rg -q 'humanFixtures' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && \
  rg -q 'humanFixtures.compactMap' "$repo_root/Sources/ProjectMDPresetCatalog.swift" || {
  echo "focused human-fixture rotation contract is missing" >&2
  exit 1
}
rg -q 'stepIndex < 16' "$metal_source" || {
  echo "bounded volumetric ray-march contract is missing" >&2
  exit 1
}
rg -q 'peakLevel' "$swift_source" && rg -q 'noiseFloor' "$swift_source" && rg -q 'analysisMaximumFrequency' "$swift_source" && rg -q 'spectrumSnapshot' "$swift_source" && rg -q 'projectmd_pcm_level_write_bands' "$swift_source" || {
    echo "spectrum-derived three-band PCM analysis contract is missing" >&2
    exit 1
}
rg -q 'buffer\.format\.isInterleaved' "$swift_source" && rg -q 'buffer\.format\.channelCount' "$swift_source" && rg -q 'samplesPerBuffer' "$swift_source" || {
  echo "channel-safe PCM analysis contract is missing" >&2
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
rg -q 'static func choices\(\)' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && rg -q 'ProjectMDPresetChoice' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && rg -q 'MilkDrop2077\.034 The Escargot 006f' "$repo_root/Sources/ProjectMDPresetCatalog.swift" || {
    echo "preset-selection contract is missing" >&2
    exit 1
}
rg -q 'humanFixtures.compactMap' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && rg -q 'MilkDrop3Test/presets' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && rg -q 'Latest MilkDrop features' "$swift_source" || {
    echo "focused asset-backed human fixture catalog contract is missing" >&2
    exit 1
}
rg -q 'pixelEquationCount' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'motionVectorCount' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'importedWaveMode' "$repo_root/Sources/ProjectMDPreset.swift" || {
    echo "downloaded-preset render-family classification contract is missing" >&2
    exit 1
}
rg -q 'bAdditiveWaves' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'bWaveDots' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'bWaveThick' "$repo_root/Sources/ProjectMDPreset.swift" || {
    echo "standard MilkDrop wave-flag alias contract is missing" >&2
    exit 1
}
rg -q 'importedMotionVectorStrength' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'var family: SIMD4<Float>' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'float4 family;' "$metal_source" || {
    echo "family-specific imported intensity contract is missing" >&2
    exit 1
}
rg -q 'parseMany' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q '"volume"' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'fwavealpha' "$repo_root/Sources/ProjectMDPreset.swift" || {
    echo "multi-assignment per-frame parser contract is missing" >&2
    exit 1
}
rg -q 'shapecode_0_enabled' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'shapeCodeBorder' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'shapeCodeAlpha' "$metal_source" || {
  echo "imported shapecode contract is missing" >&2
  exit 1
}
rg -q 'shapecode_1_enabled' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'shapeCode1Border' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'shapeCode1Border' "$metal_source" || {
  echo "additional shapecode layer contract is missing" >&2
  exit 1
}
rg -q 'ProjectMDShapeEquation' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'shapeEquations' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'ProjectMDShapeEquation\.parseMany' "$repo_root/Sources/ProjectMDPreset.swift" || {
  echo "animated shapecode equation contract is missing" >&2
  exit 1
}
rg -q 'variationHash' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'uniforms\.style\.y' "$metal_source" || {
  echo "deterministic preset variation contract is missing" >&2
  exit 1
}
rg -q 'renderFamilyName' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'render_family' "$swift_source" || {
    echo "render-family diagnostics contract is missing" >&2
    exit 1
}
rg -q 'projectmd_wavecode_feature_fragment' "$repo_root/Sources/ProjectMDRenderer.metal" && \
  rg -q 'wavecodeFeaturePipeline' "$swift_source" && \
  rg -q 'styleMode: 16.0' "$repo_root/Sources/ProjectMDPreset.swift" && \
  rg -q 'projectmd_liquid_ribbon_fragment' "$repo_root/Sources/ProjectMDRenderer.metal" && \
  rg -q 'liquidRibbonPipeline' "$swift_source" && \
  rg -q 'styleMode: 20.0' "$repo_root/Sources/ProjectMDPreset.swift" || {
    echo "focused wavecode/liquid-ribbon visual routing contract is missing" >&2
    exit 1
}
rg -q 'projectmd_batch_styles_fragment' "$repo_root/Sources/ProjectMDRenderer.metal" && \
  rg -q 'batchStylesPipeline' "$swift_source" && \
  rg -q 'styleMode: 30' "$repo_root/Sources/ProjectMDPreset.swift" || {
    echo "ten-style batch visual routing contract is missing" >&2
    exit 1
}
rg -q 'func choices\(\)' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && rg -q 'movePreset\(by:' "$swift_source" && rg -q 'Label\("Next"' "$swift_source" && rg -q 'Label\("Previous"' "$swift_source" || {
    echo "catalog previous/next navigation contract is missing" >&2
    exit 1
}
rg -q 'func wrappedPreset' "$swift_source" && rg -q 'offset \+ choices\.count' "$swift_source" || {
    echo "preset wraparound contract is missing" >&2
    exit 1
}
rg -q 'Give every catalog entry a stable identity' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && rg -q 'activePresetPosition' "$swift_source" || {
    echo "preset boundary identity contract is missing" >&2
    exit 1
}
rg -q 'parsedPresetCache' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && rg -q 'cachedPreset\(url:' "$repo_root/Sources/ProjectMDPresetCatalog.swift" || {
    echo "catalog preset parse cache contract is missing" >&2
    exit 1
}
[[ -d "$repo_root/Resources/Presets/CreamOfTheCrop" ]] && find "$repo_root/Resources/Presets/CreamOfTheCrop" -type f -name '*.milk' -print -quit | grep -q . || {
    echo "Cream of the Crop preset catalog is missing" >&2
    exit 1
}
rg -q 'projectmd.selectedPreset' "$swift_source" && rg -q '@AppStorage' "$swift_source" || {
  echo "preset-persistence contract is missing" >&2
  exit 1
}

rg -q 'PCM RMS' "$swift_source" && rg -q 'Audio Diagnostic Mode' "$swift_source" || {
  echo "pcm-diagnostics presentation contract is missing" >&2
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

rg -q 'ProjectMDRenderStats' "$swift_source" && rg -q 'Estimated misses' "$swift_source" && rg -q 'estimatedDroppedFrames' "$swift_source" || {
  echo "renderer-diagnostics contract is missing" >&2
  exit 1
}

rg -q 'projectmd.visualizerWithDiagnostics' "$swift_source" && rg -q 'Estimated misses' "$swift_source" || {
  echo "inline renderer-diagnostics contract is missing" >&2
  exit 1
}
rg -q 'Bass %.3f · Mid %.3f · Treble %.3f' "$swift_source" || {
  echo "live analyzer band readout contract is missing" >&2
  exit 1
}
rg -q 'restartGeneratedTone' "$swift_source" && rg -q 'onChange\(of: selectedTestTone' "$swift_source" || {
  echo "live test-tone switching contract is missing" >&2
  exit 1
}

rg -q 'visibilityGapCount' "$swift_source" && rg -q 'frameInterval >= 0.5' "$swift_source" || {
  echo "offscreen-gap diagnostics contract is missing" >&2
  exit 1
}
rg -q 'preset\.pixelEquations\.count >= 48' "$swift_source" && rg -q 'preset\.pixelEquations\.count >= 24' "$swift_source" && rg -q 'preset\.pixelEquations\.count >= 8' "$swift_source" && rg -q 'pixelEquationTexture\?\.width != gridSize' "$swift_source" || {
  echo "adaptive per-pixel equation workload contract is missing" >&2
  exit 1
}
rg -q 'fps_measured' "$swift_source" && rg -q 'frame_ms' "$swift_source" || {
  echo "measured renderer cadence diagnostics contract is missing" >&2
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
rg -q 'selectedPipeline = milkdropPipeline' "$swift_source" && rg -q 'selectedPipeline = feedbackPipeline' "$swift_source" || {
    echo "Metal subset fallback selection contract is missing" >&2
    exit 1
}

rg -q 'ProjectMDPresetCatalog' "$swift_source" && rg -q 'Bundle.main.url' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && [[ -d "$repo_root/Resources/Presets/CreamOfTheCrop" ]] || {
    echo "bundled preset catalog contract is missing" >&2
    exit 1
}

rg -q 'preset00' "$repo_root/Sources/ProjectMDPresetCatalog.swift" && rg -q 'fDecay' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'wave_r' "$repo_root/Sources/ProjectMDPreset.swift" || {
    echo "MilkDrop scalar alias contract is missing" >&2
    exit 1
}

rg -q 'fVideoEchoAlpha' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'fWaveScale' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'echoZoom' "$repo_root/Sources/ProjectMDRenderer.metal" || {
    echo "MilkDrop wave/echo scalar contract is missing" >&2
    exit 1
}
rg -q 'derivedRingFrequency' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'derivedOrbitFrequency' "$repo_root/Sources/ProjectMDPreset.swift" || {
    echo "MilkDrop scalar diversity mapping contract is missing" >&2
    exit 1
}
rg -q 'struct ProjectMDExpressionParser' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'preset\.animated\(' "$swift_source" && rg -q 'per_frame_' "$repo_root/Sources/ProjectMDPreset.swift" || {
    echo "per-frame equation evaluation contract is missing" >&2
    exit 1
}
rg -q 'case "min"' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'case "clamp"' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'equationMotion' "$repo_root/Sources/ProjectMDPreset.swift" || {
  echo "expanded equation-engine contract is missing" >&2
  exit 1
}
rg -q 'parseLogicalOr' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'case "&&"' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'case "!="' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'case "lerp"' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q '"meshx": 32' "$repo_root/Sources/ProjectMDPreset.swift" || {
  echo "MilkDrop logical equation compatibility contract is missing" >&2
  exit 1
}
rg -q 'case register\(Int\)' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'frameRegisters' "$repo_root/Sources/ProjectMDApp.swift" && rg -q 'registers0' "$metal_source" && rg -q 'wavecode_0_' "$repo_root/Sources/ProjectMDPreset.swift" || {
  echo "persistent MilkDrop register and wavecode contract is missing" >&2
  exit 1
}
rg -q 'case variable\(String\)' "$repo_root/Sources/ProjectMDPreset.swift" && \
  rg -q 'frameVariables' "$repo_root/Sources/ProjectMDApp.swift" && \
  rg -q 'mtime = mtime' "$repo_root/Resources/Presets/CreamOfTheCrop/Reaction/Cloudy/cope - drove through ghosts to get here.milk" || {
  echo "stateful MilkDrop frame-variable contract is missing" >&2
  exit 1
}
rg -q 'ProjectMDWaveEquation' "$repo_root/Sources/ProjectMDPreset.swift" && \
  rg -q 'waveEquations' "$repo_root/Sources/ProjectMDApp.swift" && \
  rg -q 'wavecode_0' "$repo_root/Sources/ProjectMDPreset.swift" || {
  echo "MilkDrop wavecode equation contract is missing" >&2
  exit 1
}
rg -q 'gammaAdjustment' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'fGammaAdj' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'projectmd_apply_effects' "$metal_source" || {
  echo "shared MilkDrop effect-pass contract is missing" >&2
  exit 1
}
rg -q 'shaderMode' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'comp_1' "$repo_root/Sources/ProjectMDPreset.swift" && rg -q 'uniforms\.advanced\.w' "$metal_source" || {
  echo "imported compositing shader-mode contract is missing" >&2
  exit 1
}
rg -q 'updateTextureURL' "$swift_source" && rg -q 'MTKTextureLoader' "$swift_source" && rg -q 'texture2d<float> userTexture' "$metal_source" || {
  echo "user texture binding contract is missing" >&2
  exit 1
}
rg -q '"sample"' "$repo_root/Sources/ProjectMDApp.swift" && rg -q '"phase"' "$repo_root/Sources/ProjectMDApp.swift" && rg -q '"n"' "$repo_root/Sources/ProjectMDApp.swift" || {
  echo "expanded per-vertex equation environment contract is missing" >&2
  exit 1
}
rg -q 'pixelEquationTexture' "$swift_source" && rg -q 'updatePixelEquationTexture' "$swift_source" && rg -q 'texture2d<float> pixelEquation' "$metal_source" || {
  echo "sampled per-pixel equation contract is missing" >&2
  exit 1
}
rg -q 'waveformSamplesTexture' "$swift_source" && rg -q 'waveformSamples' "$swift_source" && rg -q 'spectrumTexture' "$swift_source" && rg -q 'spectrumHistoryTexture' "$swift_source" && rg -q 'spectrumSamples' "$swift_source" && rg -q 'texture2d<float> waveformSamples' "$metal_source" && rg -q 'texture2d<float> spectrumSamples' "$metal_source" && rg -q 'texture2d<float> spectrumHistory' "$metal_source" || {
  echo "real waveform sample contract is missing" >&2
  exit 1
}
rg -q 'waveformHistoryTexture' "$swift_source" && rg -q 'waveformHistory' "$swift_source" && rg -q 'stereoWaveformTexture' "$swift_source" && rg -q 'stereoWaveformSamples' "$swift_source" && rg -q 'texture2d<float> waveformHistory' "$metal_source" && rg -q 'texture2d<float> stereoWaveform' "$metal_source" || {
  echo "waveform history contract is missing" >&2
  exit 1
}
rg -q 'waveMode == 4' "$metal_source" && rg -q 'waveMode == 7' "$metal_source" || {
  echo "extended waveform mode contract is missing" >&2
  exit 1
}

rg -q 'showingFileImporter' "$swift_source" && rg -q 'importerRoute' "$swift_source" && rg -q 'ProjectMDPresetCatalog.preset\(url:' "$swift_source" && rg -q 'filenameExtension: "milk"' "$swift_source" || {
    echo "external preset import contract is missing" >&2
    exit 1
}

rg -q 'enum ImporterRoute' "$swift_source" && rg -q 'importerRoute = \.preset' "$swift_source" && rg -q 'if route == \.preset' "$swift_source" || {
    echo "shared file-importer routing contract is missing" >&2
    exit 1
}

rg -q 'func updatePreset\(_ preset: ProjectMDPreset\)' "$swift_source" && rg -q 'context\.coordinator\.updatePreset\(preset\)' "$swift_source" || {
    echo "live imported-preset renderer update contract is missing" >&2
    exit 1
}

rg -q 'guard importedPreset == nil else \{ return \}' "$swift_source" && rg -q 'autoCyclePresets = false' "$swift_source" || {
    echo "imported-preset auto-cycle isolation contract is missing" >&2
    exit 1
}

rg -q 'projectmd.importedPresetPath' "$swift_source" && rg -q 'restoreImportedPreset' "$swift_source" && rg -q 'saveImportedPreset' "$swift_source" || {
    echo "imported-preset persistence contract is missing" >&2
    exit 1
}

echo "ProjectMD renderer checks passed"
