.pragma library
.import "Corners.js" as Corners

// The open effects a style names with its open_effect token, one row per kind: file is the effect item under open/
// (empty when the kind is drawn elsewhere), ms its own length, drawer whether it plays inside a frame drawer, at_open
// whether it starts with the opening itself instead of after the popup's accent line.
// "lockon" is drawn by FrameTicks (DrawerBrackets in a drawer) and the content fade, and keeps its timing in the style's lockon_ms.
var rows = {
    lockon: { file: "", ms: 0, drawer: true, at_open: false },
    static: { file: "StaticFx.qml", ms: 150, drawer: true, at_open: true },
    dither: { file: "DitherFx.qml", ms: 340, drawer: true, at_open: false },
    sweep: { file: "SweepFx.qml", ms: 280, drawer: true, at_open: false },
    wipe: { file: "WipeFx.qml", ms: 280, drawer: true, at_open: false },
    rows: { file: "RowsFx.qml", ms: 280, drawer: true, at_open: false },
    motes: { file: "MotesFx.qml", ms: 280, drawer: true, at_open: false },
    mosaic: { file: "MosaicFx.qml", ms: 280, drawer: true, at_open: false },
    band: { file: "BandFx.qml", ms: 280, drawer: true, at_open: false },
    sync: { file: "SyncFx.qml", ms: 300, drawer: true, at_open: false },
    settle: { file: "SettleFx.qml", ms: 280, drawer: true, at_open: false },
    float: { file: "FloatFx.qml", ms: 280, drawer: true, at_open: false },
    vector: { file: "VectorFx.qml", ms: 300, drawer: true, at_open: false },
    scan: { file: "AmberFx.qml", ms: 280, drawer: true, at_open: false },
    shimmer: { file: "ShimmerFx.qml", ms: 280, drawer: true, at_open: false },
    print: { file: "PrintLinesFx.qml", ms: 290, drawer: true, at_open: false }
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
// and 1 right or bottom. `kinds` is the drawer's { start, end } (DrawerGeometry.end_kinds): a pocket end joins the side
// band in a concave corner, which a convex bracket cannot follow, so that corner gets none. The start end is the left
// or top one, the end the right or bottom one.
function free_corners(edge, kinds) {
    let corners;
    switch (edge) {
    case "top": corners = [[0, 1], [1, 1]]; break;
    case "bottom": corners = [[0, 0], [1, 0]]; break;
    case "left": corners = [[1, 0], [1, 1]]; break;
    case "right": corners = [[0, 0], [0, 1]]; break;
    default: return [];
    }
    if (!kinds) return corners;
    const along = edge === "left" || edge === "right" ? 1 : 0;
    return corners.filter(c => (c[along] === 0 ? kinds.start : kinds.end) !== "pocket");
}

// The corner cut a drawer's bracket follows: a pocket end runs flush down the side band, so its far corner is square.
function bracket_cut(corner, edge, kinds, cut) {
    return free_corners(edge, kinds).some(c => c[0] === corner[0] && c[1] === corner[1]) ? cut : 0;
}

// One drawer bracket as a polyline in a w x h frame: an arm along each side, joined by the rim's own corner. `cut` is
// the corner's size on each side, `kind` and `step` its profile as the drawer rim draws it (Corners.js; a chamfer when
// missing), `inset` how far the line sits inside the rim and `arm` how long each arm runs from where the corner ends.
// Each profile keeps `inset` between line and rim: a chamfer's diagonal moves off the cut by inset * (sqrt 2 - 1) per
// side, a round corner shrinks to a concentric arc, and a pixel stair is shifted whole, since its faces are axis-aligned.
// A corner with no cut gets a plain L.
function bracket_path(corner, w, h, cut, inset, arm, kind, step) {
    const sx = corner[0] === 0 ? 1 : -1, sy = corner[1] === 0 ? 1 : -1;
    const ox = corner[0] === 0 ? 0 : w, oy = corner[1] === 0 ? 0 : h;
    const at = p => [ox + sx * p[0], oy + sy * p[1]];
    if (!(cut > 0)) return [[inset, inset + arm], [inset, inset], [inset + arm, inset]].map(at);
    const k = Corners.valid(kind || "chamfer");
    let turn;
    if (k === "round") {
        turn = Corners.corner_points(k, Math.max(cut - inset, 0), 0, cut, cut, 270, 180);
    } else if (k === "pixel") {
        turn = Corners.corner_points(k, cut, step >= 1 ? step : 1, cut, cut, 270, 180).map(p => [p[0] + inset, p[1] + inset]);
    } else {
        const d = cut + (Math.SQRT2 - 1) * inset;
        turn = [[d, inset], [inset, d]];
    }
    // The corner runs from the horizontal side to the vertical one; the path starts on the vertical side.
    turn = turn.slice().reverse();
    const first = turn[0], last = turn[turn.length - 1];
    return [[first[0], first[1] + arm]].concat(turn, [[last[0] + arm, last[1]]]).map(at);
}
