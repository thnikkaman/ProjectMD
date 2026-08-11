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

    // The upstream loudness contract reports a neutral relative value for a
    // silent frame whose long-term average has not been established. This
    // also exercises the explicit frame-duration API used by the renderer.
    projectmd_pcm_level_reset(store);
    projectmd_pcm_level_analyze_frame(store, 0.25f, 42);
    require_condition(fabsf(projectmd_pcm_level_read_bass(store) - 1.0f) < 0.001f,
        "silent bass neutral relative");
    require_condition(fabsf(projectmd_pcm_level_read_mid(store) - 1.0f) < 0.001f,
        "silent mid neutral relative");
    require_condition(fabsf(projectmd_pcm_level_read_treble(store) - 1.0f) < 0.001f,
        "silent treble neutral relative");

    projectmd_pcm_level_reset(store);
    require_condition(projectmd_pcm_level_read(store) == 0.0f, "reset level");
    require_condition(projectmd_pcm_level_read_bass_att(store) == 0.0f, "reset attenuation");
    projectmd_pcm_level_destroy(store);
    puts("PCM level checks passed");
    return 0;
}
