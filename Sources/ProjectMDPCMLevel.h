#ifndef PROJECT_MD_PCM_LEVEL_H
#define PROJECT_MD_PCM_LEVEL_H

#include "ProjectMDProjectMBridge.h"

typedef struct ProjectMDPCMLevel ProjectMDPCMLevel;

ProjectMDPCMLevel *projectmd_pcm_level_create(void);
void projectmd_pcm_level_destroy(ProjectMDPCMLevel *store);
void projectmd_pcm_level_write(ProjectMDPCMLevel *store, float level);
float projectmd_pcm_level_read(const ProjectMDPCMLevel *store);
void projectmd_pcm_level_write_bands(ProjectMDPCMLevel *store, float bass, float mid, float treble);
void projectmd_pcm_level_reset(ProjectMDPCMLevel *store);
float projectmd_pcm_level_read_bass(const ProjectMDPCMLevel *store);
float projectmd_pcm_level_read_mid(const ProjectMDPCMLevel *store);
float projectmd_pcm_level_read_treble(const ProjectMDPCMLevel *store);

#endif
