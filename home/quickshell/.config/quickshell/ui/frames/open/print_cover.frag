// Rebuild: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o print_cover.frag.qsb print_cover.frag
#version 440
// Pass 3 of the print lines effect: the frame-coloured cover of each inked row from its wiped edge to the right, and
// the block cursor on the print head. Empty rows are left alone. Reads the plan texture of print_plan.frag.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float rows;
    float row_h;
    float progress;
    float stagger;
    float row_span;
    float fade_start;
    float cursor_w;
    float cursor_h;
    // Size of the covered area in pixels.
    vec2 size;
    // Both premultiplied.
    vec4 cover_color;
    vec4 cursor_color;
};
layout(binding = 1) uniform sampler2D plan;

float read16(vec4 t, int a, int b) {
    float lo = a == 0 ? t.r : (a == 1 ? t.g : t.b);
    float hi = b == 0 ? t.r : (b == 1 ? t.g : t.b);
    return (floor(lo * 255.0 + 0.5) * 256.0 + floor(hi * 255.0 + 0.5)) / 16.0;
}

vec4 plan_texel(float i) {
    return texture(plan, vec2(0.5, (i + 0.5) / (rows + 2.0)));
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    float r = min(floor(p.y / row_h), rows - 1.0);
    vec4 head = plan_texel(rows);
    float count = floor(head.r * 255.0 + 0.5);
    vec4 out_px = vec4(0.0);

    vec4 t = plan_texel(r);
    if (t.a > 0.5) {
        float edge = read16(t, 0, 1);
        float ord = floor(t.b * 255.0 + 0.5);
        float wiped = clamp((progress - ord / max(1.0, count - 1.0) * stagger) / row_span, 0.0, 1.0);
        // One pixel of soft edge; a finished row has no cover left.
        float c = wiped >= 1.0 ? 0.0 : (wiped <= 0.0 ? 1.0 : clamp(p.x - edge * wiped + 0.5, 0.0, 1.0));
        out_px = cover_color * c;
    }

    float fade = 1.0 - clamp((progress - fade_start) / (1.0 - fade_start), 0.0, 1.0);
    if (count > 0.5 && fade > 0.0) {
        float cx = clamp(read16(head, 1, 2), 0.0, max(0.0, size.x - cursor_w));
        float cy = read16(plan_texel(rows + 1.0), 1, 2) + 1.0;
        vec2 inside = clamp(vec2(cursor_w, cursor_h) * 0.5 - abs(p - vec2(cx, cy) - vec2(cursor_w, cursor_h) * 0.5) + 0.5, 0.0, 1.0);
        float a = inside.x * inside.y * fade;
        out_px = cursor_color * a + out_px * (1.0 - cursor_color.a * a);
    }
    fragColor = out_px * qt_Opacity;
}
