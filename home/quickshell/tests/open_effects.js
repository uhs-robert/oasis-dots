// Checks the open-effect registry (ui/frames/OpenEffects.js) and its wiring: every Style.open_effects choice has a
// row, a label and an effect file, the Settings row sits after Tray layout, and frame_lockon is gone.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const root = path.join(__dirname, "../.config/quickshell");
const read = rel => fs.readFileSync(path.join(root, rel), "utf8");
const strip = rel => read(rel).replace(/^\.(pragma|import).*$/gm, "");
const outlines = vm.createContext({});
vm.runInContext(strip("ui/frames/IslandOutlines.js"), outlines);
const corners = vm.createContext({ Outlines: outlines });
vm.runInContext(strip("ui/frames/Corners.js"), corners);
const O = vm.createContext({ Corners: corners });
vm.runInContext(strip("ui/frames/OpenEffects.js") + "\nthis.rows = rows;", O);
const bands = vm.createContext({ Outlines: outlines });
vm.runInContext(strip("ui/frames/BandGeometry.js"), bands);
const drawer = vm.createContext({ Outlines: outlines, Band: bands, Corners: corners });
vm.runInContext(strip("ui/frames/DrawerGeometry.js"), drawer);
const cuts = vm.createContext({});
vm.runInContext(strip("ui/frames/PanelCuts.js"), cuts);
const F = vm.createContext({ Corners: corners, Drawer: drawer, Outlines: outlines, Effects: O, Cuts: cuts });
vm.runInContext(strip("ui/frames/FrameOutline.js"), F);
const style = read("theme/Style.qml");
const cases = [];
const t = (name, fn) => cases.push([name, fn]);

// The effects that mask to the frame's outline through CornerMask (PR 2 moves the rest).
const MASKED = ["AmberFx.qml", "BandFx.qml", "MosaicFx.qml", "MotesFx.qml", "PrintLinesFx.qml", "RowsFx.qml", "StaticFx.qml", "SweepFx.qml", "WipeFx.qml"];
// Effects that mask to the outline but still read some host properties for the lines or border they draw.
const MASKED_KEEPING = { "ShimmerFx.qml": [], "VectorFx.qml": ["edge_outline"], "FloatFx.qml": ["border_width", "border_outline"] };
const choices = JSON.parse(style.match(/readonly property var open_effects: (\[[^\]]*\])/)[1]);

t("every choice but None has a registry row, a label and a file that exists", () => {
  const labels = style.match(/open_effect: (\{[^}]*\})/)[1];
  assert.strictEqual(choices[0], "", "None comes first");
  for (const kind of choices.slice(1)) {
    assert.ok(O.known(kind), kind + " has a row");
    assert.match(labels, new RegExp("\\b" + kind + ":"), kind + " has a label");
    const file = O.file_of(kind);
    if (file !== "") assert.ok(fs.existsSync(path.join(root, "ui/frames/open", file)), file + " exists");
    if (kind !== "lockon") assert.ok(O.ms_of(kind, {}) > 0 && Number.isInteger(O.ms_of(kind, {})), kind + " has its own length");
  }
  for (const kind of Object.keys(O.rows)) assert.ok(choices.includes(kind), kind + " is a Settings choice");
});

t("lock-on plays in drawers and reads the style's own timing", () => {
  assert.strictEqual(O.drawer_ok("lockon"), true);
  assert.strictEqual(O.ms_of("lockon", { lockon_ms: 520 }), 520);
  assert.strictEqual(O.drawer_ok("nope"), false);
  assert.strictEqual(O.known(""), false);
  assert.strictEqual(O.ms_of("", { lockon_ms: 520 }), 0);
});

t("the drawer brackets sit on the two corners far from the bar", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.free_corners("top"))), [[0, 1], [1, 1]]);
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.free_corners("bottom"))), [[0, 0], [1, 0]]);
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.free_corners("left"))), [[1, 0], [1, 1]]);
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.free_corners("right"))), [[0, 0], [0, 1]]);
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.free_corners(""))), []);
});

t("a drawer brackets both far corners, and a pocket end's is square", () => {
  const cuts = kinds => O.free_corners("top").map(c => O.bracket_cut(c, "top", kinds, 12));
  assert.deepStrictEqual(JSON.parse(JSON.stringify(cuts({ start: "fillet", end: "fillet" }))), [12, 12]);
  assert.deepStrictEqual(JSON.parse(JSON.stringify(cuts({ start: "pocket", end: "fillet" }))), [0, 12]);
  assert.deepStrictEqual(JSON.parse(JSON.stringify(cuts({ start: "fillet", end: "pocket" }))), [12, 0]);
});

t("a pocket end's far corner is not a free one, a fillet end's is", () => {
  const plain = v => JSON.parse(JSON.stringify(v));
  const fillets = { start: "fillet", end: "fillet" };
  assert.deepStrictEqual(plain(O.free_corners("top", fillets)), plain(O.free_corners("top")));
  // A top-left which-key drawer pockets at the left end, so only the right corner is left.
  assert.deepStrictEqual(plain(O.free_corners("top", { start: "pocket", end: "fillet" })), [[1, 1]]);
  assert.deepStrictEqual(plain(O.free_corners("bottom", { start: "fillet", end: "pocket" })), [[0, 0]]);
  // On a side bar the start end is the top one.
  assert.deepStrictEqual(plain(O.free_corners("left", { start: "pocket", end: "fillet" })), [[1, 1]]);
  assert.deepStrictEqual(plain(O.free_corners("right", { start: "fillet", end: "pocket" })), [[0, 0]]);
  assert.deepStrictEqual(plain(O.free_corners("top", { start: "pocket", end: "pocket" })), []);
});

t("a drawer bracket follows the cut, 3 px inside, its arms starting where the cut ends", () => {
  const near = (got, want) => got.forEach((p, i) => { assert.ok(Math.abs(p[0] - want[i][0]) < 1e-9 && Math.abs(p[1] - want[i][1]) < 1e-9, JSON.stringify(got)); });
  const k = 10 + (Math.SQRT2 - 1) * 3;
  near(O.bracket_path([0, 0], 200, 100, 10, 3, 11), [[3, k + 11], [3, k], [k, 3], [k + 11, 3]]);
  // The bottom right corner mirrors both sides.
  near(O.bracket_path([1, 1], 200, 100, 10, 3, 11), [[197, 100 - k - 11], [197, 100 - k], [200 - k, 97], [200 - k - 11, 97]]);
  // No cut: a plain L.
  near(O.bracket_path([0, 0], 200, 100, 0, 3, 11), [[3, 14], [3, 3], [14, 3]]);
});

t("a drawer bracket follows the rim's corner profile, 3 px inside", () => {
  const plain = v => JSON.parse(JSON.stringify(v));
  const round = plain(O.bracket_path([0, 0], 200, 100, 12, 3, 11, "round", 0));
  assert.deepStrictEqual(round[0], [3, 12 + 11]);
  assert.deepStrictEqual(round[round.length - 1], [12 + 11, 3]);
  assert.ok(round.length > 4, "an arc, not a diagonal");
  for (const p of round.slice(1, -1)) assert.ok(Math.abs(Math.hypot(p[0] - 12, p[1] - 12) - 9) < 1e-9, "concentric with the rim, 3 px in");
  const stair = plain(O.bracket_path([0, 0], 200, 100, 12, 3, 11, "pixel", 4));
  assert.ok(stair.length > 4);
  for (const p of stair.slice(1, -1)) assert.ok(p[0] >= 3 && p[1] >= 3 && p[0] <= 15 && p[1] <= 15, JSON.stringify(stair));
  for (let i = 1; i + 2 < stair.length; i++) assert.ok(stair[i][0] === stair[i + 1][0] || stair[i][1] === stair[i + 1][1], "axis-aligned stairs");
  assert.deepStrictEqual(plain(O.bracket_path([0, 0], 200, 100, 12, 3, 11, "chamfer", 0)), plain(O.bracket_path([0, 0], 200, 100, 12, 3, 11)));
});

t("a pixel corner with a step of 0, NaN or undefined still ends, with a finite stair", () => {
  for (const step of [0, undefined, NaN, -3, Infinity]) {
    const pts = corners.corner_points("pixel", 12, step, 12, 12, 270, 180);
    assert.ok(pts.length >= 3 && pts.length <= 2 * 12 + 2, "corner_points, step " + step + ": " + pts.length);
    const br = O.bracket_path([0, 0], 200, 100, 12, 3, 11, "pixel", step);
    assert.ok(br.length >= 4 && br.length < 100 && br.flat().every(Number.isFinite), "bracket_path, step " + step);
  }
});

t("every StyledFrame host hands it the drawer's shape", () => {
  for (const rel of ["features/popups/WhichKey.qml", "features/popups/frames/Popup.qml", "features/osd/Osd.qml"]) {
    assert.match(read(rel), /drawer_shape: (scaffold\.shape|drawer_loader\.item)\n/, rel);
  }
});

t("the drawer brackets stay at rest, inside the drawer's frame", () => {
  const brackets = read("ui/frames/DrawerBrackets.qml");
  assert.match(brackets, /visible: root\.st\.frame_ticks === "brackets" && root\.line_color\.a > 0\n/);
  assert.match(brackets, /strokeWidth: 1\.5/);
  const frame = read("features/popups/frames/StyledFrame.qml");
  assert.match(frame, /DrawerBrackets \{(?:(?!visible)[^}])*edge: root\.drawer_edge[^}]*lockon: root\.lockon/, "no visible binding of its own: it would override the item's rule");
  assert.ok(frame.indexOf("DrawerBrackets {") < frame.indexOf("OpenFx {"), "under the effect host");
});

t("a registry passed in adds a kind without touching the shipped rows", () => {
  const extra = Object.assign({}, O.rows, { probe: { file: "ProbeFx.qml", ms: 200, drawer: true } });
  assert.ok(O.drawer_ok("probe", extra));
  assert.strictEqual(O.ms_of("probe", {}, extra), 200);
  assert.strictEqual(O.known("probe"), false);
  assert.strictEqual(O.known("constructor"), false, "no prototype keys");
});

t("the Open effect row follows Tray layout in the schema, settings_for and the Skins group", () => {
  const rows = style.split("\n").filter(l => /out\.push\(\{ key: "/.test(l)).map(l => l.match(/key: "(\w+)"/)[1]);
  assert.strictEqual(rows[rows.indexOf("tray_layout") + 1], "open_effect");
  const section = read("features/settings/sections/ThemeOptionsSection.qml");
  assert.match(section, /"tray_layout", "open_effect", "keeptabs_layout"/);
  assert.match(section, /\n\s+open_effect: "/, "a note");
  assert.match(read("theme/StyleSchema.js"), /tok\("open_effect", "string", ""/);
});

t("Reticle sets lock-on and frame_lockon is gone", () => {
  assert.match(read("styles/reticle/tokens.js"), /open_effect: "lockon"/);
  const walk = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]);
  const left = walk(root).concat(walk(__dirname)).filter(f => /\.(qml|js|py)$/.test(f) && f !== __filename && fs.readFileSync(f, "utf8").includes("frame_lockon"));
  assert.deepStrictEqual(left, []);
});

t("the host is the last child of the frame and sits inside its clip, margin 0 in a drawer", () => {
  const frame = read("features/popups/frames/StyledFrame.qml");
  assert.match(frame, /OpenFx \{\s*anchors\.fill: parent\s*anchors\.margins: root\.drawer \? 0 : root\.st\.frame_border_width[\s\S]*?\n    \}\n\}\s*$/);
  const host = read("ui/frames/OpenFx.qml");
  assert.match(host, /active: root\.running && root\.visible && root\.file !== ""/, "inactive at rest, hidden or without a file");
});

t("the static is registered with its own length, drawer play and start time", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.static)), { file: "StaticFx.qml", ms: 150, drawer: true, at_open: true });
  assert.strictEqual(O.at_open("static"), true);
  assert.strictEqual(O.at_open("lockon"), false);
  assert.strictEqual(O.at_open("nope"), false);
  assert.match(style, /open_effect: \{[^}]*static: "Static"/);
});

t("the dither is registered with its own length, drawer play and start time", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.dither)), { file: "DitherFx.qml", ms: 340, drawer: true, at_open: false });
  assert.strictEqual(O.at_open("dither"), false);
  assert.match(style, /open_effect: \{[^}]*dither: "Dither reveal"/);
});

t("GoldenEye sets static, PS1 sets dither and open_fx is gone", () => {
  assert.match(read("styles/ps1/tokens.js"), /open_effect: "dither"/);
  assert.match(read("styles/goldeneye/tokens.js"), /open_effect: "static"/);
  const walk = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]);
  const left = walk(root).concat(walk(__dirname)).filter(f => /\.(qml|js|py)$/.test(f) && f !== __filename && /\bopen_fx\b/.test(fs.readFileSync(f, "utf8")));
  assert.deepStrictEqual(left, []);
  assert.doesNotMatch(read("ui/frames/OpenFx.qml"), /qs-path: optional/, "the open/ folder holds effect files now");
});

t("the static effect covers the panel's inner screen, and the host hands effects the content layer", () => {
  assert.match(read("features/popups/frames/StyledFrame.qml"), /source_item: root\.content_view/);
  assert.match(read("ui/frames/OpenFx.qml"), /property: "source_item"/);
  const burst = read("ui/frames/open/StaticFx.qml");
  assert.match(burst, /anchors\.margins: root\.inset/);
  assert.doesNotMatch(burst, /Animation|Timer/);
  // The popup and the which-key hand the host the offsets their own overlay had.
  assert.match(read("features/popups/frames/Popup.qml"), /open_inset: root\.st\.inset_pad \+ root\.st\.lcd_margin/);
  assert.match(read("features/popups/WhichKey.qml"), /open_inset: 5/);
});

t("the dither effect reveals the cropped content layer through a Bayer threshold, with no clock of its own", () => {
  const fx = read("ui/frames/open/DitherFx.qml");
  assert.match(fx, /sourceRect: root\.crop/, "the picture is cropped to the effect's rectangle");
  assert.match(fx, /root\.progress \* 17/, "the threshold runs past the 16 ranks");
  assert.match(fx, /property real cell: 3/);
  assert.doesNotMatch(fx, /Animation|Timer/);
  const frag = read("ui/frames/open/dither.frag");
  assert.match(frag, /bayer\[16\]/);
  assert.match(frag, /level - lean >= bayer\[idx\]/);
  assert.ok(fs.existsSync(path.join(root, "ui/frames/open/dither.frag.qsb")));
});

t("every effect file declares the host's whole property contract, so no binding hits a missing property", () => {
  for (const file of fs.readdirSync(path.join(root, "ui/frames/open")).filter(f => f.endsWith(".qml") && f !== "CornerMask.qml")) {
    const src = read("ui/frames/open/" + file);
    for (const prop of ["progress", "st", "inset", "source_item", "rises"]) assert.match(src, new RegExp("property \\w+ " + prop + "\\b"), file + " declares " + prop);
    // An effect on the shared outline mask takes the frame's outline; the others still take the corner radii.
    const props = /property var frame_outline\b/.test(src) ? ["frame_outline"] : ["top_left_radius", "top_right_radius", "bottom_left_radius", "bottom_right_radius"];
    for (const prop of props) assert.match(src, new RegExp("property \\w+ " + prop + "\\b"), file + " declares " + prop);
  }
});

t("the host imports open/ so the effects can name CornerMask", () => {
  assert.match(read("ui/frames/OpenFx.qml"), /^import "open"$/m);
  for (const file of [...MASKED, ...Object.keys(MASKED_KEEPING)]) assert.match(read("ui/frames/open/" + file), /CornerMask \{/, file + " uses CornerMask");
});

t("each masked effect forwards the frame's outline to CornerMask and keeps no corner settings of its own", () => {
  for (const file of MASKED) {
    const fx = read("ui/frames/open/" + file);
    assert.match(fx, /^\s+outline: root\.frame_outline$/m, file + " forwards frame_outline to CornerMask");
    for (const gone of ["top_left_radius", "cut", "square", "slant_frame"]) assert.doesNotMatch(fx, new RegExp("property \\w+ " + gone + "\\b"), file + " has no " + gone);
  }
});

t("shimmer, vector and float mask to the frame's outline and keep only the properties their own drawing needs", () => {
  for (const [file, keep] of Object.entries(MASKED_KEEPING)) {
    const fx = read("ui/frames/open/" + file);
    assert.match(fx, /^\s+outline: root\.frame_outline$/m, file + " forwards frame_outline to CornerMask");
    assert.match(fx, /property var frame_outline\b/, file + " declares frame_outline");
    assert.doesNotMatch(fx, /slant_frame/, file + " has no slant_frame");
    for (const gone of ["top_left_radius", "cut", "square", "border_width", "edge_outline", "border_outline"].filter(p => !keep.includes(p))) assert.doesNotMatch(fx, new RegExp("property \\w+ " + gone + "\\b"), file + " has no " + gone);
    for (const kept of keep) assert.match(fx, new RegExp("property \\w+ " + kept + "\\b"), file + " keeps " + kept);
  }
  assert.doesNotMatch(read("ui/frames/open/VectorFx.qml"), /band_polygon|cut_on/, "the cover is not drawn from the cut");
  assert.doesNotMatch(read("ui/frames/open/ShimmerFx.qml"), /Shape\b|Cuts\./, "shimmer draws no Shape of its own");
  assert.doesNotMatch(read("ui/frames/OpenFx.qml"), /slant_frame/, "the host no longer passes slant_frame");
  assert.doesNotMatch(read("features/popups/frames/StyledFrame.qml"), /slant_frame: /, "the frame no longer passes slant_frame");
});

t("the host binds each corner radius to the effect, and the frame passes the four inner radii less the same step as the inset", () => {
  const host = read("ui/frames/OpenFx.qml");
  const frame = read("features/popups/frames/StyledFrame.qml");
  for (const c of ["top_left", "top_right", "bottom_left", "bottom_right"]) {
    assert.match(host, new RegExp('property: "' + c + '_radius"; value: root\\.' + c + "_radius"), "the host binds " + c);
    assert.match(frame, new RegExp(c + "_radius: Math\\.max\\(0, root\\.inner_" + c + "_radius - step\\)"), "the frame passes " + c);
  }
  assert.match(frame, /inset: step/);
  for (const gone of ["cut", "square"]) assert.doesNotMatch(host, new RegExp('property: "' + gone + '"'), "the host no longer binds " + gone);
  assert.doesNotMatch(frame.slice(frame.indexOf("OpenFx {")), /frame_cut|\n\s+square: root\.square\n/, "the frame no longer passes a cut or square corners to the host");
  assert.match(host, /property: "border_outline"[^\n]*hasOwnProperty\("border_outline"\)/);
  assert.match(host, /property: "edge_outline"[^\n]*hasOwnProperty\("edge_outline"\)/);
  assert.doesNotMatch(frame, /Math\.max\(root\.inner_top_left_radius/, "no uniform max radius");
  // The edge outline a trace follows, 1 px inside the host's edge: a round drawer corner stays round and a deep inset keeps its chamfer.
  const drawer_shape = corner => ({ kind: "drawer", w: 354, h: 500, edge: "top", kinds: null, corner, step: 3, cut: 14 });
  assert.ok(F.area_outline(drawer_shape("round"), 1).length > F.area_outline(drawer_shape("chamfer"), 1).length * 2, "a round drawer corner traces as an arc, not a chamfer");
  const oct = { kind: "octagon", w: 354, h: 500, cut: 6, square: { top_left: false, top_right: false, bottom_right: false, bottom_left: false } };
  assert.ok(F.area_outline(oct, 13).length <= 6, "the area outline of a deep inset is a plain box");
  assert.ok(F.area_outline(oct, 2).length > 6, "the edge outline at the host's edge keeps the chamfer");
});

t("the vector trace is the edge outline rotated to start at the bar-side centre, never mirrored", () => {
  const src = read("ui/frames/open/VectorFx.qml");
  const body = src.slice(src.indexOf("function trace_loop"), src.indexOf("// The first fraction f"));
  const make = (edge_outline, rises) => new Function("root", body + "; return trace_loop;")({ edge_outline, rises });
  const on_outline = (pt, loop) => loop.slice(1).some((b, i) => {
    const a = loop[i], len2 = (b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2;
    const q = len2 === 0 ? 0 : Math.max(0, Math.min(1, ((pt[0] - a[0]) * (b[0] - a[0]) + (pt[1] - a[1]) * (b[1] - a[1])) / len2));
    return Math.hypot(pt[0] - (a[0] + (b[0] - a[0]) * q), pt[1] - (a[1] + (b[1] - a[1]) * q)) < 1e-6;
  });
  // Unequal ends: the bar side (top for a drop, bottom for a rise) is square, the far side cut.
  const sq = (top, bottom) => ({ top_left: top, top_right: top, bottom_right: bottom, bottom_left: bottom });
  for (const [rises, square] of [[false, sq(true, false)], [true, sq(false, true)]]) {
    const edge = plain(F.area_outline({ kind: "octagon", w: 354, h: 500, cut: 20, square }, 2)).map(p => [p[0] + 1, p[1] + 1]);
    const loop = make(edge, rises)(354 + 2, 500 + 2);
    const ys = edge.map(p => p[1]);
    assert.strictEqual(loop[0][1], rises ? Math.max(...ys) : Math.min(...ys), "rises " + rises + ": starts at the bar-side edge");
    assert.deepStrictEqual(loop[0], loop[loop.length - 1], "closed");
    for (const pt of loop) assert.ok(on_outline(pt, edge), "rises " + rises + ": " + pt + " lies on the edge outline");
  }
});

t("the sweep falls back to the accent when the border colour is transparent", () => {
  const fx = read("ui/frames/open/SweepFx.qml");
  assert.match(fx, /frame_border_color\.a > 0/);
  assert.match(fx, /accent_color/);
});

t("the sweep is registered after the accent line, plays in drawers, and FF7 sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.sweep)), { file: "SweepFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*sweep: "Light sweep"/);
  assert.match(read("styles/ff7/tokens.js"), /open_effect: "sweep"/);
  const fx = read("ui/frames/open/SweepFx.qml");
  assert.match(read("ui/frames/open/CornerMask.qml"), /clip: true/);
  assert.match(fx, /root\.st\.frame_border_color/, "the band takes FF7's rim colour, not a fixed one");
  assert.doesNotMatch(fx, /\bShaderEffect\b|Animation|Timer/);
  assert.match(read("ui/frames/open/CornerMask.qml"), /hideSource: root\.masked/, "a hidden source item is not drawn, so the mask reads the band through hideSource");
});

t("the wipe is registered after the accent line, plays in drawers, follows the rise, and Game Boy sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.wipe)), { file: "WipeFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*wipe: "Scanline wipe"/);
  assert.match(read("styles/gameboy/tokens.js"), /open_effect: "wipe"/);
  const fx = read("ui/frames/open/WipeFx.qml");
  assert.match(fx, /root\.rises/, "the line runs up for a panel that rises");
  assert.match(fx, /root\.st\.shade_2/);
  assert.doesNotMatch(fx, /ShaderEffect|Animation|Timer/);
  assert.match(read("features/popups/frames/Popup.qml"), /open_rises: root\.frame_rises/);
  const wk = read("features/popups/WhichKey.qml");
  assert.match(wk, /open_rises: root\.at_bottom/);
  assert.match(wk, /at_bottom: root\.drawer \? root\.from_bottom : root\.position\.startsWith\("bottom"\)/, "floating which-key rises from the same position the anchors use");
});

t("the rows effect is registered after the accent line, plays in drawers, follows the rise, and NES sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.rows)), { file: "RowsFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*rows: "Dialog rows"/);
  assert.match(read("styles/nes/tokens.js"), /open_effect: "rows"/);
  const fx = read("ui/frames/open/RowsFx.qml");
  assert.match(fx, /root\.rises/, "the cover keeps the top and the bar runs up for a panel that rises");
  assert.match(fx, /root\.st\.text_strong/);
  assert.doesNotMatch(fx, /ShaderEffect|Animation|Timer/);
  assert.doesNotMatch(fx, /chord/, "the mask cuts the bar's ends, so the effect needs no corner maths");
});

t("the motes kind is registered after the accent line, plays in drawers, and PS2 sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.motes)), { file: "MotesFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*motes: "Blue motes"/);
  assert.match(read("styles/ps2/tokens.js"), /open_effect: "motes"/);
  const fx = read("ui/frames/open/MotesFx.qml");
  assert.match(fx, /Repeater/);
  assert.match(fx, /gradient: Gradient/);
  assert.doesNotMatch(fx, /ShaderEffect|Animation|Timer/);
});

t("the mosaic kind is registered after the accent line, plays in drawers, and SNES sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.mosaic)), { file: "MosaicFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*mosaic: "Mosaic tiles"/);
  assert.match(read("styles/snes/tokens.js"), /open_effect: "mosaic"/);
  const fx = read("ui/frames/open/MosaicFx.qml");
  assert.match(fx, /Repeater/);
  assert.match(fx, /max_tiles: 220/);
  assert.doesNotMatch(fx, /ShaderEffect|Animation|Timer|sqrt\([^)]*-/);
});

t("the band kind is registered after the accent line, plays in drawers, follows the rise, and Metroid sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.band)), { file: "BandFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*band: "Visor band"/);
  assert.match(read("styles/metroid/tokens.js"), /open_effect: "band"/);
  const fx = read("ui/frames/open/BandFx.qml");
  assert.match(fx, /root\.rises/, "the band runs up for a panel that rises");
  assert.match(fx, /Math\.max\(1, area\.height\)/, "every division has a divisor of at least 1");
  assert.doesNotMatch(fx, /ShaderEffect|Animation|Timer|sqrt/);
});

t("the sync kind is registered after the accent line, plays in drawers, and CRT sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.sync)), { file: "SyncFx.qml", ms: 300, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*sync: "Rolling sync"/);
  assert.match(read("styles/crt/tokens.js"), /open_effect: "sync"/);
  const fx = read("ui/frames/open/SyncFx.qml");
  assert.match(fx, /sourceRect: root\.crop/);
  assert.match(fx, /Math\.max\(1, area\.height\)/);
  assert.doesNotMatch(fx, /Animation|Timer/);
  const frag = read("ui/frames/open/sync.frag");
  assert.match(frag, /flip > 0\.5/);
  assert.ok(fs.existsSync(path.join(root, "ui/frames/open/sync.frag.qsb")));
});

t("the settle kind is registered after the accent line, plays in drawers, and Modern sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.settle)), { file: "SettleFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*settle: "Scale and blur settle"/);
  assert.match(read("styles/modern/tokens.js"), /open_effect: "settle"/);
  const fx = read("ui/frames/open/SettleFx.qml");
  assert.match(fx, /MultiEffect/);
  assert.doesNotMatch(fx, /fragmentShader|Animation|Timer/);
});

t("the float kind is registered after the accent line, plays in drawers, and Neovim sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.float)), { file: "FloatFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*float: "Float open"/);
  assert.match(read("styles/neovim/tokens.js"), /open_effect: "float"/);
  const fx = read("ui/frames/open/FloatFx.qml");
  assert.match(fx, /Repeater/);
  assert.match(fx, /CornerMask/);
  assert.doesNotMatch(fx, /ShaderEffect|Animation|Timer|sqrt|\.r\b/);
});

t("every OpenFx Binding outside the core list is guarded for effects that do not declare the property", () => {
  const core = ["progress", "st", "inset", "rises", "source_item"];
  const host = read("ui/frames/OpenFx.qml");
  const rows = host.split("\n").filter(l => /^\s*Binding \{/.test(l));
  assert.ok(rows.length >= core.length);
  for (const row of rows) {
    const prop = row.match(/property: "(\w+)"/)[1];
    if (core.includes(prop)) continue;
    assert.match(row, new RegExp('root\\.item\\.hasOwnProperty\\("' + prop + '"\\)'), "Binding for " + prop + " needs a hasOwnProperty guard");
  }
});

t("the vector kind is registered after the accent line, plays in drawers, and TIE sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.vector)), { file: "VectorFx.qml", ms: 300, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*vector: "Vector draw"/);
  assert.match(read("styles/tie/tokens.js"), /open_effect: "vector"/);
  const fx = read("ui/frames/open/VectorFx.qml");
  assert.match(fx, /CornerMask/);
  assert.match(fx, /root\.rises/);
  assert.doesNotMatch(fx, /ShaderEffect|Animation|Timer|Canvas/);
});

t("the scan kind is registered after the accent line, plays in drawers, and Half-Life sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.scan)), { file: "AmberFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*scan: "Amber scan"/);
  assert.match(read("styles/halflife/tokens.js"), /open_effect: "scan"/);
  const fx = read("ui/frames/open/AmberFx.qml");
  assert.match(fx, /gradient: Gradient/);
  assert.match(fx, /CornerMask/);
  assert.match(read("ui/frames/open/CornerMask.qml"), /maskSource: shape_source/, "the layers are masked to the corner radii");
  assert.doesNotMatch(fx, /ShaderEffect\b|Animation|Timer|Repeater/);
});

t("the shimmer kind is registered after the accent line, plays in drawers, and Oasis sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.shimmer)), { file: "ShimmerFx.qml", ms: 280, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*shimmer: "Heat shimmer"/);
  assert.match(read("styles/oasis/tokens.js"), /open_effect: "shimmer"/);
  const fx = read("ui/frames/open/ShimmerFx.qml");
  assert.match(fx, /shimmer\.frag\.qsb/);
  assert.match(fx, /CornerMask/);
  assert.doesNotMatch(fx, /Animation|Timer/);
});

t("the print kind is registered after the accent line, plays in drawers, and terminal sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.print)), { file: "PrintLinesFx.qml", ms: 290, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*print: "Print lines"/);
  assert.match(read("styles/terminal/tokens.js"), /open_effect: "print"/);
  const fx = read("ui/frames/open/PrintLinesFx.qml");
  assert.match(fx, /CornerMask/);
  assert.match(read("ui/frames/open/CornerMask.qml"), /PathPolyline \{ path: root\.masked \? root\.outline\.map/, "the mask is the outline polyline");
  assert.match(read("ui/frames/open/CornerMask.qml"), /maskSource: shape_source/, "the rows are masked to the corner radii");
  assert.match(fx, /root\.rises/);
  assert.doesNotMatch(fx, /Repeater|Animation|Timer|Canvas/);
  for (const shader of ["print_ink", "print_plan", "print_cover"]) {
    assert.match(fx, new RegExp(shader + "\\.frag\\.qsb"), "the effect loads " + shader);
    assert.ok(fs.existsSync(path.join(root, "ui/frames/open", shader + ".frag.qsb")), shader + " is built");
  }
});

// A JS twin of print_plan.frag and print_cover.frag: which rows get covered, in what order and how far each has wiped.
// `ink` holds each row's last ink x in px, or -1 for a row with no ink.
const print_motion = { stagger: 150 / 290, row_span: 110 / 290, margin: 3 };
function print_plan(ink, progress, rises, row_h) {
  const inked = ink.map((x, row) => ({ row, x })).filter(r => r.x >= 0);
  const n = inked.length;
  const last = Math.max(1, n - 1);
  const clamp01 = v => Math.max(0, Math.min(1, v));
  inked.forEach((r, rank) => {
    r.order = rises ? n - 1 - rank : rank;
    r.edge = r.x + print_motion.margin;
    r.wiped = clamp01((progress - r.order / last * print_motion.stagger) / print_motion.row_span);
    r.covered_from = r.wiped >= 1 ? Infinity : r.edge * r.wiped;
  });
  const head = clamp01(progress / print_motion.stagger) * Math.max(0, n - 1);
  const lo = Math.min(Math.max(0, n - 1), Math.floor(head));
  const hi = Math.min(Math.max(0, n - 1), lo + 1);
  const at = o => inked.find(r => r.order === o);
  let cursor = null;
  if (n > 0) {
    const a = at(lo), z = at(hi), k = head - lo;
    cursor = { x: a.edge * a.wiped + (z.edge * z.wiped - a.edge * a.wiped) * k, y: (a.row + (z.row - a.row) * k) * row_h };
  }
  return { inked, cursor };
}

t("print lines wipe each inked row to its own ink and skip empty rows", () => {
  const ink = [120, -1, 60, 200, -1];
  const mid = print_plan(ink, 0.2, false, 18);
  assert.deepStrictEqual(mid.inked.map(r => r.row), [0, 2, 3]);
  assert.deepStrictEqual(mid.inked.map(r => r.edge), [123, 63, 203]);
  assert.ok(mid.inked.every(r => Number.isFinite(r.covered_from) || r.wiped === 1), "no NaN while playing");
  const done = print_plan(ink, 1, false, 18);
  assert.ok(done.inked.every(r => r.wiped === 1 && r.covered_from === Infinity), "nothing stays covered at progress 1");
  const start = print_plan(ink, 0, false, 18);
  assert.ok(start.inked.every(r => r.wiped === 0 && r.covered_from === 0), "every inked row is fully covered at progress 0");
});

t("print lines spread the stagger and the cursor over the inked rows only", () => {
  const ink = [50, -1, -1, 70, -1, 90];
  const plan = print_plan(ink, 0, false, 18);
  assert.deepStrictEqual(plan.inked.map(r => r.order), [0, 1, 2]);
  // The third inked row starts at the end of the stagger, the second at half of it, wherever the empty rows lie.
  const p = print_plan(ink, print_motion.stagger / 2, false, 18);
  assert.strictEqual(p.inked[1].wiped, 0);
  assert.ok(p.inked[0].wiped > 0 && p.inked[2].wiped === 0);
  // The cursor sits on the second inked row (screen row 3) at the middle of the stagger, past the empty rows 1 and 2.
  assert.strictEqual(p.cursor.y, 3 * 18);
  const rise = print_plan(ink, 0.3, true, 18);
  assert.deepStrictEqual(rise.inked.map(r => r.order), [2, 1, 0], "a rising panel prints from the bottom row up");
  assert.ok(rise.inked[2].wiped > rise.inked[0].wiped);
});

t("print lines stay finite with no rows, one row, no ink or a partial last row", () => {
  for (const ink of [[], [-1], [-1, -1, -1], [40], [0], [0, 30]]) {
    for (const progress of [0, 0.5, 1]) {
      for (const rises of [false, true]) {
        const plan = print_plan(ink, progress, rises, 18);
        for (const r of plan.inked) assert.ok(Number.isFinite(r.wiped) && Number.isFinite(r.edge), JSON.stringify(ink) + " finite");
        if (plan.cursor) assert.ok(Number.isFinite(plan.cursor.x) && Number.isFinite(plan.cursor.y));
        else assert.strictEqual(plan.inked.length, 0);
      }
    }
  }
  const fx = read("ui/frames/open/PrintLinesFx.qml");
  assert.match(fx, /Math\.max\(1, area\.width\)/);
  assert.match(fx, /tex_rows: Math\.max\(1, root\.rows\)/);
  assert.match(read("ui/frames/open/print_plan.frag"), /max\(1, count - 1\)/);
  assert.match(read("ui/frames/open/print_cover.frag"), /max\(1\.0, count - 1\.0\)/);
});

t("the print shaders agree with the twin on the constants the motion shares", () => {
  const fx = read("ui/frames/open/PrintLinesFx.qml");
  assert.match(fx, /stagger: 150 \/ 290/);
  assert.match(fx, /row_span: 110 \/ 290/);
  assert.match(fx, /ink_margin: 3/);
  assert.match(fx, /max_rows: 128/);
  assert.match(read("ui/frames/open/print_plan.frag"), /max_rows = 128/);
});

// FrameOutline.js: the frame's fill outline as one polyline per frame kind (shape fields: see its header).
const plain = v => JSON.parse(JSON.stringify(v));
const NONE = { top_left: false, top_right: false, bottom_right: false, bottom_left: false };
const TOP_SQUARE = Object.assign({}, NONE, { top_left: true, top_right: true });
const bounds_of = pts => ({ x0: Math.min(...pts.map(p => p[0])), x1: Math.max(...pts.map(p => p[0])), y0: Math.min(...pts.map(p => p[1])), y1: Math.max(...pts.map(p => p[1])) });
const near = (a, b, tol = 1e-9) => Math.abs(a - b) <= tol;
const closed = pts => pts.length > 2 && pts[0][0] === pts[pts.length - 1][0] && pts[0][1] === pts[pts.length - 1][1];
// Whether p lies inside the loop or on its edge (ray casting, with a tolerance for the edge).
const within = (loop, p, tol = 1e-6) => {
  let inside = false;
  for (let k = 0; k + 1 < loop.length; k++) {
    const a = loop[k], b = loop[k + 1];
    const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
    if (len > 0) {
      const u = Math.max(0, Math.min(1, ((p[0] - a[0]) * (b[0] - a[0]) + (p[1] - a[1]) * (b[1] - a[1])) / (len * len)));
      if (Math.hypot(a[0] + u * (b[0] - a[0]) - p[0], a[1] + u * (b[1] - a[1]) - p[1]) <= tol) return true;
    }
    if ((a[1] > p[1]) !== (b[1] > p[1]) && p[0] < a[0] + (p[1] - a[1]) * (b[0] - a[0]) / (b[1] - a[1])) inside = !inside;
  }
  return inside;
};
const W = 300, H = 200;
const shapes = {
  round: { kind: "round", w: W, h: H, radii: { top_left: 12, top_right: 8, bottom_right: 16, bottom_left: 0 } },
  octagon: { kind: "octagon", w: W, h: H, cut: 20, square: NONE },
  octagon_bar: { kind: "octagon", w: W, h: H, cut: 20, square: TOP_SQUARE },
  slant: { kind: "slant", w: W, h: H, square: NONE },
  slant_bar: { kind: "slant", w: W, h: H, square: { top_left: false, top_right: false, bottom_left: true, bottom_right: false } },
  visor: { kind: "visor", w: W, h: H, top_cut: 6, square: NONE },
  visor_bar: { kind: "visor", w: W, h: H, top_cut: 0, square: TOP_SQUARE },
  chamfer: { kind: "chamfer", w: W, h: H, cut: 12, square: NONE },
  chamfer_bar: { kind: "chamfer", w: W, h: H, cut: 12, square: { top_left: false, top_right: false, bottom_left: true, bottom_right: true } },
  drawer_round: { kind: "drawer", w: W, h: H, edge: "top", kinds: null, corner: "round", step: 0, cut: 12 },
  drawer_chamfer: { kind: "drawer", w: W, h: H, edge: "bottom", kinds: { start: "fillet", end: "fillet" }, corner: "chamfer", step: 0, cut: 12 },
  drawer_pixel: { kind: "drawer", w: W, h: H, edge: "top", kinds: null, corner: "pixel", step: 4, cut: 12 },
  drawer_pocket: { kind: "drawer", w: W, h: H, edge: "top", kinds: { start: "pocket", end: "fillet" }, corner: "round", step: 0, cut: 12 },
  drawer_side: { kind: "drawer", w: W, h: H, edge: "left", kinds: { start: "fillet", end: "pocket" }, corner: "chamfer", step: 0, cut: 12 }
};

t("every frame kind has a closed, clockwise outline inside its box that touches all four sides", () => {
  for (const [name, shape] of Object.entries(shapes)) {
    const pts = plain(F.fill_outline(shape, 0));
    assert.ok(closed(pts), name + " is closed");
    const b = bounds_of(pts);
    assert.ok(near(b.x0, 0) && near(b.y0, 0) && near(b.x1, W) && near(b.y1, H), name + " spans its box: " + JSON.stringify(b));
    const area = pts.reduce((sum, p, k) => k === 0 ? 0 : sum + pts[k - 1][0] * p[1] - p[0] * pts[k - 1][1], 0) / 2;
    assert.ok(area > 0 && area <= W * H + 1e-6, name + " runs clockwise on screen (positive area in y-down) and fits the box");
    assert.ok(pts.every((p, k) => k === 0 || p[0] !== pts[k - 1][0] || p[1] !== pts[k - 1][1]), name + " has no repeated point");
  }
});

t("the octagon outline is the octagon the frame draws, with a square corner left whole", () => {
  const sq = shapes.octagon.square;
  assert.deepStrictEqual(plain(F.fill_outline(shapes.octagon, 0)), plain(cuts.octagon(W, H, 0, 20, sq)));
  assert.strictEqual(F.fill_outline(shapes.octagon, 0).length, 9, "eight corners and the closing point");
  assert.strictEqual(F.fill_outline(shapes.octagon_bar, 0).length, 7, "two square corners drop two points");
  assert.deepStrictEqual(plain(F.fill_outline(shapes.octagon_bar, 0)[0]), [0, 0], "the square corner is a point of the box");
  // A cut over half the box clamps to it, so a small frame never inverts.
  assert.ok(F.fill_outline({ kind: "octagon", w: 30, h: 200, cut: 20, square: NONE }, 0).every(p => p[0] >= 0 && p[0] <= 30));
});

t("the octagon area keeps its diagonal 1.5 px clear and a deep inset leaves a plain box", () => {
  // Inset 4: the diagonal stays 1.5 px clear, so each corner's cut is 20 + 1.5 * sqrt 2 - 2 * 4 long, as the effects' cut always was.
  const area = plain(F.area_outline(shapes.octagon, 4)), k = 20 + 1.5 * Math.SQRT2 - 8;
  assert.ok(near(area[0][0], k) && near(area[0][1], 0) && near(area[1][0], W - 8 - k), JSON.stringify(area.slice(0, 2)));
  assert.ok(near(bounds_of(area).x1, W - 8) && near(bounds_of(area).y1, H - 8), "the area is the box inside the inset, from its own origin");
  // Inset 1: the diagonal is the octagon's own 1.5 px line, kept clear of the border.
  const thin = plain(F.area_outline(shapes.octagon, 1));
  assert.ok(near(thin[0][0], 20 + 1.5 * Math.SQRT2 - 2), JSON.stringify(thin[0]));
  assert.ok(F.is_box(F.area_outline({ kind: "octagon", w: W, h: H, cut: 4, square: NONE }, 12)), "an inset deeper than the cut cuts nothing");
});

t("the slant outline is the SlantFrame's: a flat top over the foot, and a bar-side corner is square", () => {
  const foot = cuts.slant_foot(W, H, 0, NONE);
  assert.deepStrictEqual(plain(F.fill_outline(shapes.slant, 0)), plain([[0, 0], [W, 0]].concat(foot.slice().reverse(), [[0, 0]])));
  assert.strictEqual(F.fill_outline(shapes.slant, 0).length, 7);
  const bar = plain(F.fill_outline(shapes.slant_bar, 0));
  assert.deepStrictEqual(bar[bar.length - 2], [0, H], "the left foot corner is whole");
  assert.strictEqual(bar.length, 6);
  assert.ok(F.is_box(F.fill_outline({ kind: "slant", w: W, h: H, square: { top_left: false, top_right: false, bottom_left: true, bottom_right: true } }, 0)), "both foot corners square is a box");
});

t("the visor outline is VisorGlass's pane, notches and top cuts included", () => {
  const m = cuts.visor_metrics(W, H, 6);
  assert.deepStrictEqual(plain(F.fill_outline(shapes.visor, 0)), plain(cuts.visor(W, H, 0, m.k, m.t, m.y, NONE)));
  assert.strictEqual(F.fill_outline(shapes.visor, 0).length, 13, "top cuts, both notches and the closing point");
  assert.strictEqual(F.fill_outline(shapes.visor_bar, 0).length, 11, "square top corners drop their cuts, a top cut of 0 is square too");
  assert.ok(near(m.k, 18) && near(m.y, H - 18 * 0.52) && near(m.t, 6));
  assert.ok(near(cuts.visor_metrics(40, 30, 6).k, 10) && near(cuts.visor_metrics(40, 30, 99).t, 7.5), "k follows the box and t is a quarter of its height at most");
});

t("the chamfer outline is the chamfered frame's fill, and an inset moves its diagonal in with it", () => {
  assert.deepStrictEqual(plain(F.fill_outline(shapes.chamfer, 0)), plain(cuts.chamfer(W, H, 12, 0, NONE)));
  assert.strictEqual(F.fill_outline(shapes.chamfer, 0).length, 7);
  const bar = F.fill_outline(shapes.chamfer_bar, 0);
  assert.ok(F.is_box(bar), "square bottom corners leave a box");
  const inner = plain(F.fill_outline(shapes.chamfer, 3));
  assert.ok(near(inner[3][0], W - 3 - (12 - 3 * (2 - Math.SQRT2))) && near(inner[3][1], H - 3), JSON.stringify(inner[3]));
});

t("a popup that squares its top keeps square top corners in the area, rounded bottom ones (inner radii plus the border)", () => {
  const bw = 1, shape = { kind: "round", w: W, h: H, radii: { top_left: 0 + bw, top_right: 0 + bw, bottom_right: 12 + bw, bottom_left: 12 + bw } };
  const area = plain(F.area_outline(shape, 4));
  assert.deepStrictEqual(area[0], [0, 0], "the top left is a corner of the area");
  assert.ok(area.some(p => near(Math.hypot(p[0] - 9, p[1] - (H - 8 - 9)), 9, 1e-6)), "the bottom radius is the inner 12 less the 3 px step");
});

t("the rounded outline follows each corner's own radius, clamped to the box, and shrinks concentrically", () => {
  const pts = plain(F.fill_outline(shapes.round, 0));
  // Three arcs of 11 points and the square bottom-left corner, closed.
  assert.strictEqual(pts.length, 3 * 11 + 1 + 1);
  const arc_of = (cx, cy, r) => pts.filter(p => near(Math.hypot(p[0] - cx, p[1] - cy), r, 1e-6)).length;
  assert.ok(arc_of(12, 12, 12) >= 11 && arc_of(W - 8, 8, 8) >= 11 && arc_of(W - 16, H - 16, 16) >= 11);
  const area = plain(F.area_outline(shapes.round, 4));
  assert.ok(area.filter(p => near(Math.hypot(p[0] - 8, p[1] - 8), 8, 1e-6)).length >= 11, "the top left arc is 4 px smaller round the same centre, from the area's origin");
  assert.deepStrictEqual(area[area.length - 2], [0, H - 8], "a square corner stays a corner");
  // A radius past half the short side is what a Rectangle draws: half the short side.
  const big = plain(F.fill_outline({ kind: "round", w: 60, h: 40, radii: { top_left: 99, top_right: 99, bottom_right: 99, bottom_left: 99 } }, 0));
  assert.ok(bounds_of(big).y1 === 40 && big.some(p => near(Math.hypot(p[0] - 20, p[1] - 20), 20, 1e-6)));
  assert.ok(F.is_box(F.fill_outline({ kind: "round", w: W, h: H, radii: {} }, 0)), "no radius is a box, which needs no mask");
});

t("a drawer outline rounds its two far corners with the rim's profile and leaves the rest square", () => {
  const corner_sets = (pts, near_y) => ({ top: pts.some(p => near(p[0], 0) && near(p[1], near_y)) });
  const top = plain(F.fill_outline(shapes.drawer_round, 0));
  assert.ok(top.some(p => near(p[0], 0) && near(p[1], 0)) && top.some(p => near(p[0], W) && near(p[1], 0)), "the bar side is square");
  assert.ok(!top.some(p => near(p[0], 0) && near(p[1], H)) && top.some(p => near(p[0], 12) && near(p[1], H)), "the far corners are cut");
  assert.strictEqual(top.length, 2 + 2 * 11 + 1);
  assert.strictEqual(F.fill_outline(shapes.drawer_chamfer, 0).length, 2 + 2 * 2 + 1, "a chamfer corner is two points");
  assert.deepStrictEqual(plain(F.fill_outline(shapes.drawer_chamfer, 0)).filter(p => near(p[1], 0)).length, 2 + 0, "a bottom drawer hangs from the bottom: its top edge is the free one");
  const pixel = plain(F.fill_outline(shapes.drawer_pixel, 0));
  assert.strictEqual(pixel.length, 2 + 2 * 7 + 1, "three 4 px steps make seven points a corner");
  for (let k = 1; k + 1 < pixel.length; k++) assert.ok(pixel[k][0] === pixel[k + 1][0] || pixel[k][1] === pixel[k + 1][1] || k === 1 || k === pixel.length - 2, "axis-aligned stairs at " + k);
  const pocket = plain(F.fill_outline(shapes.drawer_pocket, 0));
  assert.ok(pocket.some(p => near(p[0], 0) && near(p[1], H)), "a pocket end fills its corner square");
  assert.ok(!pocket.some(p => near(p[0], W) && near(p[1], H)), "the fillet end keeps its cut");
  const side = plain(F.fill_outline(shapes.drawer_side, 0));
  assert.ok(side.some(p => near(p[0], 0) && near(p[1], 0)) && side.some(p => near(p[0], 0) && near(p[1], H)), "a left drawer's bar side is its left");
  assert.ok(side.some(p => near(p[0], W) && near(p[1], H)) && !side.some(p => near(p[0], W) && near(p[1], 0)), "its free corners are on the right, the pocket one (the end) whole");
});

t("the drawer body's far corners are the ones the drawer's own fill draws", () => {
  const lay = drawer.drawer_layout({ edge: "top", body_length: W, body_depth: H, extent: H, radius: 12, fillet: 12, start_kind: "fillet", end_kind: "fillet", cover: 3, corner: "round", step: 0 });
  const fill = drawer.fill_loop(lay), body = plain(F.fill_outline({ kind: "drawer", w: W, h: H, edge: "top", kinds: null, corner: "round", step: 0, cut: lay.radius_eff }, 0));
  const dx = lay.body.u, dy = lay.body.v;
  for (const p of body.filter(q => q[1] > H - 13 && q[1] < H)) assert.ok(fill.some(q => near(q[0], p[0] + dx, 1e-6) && near(q[1], p[1] + dy, 1e-6)), "corner point " + JSON.stringify(p) + " is in the fill");
});

t("an area outline never leaves the frame's silhouette, for every kind and inset", () => {
  for (const [name, shape] of Object.entries(shapes)) {
    const skin = plain(F.fill_outline(shape, 0));
    for (const inset of [1, 3, 6, 12]) {
      const i = Math.min(inset, W / 2);
      for (const p of plain(F.area_outline(shape, inset))) assert.ok(within(skin, [p[0] + i, p[1] + i]), name + " inset " + inset + " point " + JSON.stringify(p) + " is outside the frame");
    }
  }
});

t("an inset past half the box stays finite", () => {
  for (const shape of Object.values(shapes)) {
    const pts = plain(F.area_outline(shape, 9999));
    assert.ok(pts.flat().every(Number.isFinite), "finite");
  }
});

t("StyledFrame builds the outline from the frame it draws and hands it to the host, only while an effect plays", () => {
  const frame = read("features/popups/frames/StyledFrame.qml");
  assert.match(frame, /import "\.\.\/\.\.\/\.\.\/ui\/frames\/FrameOutline\.js" as Outline/);
  assert.match(frame, /open_outline: root\.open_running \? Outline\.area_outline\(root\.open_shape, Math\.max\(root\.open_inset, root\.drawer \? 0 : root\.st\.frame_border_width\)\) : \[\]/, "the area's inset is the host margin plus the effect's step");
  const open_fx = frame.slice(frame.indexOf("OpenFx {"));
  assert.match(open_fx, /\n\s+frame_outline: root\.open_outline\n/);
  assert.match(open_fx, /anchors\.margins: root\.drawer \? 0 : root\.st\.frame_border_width/);
  for (const kind of ["drawer", "visor", "slant", "octagon", "chamfer", "round"]) assert.match(frame, new RegExp('kind: "' + kind + '"'), kind + " has a shape");
  assert.match(frame, /top_left: root\.inner_top_left_radius \+ bw, top_right: root\.inner_top_right_radius \+ bw, bottom_right: root\.inner_bottom_right_radius \+ bw, bottom_left: root\.inner_bottom_left_radius \+ bw/, "the rounded shape takes the inner radii the effects always rounded to, plus the border");
  assert.match(read("ui/frames/OpenFx.qml"), /property: "frame_outline"[^\n]*root\.item\.hasOwnProperty\("frame_outline"\)/);
  assert.match(read("ui/frames/VisorGlass.qml"), /Cuts\.visor_metrics/, "the visor pane and its outline share their sizes");
});

t("print lines read the content with nearest-pixel sampling, so an empty row under ink ending on a row edge stays empty", () => {
  const fx = read("ui/frames/open/PrintLinesFx.qml");
  assert.match(fx, /id: picture\n[^}]*\bsmooth: false/, "the picture the ink pass reads is not interpolated");
});


let failed = 0;
for (const [name, fn] of cases) {
  try { fn(); console.log("ok   " + name); } catch (e) { failed++; console.log("FAIL " + name + "\n  " + e.message); }
}
process.exit(failed ? 1 : 0);
