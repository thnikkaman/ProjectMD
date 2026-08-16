#include "ProjectMDPCMLevel.h"

#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

#define PROJECTMD_PCM_RING_CAPACITY 16384u
#define PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES 576u
#define PROJECTMD_PCM_WAVEFORM_NATIVE_SAMPLES 480u
#define PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES 512u
#define PROJECTMD_PCM_FFT_INPUT_SAMPLES PROJECTMD_PCM_WAVEFORM_NATIVE_SAMPLES
#define PROJECTMD_PCM_FFT_SIZE 1024u
#define PROJECTMD_PCM_WAVEFORM_SAMPLES PROJECTMD_PCM_WAVEFORM_NATIVE_SAMPLES
#define PROJECTMD_PCM_SPECTRUM_SAMPLES PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES
#define PROJECTMD_PCM_ALIGNMENT_OCTAVES 6u
#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

struct ProjectMDPCMLevel {
    _Atomic float level;
    _Atomic float bass;
    _Atomic float mid;
    _Atomic float treble;
    _Atomic float bass_att;
    _Atomic float mid_att;
    _Atomic float treble_att;
    _Atomic size_t write_index;
    _Atomic size_t read_index;
    // projectM keeps a 576-sample analysis window independently of the
    // ingress queue. The larger SPSC ring above remains available to the
    // diagnostic/native-PCM reader, while this bounded mirror preserves the
    // upstream CopyNewWaveformData boundary for frame analysis. analysis_start
    // is the oldest sample currently retained, not the next write position.
    _Atomic size_t analysis_start;
    atomic_flag analysis_lock;
    float stereo_ring[PROJECTMD_PCM_RING_CAPACITY * 2u];
    _Atomic float analysis_left[PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES];
    _Atomic float analysis_right[PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES];
    float frame_left[PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES];
    float frame_right[PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES];
    float spectrum_left[PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES];
    float spectrum_right[PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES];
    float old_waveform_mips_left[PROJECTMD_PCM_ALIGNMENT_OCTAVES][PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES];
    float old_waveform_mips_right[PROJECTMD_PCM_ALIGNMENT_OCTAVES][PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES];
    float alignment_weights[PROJECTMD_PCM_ALIGNMENT_OCTAVES][PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES];
    size_t alignment_first_nonzero[PROJECTMD_PCM_ALIGNMENT_OCTAVES];
    size_t alignment_last_nonzero[PROJECTMD_PCM_ALIGNMENT_OCTAVES];
    size_t alignment_samples[PROJECTMD_PCM_ALIGNMENT_OCTAVES];
    size_t alignment_spacing[PROJECTMD_PCM_ALIGNMENT_OCTAVES];
    int alignment_ready;
    float bass_average;
    float bass_long_average;
    float mid_average;
    float mid_long_average;
    float treble_average;
    float treble_long_average;
    unsigned int analysis_frame;
    float waveform[PROJECTMD_PCM_WAVEFORM_SAMPLES];
    float stereo_waveform[PROJECTMD_PCM_WAVEFORM_SAMPLES * 2u];
    float spectrum[PROJECTMD_PCM_SPECTRUM_SAMPLES];
};

ProjectMDPCMLevel *projectmd_pcm_level_create(void) {
    ProjectMDPCMLevel *store = calloc(1, sizeof(ProjectMDPCMLevel));
    if (store != NULL) {
        atomic_init(&store->level, 0.0f);
        atomic_init(&store->bass, 0.0f);
        atomic_init(&store->mid, 0.0f);
        atomic_init(&store->treble, 0.0f);
        atomic_init(&store->bass_att, 0.0f);
        atomic_init(&store->mid_att, 0.0f);
        atomic_init(&store->treble_att, 0.0f);
        atomic_init(&store->write_index, 0u);
        atomic_init(&store->read_index, 0u);
        atomic_init(&store->analysis_start, 0u);
        atomic_flag_clear(&store->analysis_lock);
        for (size_t index = 0; index < PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES; index++) {
            atomic_init(&store->analysis_left[index], 0.0f);
            atomic_init(&store->analysis_right[index], 0.0f);
        }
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
        while (atomic_flag_test_and_set_explicit(&store->analysis_lock, memory_order_acquire)) {
        }
        atomic_store_explicit(&store->level, 0.0f, memory_order_relaxed);
        atomic_store_explicit(&store->bass, 0.0f, memory_order_relaxed);
        atomic_store_explicit(&store->mid, 0.0f, memory_order_relaxed);
        atomic_store_explicit(&store->treble, 0.0f, memory_order_relaxed);
        atomic_store_explicit(&store->bass_att, 0.0f, memory_order_relaxed);
        atomic_store_explicit(&store->mid_att, 0.0f, memory_order_relaxed);
        atomic_store_explicit(&store->treble_att, 0.0f, memory_order_relaxed);
        size_t writeIndex = atomic_load_explicit(&store->write_index, memory_order_relaxed);
        atomic_store_explicit(&store->analysis_start, writeIndex, memory_order_release);
        store->alignment_ready = 0;
        store->bass_average = 0.0f;
        store->bass_long_average = 0.0f;
        store->mid_average = 0.0f;
        store->mid_long_average = 0.0f;
        store->treble_average = 0.0f;
        store->treble_long_average = 0.0f;
        store->analysis_frame = 0;
        for (size_t index = 0; index < PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES; index++) {
            atomic_store_explicit(&store->analysis_left[index], 0.0f, memory_order_relaxed);
            atomic_store_explicit(&store->analysis_right[index], 0.0f, memory_order_relaxed);
            store->frame_left[index] = 0.0f;
            store->frame_right[index] = 0.0f;
        }
        memset(store->old_waveform_mips_left, 0, sizeof(store->old_waveform_mips_left));
        memset(store->old_waveform_mips_right, 0, sizeof(store->old_waveform_mips_right));
        memset(store->alignment_weights, 0, sizeof(store->alignment_weights));
        for (size_t band = 0; band < PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES; band++) {
            store->spectrum_left[band] = 0.0f;
            store->spectrum_right[band] = 0.0f;
        }
        atomic_store_explicit(&store->read_index, writeIndex, memory_order_release);
        for (size_t index = 0; index < PROJECTMD_PCM_WAVEFORM_SAMPLES; index++) {
            store->waveform[index] = 0.0f;
            store->stereo_waveform[index * 2u] = 0.0f;
            store->stereo_waveform[index * 2u + 1u] = 0.0f;
        }
        for (size_t index = 0; index < PROJECTMD_PCM_SPECTRUM_SAMPLES; index++) {
            store->spectrum[index] = 0.0f;
        }
        atomic_flag_clear_explicit(&store->analysis_lock, memory_order_release);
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
    size_t analysisSlot = writeIndex % PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES;
    atomic_store_explicit(&store->analysis_left[analysisSlot], left, memory_order_relaxed);
    atomic_store_explicit(&store->analysis_right[analysisSlot], right, memory_order_relaxed);
    size_t nextWriteIndex = writeIndex + 1u;
    size_t analysisStart = atomic_load_explicit(&store->analysis_start, memory_order_relaxed);
    if (nextWriteIndex - analysisStart > PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES) {
        analysisStart = nextWriteIndex - PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES;
        atomic_store_explicit(&store->analysis_start, analysisStart, memory_order_release);
    }
    atomic_store_explicit(&store->write_index, nextWriteIndex, memory_order_release);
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

void projectmd_pcm_level_write_stereo_int16_planar(
    ProjectMDPCMLevel *store,
    const int16_t *left,
    const int16_t *right,
    size_t frame_count
) {
    if (store == NULL || left == NULL || right == NULL) return;
    for (size_t frame = 0; frame < frame_count; frame++) {
        projectmd_pcm_level_push(
            store,
            (float)left[frame] / 32768.0f,
            (float)right[frame] / 32768.0f
        );
    }
}

void projectmd_pcm_level_write_stereo_int16_interleaved(
    ProjectMDPCMLevel *store,
    const int16_t *samples,
    size_t frame_count,
    size_t channel_count
) {
    if (store == NULL || samples == NULL || channel_count == 0) return;
    for (size_t frame = 0; frame < frame_count; frame++) {
        const int16_t *sample = samples + frame * channel_count;
        projectmd_pcm_level_push(
            store,
            (float)sample[0] / 32768.0f,
            (float)(channel_count > 1u ? sample[1] : sample[0]) / 32768.0f
        );
    }
}

void projectmd_pcm_level_write_stereo_int32_planar(
    ProjectMDPCMLevel *store,
    const int32_t *left,
    const int32_t *right,
    size_t frame_count
) {
    if (store == NULL || left == NULL || right == NULL) return;
    for (size_t frame = 0; frame < frame_count; frame++) {
        projectmd_pcm_level_push(
            store,
            (float)left[frame] / 2147483648.0f,
            (float)right[frame] / 2147483648.0f
        );
    }
}

void projectmd_pcm_level_write_stereo_int32_interleaved(
    ProjectMDPCMLevel *store,
    const int32_t *samples,
    size_t frame_count,
    size_t channel_count
) {
    if (store == NULL || samples == NULL || channel_count == 0) return;
    for (size_t frame = 0; frame < frame_count; frame++) {
        const int32_t *sample = samples + frame * channel_count;
        projectmd_pcm_level_push(
            store,
            (float)sample[0] / 2147483648.0f,
            (float)(channel_count > 1u ? sample[1] : sample[0]) / 2147483648.0f
        );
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

float projectmd_pcm_level_read_bass_att(const ProjectMDPCMLevel *store) {
    return store == NULL ? 0.0f : atomic_load_explicit(&store->bass_att, memory_order_relaxed);
}

float projectmd_pcm_level_read_mid_att(const ProjectMDPCMLevel *store) {
    return store == NULL ? 0.0f : atomic_load_explicit(&store->mid_att, memory_order_relaxed);
}

float projectmd_pcm_level_read_treble_att(const ProjectMDPCMLevel *store) {
    return store == NULL ? 0.0f : atomic_load_explicit(&store->treble_att, memory_order_relaxed);
}

static void projectmd_pcm_fft(float *real, float *imag) {
    for (size_t i = 1, j = 0; i < PROJECTMD_PCM_FFT_SIZE; i++) {
        size_t bit = PROJECTMD_PCM_FFT_SIZE >> 1u;
        for (; j & bit; bit >>= 1u) {
            j ^= bit;
        }
        j ^= bit;
        if (i < j) {
            float realValue = real[i];
            real[i] = real[j];
            real[j] = realValue;
            float imaginaryValue = imag[i];
            imag[i] = imag[j];
            imag[j] = imaginaryValue;
        }
    }
    for (size_t length = 2; length <= PROJECTMD_PCM_FFT_SIZE; length <<= 1u) {
        float angle = -2.0f * (float)M_PI / (float)length;
        float phaseReal = cosf(angle);
        float phaseImaginary = sinf(angle);
        for (size_t start = 0; start < PROJECTMD_PCM_FFT_SIZE; start += length) {
            float currentReal = 1.0f;
            float currentImaginary = 0.0f;
            size_t half = length >> 1u;
            for (size_t offset = 0; offset < half; offset++) {
                size_t even = start + offset;
                size_t odd = even + half;
                float productReal = currentReal * real[odd] - currentImaginary * imag[odd];
                float productImaginary = currentReal * imag[odd] + currentImaginary * real[odd];
                float evenReal = real[even];
                float evenImaginary = imag[even];
                real[even] = evenReal + productReal;
                imag[even] = evenImaginary + productImaginary;
                real[odd] = evenReal - productReal;
                imag[odd] = evenImaginary - productImaginary;
                float nextReal = currentReal * phaseReal - currentImaginary * phaseImaginary;
                float nextImaginary = currentReal * phaseImaginary + currentImaginary * phaseReal;
                currentReal = nextReal;
                currentImaginary = nextImaginary;
            }
        }
    }
}

static void projectmd_pcm_copy_analysis_window(
    ProjectMDPCMLevel *store,
    float *left,
    float *right
) {
    size_t start = atomic_load_explicit(&store->analysis_start, memory_order_acquire);
    // projectM's MilkdropFFT consumes the first 480 aligned waveform samples
    // and leaves the remainder of the 1024-point transform zero-filled. The
    // 576-sample source window is retained for the waveform aligner only.
    for (size_t index = 0; index < PROJECTMD_PCM_FFT_INPUT_SAMPLES; index++) {
        size_t slot = (start + index) % PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES;
        left[index] = atomic_load_explicit(&store->analysis_left[slot], memory_order_relaxed);
        right[index] = atomic_load_explicit(&store->analysis_right[slot], memory_order_relaxed);
    }
}

static void projectmd_pcm_update_spectrum(
    const float *waveform,
    float *spectrum
) {
    float real[PROJECTMD_PCM_FFT_SIZE] = {0};
    float imag[PROJECTMD_PCM_FFT_SIZE] = {0};
    float previous = waveform[0];
    for (size_t index = 0; index < PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES; index++) {
        // This is the same one-sample dampening used by projectM::PCM before
        // its MilkdropFFT invocation.
        float damped = 0.5f * (waveform[index] + previous);
        previous = waveform[index];
        float envelope = 0.5f + 0.5f * sinf(
            (float)index / (float)PROJECTMD_PCM_FFT_INPUT_SAMPLES
                * 2.0f * (float)M_PI - (float)M_PI * 0.5f
        );
        real[index] = damped * envelope;
    }
    projectmd_pcm_fft(real, imag);
    for (size_t index = 0; index < PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES; index++) {
        float normalized = (float)(PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES - index)
            / (float)PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES;
        float equalize = normalized > 0.0f ? -0.02f * logf(normalized) : 0.0f;
        spectrum[index] = sqrtf(real[index] * real[index] + imag[index] * imag[index])
            * equalize;
    }
}

static void projectmd_pcm_init_alignment(ProjectMDPCMLevel *store) {
    store->alignment_samples[0] = PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES;
    store->alignment_spacing[0] = PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES
        - PROJECTMD_PCM_WAVEFORM_NATIVE_SAMPLES;
    for (size_t octave = 1; octave < PROJECTMD_PCM_ALIGNMENT_OCTAVES; octave++) {
        store->alignment_samples[octave] = store->alignment_samples[octave - 1] / 2u;
        store->alignment_spacing[octave] = store->alignment_spacing[octave - 1] / 2u;
    }
    for (size_t octave = 0; octave < PROJECTMD_PCM_ALIGNMENT_OCTAVES; octave++) {
        size_t compareSamples = store->alignment_samples[octave]
            - store->alignment_spacing[octave];
        for (size_t sample = 0; sample < compareSamples; sample++) {
            float weight;
            if (sample < compareSamples / 2u) {
                weight = (float)(sample * 2u) / (float)compareSamples;
            } else {
                weight = (float)((compareSamples - 1u - sample) * 2u)
                    / (float)compareSamples;
            }
            weight = (weight - 0.8f) * 5.0f + 0.8f;
            store->alignment_weights[octave][sample] = fminf(fmaxf(weight, 0.0f), 1.0f);
        }
        size_t first = 0;
        while (first < compareSamples && store->alignment_weights[octave][first] == 0.0f) {
            first++;
        }
        size_t last = compareSamples > 0 ? compareSamples - 1u : 0u;
        while (last > 0 && store->alignment_weights[octave][last] == 0.0f) {
            last--;
        }
        store->alignment_first_nonzero[octave] = first;
        store->alignment_last_nonzero[octave] = last;
    }
    store->alignment_ready = 1;
}

static void projectmd_pcm_resample_alignment_mips(
    float mips[PROJECTMD_PCM_ALIGNMENT_OCTAVES][PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES],
    const float *waveform,
    const ProjectMDPCMLevel *store
) {
    for (size_t sample = 0; sample < PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES; sample++) {
        mips[0][sample] = waveform[sample];
    }
    for (size_t octave = 1; octave < PROJECTMD_PCM_ALIGNMENT_OCTAVES; octave++) {
        for (size_t sample = 0; sample < store->alignment_samples[octave]; sample++) {
            mips[octave][sample] = 0.5f * (
                mips[octave - 1][sample * 2u]
                + mips[octave - 1][sample * 2u + 1u]
            );
        }
    }
}

static int projectmd_pcm_alignment_offset(
    ProjectMDPCMLevel *store,
    float newMips[PROJECTMD_PCM_ALIGNMENT_OCTAVES][PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES],
    const float oldMips[PROJECTMD_PCM_ALIGNMENT_OCTAVES][PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES]
) {
    int offsetStart = 0;
    int offsetEnd = (int)store->alignment_spacing[PROJECTMD_PCM_ALIGNMENT_OCTAVES - 1u];
    int alignOffset = 0;
    for (int octave = (int)PROJECTMD_PCM_ALIGNMENT_OCTAVES - 1; octave >= 0; octave--) {
        int lowestOffset = -1;
        float lowestError = 0.0f;
        size_t first = store->alignment_first_nonzero[octave];
        size_t last = store->alignment_last_nonzero[octave];
        for (int sample = offsetStart; sample < offsetEnd; sample++) {
            float error = 0.0f;
            for (size_t index = first; index <= last; index++) {
                error += fabsf((newMips[octave][index + sample]
                    - oldMips[octave][index]) * store->alignment_weights[octave][index]);
            }
            if (lowestOffset < 0 || error < lowestError) {
                lowestOffset = sample;
                lowestError = error;
            }
        }
        if (octave > 0) {
            offsetStart = lowestOffset * 2 - 1;
            offsetEnd = lowestOffset * 2 + 3;
            if (offsetStart < 0) offsetStart = 0;
            if (offsetEnd > (int)store->alignment_spacing[octave - 1u]) {
                offsetEnd = (int)store->alignment_spacing[octave - 1u];
            }
        } else {
            alignOffset = lowestOffset < 0 ? 0 : lowestOffset;
        }
    }
    return alignOffset;
}

static void projectmd_pcm_align_waveform(
    ProjectMDPCMLevel *store,
    float *waveform,
    float oldMips[PROJECTMD_PCM_ALIGNMENT_OCTAVES][PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES]
) {
    float newMips[PROJECTMD_PCM_ALIGNMENT_OCTAVES][PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES] = {{0}};
    if (!store->alignment_ready) projectmd_pcm_init_alignment(store);
    projectmd_pcm_resample_alignment_mips(newMips, waveform, store);
    int offset = projectmd_pcm_alignment_offset(store, newMips, oldMips);
    if (offset > 0) {
        for (size_t index = 0; index < PROJECTMD_PCM_WAVEFORM_NATIVE_SAMPLES; index++) {
            waveform[index] = waveform[index + (size_t)offset];
        }
    }
    for (size_t index = PROJECTMD_PCM_WAVEFORM_NATIVE_SAMPLES;
         index < PROJECTMD_PCM_AUDIO_BUFFER_SAMPLES; index++) {
        waveform[index] = 0.0f;
    }
    projectmd_pcm_resample_alignment_mips(oldMips, waveform, store);
}

static float projectmd_pcm_rate(float rate, float seconds) {
    return powf(powf(rate, 30.0f), seconds);
}

static float projectmd_pcm_update_loudness(
    float *average,
    float *longAverage,
    const float *spectrum,
    size_t band,
    float seconds,
    unsigned int frame,
    float *attenuated
) {
    size_t start = PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES * band / 6u;
    size_t end = PROJECTMD_PCM_SPECTRUM_NATIVE_SAMPLES * (band + 1u) / 6u;
    float current = 0.0f;
    for (size_t index = start; index < end; index++) current += spectrum[index];
    float rate = projectmd_pcm_rate(current > *average ? 0.2f : 0.5f, seconds);
    *average = *average * rate + current * (1.0f - rate);
    rate = projectmd_pcm_rate(frame < 50u ? 0.9f : 0.992f, seconds);
    *longAverage = *longAverage * rate + current * (1.0f - rate);
    // A newly reset analyzer has no established long-term average. Treating
    // that state as maximum audio makes silence look like a sustained beat
    // and masks whether an imported file is reaching the tap at all.
    float currentRelative = fabsf(*longAverage) < 0.001f
        ? (current > 0.001f ? current : 0.0f)
        : current / *longAverage;
    *attenuated = fabsf(*longAverage) < 0.001f
        ? (fabsf(*average) > 0.001f ? *average : 0.0f)
        : *average / *longAverage;
    return currentRelative;
}

static void projectmd_pcm_publish_downsampled(ProjectMDPCMLevel *store) {
    for (size_t sample = 0; sample < PROJECTMD_PCM_WAVEFORM_SAMPLES; sample++) {
        store->waveform[sample] = (store->frame_left[sample] + store->frame_right[sample]) * 0.5f;
        store->stereo_waveform[sample * 2u] = store->frame_left[sample];
        store->stereo_waveform[sample * 2u + 1u] = store->frame_right[sample];
    }
    for (size_t sample = 0; sample < PROJECTMD_PCM_SPECTRUM_SAMPLES; sample++) {
        store->spectrum[sample] = (store->spectrum_left[sample]
            + store->spectrum_right[sample]) * 0.5f;
    }
}

void projectmd_pcm_level_analyze_frame(
    ProjectMDPCMLevel *store,
    float seconds_since_last_frame,
    unsigned int frame
) {
    if (store == NULL) return;
    while (atomic_flag_test_and_set_explicit(&store->analysis_lock, memory_order_acquire)) {
    }

    projectmd_pcm_copy_analysis_window(store, store->frame_left, store->frame_right);
    projectmd_pcm_update_spectrum(store->frame_left, store->spectrum_left);
    projectmd_pcm_update_spectrum(store->frame_right, store->spectrum_right);
    projectmd_pcm_align_waveform(store, store->frame_left, store->old_waveform_mips_left);
    projectmd_pcm_align_waveform(store, store->frame_right, store->old_waveform_mips_right);
    float midAttenuated = 0.0f;
    float trebleAttenuated = 0.0f;
    float bassAttenuated = 0.0f;
    float bass = projectmd_pcm_update_loudness(
        &store->bass_average, &store->bass_long_average, store->spectrum_left,
        0u, fmaxf(seconds_since_last_frame, 0.0001f), frame, &bassAttenuated
    );
    float mid = projectmd_pcm_update_loudness(
        &store->mid_average, &store->mid_long_average, store->spectrum_left,
        1u, fmaxf(seconds_since_last_frame, 0.0001f), frame, &midAttenuated
    );
    float treble = projectmd_pcm_update_loudness(
        &store->treble_average, &store->treble_long_average, store->spectrum_left,
        2u, fmaxf(seconds_since_last_frame, 0.0001f), frame, &trebleAttenuated
    );
    atomic_store_explicit(&store->level, (bass + mid + treble) / 3.0f, memory_order_relaxed);
    atomic_store_explicit(&store->bass, bass, memory_order_relaxed);
    atomic_store_explicit(&store->mid, mid, memory_order_relaxed);
    atomic_store_explicit(&store->treble, treble, memory_order_relaxed);
    atomic_store_explicit(&store->bass_att, bassAttenuated, memory_order_relaxed);
    atomic_store_explicit(&store->mid_att, midAttenuated, memory_order_relaxed);
    atomic_store_explicit(&store->treble_att, trebleAttenuated, memory_order_relaxed);
    projectmd_pcm_publish_downsampled(store);
    atomic_flag_clear_explicit(&store->analysis_lock, memory_order_release);
}

void projectmd_pcm_level_analyze(ProjectMDPCMLevel *store) {
    if (store == NULL) return;
    projectmd_pcm_level_analyze_frame(store, 1.0f / 60.0f, store->analysis_frame++);
}

static size_t projectmd_pcm_copy_locked(const float *source, float *destination, size_t count, size_t maxCount) {
    if (source == NULL || destination == NULL || maxCount == 0) return 0;
    size_t copied = count < maxCount ? count : maxCount;
    for (size_t index = 0; index < copied; index++) destination[index] = source[index];
    return copied;
}

size_t projectmd_pcm_level_read_waveform(const ProjectMDPCMLevel *store, float *samples, size_t max_sample_count) {
    if (store == NULL) return 0;
    ProjectMDPCMLevel *mutableStore = (ProjectMDPCMLevel *)store;
    while (atomic_flag_test_and_set_explicit(&mutableStore->analysis_lock, memory_order_acquire)) {
    }
    size_t result = projectmd_pcm_copy_locked(store->waveform, samples, PROJECTMD_PCM_WAVEFORM_SAMPLES, max_sample_count);
    atomic_flag_clear_explicit(&mutableStore->analysis_lock, memory_order_release);
    return result;
}

size_t projectmd_pcm_level_read_stereo_waveform(const ProjectMDPCMLevel *store, float *samples, size_t max_sample_count) {
    if (store == NULL) return 0;
    ProjectMDPCMLevel *mutableStore = (ProjectMDPCMLevel *)store;
    while (atomic_flag_test_and_set_explicit(&mutableStore->analysis_lock, memory_order_acquire)) {
    }
    size_t result = projectmd_pcm_copy_locked(store->stereo_waveform, samples,
        PROJECTMD_PCM_WAVEFORM_SAMPLES * 2u, max_sample_count);
    atomic_flag_clear_explicit(&mutableStore->analysis_lock, memory_order_release);
    return result;
}

size_t projectmd_pcm_level_read_spectrum(const ProjectMDPCMLevel *store, float *samples, size_t max_sample_count) {
    if (store == NULL) return 0;
    ProjectMDPCMLevel *mutableStore = (ProjectMDPCMLevel *)store;
    while (atomic_flag_test_and_set_explicit(&mutableStore->analysis_lock, memory_order_acquire)) {
    }
    size_t result = projectmd_pcm_copy_locked(store->spectrum, samples,
        PROJECTMD_PCM_SPECTRUM_SAMPLES, max_sample_count);
    atomic_flag_clear_explicit(&mutableStore->analysis_lock, memory_order_release);
    return result;
}

size_t projectmd_pcm_level_read_stereo_spectrum(
    const ProjectMDPCMLevel *store,
    float *samples,
    size_t max_sample_count
) {
    if (store == NULL || samples == NULL || max_sample_count == 0) return 0;
    ProjectMDPCMLevel *mutableStore = (ProjectMDPCMLevel *)store;
    while (atomic_flag_test_and_set_explicit(&mutableStore->analysis_lock, memory_order_acquire)) {
    }
    size_t count = PROJECTMD_PCM_SPECTRUM_SAMPLES * 2u;
    if (count > max_sample_count) count = max_sample_count;
    for (size_t index = 0; index < count / 2u; index++) {
        samples[index * 2u] = store->spectrum_left[index];
        samples[index * 2u + 1u] = store->spectrum_right[index];
    }
    atomic_flag_clear_explicit(&mutableStore->analysis_lock, memory_order_release);
    return count;
}
