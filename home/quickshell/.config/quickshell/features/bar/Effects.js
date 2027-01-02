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
