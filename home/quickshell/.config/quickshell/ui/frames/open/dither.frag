// Rebuild: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o dither.frag.qsb dither.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // The reveal threshold, 0 to 17: a cell shows the picture once its Bayer rank is at or below it.
    float level;
    // Cell edge in pixels.
    float cell;
    // Size of the covered rectangle in pixels.
    vec2 size;
    // What an uncovered cell shows.
    vec4 base;
};
layout(binding = 1) uniform sampler2D source;

// 4 by 4 Bayer ranks 1 to 16, indexed y * 4 + x.
const float bayer[16] = float[16](1., 9., 3., 11., 13., 5., 15., 7., 4., 12., 2., 10., 16., 8., 14., 6.);

void main() {
    vec2 cell_xy = floor(qt_TexCoord0 * size / cell);
    float rows = ceil(size.y / cell);
    // A slight lean so the top resolves a little before the bottom.
    float lean = floor(cell_xy.y / rows * 2.0 + 0.5);
    int idx = int(mod(cell_xy.y, 4.0)) * 4 + int(mod(cell_xy.x, 4.0));
    bool on = level >= 16.0 || level - lean >= bayer[idx];
    vec4 px = texture(source, qt_TexCoord0);
    vec3 rgb = on ? px.rgb + base.rgb * (1.0 - px.a) : base.rgb;
    fragColor = vec4(rgb, 1.0) * qt_Opacity;
}
