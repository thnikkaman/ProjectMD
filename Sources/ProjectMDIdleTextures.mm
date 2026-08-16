#include "ProjectMDPCMLevel.h"

#include <cstring>

#include "../vendor/projectm/libprojectM-4.1.7/src/libprojectM/Renderer/IdleTextures.hpp"

extern "C" const unsigned char *projectmd_idle_texture_bytes(const char *name, size_t *length)
{
    if (length == nullptr) {
        return nullptr;
    }
    *length = 0;
    if (name == nullptr) {
        return nullptr;
    }

    if (std::strcmp(name, "idlem") == 0) {
        *length = static_cast<size_t>(libprojectM::Renderer::M_bytes);
        return libprojectM::Renderer::M_data;
    }
    if (std::strcmp(name, "idleheadphones") == 0) {
        *length = static_cast<size_t>(libprojectM::Renderer::headphones_bytes);
        return libprojectM::Renderer::headphones_data;
    }
    if (std::strcmp(name, "project") == 0) {
        *length = static_cast<size_t>(libprojectM::Renderer::project_bytes);
        return libprojectM::Renderer::project_data;
    }
    return nullptr;
}

