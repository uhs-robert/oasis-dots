.pragma library

// The sums behind Reticle's hourly block stacks: which window of hours shows, the scale each sub-view fills its
// stacks on, and the figure printed over a stack. Pure, so the node test can run it.

const temp = 0;
const precip = 1;
const wind = 2;
const uv = 3;
const humid = 4;
const air = 5;

const window_span = 12;

// First hour of the window. The cursor walks right across the window until it reaches the middle, then the
// window slides under it, and at the far end the window stops so the last `span` hours stay on screen.
function window_start(cursor, total, span) {
    const last_start = Math.max(0, total - span);
    return Math.max(0, Math.min(last_start, cursor - Math.floor(span / 2)));
}

// The number one stack reads for one hour row (an air row for the Air sub-view).
function value_of(sub, row) {
    if (sub === precip) return row.precip;
    if (sub === wind) return row.wind_speed;
    if (sub === uv) return row.uv_index;
    if (sub === humid) return row.humidity;
    if (sub === air) return row.aqi;
    return row.temp;
}

// The scale a sub-view fills its stacks on, over the whole forecast so a stack keeps its height while the window
// slides. precip_full is the amount (in the forecast's unit) that fills a stack.
function range_of(sub, values, precip_full) {
    if (values.length === 0) return { lo: 0, hi: 1 };
    const top = Math.max(...values);
    if (sub === precip) return { lo: 0, hi: precip_full };
    if (sub === humid) return { lo: 0, hi: 100 };
    if (sub === uv) return { lo: 0, hi: Math.max(12, top + 1) };
    if (sub === wind) return { lo: 0, hi: Math.max(10, top) };
    if (sub === air) return { lo: 0, hi: Math.max(100, top) };
    const bottom = Math.min(...values);
    const pad = Math.max(2, (top - bottom) * 0.15);
    return { lo: bottom - pad, hi: top + pad };
}

function fraction(value, range) {
    return Math.max(0, Math.min(1, (value - range.lo) / (range.hi - range.lo || 1)));
}

// The figure over a stack. Rain amount keeps two decimals under 1 so 0.07 and 0.19 stay apart.
function value_text(sub, value) {
    if (sub === precip) return value.toFixed(value < 1 ? 2 : 1);
    if (sub === uv) return value.toFixed(1);
    if (sub === humid) return Math.round(value) + "%";
    if (sub === temp) return Math.round(value) + "°";
    return String(Math.round(value));
}
