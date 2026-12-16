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
const style = read("theme/Style.qml");
const cases = [];
const t = (name, fn) => cases.push([name, fn]);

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

t("a pocket end gets no bracket, a fillet end keeps its", () => {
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

t("the which-key HUD and the popup both hand their drawer's edge and corner profile to the frame", () => {
  for (const rel of ["features/popups/WhichKey.qml", "features/popups/frames/Popup.qml"]) {
    const src = read(rel);
    assert.match(src, /drawer_edge: root\.drawer \? /, rel);
    assert.match(src, /drawer_cut: root\.drawer \? \w+\.\w*layout\.radius_eff : 0/, rel);
    assert.match(src, /drawer_corner: \w+\.\w*layout\.corner/, rel);
    assert.match(src, /drawer_step: \w+\.\w*layout\.radius_step/, rel);
  }
});

t("the drawer brackets exist only while lock-on plays, inside the drawer's frame", () => {
  const brackets = read("ui/frames/DrawerBrackets.qml");
  assert.match(brackets, /visible: root\.lockon < 1 && root\.st\.frame_ticks === "brackets"/);
  assert.match(brackets, /strokeWidth: 1\.5/);
  const frame = read("features/popups/frames/StyledFrame.qml");
  assert.match(frame, /DrawerBrackets \{(?:(?!visible)[^}])*edge: root\.drawer \? root\.drawer_edge : ""[^}]*lockon: root\.lockon/, "no visible binding of its own: it would override the item's rest rule");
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
    for (const prop of ["progress", "st", "inset", "top_left_radius", "top_right_radius", "bottom_left_radius", "bottom_right_radius", "source_item", "rises"]) assert.match(src, new RegExp("property \\w+ " + prop + "\\b"), file + " declares " + prop);
  }
});

t("the host imports open/ so the effects can name CornerMask", () => {
  assert.match(read("ui/frames/OpenFx.qml"), /^import "open"$/m);
  for (const file of ["AmberFx.qml", "PrintLinesFx.qml", "SweepFx.qml"]) assert.match(read("ui/frames/open/" + file), /CornerMask \{/, file + " uses CornerMask");
});

t("each masked effect forwards its corner settings to CornerMask", () => {
  const radii = ["top_left", "top_right", "bottom_left", "bottom_right"];
  const forwarded = (file, names) => {
    const fx = read("ui/frames/open/" + file);
    for (const name of names) assert.match(fx, new RegExp("^\\s+" + name + ": root\\." + name + "$", "m"), file + " forwards " + name + " to CornerMask");
  };
  const with_radii = extra => radii.map(c => c + "_radius").concat(extra);
  forwarded("AmberFx.qml", with_radii(["cut", "square"]));
  forwarded("PrintLinesFx.qml", with_radii(["cut", "square"]));
  forwarded("SweepFx.qml", with_radii([]));
});

t("the host binds each corner radius to the effect, and the frame passes the four inner radii less the same step as the inset", () => {
  const host = read("ui/frames/OpenFx.qml");
  const frame = read("features/popups/frames/StyledFrame.qml");
  for (const c of ["top_left", "top_right", "bottom_left", "bottom_right"]) {
    assert.match(host, new RegExp('property: "' + c + '_radius"; value: root\\.' + c + "_radius"), "the host binds " + c);
    assert.match(frame, new RegExp(c + "_radius: Math\\.max\\(0, root\\.inner_" + c + "_radius - step\\)"), "the frame passes " + c);
  }
  assert.match(frame, /inset: step/);
  assert.match(host, /property: "cut"; value: root\.cut/, "the host binds the octagon cut");
  assert.match(host, /property: "square"; value: root\.square/, "the host binds the square corners");
  const open_fx = frame.slice(frame.indexOf("OpenFx {"));
  assert.match(open_fx, /\n\s+square: root\.square\n/, "the frame passes its square corners to the host");
  assert.match(open_fx, /readonly property real frame_cut: root\.drawer \? root\.drawer_cut : root\.st\.frame_octagon > 0 \? root\.st\.frame_octagon \+ 1\.5 \* Math\.SQRT2 : 0/, "the frame passes the octagon cut plus its diagonal edge");
  assert.doesNotMatch(frame, /Math\.max\(root\.inner_top_left_radius/, "no uniform max radius");
  // The geometry itself: evaluate the frame's cut expression for an octagon and for a frame without one.
  const frame_cut_expr = open_fx.match(/frame_cut: (.*)\n/)[1];
  const cut_expr = open_fx.match(/\n\s+cut: (frame_cut .*)\n/)[1].replace(/frame_cut/g, "(" + frame_cut_expr + ")");
  const cut_of = (octagon, step, border, drawer = false, drawer_cut = 0) => new Function("root", "step", "Math", "return " + cut_expr)({ drawer, drawer_cut, st: { frame_octagon: octagon, frame_border_width: border } }, step, Math);
  assert.strictEqual(cut_of(0, 0, 1), 0, "a frame with no octagon passes cut 0");
  assert.strictEqual(cut_of(0, 3, 2), 0, "an inset does not make a cut out of no octagon");
  assert.ok(Math.abs(cut_of(20, 0, 1) - (20 + 1.5 * Math.SQRT2 - 2)) < 1e-9, "an octagon passes its cut plus the diagonal edge, less the offset on both axes");
  assert.strictEqual(cut_of(20, 0, 1, true, 12), 12, "a drawer passes its own cut");
  assert.ok(Math.abs(cut_of(20, 12, 1) - (20 + 1.5 * Math.SQRT2 - 2 * 13)) < 1e-9 && cut_of(20, 12, 1) < 0, "a deep inset leaves a negative cut, so an effect can add 2 * inset back");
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
  assert.match(read("ui/frames/open/CornerMask.qml"), /hideSource: root\.rounded/, "a hidden source item is not drawn, so the mask reads the band through hideSource");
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
  assert.match(fx, /mid: Math\.max\(0, Math\.min\(area\.height, /, "the bar centre stays inside the area, so chord() never roots a negative number at progress near 1");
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
  assert.doesNotMatch(fx, /ShaderEffect|Animation|Timer|sqrt|\.r\b/);});

t("every OpenFx Binding outside the core list is guarded for effects that do not declare the property", () => {
  const core = ["progress", "st", "inset", "top_left_radius", "top_right_radius", "bottom_left_radius", "bottom_right_radius", "rises", "source_item"];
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
  assert.match(fx, /Cuts\.octagon/);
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
  assert.match(fx, /property bool slant_frame/);
  assert.match(fx, /Cuts\.slant_foot/);
  assert.match(read("ui/frames/OpenFx.qml"), /property: "slant_frame"[^\n]*root\.item\.hasOwnProperty\("slant_frame"\)/);
  assert.doesNotMatch(fx, /Animation|Timer/);
});

t("the print kind is registered after the accent line, plays in drawers, and terminal sets it", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.print)), { file: "PrintLinesFx.qml", ms: 290, drawer: true, at_open: false });
  assert.match(style, /open_effect: \{[^}]*print: "Print lines"/);
  assert.match(read("styles/terminal/tokens.js"), /open_effect: "print"/);
  const fx = read("ui/frames/open/PrintLinesFx.qml");
  assert.match(fx, /CornerMask/);
  assert.match(read("ui/frames/open/CornerMask.qml"), /Cuts\.octagon/);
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

let failed = 0;
for (const [name, fn] of cases) {
  try { fn(); console.log("ok   " + name); } catch (e) { failed++; console.log("FAIL " + name + "\n  " + e.message); }
}
process.exit(failed ? 1 : 0);
