#include "ProjectMDProjectMBridge.h"

#include "projectm-eval/api/projectm-eval.h"

#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <math.h>

#define PROJECTMD_CUSTOM_SHAPE_SLOTS 4
#define PROJECTMD_CUSTOM_WAVE_SLOTS 4
#define PROJECTMD_Q_VARIABLES 32
#define PROJECTMD_T_VARIABLES 8
#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

// projectM-Eval calls these host hooks when it accesses megabuf/gmegabuf.
// The bridge currently evaluates on the renderer callback's serialized path,
// so this first integration slice does not need a lock. Keeping the symbols
// here preserves the upstream API boundary for a future render worker.
void projectm_eval_memory_host_lock_mutex(void) {
}

void projectm_eval_memory_host_unlock_mutex(void) {
}

struct ProjectMDWaveRuntime {
    struct projectm_eval_context *context;
    projectm_eval_mem_buffer memory;
    struct projectm_eval_code *initCode;
    struct projectm_eval_code *frameCode;
    struct projectm_eval_code *pointCode;
    char error[256];
    PRJM_EVAL_F *sample;
    PRJM_EVAL_F *spectrum;
    PRJM_EVAL_F *value1;
    PRJM_EVAL_F *value2;
    PRJM_EVAL_F *value3;
    PRJM_EVAL_F *value4;
    PRJM_EVAL_F *x;
    PRJM_EVAL_F *y;
    PRJM_EVAL_F *red;
    PRJM_EVAL_F *green;
    PRJM_EVAL_F *blue;
    PRJM_EVAL_F *alpha;
    PRJM_EVAL_F *radius;
    PRJM_EVAL_F *angle;
    PRJM_EVAL_F *time;
    PRJM_EVAL_F *progress;
    PRJM_EVAL_F *bass;
    PRJM_EVAL_F *mid;
    PRJM_EVAL_F *treble;
    PRJM_EVAL_F *bassAtt;
    PRJM_EVAL_F *midAtt;
    PRJM_EVAL_F *trebleAtt;
    PRJM_EVAL_F *fps;
    PRJM_EVAL_F *frame;
    PRJM_EVAL_F *samples;
    PRJM_EVAL_F *index;
    PRJM_EVAL_F *count;
    PRJM_EVAL_F *volume;
    PRJM_EVAL_F *beat;
    PRJM_EVAL_F *q[PROJECTMD_Q_VARIABLES];
    PRJM_EVAL_F *t[PROJECTMD_T_VARIABLES];
    // CustomWaveform copies the completed per-frame q/t values into its
    // separate per-point context once per frame. Keep that snapshot distinct
    // from the mutable point evaluator: per-point code is allowed to mutate
    // q/t, but those mutations must not leak into the next point.
    PRJM_EVAL_F frameQ[PROJECTMD_Q_VARIABLES];
    PRJM_EVAL_F frameT[PROJECTMD_T_VARIABLES];
    PRJM_EVAL_F t_after_init[PROJECTMD_T_VARIABLES];
    ProjectMDWaveState defaults;
    ProjectMDWaveState frameState;
    int frameStateValid;
    int defaultsSet;
    float lastFps;
    float lastFrame;
    float lastProgress;
};

struct ProjectMDShapeRuntime {
    struct projectm_eval_context *context;
    struct projectm_eval_code *initCode;
    struct projectm_eval_code *frameCode;
    int ready;
    int defaultsSet;
    char error[256];
    ProjectMDShapeState defaults;
    PRJM_EVAL_F *time;
    PRJM_EVAL_F *fps;
    PRJM_EVAL_F *frame;
    PRJM_EVAL_F *progress;
    PRJM_EVAL_F *q[PROJECTMD_Q_VARIABLES];
    PRJM_EVAL_F *t[PROJECTMD_T_VARIABLES];
    PRJM_EVAL_F *bass;
    PRJM_EVAL_F *mid;
    PRJM_EVAL_F *treble;
    PRJM_EVAL_F *bassAtt;
    PRJM_EVAL_F *midAtt;
    PRJM_EVAL_F *trebleAtt;
    PRJM_EVAL_F *reg32;
    PRJM_EVAL_F *x;
    PRJM_EVAL_F *y;
    PRJM_EVAL_F *radius;
    PRJM_EVAL_F *angle;
    PRJM_EVAL_F *textureAngle;
    PRJM_EVAL_F *textureZoom;
    PRJM_EVAL_F *sides;
    PRJM_EVAL_F *textured;
    PRJM_EVAL_F *instance;
    PRJM_EVAL_F *numInstances;
    PRJM_EVAL_F *additive;
    PRJM_EVAL_F *thick;
    PRJM_EVAL_F *red;
    PRJM_EVAL_F *green;
    PRJM_EVAL_F *blue;
    PRJM_EVAL_F *alpha;
    PRJM_EVAL_F *red2;
    PRJM_EVAL_F *green2;
    PRJM_EVAL_F *blue2;
    PRJM_EVAL_F *alpha2;
    PRJM_EVAL_F *borderRed;
    PRJM_EVAL_F *borderGreen;
    PRJM_EVAL_F *borderBlue;
    PRJM_EVAL_F *borderAlpha;
    PRJM_EVAL_F t_after_init[PROJECTMD_T_VARIABLES];
};

struct ProjectMDFrameRuntime {
    struct projectm_eval_context *context;
    struct projectm_eval_code *initCode;
    struct projectm_eval_code *frameCode;
    char error[256];
    PRJM_EVAL_F *zoom;
    PRJM_EVAL_F *zoomExponent;
    PRJM_EVAL_F *rotation;
    PRJM_EVAL_F *warp;
    PRJM_EVAL_F *centerX;
    PRJM_EVAL_F *centerY;
    PRJM_EVAL_F *translateX;
    PRJM_EVAL_F *translateY;
    PRJM_EVAL_F *scaleX;
    PRJM_EVAL_F *scaleY;
    PRJM_EVAL_F *time;
    PRJM_EVAL_F *fps;
    PRJM_EVAL_F *bass;
    PRJM_EVAL_F *mid;
    PRJM_EVAL_F *treble;
    PRJM_EVAL_F *bassAtt;
    PRJM_EVAL_F *midAtt;
    PRJM_EVAL_F *trebleAtt;
    PRJM_EVAL_F *frame;
    PRJM_EVAL_F *decay;
    PRJM_EVAL_F *waveAlpha;
    PRJM_EVAL_F *waveRed;
    PRJM_EVAL_F *waveGreen;
    PRJM_EVAL_F *waveBlue;
    PRJM_EVAL_F *waveX;
    PRJM_EVAL_F *waveY;
    PRJM_EVAL_F *waveMystery;
    PRJM_EVAL_F *waveMode;
    PRJM_EVAL_F *waveBrighten;
    PRJM_EVAL_F *progress;
    PRJM_EVAL_F *outerBorderSize;
    PRJM_EVAL_F *outerBorderRed;
    PRJM_EVAL_F *outerBorderGreen;
    PRJM_EVAL_F *outerBorderBlue;
    PRJM_EVAL_F *outerBorderAlpha;
    PRJM_EVAL_F *innerBorderSize;
    PRJM_EVAL_F *innerBorderRed;
    PRJM_EVAL_F *innerBorderGreen;
    PRJM_EVAL_F *innerBorderBlue;
    PRJM_EVAL_F *innerBorderAlpha;
    PRJM_EVAL_F *echoZoom;
    PRJM_EVAL_F *echoAlpha;
    PRJM_EVAL_F *echoOrientation;
    PRJM_EVAL_F *waveDots;
    PRJM_EVAL_F *waveThick;
    PRJM_EVAL_F *waveAdditive;
    PRJM_EVAL_F *darkenCenter;
    PRJM_EVAL_F *gamma;
    PRJM_EVAL_F *wrap;
    PRJM_EVAL_F *invert;
    PRJM_EVAL_F *brighten;
    PRJM_EVAL_F *darken;
    PRJM_EVAL_F *solarize;
    PRJM_EVAL_F *mvX;
    PRJM_EVAL_F *mvY;
    PRJM_EVAL_F *mvDX;
    PRJM_EVAL_F *mvDY;
    PRJM_EVAL_F *mvL;
    PRJM_EVAL_F *mvR;
    PRJM_EVAL_F *mvG;
    PRJM_EVAL_F *mvB;
    PRJM_EVAL_F *mvA;
    PRJM_EVAL_F *meshX;
    PRJM_EVAL_F *meshY;
    PRJM_EVAL_F *pixelsX;
    PRJM_EVAL_F *pixelsY;
    PRJM_EVAL_F *aspectX;
    PRJM_EVAL_F *aspectY;
    PRJM_EVAL_F *blur1Min;
    PRJM_EVAL_F *blur2Min;
    PRJM_EVAL_F *blur3Min;
    PRJM_EVAL_F *blur1Max;
    PRJM_EVAL_F *blur2Max;
    PRJM_EVAL_F *blur3Max;
    PRJM_EVAL_F *blur1EdgeDarken;
    PRJM_EVAL_F *q[PROJECTMD_Q_VARIABLES];
};

struct ProjectMDPixelRuntime {
    struct projectm_eval_context *context;
    struct projectm_eval_code *code;
    char error[256];
    PRJM_EVAL_F *zoom;
    PRJM_EVAL_F *zoomExponent;
    PRJM_EVAL_F *rotation;
    PRJM_EVAL_F *warp;
    PRJM_EVAL_F *centerX;
    PRJM_EVAL_F *centerY;
    PRJM_EVAL_F *translateX;
    PRJM_EVAL_F *translateY;
    PRJM_EVAL_F *scaleX;
    PRJM_EVAL_F *scaleY;
    PRJM_EVAL_F *time;
    PRJM_EVAL_F *fps;
    PRJM_EVAL_F *bass;
    PRJM_EVAL_F *mid;
    PRJM_EVAL_F *treble;
    PRJM_EVAL_F *bassAtt;
    PRJM_EVAL_F *midAtt;
    PRJM_EVAL_F *trebleAtt;
    PRJM_EVAL_F *x;
    PRJM_EVAL_F *y;
    PRJM_EVAL_F *radius;
    PRJM_EVAL_F *angle;
    PRJM_EVAL_F *frame;
    PRJM_EVAL_F *progress;
    PRJM_EVAL_F *meshX;
    PRJM_EVAL_F *meshY;
    PRJM_EVAL_F *pixelsX;
    PRJM_EVAL_F *pixelsY;
    PRJM_EVAL_F *aspectX;
    PRJM_EVAL_F *aspectY;
    PRJM_EVAL_F *q[PROJECTMD_Q_VARIABLES];
};

struct ProjectMDProjectMBridge {
    int status;
    int evalReady;
    PRJM_EVAL_F globalVariables[100];
    projectm_eval_mem_buffer globalMemory;
    struct ProjectMDFrameRuntime frame;
    struct ProjectMDPixelRuntime pixel;
    struct ProjectMDShapeRuntime shapes[PROJECTMD_CUSTOM_SHAPE_SLOTS];
    struct ProjectMDWaveRuntime waves[PROJECTMD_CUSTOM_WAVE_SLOTS];
    PRJM_EVAL_F frameQ[PROJECTMD_Q_VARIABLES];
    PRJM_EVAL_F frameQAfterInit[PROJECTMD_Q_VARIABLES];
    float currentFps;
    float currentFrame;
    float currentProgress;
    ProjectMDRenderContext renderContext;
};

static ProjectMDRenderContext projectmd_default_render_context(void) {
    ProjectMDRenderContext context;
    context.viewport_x = 1;
    context.viewport_y = 1;
    context.per_pixel_mesh_x = 64;
    context.per_pixel_mesh_y = 48;
    context.aspect_x = 1.0f;
    context.aspect_y = 1.0f;
    context.inverse_aspect_x = 1.0f;
    context.inverse_aspect_y = 1.0f;
    context.progress = 0.0f;
    return context;
}

static PRJM_EVAL_F *projectmd_wave_register(
    struct projectm_eval_context *context,
    const char *name
) {
    return projectm_eval_context_register_variable(context, name);
}

static void projectmd_register_q_and_t(
    struct projectm_eval_context *context,
    PRJM_EVAL_F **q,
    PRJM_EVAL_F **t
) {
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        char name[8];
        snprintf(name, sizeof(name), "q%d", index + 1);
        q[index] = projectm_eval_context_register_variable(context, name);
    }
    for (int index = 0; index < PROJECTMD_T_VARIABLES; index++) {
        char name[8];
        snprintf(name, sizeof(name), "t%d", index + 1);
        t[index] = projectm_eval_context_register_variable(context, name);
    }
}

static int projectmd_wave_runtime_prepare(
    struct ProjectMDWaveRuntime *wave,
    projectm_eval_mem_buffer globalMemory,
    PRJM_EVAL_F (*globalVariables)[100]
) {
    if (wave->context != NULL) return 1;
    wave->memory = globalMemory;
    wave->context = projectm_eval_context_create(globalMemory, globalVariables);
    if (wave->context == NULL) return 0;
    wave->sample = projectmd_wave_register(wave->context, "sample");
    wave->spectrum = projectmd_wave_register(wave->context, "spectrum");
    wave->value1 = projectmd_wave_register(wave->context, "value1");
    wave->value2 = projectmd_wave_register(wave->context, "value2");
    wave->value3 = projectmd_wave_register(wave->context, "value3");
    wave->value4 = projectmd_wave_register(wave->context, "value4");
    wave->progress = projectmd_wave_register(wave->context, "progress");
    wave->x = projectmd_wave_register(wave->context, "x");
    wave->y = projectmd_wave_register(wave->context, "y");
    wave->red = projectmd_wave_register(wave->context, "r");
    wave->green = projectmd_wave_register(wave->context, "g");
    wave->blue = projectmd_wave_register(wave->context, "b");
    wave->alpha = projectmd_wave_register(wave->context, "a");
    wave->radius = projectmd_wave_register(wave->context, "rad");
    wave->angle = projectmd_wave_register(wave->context, "ang");
    wave->time = projectmd_wave_register(wave->context, "time");
    wave->bass = projectmd_wave_register(wave->context, "bass");
    wave->mid = projectmd_wave_register(wave->context, "mid");
    wave->treble = projectmd_wave_register(wave->context, "treb");
    projectmd_wave_register(wave->context, "treble");
    wave->bassAtt = projectmd_wave_register(wave->context, "bass_att");
    wave->midAtt = projectmd_wave_register(wave->context, "mid_att");
    wave->trebleAtt = projectmd_wave_register(wave->context, "treb_att");
    wave->fps = projectmd_wave_register(wave->context, "fps");
    wave->frame = projectmd_wave_register(wave->context, "frame");
    wave->samples = projectmd_wave_register(wave->context, "samples");
    wave->index = projectmd_wave_register(wave->context, "i");
    wave->count = projectmd_wave_register(wave->context, "n");
    wave->volume = projectmd_wave_register(wave->context, "vol");
    projectmd_wave_register(wave->context, "volume");
    wave->beat = projectmd_wave_register(wave->context, "beat");
    projectmd_register_q_and_t(wave->context, wave->q, wave->t);
    return wave->sample != NULL && wave->x != NULL && wave->y != NULL
        && wave->red != NULL && wave->green != NULL && wave->blue != NULL
        && wave->alpha != NULL && wave->samples != NULL
        && wave->time != NULL && wave->progress != NULL;
}

static int projectmd_shape_runtime_prepare(
    struct ProjectMDShapeRuntime *shape,
    projectm_eval_mem_buffer globalMemory,
    PRJM_EVAL_F (*globalVariables)[100]
) {
    if (shape->context != NULL) return 1;
    if (!shape->defaultsSet) {
        shape->defaults.x = 0.5f;
        shape->defaults.y = 0.5f;
        shape->defaults.radius = 0.1f;
        shape->defaults.angle = 0.0f;
        shape->defaults.texture_angle = 0.0f;
        shape->defaults.texture_zoom = 1.0f;
        shape->defaults.sides = 4.0f;
        shape->defaults.textured = 0.0f;
        shape->defaults.additive = 0.0f;
        shape->defaults.thick = 0.0f;
        shape->defaults.red = 1.0f;
        shape->defaults.green = 0.0f;
        shape->defaults.blue = 0.0f;
        shape->defaults.alpha = 1.0f;
        shape->defaults.red2 = 0.0f;
        shape->defaults.green2 = 1.0f;
        shape->defaults.blue2 = 0.0f;
        shape->defaults.alpha2 = 0.0f;
        shape->defaults.border_red = 1.0f;
        shape->defaults.border_green = 1.0f;
        shape->defaults.border_blue = 1.0f;
        shape->defaults.border_alpha = 0.0f;
    }
    shape->context = projectm_eval_context_create(globalMemory, globalVariables);
    if (shape->context == NULL) return 0;
    shape->time = projectm_eval_context_register_variable(shape->context, "time");
    shape->fps = projectm_eval_context_register_variable(shape->context, "fps");
    shape->frame = projectm_eval_context_register_variable(shape->context, "frame");
    shape->progress = projectm_eval_context_register_variable(shape->context, "progress");
    projectmd_register_q_and_t(shape->context, shape->q, shape->t);
    shape->bass = projectm_eval_context_register_variable(shape->context, "bass");
    shape->mid = projectm_eval_context_register_variable(shape->context, "mid");
    shape->treble = projectm_eval_context_register_variable(shape->context, "treb");
    projectm_eval_context_register_variable(shape->context, "treble");
    shape->bassAtt = projectm_eval_context_register_variable(shape->context, "bass_att");
    shape->midAtt = projectm_eval_context_register_variable(shape->context, "mid_att");
    shape->trebleAtt = projectm_eval_context_register_variable(shape->context, "treb_att");
    shape->reg32 = projectm_eval_context_register_variable(shape->context, "reg32");
    shape->x = projectm_eval_context_register_variable(shape->context, "x");
    shape->y = projectm_eval_context_register_variable(shape->context, "y");
    shape->radius = projectm_eval_context_register_variable(shape->context, "rad");
    shape->angle = projectm_eval_context_register_variable(shape->context, "ang");
    shape->textureAngle = projectm_eval_context_register_variable(shape->context, "tex_ang");
    shape->textureZoom = projectm_eval_context_register_variable(shape->context, "tex_zoom");
    shape->sides = projectm_eval_context_register_variable(shape->context, "sides");
    shape->textured = projectm_eval_context_register_variable(shape->context, "textured");
    shape->instance = projectm_eval_context_register_variable(shape->context, "instance");
    shape->numInstances = projectm_eval_context_register_variable(shape->context, "num_inst");
    shape->additive = projectm_eval_context_register_variable(shape->context, "additive");
    shape->thick = projectm_eval_context_register_variable(shape->context, "thick");
    shape->red = projectm_eval_context_register_variable(shape->context, "r");
    shape->green = projectm_eval_context_register_variable(shape->context, "g");
    shape->blue = projectm_eval_context_register_variable(shape->context, "b");
    shape->alpha = projectm_eval_context_register_variable(shape->context, "a");
    shape->red2 = projectm_eval_context_register_variable(shape->context, "r2");
    shape->green2 = projectm_eval_context_register_variable(shape->context, "g2");
    shape->blue2 = projectm_eval_context_register_variable(shape->context, "b2");
    shape->alpha2 = projectm_eval_context_register_variable(shape->context, "a2");
    shape->borderRed = projectm_eval_context_register_variable(shape->context, "border_r");
    shape->borderGreen = projectm_eval_context_register_variable(shape->context, "border_g");
    shape->borderBlue = projectm_eval_context_register_variable(shape->context, "border_b");
    shape->borderAlpha = projectm_eval_context_register_variable(shape->context, "border_a");
    return shape->time != NULL && shape->x != NULL && shape->y != NULL
        && shape->radius != NULL && shape->alpha != NULL;
}

static void projectmd_shape_load_defaults(struct ProjectMDShapeRuntime *shape) {
    *shape->x = shape->defaults.x;
    *shape->y = shape->defaults.y;
    *shape->radius = shape->defaults.radius;
    *shape->angle = shape->defaults.angle;
    *shape->textureAngle = shape->defaults.texture_angle;
    *shape->textureZoom = shape->defaults.texture_zoom;
    *shape->sides = shape->defaults.sides;
    *shape->textured = shape->defaults.textured;
    *shape->additive = shape->defaults.additive;
    *shape->thick = shape->defaults.thick;
    *shape->red = shape->defaults.red;
    *shape->green = shape->defaults.green;
    *shape->blue = shape->defaults.blue;
    *shape->alpha = shape->defaults.alpha;
    *shape->red2 = shape->defaults.red2;
    *shape->green2 = shape->defaults.green2;
    *shape->blue2 = shape->defaults.blue2;
    *shape->alpha2 = shape->defaults.alpha2;
    *shape->borderRed = shape->defaults.border_red;
    *shape->borderGreen = shape->defaults.border_green;
    *shape->borderBlue = shape->defaults.border_blue;
    *shape->borderAlpha = shape->defaults.border_alpha;
}

static void projectmd_shape_store_state(
    const struct ProjectMDShapeRuntime *shape,
    ProjectMDShapeState *state
) {
    state->x = (float)*shape->x;
    state->y = (float)*shape->y;
    state->radius = (float)*shape->radius;
    state->angle = (float)*shape->angle;
    state->texture_angle = (float)*shape->textureAngle;
    state->texture_zoom = (float)*shape->textureZoom;
    state->sides = (float)*shape->sides;
    state->textured = (float)*shape->textured;
    state->additive = (float)*shape->additive;
    state->thick = (float)*shape->thick;
    state->red = (float)*shape->red;
    state->green = (float)*shape->green;
    state->blue = (float)*shape->blue;
    state->alpha = (float)*shape->alpha;
    state->red2 = (float)*shape->red2;
    state->green2 = (float)*shape->green2;
    state->blue2 = (float)*shape->blue2;
    state->alpha2 = (float)*shape->alpha2;
    state->border_red = (float)*shape->borderRed;
    state->border_green = (float)*shape->borderGreen;
    state->border_blue = (float)*shape->borderBlue;
    state->border_alpha = (float)*shape->borderAlpha;
}

static void projectmd_shape_record_error(
    struct ProjectMDShapeRuntime *shape,
    struct projectm_eval_context *context
) {
    int line = 0;
    int column = 0;
    const char *error = projectm_eval_get_error(context, &line, &column);
    if (error != NULL) {
        snprintf(shape->error, sizeof(shape->error), "%s at %d:%d", error, line, column);
    }
}

static void projectmd_copy_frame_q_to_shape(
    const ProjectMDProjectMBridge *bridge,
    struct ProjectMDShapeRuntime *shape
) {
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        if (shape->q[index] != NULL) *shape->q[index] = bridge->frameQ[index];
    }
}

static void projectmd_copy_frame_q_to_wave(
    const ProjectMDProjectMBridge *bridge,
    struct ProjectMDWaveRuntime *wave
) {
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        if (wave->q[index] != NULL) *wave->q[index] = bridge->frameQ[index];
    }
}

static void projectmd_wave_set_inputs(
    struct ProjectMDWaveRuntime *wave,
    int sampleIndex,
    int sampleCount,
    float sample,
    float value1,
    float value2,
    float time,
    float bass,
    float mid,
    float treble,
    float bassAtt,
    float midAtt,
    float trebleAtt,
    float fps,
    float frame
) {
    *wave->sample = (PRJM_EVAL_F)sample;
    *wave->value1 = (PRJM_EVAL_F)value1;
    *wave->value2 = (PRJM_EVAL_F)value2;
    *wave->spectrum = (PRJM_EVAL_F)value2;
    *wave->time = (PRJM_EVAL_F)time;
    *wave->progress = (PRJM_EVAL_F)wave->lastProgress;
    *wave->bass = (PRJM_EVAL_F)bass;
    *wave->mid = (PRJM_EVAL_F)mid;
    *wave->treble = (PRJM_EVAL_F)treble;
    *wave->bassAtt = (PRJM_EVAL_F)bassAtt;
    *wave->midAtt = (PRJM_EVAL_F)midAtt;
    *wave->trebleAtt = (PRJM_EVAL_F)trebleAtt;
    *wave->fps = (PRJM_EVAL_F)fps;
    *wave->frame = (PRJM_EVAL_F)frame;
    *wave->index = (PRJM_EVAL_F)sampleIndex;
    *wave->count = (PRJM_EVAL_F)sampleCount;
    if (wave->volume != NULL) *wave->volume = (PRJM_EVAL_F)((bass + mid + treble) / 3.0f);
    if (wave->beat != NULL) *wave->beat = (PRJM_EVAL_F)(bass * 0.6f + mid * 0.3f + treble * 0.1f);
    const ProjectMDWaveState *state = wave->frameStateValid
        ? &wave->frameState : &wave->defaults;
    *wave->red = wave->defaultsSet ? (PRJM_EVAL_F)state->red : (PRJM_EVAL_F)1.0;
    *wave->green = wave->defaultsSet ? (PRJM_EVAL_F)state->green : (PRJM_EVAL_F)1.0;
    *wave->blue = wave->defaultsSet ? (PRJM_EVAL_F)state->blue : (PRJM_EVAL_F)1.0;
    *wave->alpha = wave->defaultsSet ? (PRJM_EVAL_F)state->alpha : (PRJM_EVAL_F)1.0;
    *wave->samples = wave->defaultsSet ? (PRJM_EVAL_F)state->samples : (PRJM_EVAL_F)512.0;
}

static void projectmd_wave_record_error(
    struct ProjectMDWaveRuntime *wave,
    struct projectm_eval_context *context
) {
    int line = 0;
    int column = 0;
    const char *error = projectm_eval_get_error(context, &line, &column);
    if (error != NULL) {
        snprintf(wave->error, sizeof(wave->error), "%s at %d:%d", error, line, column);
    }
}

static PRJM_EVAL_F *projectmd_frame_register(
    struct ProjectMDFrameRuntime *frame,
    const char *name
) {
    return projectm_eval_context_register_variable(frame->context, name);
}

static int projectmd_frame_runtime_prepare(ProjectMDProjectMBridge *bridge) {
    struct ProjectMDFrameRuntime *frame = &bridge->frame;
    if (frame->context != NULL) return 1;
    frame->context = projectm_eval_context_create(bridge->globalMemory, &bridge->globalVariables);
    if (frame->context == NULL) return 0;
#define REGISTER_FRAME(field, name) frame->field = projectmd_frame_register(frame, name)
    REGISTER_FRAME(zoom, "zoom");
    REGISTER_FRAME(zoomExponent, "zoomexp");
    REGISTER_FRAME(rotation, "rot");
    REGISTER_FRAME(warp, "warp");
    REGISTER_FRAME(centerX, "cx");
    REGISTER_FRAME(centerY, "cy");
    REGISTER_FRAME(translateX, "dx");
    REGISTER_FRAME(translateY, "dy");
    REGISTER_FRAME(scaleX, "sx");
    REGISTER_FRAME(scaleY, "sy");
    REGISTER_FRAME(time, "time");
    REGISTER_FRAME(fps, "fps");
    REGISTER_FRAME(bass, "bass");
    REGISTER_FRAME(mid, "mid");
    REGISTER_FRAME(treble, "treb");
    projectmd_frame_register(frame, "treble");
    REGISTER_FRAME(bassAtt, "bass_att");
    REGISTER_FRAME(midAtt, "mid_att");
    REGISTER_FRAME(trebleAtt, "treb_att");
    REGISTER_FRAME(frame, "frame");
    REGISTER_FRAME(decay, "decay");
    REGISTER_FRAME(waveAlpha, "wave_a");
    REGISTER_FRAME(waveRed, "wave_r");
    REGISTER_FRAME(waveGreen, "wave_g");
    REGISTER_FRAME(waveBlue, "wave_b");
    REGISTER_FRAME(waveX, "wave_x");
    REGISTER_FRAME(waveY, "wave_y");
    REGISTER_FRAME(waveMystery, "wave_mystery");
    REGISTER_FRAME(waveMode, "wave_mode");
    REGISTER_FRAME(waveBrighten, "wave_brighten");
    REGISTER_FRAME(progress, "progress");
    REGISTER_FRAME(outerBorderSize, "ob_size");
    REGISTER_FRAME(outerBorderRed, "ob_r");
    REGISTER_FRAME(outerBorderGreen, "ob_g");
    REGISTER_FRAME(outerBorderBlue, "ob_b");
    REGISTER_FRAME(outerBorderAlpha, "ob_a");
    REGISTER_FRAME(innerBorderSize, "ib_size");
    REGISTER_FRAME(innerBorderRed, "ib_r");
    REGISTER_FRAME(innerBorderGreen, "ib_g");
    REGISTER_FRAME(innerBorderBlue, "ib_b");
    REGISTER_FRAME(innerBorderAlpha, "ib_a");
    REGISTER_FRAME(echoZoom, "echo_zoom");
    REGISTER_FRAME(echoAlpha, "echo_alpha");
    REGISTER_FRAME(echoOrientation, "echo_orient");
    REGISTER_FRAME(waveDots, "wave_usedots");
    REGISTER_FRAME(waveThick, "wave_thick");
    REGISTER_FRAME(waveAdditive, "wave_additive");
    REGISTER_FRAME(darkenCenter, "darken_center");
    REGISTER_FRAME(gamma, "gamma");
    REGISTER_FRAME(wrap, "wrap");
    REGISTER_FRAME(invert, "invert");
    REGISTER_FRAME(brighten, "brighten");
    REGISTER_FRAME(darken, "darken");
    REGISTER_FRAME(solarize, "solarize");
    REGISTER_FRAME(mvX, "mv_x");
    REGISTER_FRAME(mvY, "mv_y");
    REGISTER_FRAME(mvDX, "mv_dx");
    REGISTER_FRAME(mvDY, "mv_dy");
    REGISTER_FRAME(mvL, "mv_l");
    REGISTER_FRAME(mvR, "mv_r");
    REGISTER_FRAME(mvG, "mv_g");
    REGISTER_FRAME(mvB, "mv_b");
    REGISTER_FRAME(mvA, "mv_a");
    REGISTER_FRAME(meshX, "meshx");
    REGISTER_FRAME(meshY, "meshy");
    REGISTER_FRAME(pixelsX, "pixelsx");
    REGISTER_FRAME(pixelsY, "pixelsy");
    REGISTER_FRAME(aspectX, "aspectx");
    REGISTER_FRAME(aspectY, "aspecty");
    REGISTER_FRAME(blur1Min, "blur1_min");
    REGISTER_FRAME(blur2Min, "blur2_min");
    REGISTER_FRAME(blur3Min, "blur3_min");
    REGISTER_FRAME(blur1Max, "blur1_max");
    REGISTER_FRAME(blur2Max, "blur2_max");
    REGISTER_FRAME(blur3Max, "blur3_max");
    REGISTER_FRAME(blur1EdgeDarken, "blur1_edge_darken");
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        char name[8];
        snprintf(name, sizeof(name), "q%d", index + 1);
        frame->q[index] = projectmd_frame_register(frame, name);
    }
    projectmd_frame_register(frame, "vol");
    projectmd_frame_register(frame, "volume");
    projectmd_frame_register(frame, "beat");
    projectmd_frame_register(frame, "meshx");
    projectmd_frame_register(frame, "meshy");
    projectmd_frame_register(frame, "pixelsx");
    projectmd_frame_register(frame, "pixelsy");
    projectmd_frame_register(frame, "aspectx");
    projectmd_frame_register(frame, "aspecty");
    projectmd_frame_register(frame, "zoomexp");
    projectmd_frame_register(frame, "wave_mode");
    projectmd_frame_register(frame, "wave_mystery");
#undef REGISTER_FRAME
    return frame->zoom != NULL && frame->rotation != NULL && frame->warp != NULL
        && frame->time != NULL && frame->bass != NULL && frame->mid != NULL
        && frame->treble != NULL && frame->q[0] != NULL;
}

static PRJM_EVAL_F *projectmd_pixel_register(
    struct ProjectMDPixelRuntime *pixel,
    const char *name
) {
    return projectm_eval_context_register_variable(pixel->context, name);
}

static int projectmd_pixel_runtime_prepare(ProjectMDProjectMBridge *bridge) {
    struct ProjectMDPixelRuntime *pixel = &bridge->pixel;
    if (pixel->context != NULL) return 1;
    pixel->context = projectm_eval_context_create(
        bridge->globalMemory, &bridge->globalVariables
    );
    if (pixel->context == NULL) return 0;
#define REGISTER_PIXEL(field, name) pixel->field = projectmd_pixel_register(pixel, name)
    REGISTER_PIXEL(zoom, "zoom");
    REGISTER_PIXEL(zoomExponent, "zoomexp");
    REGISTER_PIXEL(rotation, "rot");
    REGISTER_PIXEL(warp, "warp");
    REGISTER_PIXEL(centerX, "cx");
    REGISTER_PIXEL(centerY, "cy");
    REGISTER_PIXEL(translateX, "dx");
    REGISTER_PIXEL(translateY, "dy");
    REGISTER_PIXEL(scaleX, "sx");
    REGISTER_PIXEL(scaleY, "sy");
    REGISTER_PIXEL(time, "time");
    REGISTER_PIXEL(fps, "fps");
    REGISTER_PIXEL(bass, "bass");
    REGISTER_PIXEL(mid, "mid");
    REGISTER_PIXEL(treble, "treb");
    projectmd_pixel_register(pixel, "treble");
    REGISTER_PIXEL(bassAtt, "bass_att");
    REGISTER_PIXEL(midAtt, "mid_att");
    REGISTER_PIXEL(trebleAtt, "treb_att");
    REGISTER_PIXEL(x, "x");
    REGISTER_PIXEL(y, "y");
    REGISTER_PIXEL(radius, "rad");
    REGISTER_PIXEL(angle, "ang");
    REGISTER_PIXEL(frame, "frame");
    REGISTER_PIXEL(progress, "progress");
    REGISTER_PIXEL(meshX, "meshx");
    REGISTER_PIXEL(meshY, "meshy");
    REGISTER_PIXEL(pixelsX, "pixelsx");
    REGISTER_PIXEL(pixelsY, "pixelsy");
    REGISTER_PIXEL(aspectX, "aspectx");
    REGISTER_PIXEL(aspectY, "aspecty");
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        char name[8];
        snprintf(name, sizeof(name), "q%d", index + 1);
        pixel->q[index] = projectmd_pixel_register(pixel, name);
    }
#undef REGISTER_PIXEL
    return pixel->zoom != NULL && pixel->zoomExponent != NULL
        && pixel->rotation != NULL && pixel->warp != NULL
        && pixel->centerX != NULL && pixel->centerY != NULL
        && pixel->translateX != NULL && pixel->translateY != NULL
        && pixel->scaleX != NULL && pixel->scaleY != NULL
        && pixel->time != NULL && pixel->x != NULL && pixel->y != NULL
        && pixel->radius != NULL && pixel->angle != NULL
        && pixel->q[0] != NULL;
}

static void projectmd_pixel_record_error(
    struct ProjectMDPixelRuntime *pixel
) {
    int line = 0;
    int column = 0;
    const char *error = projectm_eval_get_error(pixel->context, &line, &column);
    snprintf(pixel->error, sizeof(pixel->error), "%s at %d:%d",
        error == NULL ? "pixel-compile-failed" : error, line, column);
}

static void projectmd_pixel_load_state(
    ProjectMDProjectMBridge *bridge,
    float time,
    float bass,
    float mid,
    float treble,
    float bassAtt,
    float midAtt,
    float trebleAtt,
    float fps,
    float frameNumber,
    float x,
    float y,
    float radius,
    float angle
) {
    struct ProjectMDPixelRuntime *pixel = &bridge->pixel;
    struct ProjectMDFrameRuntime *frame = &bridge->frame;
    *pixel->zoom = *frame->zoom;
    *pixel->zoomExponent = *frame->zoomExponent;
    *pixel->rotation = *frame->rotation;
    *pixel->warp = *frame->warp;
    *pixel->centerX = *frame->centerX;
    *pixel->centerY = *frame->centerY;
    *pixel->translateX = *frame->translateX;
    *pixel->translateY = *frame->translateY;
    *pixel->scaleX = *frame->scaleX;
    *pixel->scaleY = *frame->scaleY;
    *pixel->time = time;
    *pixel->fps = fps;
    *pixel->bass = bass;
    *pixel->mid = mid;
    *pixel->treble = treble;
    *pixel->bassAtt = bassAtt;
    *pixel->midAtt = midAtt;
    *pixel->trebleAtt = trebleAtt;
    *pixel->x = x;
    *pixel->y = y;
    *pixel->radius = radius;
    *pixel->angle = angle;
    *pixel->frame = frameNumber;
    *pixel->progress = *frame->progress;
    *pixel->meshX = *frame->meshX;
    *pixel->meshY = *frame->meshY;
    *pixel->pixelsX = *frame->pixelsX;
    *pixel->pixelsY = *frame->pixelsY;
    // PerPixelContext uses direct aspect values; PerFrameContext above uses
    // inverse aspect values for compatibility with projectM 4.1.7.
    *pixel->aspectX = (PRJM_EVAL_F)bridge->renderContext.aspect_x;
    *pixel->aspectY = (PRJM_EVAL_F)bridge->renderContext.aspect_y;
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        *pixel->q[index] = bridge->frameQ[index];
    }
}

static void projectmd_pixel_store_state(
    const struct ProjectMDPixelRuntime *pixel,
    ProjectMDPixelState *state
) {
    state->zoom = (float)*pixel->zoom;
    state->zoom_exponent = (float)*pixel->zoomExponent;
    state->rotation = (float)*pixel->rotation;
    state->warp = (float)*pixel->warp;
    state->center_x = (float)*pixel->centerX;
    state->center_y = (float)*pixel->centerY;
    state->translate_x = (float)*pixel->translateX;
    state->translate_y = (float)*pixel->translateY;
    state->scale_x = (float)*pixel->scaleX;
    state->scale_y = (float)*pixel->scaleY;
}

static void projectmd_frame_load_state(
    ProjectMDProjectMBridge *bridge,
    float time,
    float bass,
    float mid,
    float treble,
    float bassAtt,
    float midAtt,
    float trebleAtt,
    float fps,
    float frameNumber,
    const ProjectMDFrameState *defaults
) {
    struct ProjectMDFrameRuntime *runtime = &bridge->frame;
    *runtime->zoom = defaults->zoom;
    *runtime->zoomExponent = defaults->zoom_exponent;
    *runtime->rotation = defaults->rotation;
    *runtime->warp = defaults->warp;
    *runtime->centerX = defaults->center_x;
    *runtime->centerY = defaults->center_y;
    *runtime->translateX = defaults->translate_x;
    *runtime->translateY = defaults->translate_y;
    *runtime->scaleX = defaults->scale_x;
    *runtime->scaleY = defaults->scale_y;
    *runtime->time = time;
    *runtime->fps = fps;
    *runtime->bass = bass;
    *runtime->mid = mid;
    *runtime->treble = treble;
    *runtime->bassAtt = bassAtt;
    *runtime->midAtt = midAtt;
    *runtime->trebleAtt = trebleAtt;
    *runtime->frame = frameNumber;
    *runtime->decay = defaults->decay;
    *runtime->waveAlpha = defaults->wave_alpha;
    *runtime->waveRed = defaults->wave_red;
    *runtime->waveGreen = defaults->wave_green;
    *runtime->waveBlue = defaults->wave_blue;
    *runtime->waveX = defaults->wave_x;
    *runtime->waveY = defaults->wave_y;
    *runtime->waveMystery = defaults->wave_mystery;
    *runtime->waveMode = defaults->wave_mode;
    *runtime->waveBrighten = defaults->wave_brighten;
    *runtime->outerBorderSize = defaults->outer_border_size;
    *runtime->outerBorderRed = defaults->outer_border_red;
    *runtime->outerBorderGreen = defaults->outer_border_green;
    *runtime->outerBorderBlue = defaults->outer_border_blue;
    *runtime->outerBorderAlpha = defaults->outer_border_alpha;
    *runtime->innerBorderSize = defaults->inner_border_size;
    *runtime->innerBorderRed = defaults->inner_border_red;
    *runtime->innerBorderGreen = defaults->inner_border_green;
    *runtime->innerBorderBlue = defaults->inner_border_blue;
    *runtime->innerBorderAlpha = defaults->inner_border_alpha;
    *runtime->echoZoom = defaults->echo_zoom;
    *runtime->echoAlpha = defaults->echo_alpha;
    *runtime->echoOrientation = defaults->echo_orientation;
    *runtime->waveDots = defaults->wave_dots;
    *runtime->waveThick = defaults->wave_thick;
    *runtime->waveAdditive = defaults->wave_additive;
    *runtime->darkenCenter = defaults->darken_center;
    *runtime->gamma = defaults->gamma;
    *runtime->wrap = defaults->wrap;
    *runtime->invert = defaults->invert;
    *runtime->brighten = defaults->brighten;
    *runtime->darken = defaults->darken;
    *runtime->solarize = defaults->solarize;
    *runtime->mvX = defaults->mv_x;
    *runtime->mvY = defaults->mv_y;
    *runtime->mvDX = defaults->mv_dx;
    *runtime->mvDY = defaults->mv_dy;
    *runtime->mvL = defaults->mv_l;
    *runtime->mvR = defaults->mv_r;
    *runtime->mvG = defaults->mv_g;
    *runtime->mvB = defaults->mv_b;
    *runtime->mvA = defaults->mv_a;
    *runtime->meshX = defaults->mesh_x;
    *runtime->meshY = defaults->mesh_y;
    *runtime->pixelsX = defaults->pixels_x;
    *runtime->pixelsY = defaults->pixels_y;
    *runtime->aspectX = defaults->aspect_x;
    *runtime->aspectY = defaults->aspect_y;
    *runtime->blur1Min = defaults->blur1_min;
    *runtime->blur2Min = defaults->blur2_min;
    *runtime->blur3Min = defaults->blur3_min;
    *runtime->blur1Max = defaults->blur1_max;
    *runtime->blur2Max = defaults->blur2_max;
    *runtime->blur3Max = defaults->blur3_max;
    *runtime->blur1EdgeDarken = defaults->blur1_edge_darken;
    // RenderContext values are owned by the renderer, not by the preset
    // file.  projectM exposes inverse aspect to per-frame programs, live
    // viewport dimensions, and the configured per-pixel mesh resolution.
    *runtime->progress = (PRJM_EVAL_F)bridge->renderContext.progress;
    *runtime->meshX = (PRJM_EVAL_F)bridge->renderContext.per_pixel_mesh_x;
    *runtime->meshY = (PRJM_EVAL_F)bridge->renderContext.per_pixel_mesh_y;
    *runtime->pixelsX = (PRJM_EVAL_F)bridge->renderContext.viewport_x;
    *runtime->pixelsY = (PRJM_EVAL_F)bridge->renderContext.viewport_y;
    *runtime->aspectX = (PRJM_EVAL_F)bridge->renderContext.inverse_aspect_x;
    *runtime->aspectY = (PRJM_EVAL_F)bridge->renderContext.inverse_aspect_y;
    // projectM restores q variables to the values captured after
    // per_frame_init_ before every per_frame_ execution.  The frame output
    // is then copied forward for per-pixel/custom-wave/custom-shape users.
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        *runtime->q[index] = bridge->frameQAfterInit[index];
    }
}

static void projectmd_frame_store_state(
    ProjectMDProjectMBridge *bridge,
    ProjectMDFrameState *state
) {
    struct ProjectMDFrameRuntime *runtime = &bridge->frame;
#define STORE_FRAME(field, target) state->target = (float)*runtime->field
    STORE_FRAME(zoom, zoom);
    STORE_FRAME(zoomExponent, zoom_exponent);
    STORE_FRAME(rotation, rotation);
    STORE_FRAME(warp, warp);
    STORE_FRAME(centerX, center_x);
    STORE_FRAME(centerY, center_y);
    STORE_FRAME(translateX, translate_x);
    STORE_FRAME(translateY, translate_y);
    STORE_FRAME(scaleX, scale_x);
    STORE_FRAME(scaleY, scale_y);
    STORE_FRAME(decay, decay);
    STORE_FRAME(waveAlpha, wave_alpha);
    STORE_FRAME(waveRed, wave_red);
    STORE_FRAME(waveGreen, wave_green);
    STORE_FRAME(waveBlue, wave_blue);
    STORE_FRAME(waveX, wave_x);
    STORE_FRAME(waveY, wave_y);
    STORE_FRAME(waveMystery, wave_mystery);
    STORE_FRAME(waveMode, wave_mode);
    STORE_FRAME(waveBrighten, wave_brighten);
    STORE_FRAME(outerBorderSize, outer_border_size);
    STORE_FRAME(outerBorderRed, outer_border_red);
    STORE_FRAME(outerBorderGreen, outer_border_green);
    STORE_FRAME(outerBorderBlue, outer_border_blue);
    STORE_FRAME(outerBorderAlpha, outer_border_alpha);
    STORE_FRAME(innerBorderSize, inner_border_size);
    STORE_FRAME(innerBorderRed, inner_border_red);
    STORE_FRAME(innerBorderGreen, inner_border_green);
    STORE_FRAME(innerBorderBlue, inner_border_blue);
    STORE_FRAME(innerBorderAlpha, inner_border_alpha);
    STORE_FRAME(echoZoom, echo_zoom);
    STORE_FRAME(echoAlpha, echo_alpha);
    STORE_FRAME(echoOrientation, echo_orientation);
    STORE_FRAME(waveDots, wave_dots);
    STORE_FRAME(waveThick, wave_thick);
    STORE_FRAME(waveAdditive, wave_additive);
    STORE_FRAME(darkenCenter, darken_center);
    STORE_FRAME(gamma, gamma);
    STORE_FRAME(wrap, wrap);
    STORE_FRAME(invert, invert);
    STORE_FRAME(brighten, brighten);
    STORE_FRAME(darken, darken);
    STORE_FRAME(solarize, solarize);
    STORE_FRAME(mvX, mv_x);
    STORE_FRAME(mvY, mv_y);
    STORE_FRAME(mvDX, mv_dx);
    STORE_FRAME(mvDY, mv_dy);
    STORE_FRAME(mvL, mv_l);
    STORE_FRAME(mvR, mv_r);
    STORE_FRAME(mvG, mv_g);
    STORE_FRAME(mvB, mv_b);
    STORE_FRAME(mvA, mv_a);
    STORE_FRAME(meshX, mesh_x);
    STORE_FRAME(meshY, mesh_y);
    STORE_FRAME(pixelsX, pixels_x);
    STORE_FRAME(pixelsY, pixels_y);
    STORE_FRAME(aspectX, aspect_x);
    STORE_FRAME(aspectY, aspect_y);
    STORE_FRAME(blur1Min, blur1_min);
    STORE_FRAME(blur2Min, blur2_min);
    STORE_FRAME(blur3Min, blur3_min);
    STORE_FRAME(blur1Max, blur1_max);
    STORE_FRAME(blur2Max, blur2_max);
    STORE_FRAME(blur3Max, blur3_max);
    STORE_FRAME(blur1EdgeDarken, blur1_edge_darken);
#undef STORE_FRAME
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        bridge->frameQ[index] = *runtime->q[index];
        state->q[index] = (float)bridge->frameQ[index];
    }
}

static void projectmd_projectm_eval_destroy_code(struct projectm_eval_code **code) {
    if (*code != NULL) {
        projectm_eval_code_destroy(*code);
        *code = NULL;
    }
}

ProjectMDProjectMBridge *projectmd_projectm_bridge_create(void) {
    ProjectMDProjectMBridge *bridge = calloc(1, sizeof(*bridge));
    if (bridge != NULL) {
        bridge->renderContext = projectmd_default_render_context();
        bridge->globalMemory = projectm_eval_memory_buffer_create();
        bridge->status = PROJECTMD_PROJECTM_BRIDGE_READY;
        bridge->evalReady = bridge->globalMemory != NULL
            && projectmd_frame_runtime_prepare(bridge);
    }
    return bridge;
}

void projectmd_projectm_bridge_destroy(ProjectMDProjectMBridge *bridge) {
    if (bridge == NULL) {
        return;
    }
    projectmd_projectm_eval_destroy_code(&bridge->frame.initCode);
    projectmd_projectm_eval_destroy_code(&bridge->frame.frameCode);
    if (bridge->frame.context != NULL) projectm_eval_context_destroy(bridge->frame.context);
    projectmd_projectm_eval_destroy_code(&bridge->pixel.code);
    if (bridge->pixel.context != NULL) projectm_eval_context_destroy(bridge->pixel.context);
    bridge->pixel.context = NULL;
    for (int index = 0; index < PROJECTMD_CUSTOM_SHAPE_SLOTS; index++) {
        struct ProjectMDShapeRuntime *shape = &bridge->shapes[index];
        projectmd_projectm_eval_destroy_code(&shape->initCode);
        projectmd_projectm_eval_destroy_code(&shape->frameCode);
        if (shape->context != NULL) projectm_eval_context_destroy(shape->context);
    }
    for (int index = 0; index < PROJECTMD_CUSTOM_WAVE_SLOTS; index++) {
        struct ProjectMDWaveRuntime *wave = &bridge->waves[index];
        projectmd_projectm_eval_destroy_code(&wave->initCode);
        projectmd_projectm_eval_destroy_code(&wave->frameCode);
        projectmd_projectm_eval_destroy_code(&wave->pointCode);
        if (wave->context != NULL) projectm_eval_context_destroy(wave->context);
    }
    if (bridge->globalMemory != NULL) {
        projectm_eval_memory_buffer_destroy(bridge->globalMemory);
    }
    free(bridge);
}

int projectmd_projectm_bridge_start(ProjectMDProjectMBridge *bridge) {
    return bridge != NULL && bridge->status == PROJECTMD_PROJECTM_BRIDGE_READY;
}

int projectmd_projectm_bridge_status(const ProjectMDProjectMBridge *bridge) {
    return bridge == NULL ? PROJECTMD_PROJECTM_BRIDGE_UNAVAILABLE : bridge->status;
}

static void projectmd_projectm_bridge_destroy_runtime_contexts(ProjectMDProjectMBridge *bridge) {
    projectmd_projectm_eval_destroy_code(&bridge->frame.initCode);
    projectmd_projectm_eval_destroy_code(&bridge->frame.frameCode);
    if (bridge->frame.context != NULL) projectm_eval_context_destroy(bridge->frame.context);
    bridge->frame.context = NULL;
    projectmd_projectm_eval_destroy_code(&bridge->pixel.code);
    if (bridge->pixel.context != NULL) projectm_eval_context_destroy(bridge->pixel.context);
    bridge->pixel.context = NULL;
    for (int index = 0; index < PROJECTMD_CUSTOM_SHAPE_SLOTS; index++) {
        struct ProjectMDShapeRuntime *shape = &bridge->shapes[index];
        projectmd_projectm_eval_destroy_code(&shape->initCode);
        projectmd_projectm_eval_destroy_code(&shape->frameCode);
        if (shape->context != NULL) projectm_eval_context_destroy(shape->context);
        shape->context = NULL;
    }
    for (int index = 0; index < PROJECTMD_CUSTOM_WAVE_SLOTS; index++) {
        struct ProjectMDWaveRuntime *wave = &bridge->waves[index];
        projectmd_projectm_eval_destroy_code(&wave->initCode);
        projectmd_projectm_eval_destroy_code(&wave->frameCode);
        projectmd_projectm_eval_destroy_code(&wave->pointCode);
        if (wave->context != NULL) projectm_eval_context_destroy(wave->context);
        wave->context = NULL;
        wave->memory = NULL;
    }
}

void projectmd_projectm_bridge_reset_preset(ProjectMDProjectMBridge *bridge) {
    if (bridge == NULL) return;
    projectmd_projectm_bridge_destroy_runtime_contexts(bridge);
    if (bridge->globalMemory != NULL) {
        projectm_eval_memory_buffer_destroy(bridge->globalMemory);
    }
    bridge->globalMemory = projectm_eval_memory_buffer_create();
    memset(bridge->globalVariables, 0, sizeof(bridge->globalVariables));
    memset(bridge->frameQ, 0, sizeof(bridge->frameQ));
    memset(bridge->frameQAfterInit, 0, sizeof(bridge->frameQAfterInit));
    memset(&bridge->frame, 0, sizeof(bridge->frame));
    memset(bridge->shapes, 0, sizeof(bridge->shapes));
    memset(bridge->waves, 0, sizeof(bridge->waves));
    bridge->evalReady = bridge->globalMemory != NULL
        && projectmd_frame_runtime_prepare(bridge);
}

void projectmd_projectm_bridge_set_render_context(
    ProjectMDProjectMBridge *bridge,
    const ProjectMDRenderContext *context
) {
    if (bridge == NULL || context == NULL) return;

    ProjectMDRenderContext normalized = *context;
    if (normalized.viewport_x < 1) normalized.viewport_x = 1;
    if (normalized.viewport_y < 1) normalized.viewport_y = 1;
    if (normalized.per_pixel_mesh_x < 8) normalized.per_pixel_mesh_x = 8;
    if (normalized.per_pixel_mesh_y < 8) normalized.per_pixel_mesh_y = 8;
    if (normalized.aspect_x <= 0.0f) normalized.aspect_x = 1.0f;
    if (normalized.aspect_y <= 0.0f) normalized.aspect_y = 1.0f;
    if (normalized.inverse_aspect_x <= 0.0f) {
        normalized.inverse_aspect_x = 1.0f / normalized.aspect_x;
    }
    if (normalized.inverse_aspect_y <= 0.0f) {
        normalized.inverse_aspect_y = 1.0f / normalized.aspect_y;
    }
    bridge->renderContext = normalized;
}

void projectmd_projectm_bridge_prepare_frame(
    ProjectMDProjectMBridge *bridge,
    const char *init_source,
    const char *per_frame_source
) {
    if (bridge == NULL || !bridge->evalReady) return;
    struct ProjectMDFrameRuntime *frame = &bridge->frame;
    projectmd_projectm_eval_destroy_code(&frame->initCode);
    projectmd_projectm_eval_destroy_code(&frame->frameCode);
    frame->error[0] = '\0';
    if (init_source != NULL && init_source[0] != '\0') {
        frame->initCode = projectm_eval_code_compile(frame->context, init_source);
        if (frame->initCode == NULL) {
            int line = 0;
            int column = 0;
            const char *error = projectm_eval_get_error(frame->context, &line, &column);
            snprintf(frame->error, sizeof(frame->error), "%s at %d:%d",
                error == NULL ? "frame-init-compile-failed" : error, line, column);
            return;
        }
        projectm_eval_code_execute(frame->initCode);
        for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
            bridge->frameQAfterInit[index] = frame->q[index] == NULL ? 0 : *frame->q[index];
            bridge->frameQ[index] = bridge->frameQAfterInit[index];
        }
    }
    if (per_frame_source != NULL && per_frame_source[0] != '\0') {
        frame->frameCode = projectm_eval_code_compile(frame->context, per_frame_source);
        if (frame->frameCode == NULL) {
            int line = 0;
            int column = 0;
            const char *error = projectm_eval_get_error(frame->context, &line, &column);
            snprintf(frame->error, sizeof(frame->error), "%s at %d:%d",
                error == NULL ? "frame-compile-failed" : error, line, column);
        }
    }
}

int projectmd_projectm_bridge_frame_ready(const ProjectMDProjectMBridge *bridge) {
    return bridge != NULL && bridge->evalReady && bridge->frame.error[0] == '\0';
}

const char *projectmd_projectm_bridge_frame_error(const ProjectMDProjectMBridge *bridge) {
    if (bridge == NULL) return "invalid-bridge";
    return bridge->frame.error;
}

int projectmd_projectm_bridge_evaluate_frame(
    ProjectMDProjectMBridge *bridge,
    float time,
    float bass,
    float mid,
    float treble,
    float bass_att,
    float mid_att,
    float treble_att,
    float fps,
    float frame_number,
    const ProjectMDFrameState *defaults,
    ProjectMDFrameState *out_state
) {
    if (bridge == NULL || !projectmd_projectm_bridge_frame_ready(bridge)
        || defaults == NULL || out_state == NULL) return 0;
    bridge->currentFps = fps;
    bridge->currentFrame = frame_number;
    bridge->currentProgress = bridge->renderContext.progress;
    projectmd_frame_load_state(bridge, time, bass, mid, treble,
        bass_att, mid_att, treble_att, fps, frame_number, defaults);
    if (bridge->frame.frameCode != NULL) {
        projectm_eval_code_execute(bridge->frame.frameCode);
    }
    projectmd_frame_store_state(bridge, out_state);
    return 1;
}

void projectmd_projectm_bridge_prepare_pixel(
    ProjectMDProjectMBridge *bridge,
    const char *per_pixel_source
) {
    if (bridge == NULL || !bridge->evalReady) return;
    struct ProjectMDPixelRuntime *pixel = &bridge->pixel;
    if (!projectmd_pixel_runtime_prepare(bridge)) {
        snprintf(pixel->error, sizeof(pixel->error), "pixel-context-allocation-failed");
        return;
    }
    projectmd_projectm_eval_destroy_code(&pixel->code);
    pixel->error[0] = '\0';
    projectm_eval_context_reset_variables(pixel->context);
    if (per_pixel_source != NULL && per_pixel_source[0] != '\0') {
        pixel->code = projectm_eval_code_compile(pixel->context, per_pixel_source);
        if (pixel->code == NULL) {
            projectmd_pixel_record_error(pixel);
        }
    }
}

int projectmd_projectm_bridge_pixel_ready(const ProjectMDProjectMBridge *bridge) {
    return bridge != NULL && bridge->evalReady && bridge->pixel.context != NULL
        && bridge->pixel.error[0] == '\0';
}

const char *projectmd_projectm_bridge_pixel_error(const ProjectMDProjectMBridge *bridge) {
    if (bridge == NULL) return "invalid-bridge";
    return bridge->pixel.error;
}

int projectmd_projectm_bridge_evaluate_pixel(
    ProjectMDProjectMBridge *bridge,
    float time,
    float bass,
    float mid,
    float treble,
    float bass_att,
    float mid_att,
    float treble_att,
    float fps,
    float frame_number,
    float x,
    float y,
    float rad,
    float ang,
    ProjectMDPixelState *out_state
) {
    if (bridge == NULL || !projectmd_projectm_bridge_pixel_ready(bridge)
        || out_state == NULL) return 0;
    projectmd_pixel_load_state(bridge, time, bass, mid, treble,
        bass_att, mid_att, treble_att, fps, frame_number,
        x, y, rad, ang);
    if (bridge->pixel.code != NULL) {
        projectm_eval_code_execute(bridge->pixel.code);
    }
    projectmd_pixel_store_state(&bridge->pixel, out_state);
    return 1;
}

int projectmd_projectm_bridge_evaluate_pixels(
    ProjectMDProjectMBridge *bridge,
    int sample_count,
    const float *x,
    const float *y,
    const float *rad,
    const float *ang,
    float time,
    float bass,
    float mid,
    float treble,
    float bass_att,
    float mid_att,
    float treble_att,
    float fps,
    float frame_number,
    ProjectMDPixelState *out_states
) {
    if (bridge == NULL || !projectmd_projectm_bridge_pixel_ready(bridge)
        || sample_count <= 0 || x == NULL || y == NULL || rad == NULL
        || ang == NULL || out_states == NULL) {
        return 0;
    }
    for (int index = 0; index < sample_count; index++) {
        projectmd_pixel_load_state(bridge, time, bass, mid, treble,
            bass_att, mid_att, treble_att, fps, frame_number,
            x[index], y[index], rad[index], ang[index]);
        if (bridge->pixel.code != NULL) {
            projectm_eval_code_execute(bridge->pixel.code);
        }
        projectmd_pixel_store_state(&bridge->pixel, &out_states[index]);
    }
    return 1;
}

void projectmd_projectm_bridge_prepare_shape(
    ProjectMDProjectMBridge *bridge,
    int shape_index,
    const char *init_source,
    const char *per_frame_source
) {
    if (bridge == NULL || shape_index < 0 || shape_index >= PROJECTMD_CUSTOM_SHAPE_SLOTS) {
        return;
    }
    struct ProjectMDShapeRuntime *shape = &bridge->shapes[shape_index];
    if (!projectmd_shape_runtime_prepare(shape, bridge->globalMemory, &bridge->globalVariables)) {
        snprintf(shape->error, sizeof(shape->error), "shape-context-allocation-failed");
        return;
    }
    projectmd_projectm_eval_destroy_code(&shape->initCode);
    projectmd_projectm_eval_destroy_code(&shape->frameCode);
    shape->ready = 0;
    shape->error[0] = '\0';
    projectm_eval_context_reset_variables(shape->context);
    projectmd_shape_load_defaults(shape);
    if (init_source != NULL && init_source[0] != '\0') {
        shape->initCode = projectm_eval_code_compile(shape->context, init_source);
        if (shape->initCode == NULL) {
            projectmd_shape_record_error(shape, shape->context);
            return;
        }
        projectm_eval_code_execute(shape->initCode);
        for (int index = 0; index < PROJECTMD_T_VARIABLES; index++) {
            shape->t_after_init[index] = shape->t[index] == NULL ? 0 : *shape->t[index];
        }
    }
    if (per_frame_source != NULL && per_frame_source[0] != '\0') {
        shape->frameCode = projectm_eval_code_compile(shape->context, per_frame_source);
        if (shape->frameCode == NULL) {
            projectmd_shape_record_error(shape, shape->context);
            return;
        }
    }
    // A custom shape is valid without a per-frame program; upstream draws its
    // initialized defaults in that case.
    shape->ready = 1;
}

int projectmd_projectm_bridge_shape_ready(ProjectMDProjectMBridge *bridge, int shape_index) {
    return bridge != NULL && shape_index >= 0 && shape_index < PROJECTMD_CUSTOM_SHAPE_SLOTS
        ? bridge->shapes[shape_index].ready : 0;
}

const char *projectmd_projectm_bridge_shape_error(ProjectMDProjectMBridge *bridge, int shape_index) {
    if (bridge == NULL || shape_index < 0 || shape_index >= PROJECTMD_CUSTOM_SHAPE_SLOTS) {
        return "invalid-shape-index";
    }
    return bridge->shapes[shape_index].error;
}

void projectmd_projectm_bridge_set_shape_defaults(
    ProjectMDProjectMBridge *bridge,
    int shape_index,
    const ProjectMDShapeState *defaults
) {
    if (bridge == NULL || defaults == NULL || shape_index < 0
        || shape_index >= PROJECTMD_CUSTOM_SHAPE_SLOTS) {
        return;
    }
    bridge->shapes[shape_index].defaultsSet = 1;
    bridge->shapes[shape_index].defaults = *defaults;
}

int projectmd_projectm_bridge_evaluate_shape_state(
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
    ProjectMDShapeState *out_state
) {
    if (bridge == NULL || shape_index < 0 || shape_index >= PROJECTMD_CUSTOM_SHAPE_SLOTS) {
        return 0;
    }
    struct ProjectMDShapeRuntime *shape = &bridge->shapes[shape_index];
    if (!shape->ready || out_state == NULL) return 0;
    *shape->time = time;
    *shape->fps = bridge->currentFps > 0.0f ? bridge->currentFps : 60.0f;
    *shape->frame = bridge->currentFrame > 0.0f ? bridge->currentFrame : time * *shape->fps;
    *shape->progress = bridge->currentProgress;
    *shape->bass = bass;
    *shape->mid = mid;
    *shape->treble = treble;
    *shape->bassAtt = bass_att;
    *shape->midAtt = mid_att;
    *shape->trebleAtt = treble_att;
    *shape->instance = instance;
    *shape->numInstances = num_instances;
    projectmd_shape_load_defaults(shape);
    projectmd_copy_frame_q_to_shape(bridge, shape);
    *shape->reg32 = reg32;
    for (int index = 0; index < PROJECTMD_T_VARIABLES; index++) {
        if (shape->t[index] != NULL) *shape->t[index] = shape->t_after_init[index];
    }
    if (shape->frameCode != NULL) {
        projectm_eval_code_execute(shape->frameCode);
    }
    projectmd_shape_store_state(shape, out_state);
    return 1;
}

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
) {
    ProjectMDShapeState state;
    if (!projectmd_projectm_bridge_evaluate_shape_state(
        bridge, shape_index, instance, num_instances, time, bass, mid, treble,
        bass_att, mid_att, treble_att, reg32, &state
    )) {
        return 0;
    }
    if (x != NULL) *x = state.x;
    if (y != NULL) *y = state.y;
    if (radius != NULL) *radius = state.radius;
    if (alpha != NULL) *alpha = state.alpha;
    return 1;
}

void projectmd_projectm_bridge_prepare_wave(
    ProjectMDProjectMBridge *bridge,
    int wave_index,
    const char *init_source,
    const char *per_frame_source,
    const char *per_point_source
) {
    if (bridge == NULL || wave_index < 0 || wave_index >= PROJECTMD_CUSTOM_WAVE_SLOTS) return;
    struct ProjectMDWaveRuntime *wave = &bridge->waves[wave_index];
    if (!projectmd_wave_runtime_prepare(wave, bridge->globalMemory, &bridge->globalVariables)) {
        snprintf(wave->error, sizeof(wave->error), "wave-context-allocation-failed");
        return;
    }
    if (wave->initCode != NULL) {
        projectm_eval_code_destroy(wave->initCode);
        wave->initCode = NULL;
    }
    if (wave->frameCode != NULL) {
        projectm_eval_code_destroy(wave->frameCode);
        wave->frameCode = NULL;
    }
    if (wave->pointCode != NULL) {
        projectm_eval_code_destroy(wave->pointCode);
        wave->pointCode = NULL;
    }
    wave->error[0] = '\0';
    if (init_source != NULL && init_source[0] != '\0') {
        wave->initCode = projectm_eval_code_compile(wave->context, init_source);
        if (wave->initCode == NULL) {
            projectmd_wave_record_error(wave, wave->context);
            return;
        }
        projectm_eval_code_execute(wave->initCode);
        for (int index = 0; index < PROJECTMD_T_VARIABLES; index++) {
            wave->t_after_init[index] = wave->t[index] == NULL ? 0 : *wave->t[index];
        }
    }
    if (per_frame_source != NULL && per_frame_source[0] != '\0') {
        wave->frameCode = projectm_eval_code_compile(wave->context, per_frame_source);
        if (wave->frameCode == NULL) {
            projectmd_wave_record_error(wave, wave->context);
            return;
        }
    }
    if (per_point_source != NULL && per_point_source[0] != '\0') {
        wave->pointCode = projectm_eval_code_compile(wave->context, per_point_source);
        if (wave->pointCode == NULL) {
            projectmd_wave_record_error(wave, wave->context);
            return;
        }
    }
}

void projectmd_projectm_bridge_set_wave_defaults(
    ProjectMDProjectMBridge *bridge,
    int wave_index,
    const ProjectMDWaveState *defaults
) {
    if (bridge == NULL || defaults == NULL || wave_index < 0
        || wave_index >= PROJECTMD_CUSTOM_WAVE_SLOTS) {
        return;
    }
    bridge->waves[wave_index].defaults = *defaults;
    bridge->waves[wave_index].defaultsSet = 1;
}

int projectmd_projectm_bridge_wave_ready(ProjectMDProjectMBridge *bridge, int wave_index) {
    if (bridge == NULL || wave_index < 0 || wave_index >= PROJECTMD_CUSTOM_WAVE_SLOTS) return 0;
    struct ProjectMDWaveRuntime *wave = &bridge->waves[wave_index];
    return wave->context != NULL && wave->error[0] == '\0';
}

const char *projectmd_projectm_bridge_wave_error(ProjectMDProjectMBridge *bridge, int wave_index) {
    if (bridge == NULL || wave_index < 0 || wave_index >= PROJECTMD_CUSTOM_WAVE_SLOTS) {
        return "invalid-wave-index";
    }
    return bridge->waves[wave_index].error;
}

int projectmd_projectm_bridge_evaluate_wave_frame(
    ProjectMDProjectMBridge *bridge,
    int wave_index,
    float time,
    float bass,
    float mid,
    float treble,
    float bass_att,
    float mid_att,
    float treble_att,
    float fps,
    float frame
) {
    if (bridge == NULL || wave_index < 0 || wave_index >= PROJECTMD_CUSTOM_WAVE_SLOTS) return 0;
    struct ProjectMDWaveRuntime *wave = &bridge->waves[wave_index];
    if (wave->context == NULL || wave->error[0] != '\0') return 0;
    wave->frameStateValid = 0;
    wave->lastFps = fps;
    wave->lastFrame = frame;
    wave->lastProgress = bridge->renderContext.progress;
    projectmd_copy_frame_q_to_wave(bridge, wave);
    projectmd_wave_set_inputs(wave, 0, 0, 0, 0, 0, time, bass, mid, treble,
        bass_att, mid_att, treble_att, fps, frame);
    for (int index = 0; index < PROJECTMD_T_VARIABLES; index++) {
        if (wave->t[index] != NULL) *wave->t[index] = wave->t_after_init[index];
    }
    if (wave->frameCode != NULL) {
        projectm_eval_code_execute(wave->frameCode);
    }
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        wave->frameQ[index] = wave->q[index] == NULL ? 0 : *wave->q[index];
    }
    for (int index = 0; index < PROJECTMD_T_VARIABLES; index++) {
        wave->frameT[index] = wave->t[index] == NULL ? 0 : *wave->t[index];
    }
    wave->frameState = wave->defaults;
    wave->frameState.samples = (float)*wave->samples;
    wave->frameState.red = (float)*wave->red;
    wave->frameState.green = (float)*wave->green;
    wave->frameState.blue = (float)*wave->blue;
    wave->frameState.alpha = (float)*wave->alpha;
    wave->frameStateValid = 1;
    return 1;
}

int projectmd_projectm_bridge_evaluate_wave_frame_state(
    ProjectMDProjectMBridge *bridge,
    int wave_index,
    float time,
    float bass,
    float mid,
    float treble,
    float bass_att,
    float mid_att,
    float treble_att,
    float fps,
    float frame,
    ProjectMDWaveState *state
) {
    if (!projectmd_projectm_bridge_evaluate_wave_frame(
        bridge, wave_index, time, bass, mid, treble,
        bass_att, mid_att, treble_att, fps, frame
    )) {
        return 0;
    }
    if (state != NULL) {
        *state = bridge->waves[wave_index].frameState;
    }
    return 1;
}

int projectmd_projectm_bridge_evaluate_wave_point(
    ProjectMDProjectMBridge *bridge,
    int wave_index,
    int sample_index,
    int sample_count,
    float sample,
    float value1,
    float value2,
    float time,
    float bass,
    float mid,
    float treble,
    float bass_att,
    float mid_att,
    float treble_att,
    float *x,
    float *y,
    float *red,
    float *green,
    float *blue,
    float *alpha
) {
    if (bridge == NULL || wave_index < 0 || wave_index >= PROJECTMD_CUSTOM_WAVE_SLOTS) return 0;
    struct ProjectMDWaveRuntime *wave = &bridge->waves[wave_index];
    if (wave->context == NULL || wave->error[0] != '\0') return 0;
    for (int index = 0; index < PROJECTMD_Q_VARIABLES; index++) {
        if (wave->q[index] != NULL) *wave->q[index] = wave->frameQ[index];
    }
    for (int index = 0; index < PROJECTMD_T_VARIABLES; index++) {
        if (wave->t[index] != NULL) *wave->t[index] = wave->frameT[index];
    }
    projectmd_wave_set_inputs(wave, sample_index, sample_count, sample, value1, value2,
        time, bass, mid, treble, bass_att, mid_att, treble_att,
        wave->lastFps > 0.0f ? wave->lastFps : 60.0f,
        wave->lastFrame > 0.0f ? wave->lastFrame : time * 60.0f);
    // CustomWaveform::LoadPerPointEvaluationVariables starts each point at
    // the left/right sample offsets, then lets the expression mutate them.
    *wave->x = (PRJM_EVAL_F)(0.5f + value1);
    *wave->y = (PRJM_EVAL_F)(0.5f + value2);
    *wave->radius = (PRJM_EVAL_F)0.01f;
    *wave->angle = (PRJM_EVAL_F)(sample * 2.0f * (float)M_PI);
    *wave->value3 = 0;
    *wave->value4 = 0;
    if (wave->pointCode != NULL) {
        projectm_eval_code_execute(wave->pointCode);
    }
    if (x != NULL) *x = (float)*wave->x;
    if (y != NULL) *y = (float)*wave->y;
    if (red != NULL) *red = (float)*wave->red;
    if (green != NULL) *green = (float)*wave->green;
    if (blue != NULL) *blue = (float)*wave->blue;
    if (alpha != NULL) *alpha = (float)*wave->alpha;
    return 1;
}

int projectmd_projectm_bridge_evaluate_wave_points(
    ProjectMDProjectMBridge *bridge,
    int wave_index,
    int sample_count,
    const float *samples,
    const float *value1,
    const float *value2,
    float time,
    float bass,
    float mid,
    float treble,
    float bass_att,
    float mid_att,
    float treble_att,
    float *x,
    float *y,
    float *red,
    float *green,
    float *blue,
    float *alpha
) {
    if (bridge == NULL || sample_count <= 0 || samples == NULL || value1 == NULL
        || value2 == NULL || x == NULL || y == NULL || red == NULL
        || green == NULL || blue == NULL || alpha == NULL) {
        return 0;
    }
    for (int sampleIndex = 0; sampleIndex < sample_count; sampleIndex++) {
        if (!projectmd_projectm_bridge_evaluate_wave_point(
            bridge, wave_index, sampleIndex, sample_count,
            samples[sampleIndex], value1[sampleIndex], value2[sampleIndex],
            time, bass, mid, treble, bass_att, mid_att, treble_att,
            &x[sampleIndex], &y[sampleIndex], &red[sampleIndex],
            &green[sampleIndex], &blue[sampleIndex], &alpha[sampleIndex]
        )) {
            return 0;
        }
    }
    return 1;
}

const char *projectmd_projectm_bridge_status_message(const ProjectMDProjectMBridge *bridge) {
    if (bridge == NULL) {
        return "bridge-allocation-failed";
    }
    if (bridge->status == PROJECTMD_PROJECTM_BRIDGE_READY) {
        return bridge->evalReady
            ? "projectm-eval-frame-pixel-wave-shape+metal-milkdrop-subset"
            : "metal-milkdrop-subset-ready";
    }
    return "metal-milkdrop-subset-ready";
}
