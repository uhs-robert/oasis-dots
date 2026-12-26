.pragma library
.import "Corners.js" as Corners
.import "DrawerGeometry.js" as Drawer
.import "IslandOutlines.js" as Outlines
.import "OpenEffects.js" as Effects
.import "PanelCuts.js" as Cuts

// The outline of a popup frame's fill as one closed polyline, clockwise, for every shape the frame draws: rounded
// corners with their own radii, the octagon, the slant foot, the visor, the brow visor, the chamfer and the drawer body. An open effect
// masks itself to it, so it never needs a corner property of its own per shape. Each shape calls the primitive its
// frame draws with (PanelCuts.js, Corners.js), so a frame and its outline cannot drift apart.
//
// A shape is { kind, w, h, ... } with the fields of its kind:
//   round    radii: { top_left, top_right, bottom_right, bottom_left }
//   octagon  cut, square          (PanelCuts.js `square` names the corners that touch the bar and stay whole)
//   slant    square
//   visor    top_cut, square
//   brow     unit, side, flip       (PanelCuts.js `brow`)
//   chamfer  cut, square
//   drawer   edge, kinds, corner, step, cut: the drawer body's own corners, where `cut` is the free corners' fitted size
//            (DrawerGeometry.drawer_layout radius_eff) and `kinds` the ends ({ start, end }, null when both are fillets)

// The octagon frame's diagonal is a line of its own this thick (OctagonFrame.edge); an area inside it keeps clear of it.
const OCTAGON_EDGE = 1.5;

// Drops a point that repeats the one before it, which a square corner of a cut shape leaves behind.
function clean(points) {
    return Drawer.without_repeats(points);
}

function rounded(w, h, radii, i) {
    const limit = Math.min(w, h) / 2;
    const r = v => Math.max(0, Math.min(v || 0, limit) - i);
    const tl = r(radii.top_left), tr = r(radii.top_right), br = r(radii.bottom_right), bl = r(radii.bottom_left);
    const corner = (cx, cy, k, a0, a1, x, y) => k > 0 ? Outlines.arc(cx, cy, k, a0, a1) : [[x, y]];
    return [].concat(
        corner(i + tl, i + tl, tl, 180, 270, i, i),
        corner(w - i - tr, i + tr, tr, 270, 360, w - i, i),
        corner(w - i - br, h - i - br, br, 0, 90, w - i, h - i),
        corner(i + bl, h - i - bl, bl, 90, 180, i, h - i));
}

// A positive inset is an area inside the frame's border: the diagonal keeps its own 1.5 px edge clear however deep the
// inset, as the effects' cut always did; at 0 it is the silhouette. The diagonal lies d in from the cut's own line.
function octagon(w, h, cut, sq, i) {
    const c = Math.max(0, Math.min(cut, w / 2, h / 2));
    const d = i > 0 ? OCTAGON_EDGE : 0;
    return Cuts.octagon(w, h, i, Math.max(0, c + d * Math.SQRT2 - 2 * i), sq);
}

function slant(w, h, sq, i) {
    return [[i, i], [w - i, i]].concat(Cuts.slant_foot(w, h, i, sq).reverse(), [[i, i]]);
}

function visor(w, h, top_cut, sq, i) {
    const m = Cuts.visor_metrics(w, h, top_cut);
    return Cuts.visor(w, h, i, m.k, m.t, m.y, sq);
}

function chamfer(w, h, cut, sq, i) {
    return Cuts.chamfer_box(w, h, Math.min(cut, h / 2, w / 2), i, sq);
}

// The drawer body: its far corners (the two OpenEffects.free_corners names) take the corner profile, every other corner
// is square, since it touches the bar's band or the side band of a pocket.
function drawer(shape, i) {
    const w = shape.w, h = shape.h, kind = Corners.valid(shape.corner);
    // A diagonal or a stair moves in by i * (2 - sqrt 2) on its cut, a round corner by i.
    const shrink = kind === "round" ? i : i * (2 - Math.SQRT2);
    const free = Effects.free_corners(shape.edge, shape.kinds);
    // A stair moves in by whole steps, rounded up so the smaller stair never pokes out of the frame's own.
    const want = kind === "pixel" && shape.step >= 1 ? Math.min(shape.cut, Math.ceil((shape.cut - shrink) / shape.step) * shape.step) : shape.cut - shrink;
    const fit = Corners.fit(kind, Math.min(want, (w - 2 * i) / 2, (h - 2 * i) / 2), shape.step);
    const corners = [[0, 0, 180, 270], [1, 0, 270, 360], [1, 1, 0, 90], [0, 1, 90, 180]];
    return [].concat(...corners.map(c => {
        const on = free.some(f => f[0] === c[0] && f[1] === c[1]);
        const r = on ? fit.radius : 0;
        const cx = c[0] === 0 ? i + r : w - i - r, cy = c[1] === 0 ? i + r : h - i - r;
        return Corners.corner_points(kind, r, fit.step, cx, cy, c[2], c[3]);
    }));
}

// The shape's fill outline with its box moved in by `inset` on every side, as a closed loop: [[x, y], ...], the last
// point the first. Inset 0 is the frame's silhouette.
function fill_outline(shape, inset) {
    const i = Math.max(0, Math.min(inset || 0, shape.w / 2, shape.h / 2));
    const sq = shape.square || Cuts.none;
    let loop;
    switch (shape.kind) {
    case "octagon": loop = octagon(shape.w, shape.h, shape.cut, sq, i); break;
    case "slant": loop = slant(shape.w, shape.h, sq, i); break;
    case "visor": loop = visor(shape.w, shape.h, shape.top_cut, sq, i); break;
    case "brow": loop = Cuts.brow(shape.w, shape.h, i, shape.unit, shape.side, shape.flip); break;
    case "chamfer": loop = chamfer(shape.w, shape.h, shape.cut, sq, i); break;
    case "drawer": loop = drawer(shape, i); break;
    default: loop = rounded(shape.w, shape.h, shape.radii || {}, i);
    }
    loop = clean(loop);
    return loop.length > 0 && (loop[0][0] !== loop[loop.length - 1][0] || loop[0][1] !== loop[loop.length - 1][1]) ? loop.concat([loop[0]]) : loop;
}

// The outline of the area an effect fills: the frame's, moved in by `inset`, with its origin at that area's top left.
function area_outline(shape, inset) {
    const i = Math.max(0, Math.min(inset || 0, shape.w / 2, shape.h / 2));
    return fill_outline(shape, i).map(p => [p[0] - i, p[1] - i]);
}

// Whether the loop is only the corners of its own bounding box, a plain rectangle, which needs no mask.
function is_box(points) {
    if (points.length === 0) return true;
    const xs = points.map(p => p[0]), ys = points.map(p => p[1]);
    const x0 = Math.min(...xs), x1 = Math.max(...xs), y0 = Math.min(...ys), y1 = Math.max(...ys);
    return points.every(p => (p[0] === x0 || p[0] === x1) && (p[1] === y0 || p[1] === y1));
}
