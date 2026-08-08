#include "ProjectMDProjectMBridge.h"

#include "projectm-eval/api/projectm-eval.h"

#include <stdlib.h>
#include <stdio.h>
#include <string.h>

// projectM-Eval calls these host hooks when it accesses megabuf/gmegabuf.
// The bridge currently evaluates on the renderer callback's serialized path,
// so this first integration slice does not need a lock. Keeping the symbols
// here preserves the upstream API boundary for a future render worker.
void projectm_eval_memory_host_lock_mutex(void) {
}

void projectm_eval_memory_host_unlock_mutex(void) {
}

struct ProjectMDProjectMBridge {
    int status;
    int evalReady;
    PRJM_EVAL_F globalVariables[100];
    struct projectm_eval_context *evalContext;
    struct projectm_eval_code *evalProgram;
    PRJM_EVAL_F *time;
    PRJM_EVAL_F *bass;
    PRJM_EVAL_F *mid;
    PRJM_EVAL_F *treble;
    projectm_eval_mem_buffer globalMemory;
    struct projectm_eval_code *shapeInit[2];
    struct projectm_eval_code *shapeFrame[2];
    int shapeReady[2];
    char shapeError[2][256];
    PRJM_EVAL_F *shapeVariables[2][16];
};

static const char *shapeVariableNames[16] = {
    "instance", "num_inst", "time", "bass", "mid", "treb", "bass_att", "mid_att",
    "treb_att", "fps", "reg32", "x", "y", "z", "rad", "a"
};

static void projectmd_projectm_shape_register_variables(ProjectMDProjectMBridge *bridge, int shapeIndex) {
    for (int index = 0; index < 16; index++) {
        bridge->shapeVariables[shapeIndex][index] = projectm_eval_context_register_variable(
            bridge->evalContext, shapeVariableNames[index]
        );
    }
    // MilkDrop shape programs may use scratch variables and explicit colors.
    projectm_eval_context_register_variable(bridge->evalContext, "i");
    projectm_eval_context_register_variable(bridge->evalContext, "k1");
    projectm_eval_context_register_variable(bridge->evalContext, "zmax");
    projectm_eval_context_register_variable(bridge->evalContext, "speed");
    projectm_eval_context_register_variable(bridge->evalContext, "out");
    projectm_eval_context_register_variable(bridge->evalContext, "r2");
    projectm_eval_context_register_variable(bridge->evalContext, "g2");
    projectm_eval_context_register_variable(bridge->evalContext, "sounds");
    projectm_eval_context_register_variable(bridge->evalContext, "att");
}

static int projectmd_projectm_eval_prepare(ProjectMDProjectMBridge *bridge) {
    bridge->globalMemory = projectm_eval_memory_buffer_create();
    bridge->evalContext = projectm_eval_context_create(bridge->globalMemory, &bridge->globalVariables);
    if (bridge->evalContext == NULL) {
        return 0;
    }
    bridge->time = projectm_eval_context_register_variable(bridge->evalContext, "time");
    bridge->bass = projectm_eval_context_register_variable(bridge->evalContext, "bass");
    bridge->mid = projectm_eval_context_register_variable(bridge->evalContext, "mid");
    bridge->treble = projectm_eval_context_register_variable(bridge->evalContext, "treble");
    if (bridge->time == NULL || bridge->bass == NULL || bridge->mid == NULL || bridge->treble == NULL) {
        return 0;
    }
    bridge->evalProgram = projectm_eval_code_compile(
        bridge->evalContext,
        "0.5 + 0.5 * sin(time + bass * 2 + mid * 3 + treble * 4)"
    );
    if (bridge->evalProgram == NULL) {
        return 0;
    }

    *bridge->time = (PRJM_EVAL_F)0.0;
    *bridge->bass = (PRJM_EVAL_F)0.0;
    *bridge->mid = (PRJM_EVAL_F)0.0;
    *bridge->treble = (PRJM_EVAL_F)0.0;
    PRJM_EVAL_F result = projectm_eval_code_execute(bridge->evalProgram);
    return result > (PRJM_EVAL_F)0.499 && result < (PRJM_EVAL_F)0.501;
}

ProjectMDProjectMBridge *projectmd_projectm_bridge_create(void) {
    ProjectMDProjectMBridge *bridge = calloc(1, sizeof(*bridge));
    if (bridge != NULL) {
        // This is the translated Metal subset, not the upstream C++ engine.
        // Keep the capability behind the bridge so the full engine can replace
        // it without changing Swift ownership or renderer selection.
        bridge->status = PROJECTMD_PROJECTM_BRIDGE_READY;
        bridge->evalReady = projectmd_projectm_eval_prepare(bridge);
    }
    return bridge;
}

void projectmd_projectm_bridge_destroy(ProjectMDProjectMBridge *bridge) {
    if (bridge == NULL) {
        return;
    }
    if (bridge->evalProgram != NULL) {
        projectm_eval_code_destroy(bridge->evalProgram);
    }
    if (bridge->evalContext != NULL) {
        projectm_eval_context_destroy(bridge->evalContext);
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

float projectmd_projectm_bridge_evaluate(
    ProjectMDProjectMBridge *bridge,
    float time,
    float bass,
    float mid,
    float treble
) {
    if (bridge == NULL || !bridge->evalReady || bridge->evalProgram == NULL) {
        return 0.0f;
    }
    *bridge->time = (PRJM_EVAL_F)time;
    *bridge->bass = (PRJM_EVAL_F)bass;
    *bridge->mid = (PRJM_EVAL_F)mid;
    *bridge->treble = (PRJM_EVAL_F)treble;
    PRJM_EVAL_F result = projectm_eval_code_execute(bridge->evalProgram);
    if (result < (PRJM_EVAL_F)0.0) {
        return 0.0f;
    }
    if (result > (PRJM_EVAL_F)1.0) {
        return 1.0f;
    }
    return (float)result;
}

void projectmd_projectm_bridge_prepare_shape(
    ProjectMDProjectMBridge *bridge,
    int shape_index,
    const char *init_source,
    const char *per_frame_source
) {
    if (bridge == NULL || shape_index < 0 || shape_index > 1) {
        return;
    }
    if (bridge->shapeInit[shape_index] != NULL) {
        projectm_eval_code_destroy(bridge->shapeInit[shape_index]);
        bridge->shapeInit[shape_index] = NULL;
    }
    if (bridge->shapeFrame[shape_index] != NULL) {
        projectm_eval_code_destroy(bridge->shapeFrame[shape_index]);
        bridge->shapeFrame[shape_index] = NULL;
    }
    bridge->shapeReady[shape_index] = 0;
    bridge->shapeError[shape_index][0] = '\0';
    if (shape_index == 0) {
        projectm_eval_context_free_memory(bridge->evalContext);
    }
    projectmd_projectm_shape_register_variables(bridge, shape_index);
    if (init_source != NULL && init_source[0] != '\0') {
        bridge->shapeInit[shape_index] = projectm_eval_code_compile(bridge->evalContext, init_source);
        if (bridge->shapeInit[shape_index] != NULL) {
            projectm_eval_code_execute(bridge->shapeInit[shape_index]);
        }
    }
    if (per_frame_source != NULL && per_frame_source[0] != '\0') {
        bridge->shapeFrame[shape_index] = projectm_eval_code_compile(bridge->evalContext, per_frame_source);
        if (bridge->shapeFrame[shape_index] == NULL) {
            int line = 0;
            int column = 0;
            const char *error = projectm_eval_get_error(bridge->evalContext, &line, &column);
            if (error != NULL) {
                snprintf(bridge->shapeError[shape_index], sizeof(bridge->shapeError[shape_index]),
                    "%s at %d:%d", error, line, column);
            }
        }
    }
    bridge->shapeReady[shape_index] = bridge->shapeFrame[shape_index] != NULL;
}

int projectmd_projectm_bridge_shape_ready(ProjectMDProjectMBridge *bridge, int shape_index) {
    return bridge != NULL && shape_index >= 0 && shape_index < 2
        ? bridge->shapeReady[shape_index] : 0;
}

const char *projectmd_projectm_bridge_shape_error(ProjectMDProjectMBridge *bridge, int shape_index) {
    if (bridge == NULL || shape_index < 0 || shape_index >= 2) {
        return "invalid-shape-index";
    }
    return bridge->shapeError[shape_index];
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
    if (bridge == NULL || shape_index < 0 || shape_index > 1 || bridge->shapeFrame[shape_index] == NULL) {
        return 0;
    }
    PRJM_EVAL_F **v = bridge->shapeVariables[shape_index];
    *v[0] = instance;
    *v[1] = num_instances;
    *v[2] = time;
    *v[3] = bass;
    *v[4] = mid;
    *v[5] = treble;
    *v[6] = bass_att;
    *v[7] = mid_att;
    *v[8] = treble_att;
    *v[9] = 60.0;
    *v[10] = reg32;
    *v[11] = 0.5;
    *v[12] = 0.5;
    *v[13] = 1.0;
    *v[14] = 0.02;
    *v[15] = 1.0;
    projectm_eval_code_execute(bridge->shapeFrame[shape_index]);
    if (x != NULL) *x = (float)*v[11];
    if (y != NULL) *y = (float)*v[12];
    if (radius != NULL) *radius = (float)*v[14];
    if (alpha != NULL) *alpha = (float)*v[15];
    return 1;
}

const char *projectmd_projectm_bridge_status_message(const ProjectMDProjectMBridge *bridge) {
    if (bridge == NULL) {
        return "bridge-allocation-failed";
    }
    if (bridge->status == PROJECTMD_PROJECTM_BRIDGE_READY) {
        return bridge->evalReady
            ? "projectm-eval-ready+metal-milkdrop-subset"
            : "metal-milkdrop-subset-ready";
    }
    return "metal-milkdrop-subset-ready";
}
