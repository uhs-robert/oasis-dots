// Rebuild: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o posterize.frag.qsb posterize.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // Levels per colour channel; 0 leaves the colours as they are.
    float levels;
    // 0 is the base colour, 1 the picture.
    float bright;
    // What shows through the picture's transparent parts, and what it fades up from.
    vec4 base;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec4 px = texture(source, qt_TexCoord0);
    vec3 rgb = px.rgb + base.rgb * (1.0 - px.a);
    // Rounded to the nearest of `levels` evenly spaced values per channel, so white stays white.
    if (levels > 0.0) rgb = floor(rgb * (levels - 1.0) + 0.5) / (levels - 1.0);
    fragColor = vec4(mix(base.rgb, rgb, bright), 1.0) * qt_Opacity;
}
