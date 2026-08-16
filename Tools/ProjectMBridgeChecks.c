#include "ProjectMDProjectMBridge.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void require_condition(int condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "ProjectM bridge check failed: %s\n", message);
        exit(1);
    }
}

static void require_near(float actual, float expected, float tolerance, const char *message) {
    if (fabsf(actual - expected) > tolerance) {
        fprintf(stderr, "ProjectM bridge check failed: %s (%.5f vs %.5f)\n",
            message, actual, expected);
        exit(1);
    }
}

int main(void) {
    ProjectMDProjectMBridge *bridge = projectmd_projectm_bridge_create();
    require_condition(bridge != NULL, "allocation");
    require_condition(projectmd_projectm_bridge_start(bridge) != 0, "start");

    ProjectMDRenderContext renderContext;
    memset(&renderContext, 0, sizeof(renderContext));
    renderContext.viewport_x = 900;
    renderContext.viewport_y = 1200;
    renderContext.per_pixel_mesh_x = 64;
    renderContext.per_pixel_mesh_y = 48;
    renderContext.aspect_x = 0.75f;
    renderContext.aspect_y = 1.0f;
    renderContext.inverse_aspect_x = 1.0f / 0.75f;
    renderContext.inverse_aspect_y = 1.0f;
    renderContext.progress = 0.35f;
    projectmd_projectm_bridge_set_render_context(bridge, &renderContext);

    projectmd_projectm_bridge_reset_preset(bridge);
    projectmd_projectm_bridge_prepare_frame(
        bridge,
        "q1=0.25; q2=0.5;",
        "q1=q1+0.5; q3=progress; q4=meshx+meshy+pixelsx+pixelsy+aspectx+aspecty; ib_r=0.25+time; ib_g=q1; wave_mystery=0.3+time; wave_mode=2; wave_brighten=1; mv_x=0.1; mv_dx=0.2; blur1_min=0.4; blur1_max=0.8; blur1_edge_darken=0.6;"
    );
    require_condition(projectmd_projectm_bridge_frame_ready(bridge) != 0, "frame compile");

    ProjectMDFrameState defaults;
    memset(&defaults, 0, sizeof(defaults));
    defaults.zoom = 1.0f;
    defaults.zoom_exponent = 1.0f;
    defaults.decay = 0.98f;
    defaults.wave_alpha = 0.24f;
    defaults.wave_red = 1.0f;
    defaults.wave_green = 1.0f;
    defaults.wave_blue = 1.0f;
    defaults.wave_x = 0.5f;
    defaults.wave_y = 0.5f;
    defaults.scale_x = 1.0f;
    defaults.scale_y = 1.0f;
    defaults.echo_zoom = 1.0f;
    ProjectMDFrameState frame;
    require_condition(projectmd_projectm_bridge_evaluate_frame(
        bridge, 0.5f, 0.2f, 0.3f, 0.4f, 0.1f, 0.1f, 0.1f,
        60.0f, 1.0f, &defaults, &frame
    ) != 0, "frame evaluation");
    require_near(frame.q[0], 0.75f, 0.001f, "q register persistence");
    require_near(frame.q[2], 0.35f, 0.001f, "live render progress");
    require_near(frame.q[3], 2214.3333f, 0.01f, "live frame render context");
    require_near(frame.inner_border_red, 0.75f, 0.001f, "frame output");
    require_near(frame.wave_mystery, 0.8f, 0.001f, "wave mystery output");
    require_near(frame.wave_mode, 2.0f, 0.001f, "wave mode output");
    require_near(frame.wave_brighten, 1.0f, 0.001f, "wave brighten output");
    require_near(frame.mv_x, 0.1f, 0.001f, "motion vector output");
    require_near(frame.mv_dx, 0.2f, 0.001f, "motion vector delta output");
    require_near(frame.blur1_min, 0.4f, 0.001f, "blur minimum output");
    require_near(frame.blur1_max, 0.8f, 0.001f, "blur maximum output");
    require_near(frame.blur1_edge_darken, 0.6f, 0.001f, "blur edge output");

    projectmd_projectm_bridge_prepare_pixel(
        bridge,
        "zoom=1+x+aspectx; zoomexp=1+rad+aspecty; rot=ang; warp=0.25+rad+aspecty; cx=pixelsx/1000; cy=meshy/100; dx=q1; dy=q2; sx=aspectx; sy=aspecty;"
    );
    require_condition(projectmd_projectm_bridge_pixel_ready(bridge) != 0, "pixel compile");
    ProjectMDPixelState pixel;
    require_condition(projectmd_projectm_bridge_evaluate_pixel(
        bridge, 0.5f, 0.2f, 0.3f, 0.4f, 0.1f, 0.1f, 0.1f,
        60.0f, 1.0f, 0.2f, 0.7f, 0.4f, -0.25f, &pixel
    ) != 0, "pixel evaluation");
    require_near(pixel.zoom, 1.95f, 0.001f, "pixel direct aspect zoom output");
    require_near(pixel.zoom_exponent, 2.4f, 0.001f, "pixel direct aspect zoom exponent output");
    require_near(pixel.rotation, -0.25f, 0.001f, "pixel angle output");
    require_near(pixel.warp, 1.65f, 0.001f, "pixel direct aspect warp output");
    require_near(pixel.center_x, 0.9f, 0.001f, "pixel viewport width output");
    require_near(pixel.center_y, 0.48f, 0.001f, "pixel mesh height output");
    require_near(pixel.translate_x, 0.75f, 0.001f, "pixel q1 output");
    require_near(pixel.translate_y, 0.5f, 0.001f, "pixel q2 output");
    require_near(pixel.scale_x, 0.75f, 0.001f, "pixel direct aspect x output");
    require_near(pixel.scale_y, 1.0f, 0.001f, "pixel direct aspect y output");

    const int pixelBatchCount = 3;
    const float pixelX[] = {0.2f, 0.4f, 0.8f};
    const float pixelY[] = {0.7f, 0.3f, 0.6f};
    const float pixelRadius[] = {0.4f, 0.2f, 0.9f};
    const float pixelAngle[] = {-0.25f, 0.5f, -1.0f};
    ProjectMDPixelState pixelBatch[pixelBatchCount];
    require_condition(projectmd_projectm_bridge_evaluate_pixels(
        bridge, pixelBatchCount, pixelX, pixelY, pixelRadius, pixelAngle,
        0.5f, 0.2f, 0.3f, 0.4f, 0.1f, 0.1f, 0.1f, 60.0f, 1.0f,
        pixelBatch
    ) != 0, "pixel batch evaluation");
    for (int index = 0; index < pixelBatchCount; index++) {
        ProjectMDPixelState scalar;
        require_condition(projectmd_projectm_bridge_evaluate_pixel(
            bridge, 0.5f, 0.2f, 0.3f, 0.4f, 0.1f, 0.1f, 0.1f,
            60.0f, 1.0f, pixelX[index], pixelY[index], pixelRadius[index],
            pixelAngle[index], &scalar
        ) != 0, "pixel scalar reference evaluation");
        require_near(pixelBatch[index].zoom, scalar.zoom, 0.0001f, "pixel batch zoom");
        require_near(pixelBatch[index].zoom_exponent, scalar.zoom_exponent, 0.0001f, "pixel batch zoom exponent");
        require_near(pixelBatch[index].rotation, scalar.rotation, 0.0001f, "pixel batch rotation");
        require_near(pixelBatch[index].warp, scalar.warp, 0.0001f, "pixel batch warp");
        require_near(pixelBatch[index].center_x, scalar.center_x, 0.0001f, "pixel batch center x");
        require_near(pixelBatch[index].center_y, scalar.center_y, 0.0001f, "pixel batch center y");
        require_near(pixelBatch[index].translate_x, scalar.translate_x, 0.0001f, "pixel batch translate x");
        require_near(pixelBatch[index].translate_y, scalar.translate_y, 0.0001f, "pixel batch translate y");
        require_near(pixelBatch[index].scale_x, scalar.scale_x, 0.0001f, "pixel batch scale x");
        require_near(pixelBatch[index].scale_y, scalar.scale_y, 0.0001f, "pixel batch scale y");
    }

    ProjectMDShapeState shapeDefaults;
    memset(&shapeDefaults, 0, sizeof(shapeDefaults));
    shapeDefaults.angle = 0.33f;
    shapeDefaults.texture_angle = 0.44f;
    shapeDefaults.texture_zoom = 0.55f;
    shapeDefaults.sides = 7.0f;
    shapeDefaults.textured = 1.0f;
    shapeDefaults.additive = 1.0f;
    shapeDefaults.thick = 1.0f;
    shapeDefaults.red = 0.2f;
    shapeDefaults.green = 0.3f;
    shapeDefaults.blue = 0.4f;
    shapeDefaults.alpha = 0.5f;
    shapeDefaults.red2 = 0.6f;
    shapeDefaults.green2 = 0.7f;
    shapeDefaults.blue2 = 0.8f;
    shapeDefaults.alpha2 = 0.9f;
    shapeDefaults.border_red = 0.11f;
    shapeDefaults.border_green = 0.22f;
    shapeDefaults.border_blue = 0.33f;
    shapeDefaults.border_alpha = 0.44f;
    projectmd_projectm_bridge_set_shape_defaults(bridge, 0, &shapeDefaults);
    projectmd_projectm_bridge_prepare_shape(bridge, 0, "t1=0.25;", "x=0.1+instance/num_inst*0.2; y=t1; r=0.2; a=0.4; ang=ang+0.1; tex_ang=tex_ang+0.2;");
    projectmd_projectm_bridge_prepare_shape(bridge, 1, "t1=0.75;", "x=0.8; y=t1; r=0.3; a=0.6;");
    require_condition(projectmd_projectm_bridge_shape_ready(bridge, 0) != 0, "shape 0 compile");
    require_condition(projectmd_projectm_bridge_shape_ready(bridge, 1) != 0, "shape 1 compile");
    float x0 = 0, y0 = 0, radius0 = 0, alpha0 = 0;
    float x1 = 0, y1 = 0, radius1 = 0, alpha1 = 0;
    require_condition(projectmd_projectm_bridge_evaluate_shape(
        bridge, 0, 1, 4, 1.0f, 0.2f, 0.3f, 0.4f, 0.1f, 0.1f, 0.1f, 0,
        &x0, &y0, &radius0, &alpha0
    ) != 0, "shape 0 evaluation");
    require_condition(projectmd_projectm_bridge_evaluate_shape(
        bridge, 1, 1, 4, 1.0f, 0.2f, 0.3f, 0.4f, 0.1f, 0.1f, 0.1f, 0,
        &x1, &y1, &radius1, &alpha1
    ) != 0, "shape 1 evaluation");
    require_near(x0, 0.15f, 0.001f, "shape 0 independent context");
    require_near(y0, 0.25f, 0.001f, "shape 0 init state");
    require_near(x1, 0.8f, 0.001f, "shape 1 independent context");
    require_near(y1, 0.75f, 0.001f, "shape 1 init state");
    require_near(alpha0, 0.4f, 0.001f, "shape 0 alpha");
    require_near(alpha1, 0.6f, 0.001f, "shape 1 alpha");
    ProjectMDShapeState shapeState;
    require_condition(projectmd_projectm_bridge_evaluate_shape_state(
        bridge, 0, 1, 4, 1.0f, 0.2f, 0.3f, 0.4f, 0.1f, 0.1f, 0.1f, 0,
        &shapeState
    ) != 0, "full shape state evaluation");
    require_near(shapeState.angle, 0.43f, 0.001f, "shape angle state");
    require_near(shapeState.texture_angle, 0.64f, 0.001f, "shape texture angle state");
    require_near(shapeState.texture_zoom, 0.55f, 0.001f, "shape texture zoom state");
    require_near(shapeState.sides, 7.0f, 0.001f, "shape sides state");
    require_near(shapeState.textured, 1.0f, 0.001f, "shape textured state");
    require_near(shapeState.additive, 1.0f, 0.001f, "shape additive state");
    require_near(shapeState.thick, 1.0f, 0.001f, "shape outline state");
    require_near(shapeState.red2, 0.6f, 0.001f, "shape second color state");
    require_near(shapeState.border_alpha, 0.44f, 0.001f, "shape border state");

    projectmd_projectm_bridge_prepare_wave(bridge, 0, "t3=2;", "t3=t3+1;", "x=sample; y=0.5+value1; r=t3; a=1;");
    projectmd_projectm_bridge_prepare_wave(bridge, 1, "t4=4;", "t4=t4+2;", "x=1-sample; y=0.5+value2; r=t4; a=0.5;");
    require_condition(projectmd_projectm_bridge_wave_ready(bridge, 0) != 0, "wave 0 compile");
    require_condition(projectmd_projectm_bridge_wave_ready(bridge, 1) != 0, "wave 1 compile");
    require_condition(projectmd_projectm_bridge_evaluate_wave_frame(
        bridge, 0, 1.0f, 0.2f, 0.3f, 0.4f, 0.1f, 0.1f, 0.1f, 60.0f, 60.0f
    ) != 0, "wave 0 frame");
    require_condition(projectmd_projectm_bridge_evaluate_wave_frame(
        bridge, 1, 1.0f, 0.2f, 0.3f, 0.4f, 0.1f, 0.1f, 0.1f, 60.0f, 60.0f
    ) != 0, "wave 1 frame");
    float wx0 = 0, wy0 = 0, wr0 = 0, wg0 = 0, wb0 = 0, wa0 = 0;
    float wx1 = 0, wy1 = 0, wr1 = 0, wg1 = 0, wb1 = 0, wa1 = 0;
    require_condition(projectmd_projectm_bridge_evaluate_wave_point(
        bridge, 0, 2, 4, 0.5f, 0.1f, 0.2f, 1.0f, 0.2f, 0.3f, 0.4f,
        0.1f, 0.1f, 0.1f, &wx0, &wy0, &wr0, &wg0, &wb0, &wa0
    ) != 0, "wave 0 point");
    require_condition(projectmd_projectm_bridge_evaluate_wave_point(
        bridge, 1, 2, 4, 0.5f, 0.1f, 0.2f, 1.0f, 0.2f, 0.3f, 0.4f,
        0.1f, 0.1f, 0.1f, &wx1, &wy1, &wr1, &wg1, &wb1, &wa1
    ) != 0, "wave 1 point");
    require_near(wx0, 0.5f, 0.001f, "wave 0 point output");
    require_near(wx1, 0.5f, 0.001f, "wave 1 point output");
    require_near(wy0, 0.6f, 0.001f, "wave 0 left value");
    require_near(wy1, 0.7f, 0.001f, "wave 1 right value");
    require_near(wr0, 3.0f, 0.001f, "wave 0 t isolation");
    require_near(wr1, 6.0f, 0.001f, "wave 1 q isolation");
    require_near(wa0, 1.0f, 0.001f, "wave 0 alpha");
    require_near(wa1, 0.5f, 0.001f, "wave 1 alpha");

    // Frame, shape, and wave contexts must share projectM's gmegabuf.  A
    // large class of Cream of the Crop presets writes geometry in the frame
    // program and consumes it from a custom shape on the same render frame.
    projectmd_projectm_bridge_reset_preset(bridge);
    projectmd_projectm_bridge_prepare_frame(
        bridge,
        "i=0; loop(4,gmegabuf(i)=i+1; i=i+1;);",
        "q1=gmegabuf(0); q2=gmegabuf(1);"
    );
    require_condition(projectmd_projectm_bridge_frame_ready(bridge) != 0, "gmegabuf frame compile");
    ProjectMDFrameState gmegabufFrame;
    require_condition(projectmd_projectm_bridge_evaluate_frame(
        bridge, 0.5f, 0, 0, 0, 0, 0, 0, 60.0f, 0.0f,
        &defaults, &gmegabufFrame
    ) != 0, "gmegabuf frame evaluation");
    require_near(gmegabufFrame.q[0], 1.0f, 0.001f, "gmegabuf first value");
    require_near(gmegabufFrame.q[1], 2.0f, 0.001f, "gmegabuf second value");
    projectmd_projectm_bridge_prepare_shape(
        bridge, 0, "", "i=2*instance; x=gmegabuf(i); y=gmegabuf(i+1); r=.1; a=1;"
    );
    require_condition(projectmd_projectm_bridge_shape_ready(bridge, 0) != 0, "gmegabuf shape compile");
    ProjectMDShapeState gmegabufShape;
    require_condition(projectmd_projectm_bridge_evaluate_shape_state(
        bridge, 0, 0, 1, 0.5f, 0, 0, 0, 0, 0, 0, 0, &gmegabufShape
    ) != 0, "gmegabuf shape evaluation");
    require_near(gmegabufShape.x, 1.0f, 0.001f, "gmegabuf shape first value");
    require_near(gmegabufShape.y, 2.0f, 0.001f, "gmegabuf shape second value");

    // Growth's one-shot geometry writer uses the prior frame's c value and
    // writes from i=0.  Preserve that ordering in a focused regression so a
    // harmless-looking initialization change cannot make it collapse to the
    // default center point again.
    projectmd_projectm_bridge_reset_preset(bridge);
    projectmd_projectm_bridge_prepare_frame(
        bridge,
        "i=0; loop(10000, gmegabuf(i)=0; i=i+1;); t=0; t0=time;",
        "chng=sin(time*.5); cthr=.9999; q21=if(above(chng,cthr),rand(3),q21); q22=if(above(chng,cthr),rand(3),q22); q23=if(above(chng,cthr),rand(3),q23); q24=if(above(chng,cthr),rand(2),q24); q25=if(above(chng,cthr),rand(2),q25); q26=if(above(chng,cthr),rand(2),q26); q27=if(above(chng,cthr),rand(1),q27); q28=if(above(chng,cthr),rand(1),q28); q29=if(above(chng,cthr),rand(1)*.3,q29); q31=if(above(chng,cthr),rand(1)*.3,q31); q6=aspecty; t=t+.1/fps; t1=t1+1/fps; s=150+140*sin(t); q1=pow(abs(s),.25); i=0; x=0; y=0; p=0; p1=0; loop(1024*c, p=p+s*(sin(i*s)-cos(i*s))/i; p1=p1-p; x=x+sin(p1); y=y+cos(p1); gmegabuf(2*i)=x; gmegabuf(2*i+1)=y; i=i+1;); n=10; decay=above(time-t0,.2)-equal((5*t1)%(5*n),0); m=1; c=bnot(frame%m); q2=.005; q30=c; q31=gmegabuf(0);"
    );
    require_condition(projectmd_projectm_bridge_frame_ready(bridge) != 0, "growth frame compile");
    ProjectMDFrameState growthFrame;
    require_condition(projectmd_projectm_bridge_evaluate_frame(
        bridge, 0.5f, 0, 0, 0, 0, 0, 0, 60.0f, 0.0f,
        &defaults, &growthFrame
    ) != 0, "growth frame first evaluation");
    require_condition(isfinite(growthFrame.q[0]), "growth first frame finite q");
    require_condition(projectmd_projectm_bridge_evaluate_frame(
        bridge, 0.6f, 0, 0, 0, 0, 0, 0, 60.0f, 1.0f,
        &defaults, &growthFrame
    ) != 0, "growth frame second evaluation");
    projectmd_projectm_bridge_prepare_shape(
        bridge, 0, "", "i=2*instance; x=gmegabuf(i); y=gmegabuf(i+1); r=.1; a=1;"
    );
    ProjectMDShapeState growthShape;
    require_condition(projectmd_projectm_bridge_evaluate_shape_state(
        bridge, 0, 0, 1, 0.6f, 0, 0, 0, 0, 0, 0, 0, &growthShape
    ) != 0, "growth shape evaluation");
    fprintf(stderr, "growth probe frame=1 q30(c)=%.6f q31(gmem0)=%.6f instances=(%.6f,%.6f)",
        growthFrame.q[29], growthFrame.q[30], growthShape.x, growthShape.y);
    const int growthInstances[] = {1, 2, 3, 10, 100, 512, 1023};
    for (size_t growthIndex = 0; growthIndex < sizeof(growthInstances) / sizeof(growthInstances[0]); growthIndex++) {
        const int instance = growthInstances[growthIndex];
        require_condition(projectmd_projectm_bridge_evaluate_shape_state(
            bridge, 0, instance, 1024, 0.6f, 0, 0, 0, 0, 0, 0, 0, &growthShape
        ) != 0, "growth shape instance evaluation");
        fprintf(stderr, " (%.6f,%.6f)", growthShape.x, growthShape.y);
    }
    fputc('\n', stderr);

    projectmd_projectm_bridge_prepare_shape(bridge, 2, "", "x=(;");
    require_condition(projectmd_projectm_bridge_shape_ready(bridge, 2) == 0, "invalid shape rejected");
    require_condition(projectmd_projectm_bridge_shape_error(bridge, 2)[0] != '\0', "shape error reported");
    projectmd_projectm_bridge_destroy(bridge);
    puts("ProjectM bridge checks passed");
    return 0;
}
