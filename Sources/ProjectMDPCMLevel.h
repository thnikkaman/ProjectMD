#ifndef PROJECT_MD_PCM_LEVEL_H
#define PROJECT_MD_PCM_LEVEL_H

#include <stdint.h>
#include <stddef.h>

#include "ProjectMDProjectMBridge.h"

typedef struct ProjectMDPCMLevel ProjectMDPCMLevel;

ProjectMDPCMLevel *projectmd_pcm_level_create(void);
void projectmd_pcm_level_destroy(ProjectMDPCMLevel *store);
void projectmd_pcm_level_write(ProjectMDPCMLevel *store, float level);
float projectmd_pcm_level_read(const ProjectMDPCMLevel *store);
void projectmd_pcm_level_write_bands(ProjectMDPCMLevel *store, float bass, float mid, float treble);
void projectmd_pcm_level_write_stereo_planar(ProjectMDPCMLevel *store, const float *left, const float *right, size_t frame_count);
void projectmd_pcm_level_write_stereo_interleaved(ProjectMDPCMLevel *store, const float *samples, size_t frame_count, size_t channel_count);
void projectmd_pcm_level_write_stereo_int16_planar(ProjectMDPCMLevel *store, const int16_t *left, const int16_t *right, size_t frame_count);
void projectmd_pcm_level_write_stereo_int16_interleaved(ProjectMDPCMLevel *store, const int16_t *samples, size_t frame_count, size_t channel_count);
void projectmd_pcm_level_write_stereo_int32_planar(ProjectMDPCMLevel *store, const int32_t *left, const int32_t *right, size_t frame_count);
void projectmd_pcm_level_write_stereo_int32_interleaved(ProjectMDPCMLevel *store, const int32_t *samples, size_t frame_count, size_t channel_count);
size_t projectmd_pcm_level_read_stereo(ProjectMDPCMLevel *store, float *samples, size_t max_frame_count);
void projectmd_pcm_level_reset(ProjectMDPCMLevel *store);
float projectmd_pcm_level_read_bass(const ProjectMDPCMLevel *store);
float projectmd_pcm_level_read_mid(const ProjectMDPCMLevel *store);
float projectmd_pcm_level_read_treble(const ProjectMDPCMLevel *store);
float projectmd_pcm_level_read_bass_att(const ProjectMDPCMLevel *store);
float projectmd_pcm_level_read_mid_att(const ProjectMDPCMLevel *store);
float projectmd_pcm_level_read_treble_att(const ProjectMDPCMLevel *store);

// Analysis runs on the renderer/analysis queue, never on the audio tap.
void projectmd_pcm_level_analyze(ProjectMDPCMLevel *store);
// Frame-aware variant matching projectM's UpdateFrameAudioData contract.
// seconds_since_last_frame and frame control the rate-adjusted loudness
// averages; the compatibility wrapper above uses a 60 Hz default.
void projectmd_pcm_level_analyze_frame(
    ProjectMDPCMLevel *store,
    float seconds_since_last_frame,
    unsigned int frame
);

// Exact projectM 4.1.7 idle-preset TGA payloads. The Objective-C++ bridge
// exposes the vendor-owned bytes without copying them into a second asset.
#ifdef __cplusplus
extern "C" {
#endif
const unsigned char *projectmd_idle_texture_bytes(const char *name, size_t *length);
#ifdef __cplusplus
}
#endif

size_t projectmd_pcm_level_read_waveform(const ProjectMDPCMLevel *store, float *samples, size_t max_sample_count);
size_t projectmd_pcm_level_read_stereo_waveform(const ProjectMDPCMLevel *store, float *samples, size_t max_sample_count);
size_t projectmd_pcm_level_read_spectrum(const ProjectMDPCMLevel *store, float *samples, size_t max_sample_count);
size_t projectmd_pcm_level_read_stereo_spectrum(const ProjectMDPCMLevel *store, float *samples, size_t max_sample_count);

#endif
