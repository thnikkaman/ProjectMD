#include "ProjectMDPCMLevel.h"

#include <stdatomic.h>
#include <stdlib.h>

struct ProjectMDPCMLevel {
    _Atomic float level;
    _Atomic float bass;
    _Atomic float mid;
    _Atomic float treble;
};

ProjectMDPCMLevel *projectmd_pcm_level_create(void) {
    ProjectMDPCMLevel *store = calloc(1, sizeof(ProjectMDPCMLevel));
    if (store != NULL) {
        atomic_init(&store->level, 0.0f);
        atomic_init(&store->bass, 0.0f);
        atomic_init(&store->mid, 0.0f);
        atomic_init(&store->treble, 0.0f);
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

void projectmd_pcm_level_write_bands(ProjectMDPCMLevel *store, float bass, float mid, float treble) {
    if (store != NULL) {
        atomic_store_explicit(&store->bass, bass, memory_order_relaxed);
        atomic_store_explicit(&store->mid, mid, memory_order_relaxed);
        atomic_store_explicit(&store->treble, treble, memory_order_relaxed);
    }
}

void projectmd_pcm_level_reset(ProjectMDPCMLevel *store) {
    if (store != NULL) {
        atomic_store_explicit(&store->level, 0.0f, memory_order_relaxed);
        atomic_store_explicit(&store->bass, 0.0f, memory_order_relaxed);
        atomic_store_explicit(&store->mid, 0.0f, memory_order_relaxed);
        atomic_store_explicit(&store->treble, 0.0f, memory_order_relaxed);
    }
}

float projectmd_pcm_level_read_bass(const ProjectMDPCMLevel *store) {
    return store == NULL ? 0.0f : atomic_load_explicit(&store->bass, memory_order_relaxed);
}

float projectmd_pcm_level_read_mid(const ProjectMDPCMLevel *store) {
    return store == NULL ? 0.0f : atomic_load_explicit(&store->mid, memory_order_relaxed);
}

float projectmd_pcm_level_read_treble(const ProjectMDPCMLevel *store) {
    return store == NULL ? 0.0f : atomic_load_explicit(&store->treble, memory_order_relaxed);
}
