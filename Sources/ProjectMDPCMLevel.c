#include "ProjectMDPCMLevel.h"

#include <stdatomic.h>
#include <stdlib.h>

#define PROJECTMD_PCM_RING_CAPACITY 16384u

struct ProjectMDPCMLevel {
    _Atomic float level;
    _Atomic float bass;
    _Atomic float mid;
    _Atomic float treble;
    _Atomic size_t write_index;
    _Atomic size_t read_index;
    float stereo_ring[PROJECTMD_PCM_RING_CAPACITY * 2u];
};

ProjectMDPCMLevel *projectmd_pcm_level_create(void) {
    ProjectMDPCMLevel *store = calloc(1, sizeof(ProjectMDPCMLevel));
    if (store != NULL) {
        atomic_init(&store->level, 0.0f);
        atomic_init(&store->bass, 0.0f);
        atomic_init(&store->mid, 0.0f);
        atomic_init(&store->treble, 0.0f);
        atomic_init(&store->write_index, 0u);
        atomic_init(&store->read_index, 0u);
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
        size_t writeIndex = atomic_load_explicit(&store->write_index, memory_order_relaxed);
        atomic_store_explicit(&store->read_index, writeIndex, memory_order_release);
    }
}

static void projectmd_pcm_level_push(ProjectMDPCMLevel *store, float left, float right) {
    size_t writeIndex = atomic_load_explicit(&store->write_index, memory_order_relaxed);
    size_t readIndex = atomic_load_explicit(&store->read_index, memory_order_acquire);
    if (writeIndex - readIndex >= PROJECTMD_PCM_RING_CAPACITY) {
        readIndex++;
        atomic_store_explicit(&store->read_index, readIndex, memory_order_release);
    }
    size_t slot = (writeIndex % PROJECTMD_PCM_RING_CAPACITY) * 2u;
    store->stereo_ring[slot] = left;
    store->stereo_ring[slot + 1u] = right;
    atomic_store_explicit(&store->write_index, writeIndex + 1u, memory_order_release);
}

void projectmd_pcm_level_write_stereo_planar(ProjectMDPCMLevel *store, const float *left, const float *right, size_t frame_count) {
    if (store == NULL || left == NULL || right == NULL) return;
    for (size_t frame = 0; frame < frame_count; frame++) {
        projectmd_pcm_level_push(store, left[frame], right[frame]);
    }
}

void projectmd_pcm_level_write_stereo_interleaved(ProjectMDPCMLevel *store, const float *samples, size_t frame_count, size_t channel_count) {
    if (store == NULL || samples == NULL || channel_count == 0) return;
    for (size_t frame = 0; frame < frame_count; frame++) {
        const float *sample = samples + frame * channel_count;
        projectmd_pcm_level_push(store, sample[0], channel_count > 1u ? sample[1] : sample[0]);
    }
}

size_t projectmd_pcm_level_read_stereo(ProjectMDPCMLevel *store, float *samples, size_t max_frame_count) {
    if (store == NULL || samples == NULL || max_frame_count == 0) return 0;
    size_t readIndex = atomic_load_explicit(&store->read_index, memory_order_relaxed);
    size_t writeIndex = atomic_load_explicit(&store->write_index, memory_order_acquire);
    size_t available = writeIndex - readIndex;
    size_t count = available < max_frame_count ? available : max_frame_count;
    for (size_t frame = 0; frame < count; frame++) {
        size_t slot = ((readIndex + frame) % PROJECTMD_PCM_RING_CAPACITY) * 2u;
        samples[frame * 2u] = store->stereo_ring[slot];
        samples[frame * 2u + 1u] = store->stereo_ring[slot + 1u];
    }
    atomic_store_explicit(&store->read_index, readIndex + count, memory_order_release);
    return count;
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
