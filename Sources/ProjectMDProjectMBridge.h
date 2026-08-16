#ifndef PROJECT_MD_PROJECTM_BRIDGE_H
#define PROJECT_MD_PROJECTM_BRIDGE_H

#include <stdint.h>

typedef struct ProjectMDProjectMBridge ProjectMDProjectMBridge;

#define PROJECTMD_PROJECTM_Q_VARIABLES 32

typedef struct ProjectMDFrameState {
    float zoom;
    float zoom_exponent;
    float rotation;
    float warp;
    float center_x;
    float center_y;
    float translate_x;
    float translate_y;
    float scale_x;
    float scale_y;
    float decay;
    float wave_alpha;
    float wave_red;
    float wave_green;
    float wave_blue;
    float wave_x;
    float wave_y;
    float wave_mystery;
    float wave_mode;
    float wave_brighten;
    float outer_border_size;
    float outer_border_red;
    float outer_border_green;
    float outer_border_blue;
    float outer_border_alpha;
    float inner_border_size;
    float inner_border_red;
    float inner_border_green;
    float inner_border_blue;
    float inner_border_alpha;
    float echo_zoom;
    float echo_alpha;
    float echo_orientation;
    float wave_dots;
    float wave_thick;
    float wave_additive;
    float darken_center;
    float gamma;
    float wrap;
    float invert;
    float brighten;
    float darken;
    float solarize;
    float mv_x;
    float mv_y;
    float mv_dx;
    float mv_dy;
    float mv_l;
    float mv_r;
    float mv_g;
    float mv_b;
    float mv_a;
    float mesh_x;
    float mesh_y;
    float pixels_x;
    float pixels_y;
    float aspect_x;
    float aspect_y;
    float blur1_min;
    float blur2_min;
    float blur3_min;
    float blur1_max;
    float blur2_max;
    float blur3_max;
    float blur1_edge_darken;
    float q[PROJECTMD_PROJECTM_Q_VARIABLES];
} ProjectMDFrameState;

// The per-pixel program mutates the ten values consumed by projectM's warp
// mesh.  Inputs such as x/y/rad/ang and the read-only audio/frame variables
// are supplied to the evaluation call; q variables are copied from the
// already-evaluated frame context inside the bridge.
typedef struct ProjectMDPixelState {
    float zoom;
    float zoom_exponent;
    float rotation;
    float warp;
    float center_x;
    float center_y;
    float translate_x;
    float translate_y;
    float scale_x;
    float scale_y;
} ProjectMDPixelState;

typedef struct ProjectMDShapeState {
    float x;
    float y;
    float radius;
    float angle;
    float texture_angle;
    float texture_zoom;
    float sides;
    float textured;
    float additive;
    float thick;
    float red;
    float green;
    float blue;
    float alpha;
    float red2;
    float green2;
    float blue2;
    float alpha2;
    float border_red;
    float border_green;
    float border_blue;
    float border_alpha;
} ProjectMDShapeState;

// Defaults and mutable per-frame values for one projectM custom waveform.
// These fields mirror CustomWaveform.cpp so a wave with no expression block
// still has the same baseline behavior as upstream.
typedef struct ProjectMDWaveState {
    float samples;
    float separation;
    float spectrum;
    float dots;
    float thick;
    float additive;
    float scaling;
    float smoothing;
    float red;
    float green;
    float blue;
    float alpha;
} ProjectMDWaveState;

// Values that projectM supplies from its live Renderer::RenderContext.  The
// same context is visible to every evaluator for a frame, but the aspect
// convention intentionally differs between contexts: per-frame code receives
// inverse aspect values while per-pixel code receives direct aspect values.
typedef struct ProjectMDRenderContext {
    int viewport_x;
    int viewport_y;
    int per_pixel_mesh_x;
    int per_pixel_mesh_y;
    float aspect_x;
    float aspect_y;
    float inverse_aspect_x;
    float inverse_aspect_y;
    float progress;
} ProjectMDRenderContext;

enum {
    PROJECTMD_PROJECTM_BRIDGE_UNAVAILABLE = 0,
    PROJECTMD_PROJECTM_BRIDGE_READY = 1
};

ProjectMDProjectMBridge *projectmd_projectm_bridge_create(void);
void projectmd_projectm_bridge_destroy(ProjectMDProjectMBridge *bridge);
int projectmd_projectm_bridge_start(ProjectMDProjectMBridge *bridge);
int projectmd_projectm_bridge_status(const ProjectMDProjectMBridge *bridge);
const char *projectmd_projectm_bridge_status_message(const ProjectMDProjectMBridge *bridge);
void projectmd_projectm_bridge_reset_preset(ProjectMDProjectMBridge *bridge);
void projectmd_projectm_bridge_set_render_context(
    ProjectMDProjectMBridge *bridge,
    const ProjectMDRenderContext *context
);
void projectmd_projectm_bridge_prepare_frame(
    ProjectMDProjectMBridge *bridge,
    const char *init_source,
    const char *per_frame_source
);
int projectmd_projectm_bridge_frame_ready(const ProjectMDProjectMBridge *bridge);
const char *projectmd_projectm_bridge_frame_error(const ProjectMDProjectMBridge *bridge);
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
    float frame,
    const ProjectMDFrameState *defaults,
    ProjectMDFrameState *out_state
);

void projectmd_projectm_bridge_prepare_pixel(
    ProjectMDProjectMBridge *bridge,
    const char *per_pixel_source
);
int projectmd_projectm_bridge_pixel_ready(const ProjectMDProjectMBridge *bridge);
const char *projectmd_projectm_bridge_pixel_error(const ProjectMDProjectMBridge *bridge);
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
    float frame,
    float x,
    float y,
    float rad,
    float ang,
    ProjectMDPixelState *out_state
);

// Evaluates a complete per-pixel mesh batch inside the C evaluator. The
// scalar and batch APIs share the same state-loading, expression execution,
// and state-store routines; batching only removes repeated Swift-to-C call
// boundaries from the renderer's mesh upload path.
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
    float frame,
    ProjectMDPixelState *out_states
);

void projectmd_projectm_bridge_prepare_shape(
    ProjectMDProjectMBridge *bridge,
    int shape_index,
    const char *init_source,
    const char *per_frame_source
);

int projectmd_projectm_bridge_shape_ready(ProjectMDProjectMBridge *bridge, int shape_index);
const char *projectmd_projectm_bridge_shape_error(ProjectMDProjectMBridge *bridge, int shape_index);
void projectmd_projectm_bridge_set_shape_defaults(
    ProjectMDProjectMBridge *bridge,
    int shape_index,
    const ProjectMDShapeState *defaults
);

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
);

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

void projectmd_projectm_bridge_prepare_wave(
    ProjectMDProjectMBridge *bridge,
    int wave_index,
    const char *init_source,
    const char *per_frame_source,
    const char *per_point_source
);

void projectmd_projectm_bridge_set_wave_defaults(
    ProjectMDProjectMBridge *bridge,
    int wave_index,
    const ProjectMDWaveState *defaults
);

int projectmd_projectm_bridge_wave_ready(ProjectMDProjectMBridge *bridge, int wave_index);
const char *projectmd_projectm_bridge_wave_error(ProjectMDProjectMBridge *bridge, int wave_index);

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
);

// Evaluate one custom waveform's per-frame program and return the mutable
// state that projectM carries into its per-point context and draw pass.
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
);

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
);

// Evaluates one complete custom-wave point batch inside the C evaluator. The
// batch API preserves the same per-point semantics as the scalar API while
// avoiding one Swift-to-C call boundary per vertex in the render loop.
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
);

#endif
