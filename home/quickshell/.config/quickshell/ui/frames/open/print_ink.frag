// Rebuild: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o print_ink.frag.qsb print_ink.frag
#version 440
// Pass 1 of the print lines effect: one texel per 18 px row of the frame's content, holding the row's last ink x.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // Number of rows, which is also the height of this texture in texels.
    float rows;
    // Height of one row in pixels.
    float row_h;
    // Size of the content picture in pixels.
    vec2 size;
};
// The picture arrives with nearest-pixel filtering (smooth: false on its ShaderEffectSource), so a sample is the one pixel it lands in.
layout(binding = 1) uniform sampler2D source;

// The row is scanned at this many columns and this many lines; a thinner stroke than the stride can slip between samples,
// which the plan pass's 3 px margin and the glyph widths cover.
const int cols = 512;
const int lines = 18;
// Premultiplied alpha above this counts as ink; the popup's own faint backdrops stay below it.
const float ink_alpha = 0.05;

void main() {
    float r = floor(qt_TexCoord0.y * rows);
    float right = -1.0;
    for (int j = 0; j < lines; j++) {
        float y = clamp(r * row_h + (float(j) + 0.5) / float(lines) * row_h, 0.0, size.y - 0.5) / size.y;
        for (int i = cols - 1; i >= 0; i--) {
            if (float(i + 1) / float(cols) * size.x <= right) break;
            if (texture(source, vec2((float(i) + 0.5) / float(cols), y)).a > ink_alpha) {
                right = float(i + 1) / float(cols) * size.x;
                break;
            }
        }
    }
    // The position in 1/16 px over two bytes; blue says whether the row has any ink at all.
    float v = floor(max(right, 0.0) * 16.0 + 0.5);
    float hi = floor(v / 256.0);
    fragColor = vec4(hi / 255.0, (v - hi * 256.0) / 255.0, right >= 0.0 ? 1.0 : 0.0, 1.0);
}
