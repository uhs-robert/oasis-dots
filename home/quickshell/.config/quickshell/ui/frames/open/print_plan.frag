// Rebuild: /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o print_plan.frag.qsb print_plan.frag
#version 440
// Pass 2 of the print lines effect: the print order of the inked rows and where the cursor is. A texture one texel
// wide and rows + 2 tall. Texel r (a row): red and green are the wipe edge in 1/16 px over two bytes, blue the row's
// print order, alpha 1 for an inked row and 0 for an empty one. Texel `rows`: red the inked row count, green and blue
// the cursor x in 1/16 px. Texel `rows + 1`: green and blue the cursor y in 1/16 px.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float rows;
    float row_h;
    float progress;
    // Start spread and per-row length as fractions of the whole motion.
    float stagger;
    float row_span;
    // 1 when the panel grows upward and prints from the bottom, else 0.
    float rises;
    // Pixels past the last ink that the wipe still covers.
    float margin;
};
layout(binding = 1) uniform sampler2D ink;

// The most rows the effect plays; the host caps its row count to this.
const int max_rows = 128;

float edge_of(vec4 t) {
    return (floor(t.r * 255.0 + 0.5) * 256.0 + floor(t.g * 255.0 + 0.5)) / 16.0;
}

vec4 ink_row(int j) {
    return texture(ink, vec2(0.5, (float(j) + 0.5) / rows));
}

vec4 pack16(float v) {
    float q = floor(clamp(v, 0.0, 65535.0 / 16.0) * 16.0 + 0.5);
    float hi = floor(q / 256.0);
    return vec4(hi / 255.0, (q - hi * 256.0) / 255.0, 0.0, 0.0);
}

void main() {
    int n_rows = int(rows + 0.5);
    int i = int(floor(qt_TexCoord0.y * (rows + 2.0)));
    int count = 0;
    for (int j = 0; j < max_rows; j++) {
        if (j >= n_rows) break;
        if (ink_row(j).b > 0.5) count++;
    }
    float last = float(max(1, count - 1));
    if (i < n_rows) {
        int rank = 0;
        for (int j = 0; j < max_rows; j++) {
            if (j >= i) break;
            if (ink_row(j).b > 0.5) rank++;
        }
        vec4 t = ink_row(i);
        float ord = rises > 0.5 ? float(count - 1 - rank) : float(rank);
        vec4 e = pack16(edge_of(t) + margin);
        fragColor = t.b > 0.5 ? vec4(e.r, e.g, max(ord, 0.0) / 255.0, 1.0) : vec4(0.0);
        return;
    }
    // The cursor crosses the inked rows during the stagger; it sits between the rows with print orders lo and hi.
    float head = clamp(progress / stagger, 0.0, 1.0) * float(max(0, count - 1));
    float lo = min(float(max(0, count - 1)), floor(head));
    float hi = min(float(max(0, count - 1)), lo + 1.0);
    float k = head - lo;
    float x_lo = 0.0, x_hi = 0.0, y_lo = 0.0, y_hi = 0.0;
    int rank = 0;
    for (int j = 0; j < max_rows; j++) {
        if (j >= n_rows) break;
        vec4 t = ink_row(j);
        if (t.b < 0.5) continue;
        float ord = rises > 0.5 ? float(count - 1 - rank) : float(rank);
        rank++;
        float wiped = clamp((progress - ord / last * stagger) / row_span, 0.0, 1.0);
        float x = edge_of(t) + margin;
        if (ord == lo) { x_lo = x * wiped; y_lo = float(j) * row_h; }
        if (ord == hi) { x_hi = x * wiped; y_hi = float(j) * row_h; }
    }
    float x = x_lo + (x_hi - x_lo) * k;
    float y = y_lo + (y_hi - y_lo) * k;
    if (i == n_rows) {
        vec4 p = pack16(x);
        fragColor = vec4(min(float(count), 255.0) / 255.0, p.r, p.g, 1.0);
    } else {
        vec4 p = pack16(y);
        fragColor = vec4(0.0, p.r, p.g, 1.0);
    }
}
