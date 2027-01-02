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
layout(location = 8) flat out int skinPart;
layout(location = 9) flat out vec4 skinBox;
layout(location = 10) flat out vec4 skinSize;
layout(location = 11) out float skinBad; // not flat, so one bad corner marks the whole face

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


void main() {
    skinPart = 0;
    skinBad = 0.0;
    skinBox = vec4(0.0);
    skinSize = vec4(0.0);
    vec3 position = Position;
    vec2 uv = UV0;
    // The shift points down in the world, or down the screen on a center billboard
    vec3 up = vec3(0.0, 1.0, 0.0);
    float depth = -Position.y;
    if (dot(Position, Position) > 512.0 * 512.0) { // normal entities skip this
        vec3 cameraUp = transpose(mat3(ModelViewMat)) * up;
        float screenDepth = -dot(Position, cameraUp);
        vec3 inWorld = Position + up * (floor(depth / 1024.0 + 0.5) * 1024.0);
        vec3 onScreen = Position + cameraUp * (floor(screenDepth / 1024.0 + 0.5) * 1024.0);
        // the right one brings the vertex back near the camera
        if (dot(onScreen, onScreen) < dot(inWorld, inWorld)) {
            up = cameraUp;
            depth = screenDepth;
        }
    }
    int part = max(int(floor(depth / 1024.0 + 0.5)), 0);
    bool hurt = part > 32 && part <= 48;
    if (hurt) {
        part -= 32;
        position += up * (1024.0 * 32.0);
    }
    if (part == 16) {
        position += up * (1024.0 * 16.0); // the head keeps its own texture
        skinPart = 16;
    }
    if (part >= 1 && part <= 15) {
        position += up * (1024.0 * float(part));
        skinPart = part; // the fragment shader picks the texture
        skinBox = BOX[part - 1];
        skinSize = SIZE[part - 1];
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

    // A limb caught between two parts lands far above or below. Its corners stay where they are,
    // since moving only some of them would stretch the face, and the fragment shader drops it.
    if (part >= 1 && part <= 48 && abs(dot(position, up)) > 256.0) {
        skinBad = 1.0;
    }
}
