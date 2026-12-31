#version 330
#extension GL_ARB_separate_shader_objects : require

#if defined(PER_FACE_LIGHTING) || !defined(NO_CARDINAL_LIGHTING)
#include <minecraft:light.glsl>
#endif
#include <minecraft:fog.glsl>
#include <minecraft:dynamictransforms.glsl>
#include <minecraft:projection.glsl>
#include <minecraft:sample_lightmap.glsl>

layout(location = 0) in vec3 Position;
layout(location = 1) in vec4 Color;
layout(location = 2) in vec2 UV0;
layout(location = 3) in ivec2 UV1;
layout(location = 4) in ivec2 UV2;
layout(location = 5) in vec3 Normal;

#if !defined(NO_OVERLAY) && !defined(OIT_ALPHA_ONLY)
uniform sampler2D Sampler1;
#endif

#if !defined(EMISSIVE) && !defined(OIT_ALPHA_ONLY)
uniform sampler2D Sampler2;
#endif

layout(location = 0) out float sphericalVertexDistance;
layout(location = 1) out float cylindricalVertexDistance;

#ifdef PER_FACE_LIGHTING
layout(location = 2) out vec4 vertexPerFaceColorBack;
layout(location = 3) out vec4 vertexPerFaceColorFront;
#else
layout(location = 2) out vec4 vertexColor;
#endif

#ifndef EMISSIVE
layout(location = 4) out vec4 lightMapColor;
#endif

#ifndef NO_OVERLAY
layout(location = 5) out vec4 overlayColor;
#endif

layout(location = 6) out vec2 texCoord0;
#ifdef GLINT
layout(location = 7) out vec2 texCoordGlint;
#endif

// Skin limbs: a player head shifted down 1024 blocks per part is drawn at its real
// position and takes its texture from that body part.
// Faces in order: down, up, west, north, east, south. Rects are x, y, width, height in skin pixels.
const vec4 HEAD[6] = vec4[6](vec4(8,0,8,8), vec4(16,0,8,8), vec4(0,8,8,8), vec4(8,8,8,8), vec4(16,8,8,8), vec4(24,8,8,8));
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

vec4 faceRect(int face, vec2 o, vec4 s) {
    float w = s.x, d = s.y, top = o.y + d + s.z, h = s.w;
    if (face == 0) return vec4(o.x + d, o.y, w, d);
    if (face == 1) return vec4(o.x + d + w, o.y, w, d);
    if (face == 2) return vec4(o.x, top, d, h);
    if (face == 3) return vec4(o.x + d, top, w, h);
    if (face == 4) return vec4(o.x + d + w, top, d, h);
    return vec4(o.x + 2.0 * d + w, top, w, h);
}

void main() {
    vec3 position = Position;
    vec2 uv = UV0;
    int part = max(int(floor(-Position.y / 1024.0 + 0.5)), 0);
    bool hurt = part > 32 && part <= 48;
    if (hurt) {
        part -= 32;
        position.y += 1024.0 * 32.0;
    }
    if (part == 16) {
        position.y += 1024.0 * 16.0; // the head keeps its own texture
    }
    if (part >= 1 && part <= 15) {
        position.y += 1024.0 * float(part);
        int face = (gl_VertexIndex / 4) % 6;
        int layer = (gl_VertexIndex / 24) % 2; // 0 = skin, 1 = outer layer
        vec4 from = HEAD[face];
        vec4 box = BOX[part - 1];
        vec4 to = faceRect(face, box.xy, SIZE[part - 1]);
        vec2 f = (UV0 * 64.0 - from.xy - vec2(32.0 * layer, 0.0)) / from.zw;
        uv = (to.xy + box.zw * float(layer) + f * to.zw) / 64.0;
    }

    gl_Position = ProjMat * ModelViewMat * vec4(position, 1.0);

    sphericalVertexDistance = fog_spherical_distance(position);
    cylindricalVertexDistance = fog_cylindrical_distance(position);

#ifdef PER_FACE_LIGHTING
    vec2 light = minecraft_compute_light(Light0_Direction, Light1_Direction, Normal);
    vertexPerFaceColorBack = minecraft_mix_light_separate(-light, Color);
    vertexPerFaceColorFront = minecraft_mix_light_separate(light, Color);
#elif defined(NO_CARDINAL_LIGHTING)
    vertexColor = Color;
#else
    vertexColor = minecraft_mix_light(Light0_Direction, Light1_Direction, Normal, Color);
#endif

#if !defined(EMISSIVE) && !defined(OIT_ALPHA_ONLY)
    lightMapColor = sample_lightmap(Sampler2, UV2);
#endif

#if !defined(NO_OVERLAY) && !defined(OIT_ALPHA_ONLY)
    overlayColor = texelFetch(Sampler1, UV1, 0);
#endif

    texCoord0 = uv;

#ifdef APPLY_TEXTURE_MATRIX
    texCoord0 = (TextureMat * vec4(uv, 0.0, 1.0)).xy;
#endif

#ifdef GLINT
    texCoordGlint = (TextureMat * vec4(uv, 0.0, 1.0)).xy;
#endif

    if (hurt) {
        vec3 red = vec3(1.0, 0.475, 0.475);
#ifdef PER_FACE_LIGHTING
        vertexPerFaceColorBack.rgb *= red;
        vertexPerFaceColorFront.rgb *= red;
#else
        vertexColor.rgb *= red;
#endif
    }
}
