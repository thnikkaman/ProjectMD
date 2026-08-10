#include "ProjectMDNativeProjectMBridge.h"

#include <projectM-4/projectM.h>

#include <OpenGLES/ES3/gl.h>
#import <UIKit/UIKit.h>

#include <cstring>
#include <string>
#include <vector>

namespace {
constexpr double kProjectMTransitionDurationSeconds = 1.0;
}

struct ProjectMDNativeProjectM {
    projectm_handle handle = nullptr;
    std::string primaryTexturePath;
    std::string secondaryTexturePath;
    std::string lastError;
    bool presetLoadFailed = false;
};

struct ProjectMDPreparedLyric {
    std::vector<unsigned char> pixels;
    int width = 0;
    int height = 0;
};

static std::vector<unsigned char> ProjectMDRasterizeLyric(const char *utf8Text, int &width, int &height) {
    width = 1024;
    height = 256;
    NSString *text = utf8Text == nullptr ? @"" : [NSString stringWithUTF8String:utf8Text];
    if (text.length == 0) {
        return {};
    }

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.opaque = YES;
    format.scale = 1.0;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc]
        initWithSize:CGSizeMake(width, height) format:format];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[UIColor blackColor] setFill];
        UIRectFill(CGRectMake(0, 0, width, height));

        NSMutableParagraphStyle *paragraph = [[NSMutableParagraphStyle alloc] init];
        paragraph.alignment = NSTextAlignmentCenter;
        paragraph.lineBreakMode = NSLineBreakByWordWrapping;
        const CGSize limit = CGSizeMake(width - 80, height - 36);
        CGFloat low = 24.0;
        CGFloat high = 92.0;
        UIFont *font = [UIFont boldSystemFontOfSize:low];
        NSDictionary *attributes = nil;
        for (int iteration = 0; iteration < 8; ++iteration) {
            const CGFloat candidateSize = (low + high) * 0.5;
            UIFontDescriptor *descriptor = [[UIFont boldSystemFontOfSize:candidateSize].fontDescriptor
                fontDescriptorWithDesign:UIFontDescriptorSystemDesignSerif];
            UIFont *candidate = [UIFont fontWithDescriptor:descriptor size:candidateSize];
            NSDictionary *candidateAttributes = @{
                NSFontAttributeName: candidate,
                NSForegroundColorAttributeName: UIColor.whiteColor,
                NSParagraphStyleAttributeName: paragraph
            };
            CGRect bounds = [text boundingRectWithSize:limit
                                               options:NSStringDrawingUsesLineFragmentOrigin |
                                                       NSStringDrawingUsesFontLeading
                                            attributes:candidateAttributes
                                               context:nil];
            if (bounds.size.width <= limit.width && bounds.size.height <= limit.height) {
                low = candidateSize;
                font = candidate;
                attributes = candidateAttributes;
            } else {
                high = candidateSize;
            }
        }
        if (attributes == nil) {
            attributes = @{
                NSFontAttributeName: font,
                NSForegroundColorAttributeName: UIColor.whiteColor,
                NSParagraphStyleAttributeName: paragraph
            };
        }
        CGRect bounds = [text boundingRectWithSize:limit
                                           options:NSStringDrawingUsesLineFragmentOrigin |
                                                   NSStringDrawingUsesFontLeading
                                        attributes:attributes
                                           context:nil];
        CGRect drawRect = CGRectMake(40, (height - ceil(bounds.size.height)) * 0.5,
                                     width - 80, ceil(bounds.size.height));
        [text drawWithRect:drawRect
                   options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                attributes:attributes
                   context:nil];
    }];

    std::vector<unsigned char> pixels(static_cast<size_t>(width * height * 4), 0);
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef bitmap = CGBitmapContextCreate(pixels.data(), width, height, 8, width * 4,
                                                colorSpace,
                                                kCGBitmapByteOrder32Big |
                                                kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(colorSpace);
    if (bitmap == nullptr || image.CGImage == nullptr) {
        if (bitmap != nullptr) {
            CGContextRelease(bitmap);
        }
        return {};
    }
    CGContextTranslateCTM(bitmap, 0, height);
    CGContextScaleCTM(bitmap, 1, -1);
    CGContextDrawImage(bitmap, CGRectMake(0, 0, width, height), image.CGImage);
    CGContextRelease(bitmap);
    return pixels;
}

static void ProjectMNativePresetFailed(const char *presetFilename, const char *message, void *userData) {
    auto *renderer = static_cast<ProjectMDNativeProjectM *>(userData);
    if (renderer == nullptr) {
        return;
    }
    renderer->presetLoadFailed = true;
    renderer->lastError = std::string(presetFilename == nullptr ? "" : presetFilename) + ": " +
        (message == nullptr ? "unknown projectM preset error" : message);
}

ProjectMDNativeProjectM *projectmd_native_projectm_create(void) {
    auto *renderer = new ProjectMDNativeProjectM();
    renderer->handle = projectm_create();
    if (renderer->handle != nullptr) {
        projectm_set_preset_switch_failed_event_callback(renderer->handle, ProjectMNativePresetFailed, renderer);
        projectm_set_fps(renderer->handle, 60);
        projectm_set_aspect_correction(renderer->handle, true);
        projectm_set_soft_cut_duration(renderer->handle, kProjectMTransitionDurationSeconds);
    }
    return renderer;
}

void projectmd_native_projectm_destroy(ProjectMDNativeProjectM *renderer) {
    if (renderer == nullptr) {
        return;
    }
    if (renderer->handle != nullptr) {
        projectm_destroy(renderer->handle);
    }
    delete renderer;
}

bool projectmd_native_projectm_is_ready(const ProjectMDNativeProjectM *renderer) {
    return renderer != nullptr && renderer->handle != nullptr;
}

const char *projectmd_native_projectm_last_error(const ProjectMDNativeProjectM *renderer) {
    return renderer == nullptr ? nullptr : renderer->lastError.c_str();
}

void projectmd_native_projectm_set_window_size(ProjectMDNativeProjectM *renderer, size_t width, size_t height) {
    if (projectmd_native_projectm_is_ready(renderer)) {
        projectm_set_window_size(renderer->handle, width, height);
    }
}

void projectmd_native_projectm_set_texture_path(ProjectMDNativeProjectM *renderer, const char *path) {
    if (!projectmd_native_projectm_is_ready(renderer) || path == nullptr || path[0] == '\0') {
        return;
    }
    if (renderer->primaryTexturePath == path && renderer->secondaryTexturePath.empty()) {
        return;
    }
    renderer->primaryTexturePath = path;
    renderer->secondaryTexturePath.clear();
    const char *paths[] = { renderer->primaryTexturePath.c_str() };
    projectm_set_texture_search_paths(renderer->handle, paths, 1);
}

void projectmd_native_projectm_set_texture_paths(ProjectMDNativeProjectM *renderer, const char *primaryPath, const char *secondaryPath) {
    if (!projectmd_native_projectm_is_ready(renderer)) {
        return;
    }
    const std::string nextPrimary = primaryPath == nullptr ? "" : primaryPath;
    const std::string nextSecondary = secondaryPath == nullptr ? "" : secondaryPath;
    if (renderer->primaryTexturePath == nextPrimary &&
        renderer->secondaryTexturePath == nextSecondary) {
        return;
    }
    renderer->primaryTexturePath = nextPrimary;
    renderer->secondaryTexturePath = nextSecondary;
    const char *paths[2] = { renderer->primaryTexturePath.c_str(), renderer->secondaryTexturePath.c_str() };
    const unsigned int count = renderer->secondaryTexturePath.empty() ? 1U : 2U;
    projectm_set_texture_search_paths(renderer->handle, paths, count);
}

bool projectmd_native_projectm_load_preset_file(ProjectMDNativeProjectM *renderer, const char *path, bool smooth_transition) {
    if (projectmd_native_projectm_is_ready(renderer) && path != nullptr) {
        renderer->lastError.clear();
        renderer->presetLoadFailed = false;
        projectm_load_preset_file(renderer->handle, path, smooth_transition);
        return !renderer->presetLoadFailed && renderer->lastError.empty();
    }
    return false;
}

bool projectmd_native_projectm_load_preset_data(ProjectMDNativeProjectM *renderer, const char *data, bool smooth_transition) {
    if (projectmd_native_projectm_is_ready(renderer) && data != nullptr) {
        renderer->lastError.clear();
        renderer->presetLoadFailed = false;
        projectm_load_preset_data(renderer->handle, data, smooth_transition);
        return !renderer->presetLoadFailed && renderer->lastError.empty();
    }
    return false;
}

void projectmd_native_projectm_add_stereo_pcm(ProjectMDNativeProjectM *renderer, const float *samples, size_t frame_count) {
    if (projectmd_native_projectm_is_ready(renderer) && samples != nullptr && frame_count > 0) {
        projectm_pcm_add_float(renderer->handle, samples, static_cast<unsigned int>(frame_count), PROJECTM_STEREO);
    }
}

void projectmd_native_projectm_render(ProjectMDNativeProjectM *renderer) {
    if (projectmd_native_projectm_is_ready(renderer)) {
        projectm_opengl_render_frame(renderer->handle);
    }
}

void projectmd_native_projectm_set_target_framebuffer(ProjectMDNativeProjectM *renderer, unsigned int framebuffer) {
    if (projectmd_native_projectm_is_ready(renderer)) {
        projectm_opengl_set_target_framebuffer(renderer->handle, framebuffer);
    }
}

ProjectMDPreparedLyric *projectmd_native_projectm_prepare_lyric(const char *utf8_text) {
    if (utf8_text == nullptr) {
        return nullptr;
    }
    auto *prepared = new ProjectMDPreparedLyric();
    prepared->pixels = ProjectMDRasterizeLyric(utf8_text, prepared->width, prepared->height);
    if (prepared->pixels.empty()) {
        delete prepared;
        return nullptr;
    }
    return prepared;
}

bool projectmd_native_projectm_apply_prepared_lyric(
    ProjectMDNativeProjectM *renderer,
    const ProjectMDPreparedLyric *prepared
) {
    if (!projectmd_native_projectm_is_ready(renderer) || prepared == nullptr || prepared->pixels.empty()) {
        return false;
    }
    projectm_opengl_set_lyric_texture(
        renderer->handle,
        prepared->pixels.data(),
        prepared->width,
        prepared->height
    );
    return true;
}

void projectmd_native_projectm_destroy_prepared_lyric(ProjectMDPreparedLyric *prepared) {
    delete prepared;
}

void projectmd_native_projectm_set_lyric_progress(ProjectMDNativeProjectM *renderer, float progress) {
    if (projectmd_native_projectm_is_ready(renderer)) {
        projectm_opengl_set_lyric_progress(renderer->handle, progress);
    }
}

void projectmd_native_projectm_clear_lyric(ProjectMDNativeProjectM *renderer) {
    if (projectmd_native_projectm_is_ready(renderer)) {
        projectm_opengl_clear_lyric_texture(renderer->handle);
    }
}
