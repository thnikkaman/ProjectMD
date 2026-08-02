#ifndef PROJECT_MD_PCM_LEVEL_H
#define PROJECT_MD_PCM_LEVEL_H

#include "ProjectMDProjectMBridge.h"

typedef struct ProjectMDPCMLevel ProjectMDPCMLevel;

ProjectMDPCMLevel *projectmd_pcm_level_create(void);
void projectmd_pcm_level_destroy(ProjectMDPCMLevel *store);
void projectmd_pcm_level_write(ProjectMDPCMLevel *store, float level);
float projectmd_pcm_level_read(const ProjectMDPCMLevel *store);

#endif
