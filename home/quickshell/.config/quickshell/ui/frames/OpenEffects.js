.pragma library

// The open effects a style names with its open_effect token, one row per kind: file is the effect item under open/
// (empty when the kind is drawn elsewhere), ms its own length, drawer whether it plays inside a frame drawer, at_open
// whether it starts with the opening itself instead of after the popup's accent line.
// "lockon" is drawn by FrameTicks (DrawerBrackets in a drawer) and the content fade, and keeps its timing in the style's lockon_ms.
var rows = {
    lockon: { file: "", ms: 0, drawer: true, at_open: false },
    static: { file: "StaticFx.qml", ms: 150, drawer: true, at_open: true },
    dither: { file: "DitherFx.qml", ms: 340, drawer: true, at_open: false },
    sweep: { file: "SweepFx.qml", ms: 280, drawer: true, at_open: false }
};

function row_of(kind, registry) {
    const table = registry || rows;
    return Object.prototype.hasOwnProperty.call(table, kind) ? table[kind] : null;
}

function known(kind, registry) {
    return row_of(kind, registry) !== null;
}

function drawer_ok(kind, registry) {
    const row = row_of(kind, registry);
    return row !== null && row.drawer === true;
}

function at_open(kind, registry) {
    const row = row_of(kind, registry);
    return row !== null && row.at_open === true;
}

function file_of(kind, registry) {
    const row = row_of(kind, registry);
    return row === null ? "" : row.file;
}

// Milliseconds before the surface's animation scale; the lockon kind reads the style's own.
function ms_of(kind, st, registry) {
    const row = row_of(kind, registry);
    if (row === null) return 0;
    return kind === "lockon" ? st.lockon_ms : row.ms;
}

// The frame corners a drawer's lock-on brackets sit on: the two far from the bar, which are the only free ones.
// The drawer grows toward them, so the brackets ride the growing edge. Each is [x_side, y_side] with 0 left or top
// and 1 right or bottom.
function free_corners(edge) {
    switch (edge) {
    case "top": return [[0, 1], [1, 1]];
    case "bottom": return [[0, 0], [1, 0]];
    case "left": return [[1, 0], [1, 1]];
    case "right": return [[0, 0], [0, 1]];
    default: return [];
    }
}

// One drawer bracket as a polyline in a w x h frame: an arm along each side, joined by a diagonal that follows the
// corner's cut. `cut` is the cut's size on each side, `inset` how far the line sits inside the rim and `arm` how long
// each arm runs from where the diagonal ends. The diagonal is moved off the cut by inset * (sqrt 2 - 1) per side so it
// stays `inset` away from it perpendicular; a corner with no cut gets a plain L.
function bracket_path(corner, w, h, cut, inset, arm) {
    const sx = corner[0] === 0 ? 1 : -1, sy = corner[1] === 0 ? 1 : -1;
    const ox = corner[0] === 0 ? 0 : w, oy = corner[1] === 0 ? 0 : h;
    const k = cut > 0 ? cut + (Math.SQRT2 - 1) * inset : inset;
    const at = (u, v) => [ox + sx * u, oy + sy * v];
    if (!(cut > 0)) return [at(inset, inset + arm), at(inset, inset), at(inset + arm, inset)];
    return [at(inset, k + arm), at(inset, k), at(k, inset), at(k + arm, inset)];
}
