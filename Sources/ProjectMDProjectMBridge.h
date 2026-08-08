#ifndef PROJECT_MD_PROJECTM_BRIDGE_H
#define PROJECT_MD_PROJECTM_BRIDGE_H

#include <stdint.h>

typedef struct ProjectMDProjectMBridge ProjectMDProjectMBridge;

enum {
    PROJECTMD_PROJECTM_BRIDGE_UNAVAILABLE = 0,
    PROJECTMD_PROJECTM_BRIDGE_READY = 1
};

ProjectMDProjectMBridge *projectmd_projectm_bridge_create(void);
void projectmd_projectm_bridge_destroy(ProjectMDProjectMBridge *bridge);
int projectmd_projectm_bridge_start(ProjectMDProjectMBridge *bridge);
int projectmd_projectm_bridge_status(const ProjectMDProjectMBridge *bridge);
const char *projectmd_projectm_bridge_status_message(const ProjectMDProjectMBridge *bridge);
float projectmd_projectm_bridge_evaluate(
    ProjectMDProjectMBridge *bridge,
    float time,
    float bass,
    float mid,
    float treble
);

void projectmd_projectm_bridge_prepare_shape(
    ProjectMDProjectMBridge *bridge,
    int shape_index,
    const char *init_source,
    const char *per_frame_source
);

int projectmd_projectm_bridge_shape_ready(ProjectMDProjectMBridge *bridge, int shape_index);
const char *projectmd_projectm_bridge_shape_error(ProjectMDProjectMBridge *bridge, int shape_index);

int projectmd_projectm_bridge_evaluate_shape(
    ProjectMDProjectMBridge *bridge,
    int shape_index,
    int instance,
    int num_instances,
    float time,
    float bass,
    float mid,
    float treble,
    float bass_att,
    float mid_att,
    float treble_att,
    float reg32,
    float *x,
    float *y,
    float *radius,
    float *alpha
);

#endif
