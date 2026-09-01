#include "projectm-eval/api/projectm-eval.h"

#include <errno.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_VALUES 4096
#define MAX_LINE 16384
#define Q_COUNT 32

void projectm_eval_memory_host_lock_mutex(void) {}
void projectm_eval_memory_host_unlock_mutex(void) {}

typedef struct {
    char *key;
    char *value;
} ReferenceValue;

typedef struct {
    ReferenceValue values[MAX_VALUES];
    size_t count;
} ReferencePreset;

typedef struct {
    struct projectm_eval_context *context;
    struct projectm_eval_code *init_code;
    struct projectm_eval_code *frame_code;
    struct projectm_eval_code *pixel_code;
    projectm_eval_mem_buffer memory;
    PRJM_EVAL_F globals[100];
    PRJM_EVAL_F *zoom;
    PRJM_EVAL_F *zoomexp;
    PRJM_EVAL_F *rot;
    PRJM_EVAL_F *warp;
    PRJM_EVAL_F *cx;
    PRJM_EVAL_F *cy;
    PRJM_EVAL_F *dx;
    PRJM_EVAL_F *dy;
    PRJM_EVAL_F *sx;
    PRJM_EVAL_F *sy;
    PRJM_EVAL_F *time;
    PRJM_EVAL_F *fps;
    PRJM_EVAL_F *bass;
    PRJM_EVAL_F *mid;
    PRJM_EVAL_F *treb;
    PRJM_EVAL_F *bass_att;
    PRJM_EVAL_F *mid_att;
    PRJM_EVAL_F *treb_att;
    PRJM_EVAL_F *frame;
    PRJM_EVAL_F *decay;
    PRJM_EVAL_F *wave_a;
    PRJM_EVAL_F *wave_r;
    PRJM_EVAL_F *wave_g;
    PRJM_EVAL_F *wave_b;
    PRJM_EVAL_F *wave_x;
    PRJM_EVAL_F *wave_y;
    PRJM_EVAL_F *wave_mystery;
    PRJM_EVAL_F *wave_mode;
    PRJM_EVAL_F *q[Q_COUNT];
    PRJM_EVAL_F *progress;
    PRJM_EVAL_F *ob_size;
    PRJM_EVAL_F *ob_r;
    PRJM_EVAL_F *ob_g;
    PRJM_EVAL_F *ob_b;
    PRJM_EVAL_F *ob_a;
    PRJM_EVAL_F *ib_size;
    PRJM_EVAL_F *ib_r;
    PRJM_EVAL_F *ib_g;
    PRJM_EVAL_F *ib_b;
    PRJM_EVAL_F *ib_a;
    PRJM_EVAL_F *mv_x;
    PRJM_EVAL_F *mv_y;
    PRJM_EVAL_F *mv_dx;
    PRJM_EVAL_F *mv_dy;
    PRJM_EVAL_F *mv_l;
    PRJM_EVAL_F *mv_r;
    PRJM_EVAL_F *mv_g;
    PRJM_EVAL_F *mv_b;
    PRJM_EVAL_F *mv_a;
    PRJM_EVAL_F *echo_zoom;
    PRJM_EVAL_F *echo_alpha;
    PRJM_EVAL_F *echo_orient;
    PRJM_EVAL_F *wave_usedots;
    PRJM_EVAL_F *wave_thick;
    PRJM_EVAL_F *wave_additive;
    PRJM_EVAL_F *wave_brighten;
    PRJM_EVAL_F *darken_center;
    PRJM_EVAL_F *gamma;
    PRJM_EVAL_F *wrap;
    PRJM_EVAL_F *invert;
    PRJM_EVAL_F *brighten;
    PRJM_EVAL_F *darken;
    PRJM_EVAL_F *solarize;
    PRJM_EVAL_F *meshx;
    PRJM_EVAL_F *meshy;
    PRJM_EVAL_F *pixelsx;
    PRJM_EVAL_F *pixelsy;
    PRJM_EVAL_F *aspectx;
    PRJM_EVAL_F *aspecty;
    PRJM_EVAL_F *blur1_min;
    PRJM_EVAL_F *blur2_min;
    PRJM_EVAL_F *blur3_min;
    PRJM_EVAL_F *blur1_max;
    PRJM_EVAL_F *blur2_max;
    PRJM_EVAL_F *blur3_max;
    PRJM_EVAL_F *blur1_edge_darken;
    PRJM_EVAL_F q_after_init[Q_COUNT];
} ReferenceFrame;

typedef struct {
    struct projectm_eval_context *context;
    struct projectm_eval_code *code;
    PRJM_EVAL_F *zoom;
    PRJM_EVAL_F *sy;
    PRJM_EVAL_F *x;
    PRJM_EVAL_F *y;
    PRJM_EVAL_F *q[Q_COUNT];
} ReferencePixel;

static void fail(const char *message) {
    fprintf(stderr, "ProjectM reference runner failed: %s\n", message);
    exit(1);
}

static char *duplicate_string(const char *value) {
    size_t length = strlen(value) + 1;
    char *copy = malloc(length);
    if (copy == NULL) fail("out of memory");
    memcpy(copy, value, length);
    return copy;
}

static void reference_destroy(ReferencePreset *preset) {
    for (size_t index = 0; index < preset->count; index++) {
        free(preset->values[index].key);
        free(preset->values[index].value);
    }
    preset->count = 0;
}

static const char *reference_get(const ReferencePreset *preset, const char *key) {
    for (size_t index = 0; index < preset->count; index++) {
        if (strcmp(preset->values[index].key, key) == 0) {
            return preset->values[index].value;
        }
    }
    return NULL;
}

static void reference_parse_line(ReferencePreset *preset, char *line) {
    char *delimiter = strpbrk(line, " =");
    if (delimiter == NULL || delimiter == line) return;
    *delimiter = '\0';
    if (reference_get(preset, line) != NULL) return;
    if (preset->count >= MAX_VALUES) fail("preset has too many scalar values");
    preset->values[preset->count].key = duplicate_string(line);
    preset->values[preset->count].value = duplicate_string(delimiter + 1);
    preset->count++;
}

static void reference_read(const char *path, ReferencePreset *preset) {
    FILE *file = fopen(path, "rb");
    if (file == NULL) fail("could not open fixture");
    char line[MAX_LINE];
    while (fgets(line, sizeof(line), file) != NULL) {
        size_t length = strlen(line);
        while (length > 0 && (line[length - 1] == '\n' || line[length - 1] == '\r')) {
            line[--length] = '\0';
        }
        reference_parse_line(preset, line);
    }
    fclose(file);
    if (preset->count == 0) fail("fixture contains no values");
}

static PRJM_EVAL_F reference_float(const ReferencePreset *preset, const char *key, PRJM_EVAL_F fallback) {
    const char *raw = reference_get(preset, key);
    if (raw == NULL) return fallback;
    char *end = NULL;
    errno = 0;
    double result = strtod(raw, &end);
    if (end == raw || errno == ERANGE) return fallback;
    return (PRJM_EVAL_F)result;
}

static int reference_int(const ReferencePreset *preset, const char *key, int fallback) {
    const char *raw = reference_get(preset, key);
    if (raw == NULL) return fallback;
    char *end = NULL;
    errno = 0;
    long result = strtol(raw, &end, 10);
    if (end == raw || errno == ERANGE) return fallback;
    return (int)result;
}

static char *reference_code(const ReferencePreset *preset, const char *prefix) {
    size_t capacity = 1024;
    size_t length = 0;
    char *code = calloc(capacity, 1);
    if (code == NULL) fail("out of memory");
    for (int index = 1; index <= 99999; index++) {
        char key[128];
        snprintf(key, sizeof(key), "%s%d", prefix, index);
        const char *raw = reference_get(preset, key);
        if (raw == NULL) break;
        const char *line = raw[0] == '`' ? raw + 1 : raw;
        size_t line_length = strlen(line);
        if (length + line_length + 2 > capacity) {
            while (length + line_length + 2 > capacity) capacity *= 2;
            char *grown = realloc(code, capacity);
            if (grown == NULL) fail("out of memory");
            code = grown;
        }
        memcpy(code + length, line, line_length);
        length += line_length;
        code[length++] = '\n';
        code[length] = '\0';
    }
    return code;
}

static void register_frame(ReferenceFrame *frame, const char *name, PRJM_EVAL_F **slot) {
    *slot = projectm_eval_context_register_variable(frame->context, name);
    if (*slot == NULL) fail("could not register evaluator variable");
}

static void register_builtins(ReferenceFrame *frame) {
#define REGISTER(name) register_frame(frame, #name, &frame->name)
    projectm_eval_context_reset_variables(frame->context);
    REGISTER(zoom);
    REGISTER(zoomexp);
    REGISTER(rot);
    REGISTER(warp);
    REGISTER(cx);
    REGISTER(cy);
    REGISTER(dx);
    REGISTER(dy);
    REGISTER(sx);
    REGISTER(sy);
    REGISTER(time);
    REGISTER(fps);
    REGISTER(bass);
    REGISTER(mid);
    REGISTER(treb);
    REGISTER(bass_att);
    REGISTER(mid_att);
    REGISTER(treb_att);
    REGISTER(frame);
    REGISTER(decay);
    REGISTER(wave_a);
    REGISTER(wave_r);
    REGISTER(wave_g);
    REGISTER(wave_b);
    REGISTER(wave_x);
    REGISTER(wave_y);
    REGISTER(wave_mystery);
    REGISTER(wave_mode);
    for (int index = 0; index < Q_COUNT; index++) {
        char name[8];
        snprintf(name, sizeof(name), "q%d", index + 1);
        register_frame(frame, name, &frame->q[index]);
    }
    REGISTER(progress);
    REGISTER(ob_size);
    REGISTER(ob_r);
    REGISTER(ob_g);
    REGISTER(ob_b);
    REGISTER(ob_a);
    REGISTER(ib_size);
    REGISTER(ib_r);
    REGISTER(ib_g);
    REGISTER(ib_b);
    REGISTER(ib_a);
    REGISTER(mv_x);
    REGISTER(mv_y);
    REGISTER(mv_dx);
    REGISTER(mv_dy);
    REGISTER(mv_l);
    REGISTER(mv_r);
    REGISTER(mv_g);
    REGISTER(mv_b);
    REGISTER(mv_a);
    REGISTER(echo_zoom);
    REGISTER(echo_alpha);
    REGISTER(echo_orient);
    REGISTER(wave_usedots);
    REGISTER(wave_thick);
    REGISTER(wave_additive);
    REGISTER(wave_brighten);
    REGISTER(darken_center);
    REGISTER(gamma);
    REGISTER(wrap);
    REGISTER(invert);
    REGISTER(brighten);
    REGISTER(darken);
    REGISTER(solarize);
    REGISTER(meshx);
    REGISTER(meshy);
    REGISTER(pixelsx);
    REGISTER(pixelsy);
    REGISTER(aspectx);
    REGISTER(aspecty);
    REGISTER(blur1_min);
    REGISTER(blur2_min);
    REGISTER(blur3_min);
    REGISTER(blur1_max);
    REGISTER(blur2_max);
    REGISTER(blur3_max);
    REGISTER(blur1_edge_darken);
#undef REGISTER
}

static void load_defaults(ReferenceFrame *frame, const ReferencePreset *preset,
                          PRJM_EVAL_F time, PRJM_EVAL_F frame_number) {
    *frame->zoom = reference_float(preset, "zoom", 1.0);
    *frame->zoomexp = reference_float(preset, "fZoomExponent", 1.0);
    *frame->rot = reference_float(preset, "rot", 0.0);
    *frame->warp = reference_float(preset, "warp", 1.0);
    *frame->cx = reference_float(preset, "cx", 0.5);
    *frame->cy = reference_float(preset, "cy", 0.5);
    *frame->dx = reference_float(preset, "dx", 0.0);
    *frame->dy = reference_float(preset, "dy", 0.0);
    *frame->sx = reference_float(preset, "sx", 1.0);
    *frame->sy = reference_float(preset, "sy", 1.0);
    *frame->time = time;
    *frame->fps = 60.0;
    *frame->bass = 0.2;
    *frame->mid = 0.3;
    *frame->treb = 0.4;
    *frame->bass_att = 0.1;
    *frame->mid_att = 0.1;
    *frame->treb_att = 0.1;
    *frame->frame = frame_number;
    *frame->progress = 0.0;
    *frame->decay = reference_float(preset, "fDecay", 0.98);
    *frame->wave_a = reference_float(preset, "fWaveAlpha", 0.8);
    *frame->wave_r = reference_float(preset, "wave_r", 1.0);
    *frame->wave_g = reference_float(preset, "wave_g", 1.0);
    *frame->wave_b = reference_float(preset, "wave_b", 1.0);
    *frame->wave_x = reference_float(preset, "wave_x", 0.5);
    *frame->wave_y = reference_float(preset, "wave_y", 0.5);
    *frame->wave_mystery = reference_float(preset, "fWaveParam", 0.0);
    *frame->wave_mode = reference_int(preset, "nWaveMode", 0);
    *frame->ob_size = reference_float(preset, "ob_size", 0.01);
    *frame->ob_r = reference_float(preset, "ob_r", 0.0);
    *frame->ob_g = reference_float(preset, "ob_g", 0.0);
    *frame->ob_b = reference_float(preset, "ob_b", 0.0);
    *frame->ob_a = reference_float(preset, "ob_a", 0.0);
    *frame->ib_size = reference_float(preset, "ib_size", 0.01);
    *frame->ib_r = reference_float(preset, "ib_r", 0.25);
    *frame->ib_g = reference_float(preset, "ib_g", 0.25);
    *frame->ib_b = reference_float(preset, "ib_b", 0.25);
    *frame->ib_a = reference_float(preset, "ib_a", 0.0);
    *frame->mv_x = reference_float(preset, "nMotionVectorsX", 12.0);
    *frame->mv_y = reference_float(preset, "nMotionVectorsY", 9.0);
    *frame->mv_dx = reference_float(preset, "mv_dx", 0.0);
    *frame->mv_dy = reference_float(preset, "mv_dy", 0.0);
    *frame->mv_l = reference_float(preset, "mv_l", 0.9);
    *frame->mv_r = reference_float(preset, "mv_r", 1.0);
    *frame->mv_g = reference_float(preset, "mv_g", 1.0);
    *frame->mv_b = reference_float(preset, "mv_b", 1.0);
    *frame->mv_a = reference_float(preset, "mv_a", 0.0);
    *frame->echo_zoom = reference_float(preset, "fVideoEchoZoom", 2.0);
    *frame->echo_alpha = reference_float(preset, "fVideoEchoAlpha", 0.0);
    *frame->echo_orient = reference_int(preset, "nVideoEchoOrientation", 0);
    *frame->wave_usedots = reference_int(preset, "bWaveDots", 0) > 0;
    *frame->wave_thick = reference_int(preset, "bWaveThick", 0) > 0;
    *frame->wave_additive = reference_int(preset, "bAdditiveWaves", 0) > 0;
    *frame->wave_brighten = reference_int(preset, "bMaximizeWaveColor", 1) > 0;
    *frame->darken_center = reference_int(preset, "bDarkenCenter", 0) > 0;
    *frame->gamma = reference_float(preset, "fGammaAdj", 2.0);
    *frame->wrap = reference_int(preset, "bTexWrap", 1) > 0;
    *frame->invert = reference_int(preset, "bInvert", 0) > 0;
    *frame->brighten = reference_int(preset, "bBrighten", 0) > 0;
    *frame->darken = reference_int(preset, "bDarken", 0) > 0;
    *frame->solarize = reference_int(preset, "bSolarize", 0) > 0;
    *frame->meshx = 64.0;
    *frame->meshy = 48.0;
    *frame->pixelsx = 1110.0;
    *frame->pixelsy = 660.0;
    *frame->aspectx = 1.0;
    *frame->aspecty = 1.0;
    *frame->blur1_min = reference_float(preset, "b1n", 0.0);
    *frame->blur2_min = reference_float(preset, "b2n", 0.0);
    *frame->blur3_min = reference_float(preset, "b3n", 0.0);
    *frame->blur1_max = reference_float(preset, "b1x", 1.0);
    *frame->blur2_max = reference_float(preset, "b2x", 1.0);
    *frame->blur3_max = reference_float(preset, "b3x", 1.0);
    *frame->blur1_edge_darken = reference_float(preset, "b1ed", 0.25);
    for (int index = 0; index < Q_COUNT; index++) {
        *frame->q[index] = frame->q_after_init[index];
    }
}

static void compile_or_fail(struct projectm_eval_context *context,
                            struct projectm_eval_code **destination,
                            const char *source, const char *label) {
    if (source == NULL || source[0] == '\0') return;
    *destination = projectm_eval_code_compile(context, source);
    if (*destination == NULL) {
        int line = 0;
        int column = 0;
        const char *error = projectm_eval_get_error(context, &line, &column);
        fprintf(stderr, "%s at %d:%d: %s\n", label, line, column,
                error == NULL ? "compile failed" : error);
        exit(1);
    }
}

static void print_frame(const ReferenceFrame *frame, int frame_number) {
    printf("frame %d q1=%.6f q2=%.6f zoom=%.6f warp=%.6f wave_a=%.6f ib_r=%.6f\n",
           frame_number, (double)*frame->q[0], (double)*frame->q[1],
           (double)*frame->zoom, (double)*frame->warp,
           (double)*frame->wave_a, (double)*frame->ib_r);
}

static void register_pixel_variable(ReferencePixel *pixel, const char *name,
                                    PRJM_EVAL_F **selected) {
    PRJM_EVAL_F *value = projectm_eval_context_register_variable(pixel->context, name);
    if (value == NULL) fail("could not register pixel variable");
    if (selected != NULL) *selected = value;
}

static void register_pixel_builtins(ReferencePixel *pixel) {
    projectm_eval_context_reset_variables(pixel->context);
    register_pixel_variable(pixel, "zoom", &pixel->zoom);
    register_pixel_variable(pixel, "zoomexp", NULL);
    register_pixel_variable(pixel, "rot", NULL);
    register_pixel_variable(pixel, "warp", NULL);
    register_pixel_variable(pixel, "cx", NULL);
    register_pixel_variable(pixel, "cy", NULL);
    register_pixel_variable(pixel, "dx", NULL);
    register_pixel_variable(pixel, "dy", NULL);
    register_pixel_variable(pixel, "sx", NULL);
    register_pixel_variable(pixel, "sy", &pixel->sy);
    register_pixel_variable(pixel, "time", NULL);
    register_pixel_variable(pixel, "fps", NULL);
    register_pixel_variable(pixel, "bass", NULL);
    register_pixel_variable(pixel, "mid", NULL);
    register_pixel_variable(pixel, "treb", NULL);
    register_pixel_variable(pixel, "bass_att", NULL);
    register_pixel_variable(pixel, "mid_att", NULL);
    register_pixel_variable(pixel, "treb_att", NULL);
    register_pixel_variable(pixel, "frame", NULL);
    register_pixel_variable(pixel, "x", &pixel->x);
    register_pixel_variable(pixel, "y", &pixel->y);
    register_pixel_variable(pixel, "rad", NULL);
    register_pixel_variable(pixel, "ang", NULL);
    for (int index = 0; index < Q_COUNT; index++) {
        char name[8];
        snprintf(name, sizeof(name), "q%d", index + 1);
        register_pixel_variable(pixel, name, &pixel->q[index]);
    }
    register_pixel_variable(pixel, "progress", NULL);
    register_pixel_variable(pixel, "meshx", NULL);
    register_pixel_variable(pixel, "meshy", NULL);
    register_pixel_variable(pixel, "pixelsx", NULL);
    register_pixel_variable(pixel, "pixelsy", NULL);
    register_pixel_variable(pixel, "aspectx", NULL);
    register_pixel_variable(pixel, "aspecty", NULL);
}

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: %s fixture.milk\n", argv[0]);
        return 2;
    }

    ReferencePreset preset = {0};
    reference_read(argv[1], &preset);
    const char *duplicate = reference_get(&preset, "duplicate");
    const char *decay = reference_get(&preset, "fDecay");
    printf("parser duplicate=%s\n", duplicate == NULL ? "<missing>" : duplicate);
    printf("parser fDecay=%s\n", decay == NULL ? "<missing>" : decay);

    char *init_source = reference_code(&preset, "per_frame_init_");
    char *frame_source = reference_code(&preset, "per_frame_");
    char *pixel_source = reference_code(&preset, "per_pixel_");
    printf("code per_frame_init_=");
    for (const char *cursor = init_source; *cursor != '\0'; cursor++) {
        if (*cursor == '\n') printf("\\n"); else putchar(*cursor);
    }
    putchar('\n');
    printf("code per_frame_=");
    for (const char *cursor = frame_source; *cursor != '\0'; cursor++) {
        if (*cursor == '\n') printf("\\n"); else putchar(*cursor);
    }
    putchar('\n');

    ReferenceFrame frame = {0};
    frame.memory = projectm_eval_memory_buffer_create();
    frame.context = projectm_eval_context_create(frame.memory, &frame.globals);
    if (frame.memory == NULL || frame.context == NULL) fail("could not create evaluator");
    register_builtins(&frame);
    compile_or_fail(frame.context, &frame.init_code, init_source, "per_frame_init_");
    if (frame.init_code != NULL) {
        projectm_eval_code_execute(frame.init_code);
        for (int index = 0; index < Q_COUNT; index++) {
            frame.q_after_init[index] = *frame.q[index];
        }
    }
    compile_or_fail(frame.context, &frame.frame_code, frame_source, "per_frame_");

    for (int number = 0; number < 2; number++) {
        PRJM_EVAL_F time = number == 0 ? 0.5 : 1.5;
        load_defaults(&frame, &preset, time, (PRJM_EVAL_F)number);
        if (frame.frame_code != NULL) projectm_eval_code_execute(frame.frame_code);
        print_frame(&frame, number);
    }

    ReferencePixel pixel = {0};
    pixel.context = projectm_eval_context_create(frame.memory, &frame.globals);
    if (pixel.context == NULL) fail("could not create pixel evaluator");
    register_pixel_builtins(&pixel);
    compile_or_fail(pixel.context, &pixel.code, pixel_source, "per_pixel_");
    *pixel.zoom = *frame.zoom;
    *pixel.sy = *frame.sy;
    *pixel.x = 0.2;
    *pixel.y = 0.7;
    for (int index = 0; index < Q_COUNT; index++) {
        *pixel.q[index] = *frame.q[index];
    }
    if (pixel.code != NULL) projectm_eval_code_execute(pixel.code);
    printf("pixel zoom=%.6f sy=%.6f q2=%.6f\n",
           (double)*pixel.zoom, (double)*pixel.sy, (double)*pixel.q[1]);

    projectm_eval_code_destroy(frame.init_code);
    projectm_eval_code_destroy(frame.frame_code);
    projectm_eval_code_destroy(pixel.code);
    projectm_eval_context_destroy(pixel.context);
    projectm_eval_context_destroy(frame.context);
    projectm_eval_memory_buffer_destroy(frame.memory);
    free(init_source);
    free(frame_source);
    free(pixel_source);
    reference_destroy(&preset);
    return 0;
}
