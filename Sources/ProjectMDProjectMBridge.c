#include "ProjectMDProjectMBridge.h"

#include "projectm-eval/api/projectm-eval.h"

#include <stdlib.h>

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
};

static int projectmd_projectm_eval_prepare(ProjectMDProjectMBridge *bridge) {
    bridge->evalContext = projectm_eval_context_create(NULL, &bridge->globalVariables);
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
