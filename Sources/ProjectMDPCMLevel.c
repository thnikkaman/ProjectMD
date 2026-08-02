#include "ProjectMDPCMLevel.h"

#include <stdatomic.h>
#include <stdlib.h>

struct ProjectMDPCMLevel {
    _Atomic float level;
};

ProjectMDPCMLevel *projectmd_pcm_level_create(void) {
    ProjectMDPCMLevel *store = calloc(1, sizeof(ProjectMDPCMLevel));
    if (store != NULL) {
        atomic_init(&store->level, 0.0f);
    }
    return store;
}

void projectmd_pcm_level_destroy(ProjectMDPCMLevel *store) {
    free(store);
}

void projectmd_pcm_level_write(ProjectMDPCMLevel *store, float level) {
    if (store != NULL) {
        atomic_store_explicit(&store->level, level, memory_order_relaxed);
    }
}

float projectmd_pcm_level_read(const ProjectMDPCMLevel *store) {
    if (store == NULL) {
        return 0.0f;
    }
    return atomic_load_explicit(&store->level, memory_order_relaxed);
}
