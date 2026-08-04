#include "ProjectMDProjectMBridge.h"

#include "projectm-eval/api/projectm-eval.h"

#include <stdlib.h>

// projectM-Eval calls these host hooks when it accesses megabuf/gmegabuf.
// The bridge currently evaluates on the app's serialized setup path, so the
// first integration probe does not need a lock. Keeping the symbols here
// preserves the upstream API boundary for the future render worker.
void projectm_eval_memory_host_lock_mutex(void) {
}

void projectm_eval_memory_host_unlock_mutex(void) {
}

static int projectmd_projectm_eval_probe(void) {
    PRJM_EVAL_F globalVariables[100] = { 0 };
    struct projectm_eval_context *context = projectm_eval_context_create(
        NULL, &globalVariables
    );
    if (context == NULL) {
        return 0;
    }

    PRJM_EVAL_F *time = projectm_eval_context_register_variable(context, "time");
    if (time == NULL) {
        projectm_eval_context_destroy(context);
        return 0;
    }
    *time = (PRJM_EVAL_F)2.0;

    struct projectm_eval_code *program = projectm_eval_code_compile(
        context, "time * 2 + 1"
    );
    if (program == NULL) {
        projectm_eval_context_destroy(context);
        return 0;
    }

    PRJM_EVAL_F result = projectm_eval_code_execute(program);
    projectm_eval_code_destroy(program);
    projectm_eval_context_destroy(context);
    return result > (PRJM_EVAL_F)4.999 && result < (PRJM_EVAL_F)5.001;
}

struct ProjectMDProjectMBridge {
    int status;
    int evalReady;
};

ProjectMDProjectMBridge *projectmd_projectm_bridge_create(void) {
    ProjectMDProjectMBridge *bridge = calloc(1, sizeof(*bridge));
    if (bridge != NULL) {
        // This is the translated Metal subset, not the upstream C++ engine.
        // Keep the capability behind the bridge so the full engine can replace
        // it without changing Swift ownership or renderer selection.
        bridge->status = PROJECTMD_PROJECTM_BRIDGE_READY;
        bridge->evalReady = projectmd_projectm_eval_probe();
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
        return bridge->evalReady
            ? "projectm-eval-ready+metal-milkdrop-subset"
            : "metal-milkdrop-subset-ready";
    }
    return "metal-milkdrop-subset-ready";
}
