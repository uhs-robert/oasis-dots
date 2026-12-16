// Rebuild: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o sync.frag.qsb sync.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    // Top edge of the rolling bar and its height, in pixels along the roll.
    float bar_y;
    float bar_h;
    // Peak sideways tear in pixels, and the phase that makes the tear crawl.
    float amp;
    float phase;
    // 1 when the roll runs upward: the whole bar is mirrored top to bottom.
    float flip;
    // Size of the covered rectangle in pixels; never below 1.
    vec2 size;
};
layout(binding = 1) uniform sampler2D source;

const float PI = 3.14159265;
const float STRIP = 3.0;
const float GAP = 6.0;

void main() {
    float py = qt_TexCoord0.y * size.y;
    if (flip > 0.5) py = size.y - py;
    vec4 px = vec4(0.0);
    if (py < bar_y) {
        // Behind the bar the picture is settled.
        px = texture(source, qt_TexCoord0);
    } else if (py < bar_y + bar_h - GAP) {
        // In the bar the picture is torn sideways in 3 px strips, by a sine that peaks mid-bar, and over-bright.
        float env = sin((py - bar_y) / bar_h * PI);
        float dx = floor(sin(floor(py / STRIP) * STRIP * 0.21 + phase) * amp * env + 0.5);
        float x = qt_TexCoord0.x * size.x - dx;
        if (x >= 0.0 && x < size.x) {
            px = texture(source, vec2(x / size.x, qt_TexCoord0.y));
            // Premultiplied, so brighten the colour and keep it at or below its alpha.
            px.rgb = min(px.rgb * (1.0 + 0.7 * env), vec3(px.a));
        }
    }
    // Ahead of the bar, and in its blanking gap, nothing shows: the frame behind stays dark.
    fragColor = px * qt_Opacity;
}
