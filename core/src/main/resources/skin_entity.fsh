#version 330
#extension GL_ARB_separate_shader_objects : require

#ifdef GLINT
#include <minecraft:globals.glsl>
#endif
#include <minecraft:fog.glsl>
#include <minecraft:dynamictransforms.glsl>
#include <minecraft:oit.glsl>

uniform sampler2D Sampler0;

#ifdef DISSOLVE
uniform sampler2D DissolveMaskSampler;
#endif

#ifdef GLINT
uniform sampler2D GlintSampler;
#endif

layout(location = 0) in float sphericalVertexDistance;
layout(location = 1) in float cylindricalVertexDistance;
#ifdef PER_FACE_LIGHTING
layout(location = 2) in vec4 vertexPerFaceColorBack;
layout(location = 3) in vec4 vertexPerFaceColorFront;
#else
layout(location = 2) in vec4 vertexColor;
#endif

#ifndef EMISSIVE
layout(location = 4) in vec4 lightMapColor;
#endif

#ifndef NO_OVERLAY
layout(location = 5) in vec4 overlayColor;
#endif

layout(location = 6) in vec2 texCoord0;
#ifdef GLINT
layout(location = 7) in vec2 texCoordGlint;
#endif

#ifndef OIT_ALPHA_ONLY
layout(location = 0) out vec4 fragColor;
#endif

vec4 calculateFinalColor(vec4 color) {
    #ifndef NO_OVERLAY
    color.rgb = mix(overlayColor.rgb, color.rgb, overlayColor.a);
    #endif

    #ifndef EMISSIVE
    color *= lightMapColor;
    #endif

    #ifdef GLINT
    vec4 glintColor = GlintAlpha * texture(GlintSampler, texCoordGlint);
    // Matches BlendFuntion.GLINT
    color.rgb += glintColor.rgb * glintColor.rgb;
    #endif

    #ifdef OIT_ACCUMULATE
    color = sampleColorForAccumulation(color);
    vec4 fogColor = vec4(FogColor.rgb * color.a, FogColor.a);
    #else
    vec4 fogColor = FogColor;
    #endif

    return apply_fog(color, sphericalVertexDistance, cylindricalVertexDistance, FogEnvironmentalStart, FogEnvironmentalEnd, FogRenderDistanceStart, FogRenderDistanceEnd, fogColor);
}

layout(location = 8) flat in int skinPart;

// Per part: skin box u, v and outer layer offset
const vec4 BOX[15] = vec4[15](
    vec4(16,16,0,16),
    vec4(16,16,0,16),
    vec4(16,16,0,16),
    vec4(40,16,0,16),
    vec4(40,16,0,16),
    vec4(32,48,16,0),
    vec4(32,48,16,0),
    vec4(0,16,0,16),
    vec4(0,16,0,16),
    vec4(16,48,-16,0),
    vec4(16,48,-16,0),
    vec4(40,16,0,16),
    vec4(40,16,0,16),
    vec4(32,48,16,0),
    vec4(32,48,16,0));
// Per part: box width, depth, first row used, number of rows
const vec4 SIZE[15] = vec4[15](
    vec4(8,4,0,4),
    vec4(8,4,4,4),
    vec4(8,4,8,4),
    vec4(4,4,0,6),
    vec4(4,4,6,6),
    vec4(4,4,0,6),
    vec4(4,4,6,6),
    vec4(4,4,0,6),
    vec4(4,4,6,6),
    vec4(4,4,0,6),
    vec4(4,4,6,6),
    vec4(3,4,0,6),
    vec4(3,4,6,6),
    vec4(3,4,0,6),
    vec4(3,4,6,6));

// Turns a player head UV into the same spot on this part's box.
// The face comes from where the UV lies on the head, so vertex order doesn't matter.
vec2 skinLimbUV(vec2 uv) {
    vec2 pixel = uv * 64.0;
    float layer = pixel.x >= 32.0 ? 1.0 : 0.0; // 0 = skin, 1 = outer layer
    pixel.x -= 32.0 * layer;
    ivec2 cell = ivec2(floor(pixel / 8.0));
    vec2 f = fract(pixel / 8.0);

    vec4 box = BOX[skinPart - 1];
    vec4 size = SIZE[skinPart - 1];
    vec2 o = box.xy + box.zw * layer;
    float w = size.x, d = size.y, top = o.y + d + size.z, h = size.w;

    vec4 r;
    if (cell.y == 0) {
        r = cell.x == 1 ? vec4(o.x + d, o.y, w, d) : vec4(o.x + d + w, o.y, w, d); // top, bottom
    } else if (cell.x == 0) {
        r = vec4(o.x, top, d, h); // right side
    } else if (cell.x == 1) {
        r = vec4(o.x + d, top, w, h); // front
    } else if (cell.x == 2) {
        r = vec4(o.x + d + w, top, d, h); // left side
    } else {
        r = vec4(o.x + 2.0 * d + w, top, w, h); // back
    }
    return (r.xy + f * r.zw) / 64.0;
}

void main() {
    vec2 skinUV = skinPart > 0 ? skinLimbUV(texCoord0) : texCoord0;
    vec4 color = texture(Sampler0, skinUV);
    if (skinPart > 0 && color.a == 0.0) {
        discard;
    }

    #ifdef OIT_ADDITIVE
    color.a = min(0.99, color.a);
    #endif

    #ifdef ALPHA_CUTOUT
    if (color.a < ALPHA_CUTOUT) {
        discard;
    }
    #endif

    #ifdef PER_FACE_LIGHTING
    vec4 faceVertexColor = gl_FrontFacing ? vertexPerFaceColorFront : vertexPerFaceColorBack;
    #else
    vec4 faceVertexColor = vertexColor;
    #endif

    #ifdef DISSOLVE
    if (faceVertexColor.a < texture(DissolveMaskSampler, skinUV).a) {
        discard;
    }
    // The dissolve effect entirely replaces translucency
    faceVertexColor.a = 1.0;
    #endif

    color *= faceVertexColor * ColorModulator;

    #ifdef GLINT
    color.a = max(color.a, GlintAlpha);
    #endif

    #ifdef OIT_ALPHA_ONLY
    executeAlphaOnlyPhase(gl_FragCoord.z, color.a);
    #else
    fragColor = calculateFinalColor(color);
    #endif
}
