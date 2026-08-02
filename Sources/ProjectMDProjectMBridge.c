#include "ProjectMDProjectMBridge.h"

#include <stdlib.h>

struct ProjectMDProjectMBridge {
    int status;
};

ProjectMDProjectMBridge *projectmd_projectm_bridge_create(void) {
    ProjectMDProjectMBridge *bridge = calloc(1, sizeof(*bridge));
    if (bridge != NULL) {
        // This is the translated Metal subset, not the upstream C++ engine.
        // Keep the capability behind the bridge so the full engine can replace
        // it without changing Swift ownership or renderer selection.
        bridge->status = PROJECTMD_PROJECTM_BRIDGE_READY;
    }
    return bridge;
}

void projectmd_projectm_bridge_destroy(ProjectMDProjectMBridge *bridge) {
    free(bridge);
}

int projectmd_projectm_bridge_start(ProjectMDProjectMBridge *bridge) {
    return bridge != NULL && bridge->status == PROJECTMD_PROJECTM_BRIDGE_READY;
}

int projectmd_projectm_bridge_status(const ProjectMDProjectMBridge *bridge) {
    return bridge == NULL ? PROJECTMD_PROJECTM_BRIDGE_UNAVAILABLE : bridge->status;
}

const char *projectmd_projectm_bridge_status_message(const ProjectMDProjectMBridge *bridge) {
    if (bridge == NULL) {
        return "bridge-allocation-failed";
    }
    if (bridge->status == PROJECTMD_PROJECTM_BRIDGE_READY) {
        return "metal-milkdrop-subset-ready";
    }
    return "metal-milkdrop-subset-ready";
}
