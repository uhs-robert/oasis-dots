// Rebuild: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o shimmer.frag.qsb shimmer.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // Sideways swing of the wave in pixels at its crest.
    float amp;
    // Phase of the wave in radians; it drifts slowly while the effect runs.
    float phase;
    // Opacity of the picture, 0 to 1.
    float alpha;
    // Size of the covered rectangle in pixels.
    vec2 size;
};
layout(binding = 1) uniform sampler2D source;

// Rows are moved in strips of this many pixels, as in the mock, so the wave reads as heat haze and not as a smooth bend.
const float strip = 4.0;
// One long wave: about 180 px from crest to crest.
const float wave_k = 0.035;

void main() {
    float y = qt_TexCoord0.y * size.y;
    float dx = sin(floor(y / strip) * strip * wave_k + phase) * amp;
    float u = qt_TexCoord0.x - dx / size.x;
    // Premultiplied; a strip pushed past the edge leaves nothing behind it.
    vec4 px = (u < 0.0 || u > 1.0) ? vec4(0.0) : texture(source, vec2(u, qt_TexCoord0.y));
    fragColor = px * (alpha * qt_Opacity);
}
