#include "ProjectMDPCMLevel.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static void require_condition(int condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "PCM check failed: %s\n", message);
        exit(1);
    }
}

int main(void) {
    ProjectMDPCMLevel *store = projectmd_pcm_level_create();
    require_condition(store != NULL, "allocation");

    // The analyzer must use the oldest sample in the retained 576-sample
    // window. With less than one full window available, the first waveform
    // sample is the first newly written sample rather than a stale slot near
    // the ring's wrap point.
    float recentLeft[512];
    float recentRight[512];
    for (size_t index = 0; index < 512; index++) {
        recentLeft[index] = recentRight[index] = index == 0 ? 0.75f : 0.25f;
    }
    projectmd_pcm_level_write_stereo_planar(store, recentLeft, recentRight, 512);
    projectmd_pcm_level_analyze_frame(store, 1.0f / 60.0f, 0);
    float recentWaveform[480] = {0};
    require_condition(projectmd_pcm_level_read_waveform(store, recentWaveform, 480) == 480,
        "recent waveform length");
    require_condition(fabsf(recentWaveform[0] - 0.75f) < 0.01f,
        "recent waveform starts at oldest retained sample");
    projectmd_pcm_level_reset(store);

    float left[2048];
    float right[2048];
    for (size_t index = 0; index < 2048; index++) {
        float phase = 2.0f * 3.14159265358979323846f * 440.0f * (float)index / 44100.0f;
        left[index] = sinf(phase);
        right[index] = sinf(phase + 0.25f);
    }
    projectmd_pcm_level_write_stereo_planar(store, left, right, 2048);
    projectmd_pcm_level_analyze(store);

    float waveform[480] = {0};
    float stereo[960] = {0};
    float spectrum[512] = {0};
    float stereoSpectrum[1024] = {0};
    require_condition(projectmd_pcm_level_read_waveform(store, waveform, 480) == 480, "waveform length");
    require_condition(projectmd_pcm_level_read_stereo_waveform(store, stereo, 960) == 960, "stereo waveform length");
    require_condition(projectmd_pcm_level_read_spectrum(store, spectrum, 512) == 512, "spectrum length");
    require_condition(projectmd_pcm_level_read_stereo_spectrum(store, stereoSpectrum, 1024) == 1024, "stereo spectrum length");
    require_condition(projectmd_pcm_level_read(store) > 0.1f, "RMS level");
    require_condition(projectmd_pcm_level_read_bass(store) > 0.01f, "bass band");
    require_condition(fabsf(waveform[32]) > 0.001f, "waveform samples");
    require_condition(stereo[0] != stereo[1], "stereo separation");
    require_condition(isfinite(projectmd_pcm_level_read_bass_att(store)), "bass attenuation finite");
    require_condition(isfinite(projectmd_pcm_level_read_mid_att(store)), "mid attenuation finite");
    require_condition(isfinite(projectmd_pcm_level_read_treble_att(store)), "treble attenuation finite");
    for (size_t index = 0; index < 512; index++) {
        require_condition(isfinite(spectrum[index]), "spectrum finite");
        require_condition(isfinite(stereoSpectrum[index * 2u]), "left spectrum finite");
        require_condition(isfinite(stereoSpectrum[index * 2u + 1u]), "right spectrum finite");
    }

    // Imported files may arrive at an audio tap as native signed PCM rather
    // than Float32. Exercise both common integer widths through the same
    // normalization path used by the AVAudioPCMBuffer adapter.
    int16_t int16Left[2048];
    int16_t int16Right[2048];
    int32_t int32Left[2048];
    int32_t int32Right[2048];
    for (size_t index = 0; index < 2048; index++) {
        int16Left[index] = (int16_t)(left[index] * 16000.0f);
        int16Right[index] = (int16_t)(right[index] * 16000.0f);
        int32Left[index] = (int32_t)(left[index] * 1600000000.0f);
        int32Right[index] = (int32_t)(right[index] * 1600000000.0f);
    }
    projectmd_pcm_level_reset(store);
    projectmd_pcm_level_write_stereo_int16_planar(store, int16Left, int16Right, 2048);
    projectmd_pcm_level_analyze(store);
    require_condition(projectmd_pcm_level_read(store) > 0.1f, "Int16 PCM level");
    projectmd_pcm_level_reset(store);
    projectmd_pcm_level_write_stereo_int32_planar(store, int32Left, int32Right, 2048);
    projectmd_pcm_level_analyze(store);
    require_condition(projectmd_pcm_level_read(store) > 0.1f, "Int32 PCM level");

    // A silent frame with no established long-term average must publish zero,
    // not maximum audio. This keeps a reset analyzer from driving the Metal
    // uniforms as though a beat were continuously present.
    projectmd_pcm_level_reset(store);
    projectmd_pcm_level_analyze_frame(store, 0.25f, 42);
    require_condition(projectmd_pcm_level_read(store) == 0.0f, "silent level zero");
    require_condition(projectmd_pcm_level_read_bass(store) == 0.0f,
        "silent bass zero");
    require_condition(projectmd_pcm_level_read_mid(store) == 0.0f,
        "silent mid zero");
    require_condition(projectmd_pcm_level_read_treble(store) == 0.0f,
        "silent treble zero");

    projectmd_pcm_level_reset(store);
    require_condition(projectmd_pcm_level_read(store) == 0.0f, "reset level");
    require_condition(projectmd_pcm_level_read_bass_att(store) == 0.0f, "reset attenuation");
    projectmd_pcm_level_destroy(store);
    puts("PCM level checks passed");
    return 0;
}
