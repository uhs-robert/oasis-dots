.pragma library

// Effects the workspace looks and the directory label share, as pure functions.

// A tiling mask keeping `level` of each 16 pixels, as an ordered dither in 2px squares.
function dither_tile(level) {
    const bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
    let d = "M0 0";
    for (let i = 0; i < 16; i++)
        if (bayer[i] < level) d += "M" + (i % 4) * 2 + " " + Math.floor(i / 4) * 2 + "h2v2h-2z";
    return "data:image/svg+xml;utf8," + encodeURIComponent("<svg xmlns='http://www.w3.org/2000/svg' width='8' height='8'><path d='" + d + "' fill='#fff'/></svg>");
}

// The strength of the PS2 bloom `ms` after it starts: a swell to full at 130 ms, gone at 430.
function bloom(ms) {
    if (ms >= 430) return 0;
    return ms < 130 ? 0.3 + 0.7 * (1 - Math.pow(1 - ms / 130, 2)) : 0.5 + 0.5 * Math.cos(Math.PI * (ms - 130) / 300);
}

function out_cubic(t) {
    const u = 1 - Math.max(0, Math.min(1, t));
    return 1 - u * u * u;
}

// The Modern directory change, over its progress: the old end has faded by 0.3 and the new one starts rising at 0.2.
var crumb_rise_start = 0.2;

function crumb_out(progress) {
    return Math.max(0, 1 - progress / 0.3);
}

function crumb_in(progress) {
    return out_cubic((progress - crumb_rise_start) / 0.6);
}

// How far below its place the new end is, in half pixels.
function crumb_drop(progress) {
    return Math.round(3 * (1 - out_cubic((progress - crumb_rise_start) / 0.8)) * 2) / 2;
}

// The leading folders two drawn paths share, as a prefix of the new one. It compares what is on screen, so paths
// elided to different starts share nothing and move whole.
function shared_folders(before, after) {
    // A path that has just appeared or gone shares nothing, not even the root slash that "" would match.
    if (before === "" || after === "") return "";
    const a = before.split("/");
    const b = after.split("/");
    let n = 0;
    while (n < a.length && n < b.length && a[n] === b[n]) n++;
    if (n === 0) return "";
    return b.slice(0, n).join("/") + (n < b.length ? "/" : "");
}
