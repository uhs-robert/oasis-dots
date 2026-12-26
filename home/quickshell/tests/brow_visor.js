// The Metroid popup menus' visor: the brow outline (PanelCuts.js, and FrameOutline.js for the open effects), the kit's
// sizes and tick math (styles/metroid/widgets/Visor.js) and the popup_views token that turns the views on.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const qs = path.join(__dirname, "../.config/quickshell");
const read = rel => fs.readFileSync(path.join(qs, rel), "utf8");
const load = (rel, globals) => {
  const context = vm.createContext(globals || {});
  vm.runInContext(read(rel).replace(/^\.(pragma|import).*$/gm, ""), context);
  return context;
};
const cuts = load("ui/frames/PanelCuts.js");
const outlines = load("ui/frames/IslandOutlines.js");
const corners = load("ui/frames/Corners.js", { Outlines: outlines });
const drawer = load("ui/frames/DrawerGeometry.js", { Corners: corners, Outlines: outlines });
const outline = load("ui/frames/FrameOutline.js", { Corners: corners, Drawer: drawer, Outlines: outlines, Effects: load("ui/frames/OpenEffects.js"), Cuts: cuts });
const visor = load("styles/metroid/widgets/Visor.js", { Cuts: cuts });
vm.runInContext("this.column = column; this.width = width;", visor);

const plain = v => JSON.parse(JSON.stringify(v));
const near = (a, b, tol = 1e-6) => Math.abs(a - b) <= tol;
const bounds = pts => ({ x0: Math.min(...pts.map(p => p[0])), x1: Math.max(...pts.map(p => p[0])), y0: Math.min(...pts.map(p => p[1])), y1: Math.max(...pts.map(p => p[1])) });
const area = pts => pts.reduce((sum, p, k) => k === 0 ? 0 : sum + pts[k - 1][0] * p[1] - p[0] * pts[k - 1][1], 0) / 2;
const has = (pts, x, y) => pts.some(p => near(p[0], x) && near(p[1], y));
const within = (loop, p) => {
  let inside = false;
  for (let k = 0; k + 1 < loop.length; k++) {
    const a = loop[k], b = loop[k + 1];
    const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
    if (len > 0) {
      const u = Math.max(0, Math.min(1, ((p[0] - a[0]) * (b[0] - a[0]) + (p[1] - a[1]) * (b[1] - a[1])) / (len * len)));
      if (Math.hypot(a[0] + u * (b[0] - a[0]) - p[0], a[1] + u * (b[1] - a[1]) - p[1]) <= 1e-6) return true;
    }
    if ((a[1] > p[1]) !== (b[1] > p[1]) && p[0] < a[0] + (p[1] - a[1]) * (b[0] - a[0]) / (b[1] - a[1])) inside = !inside;
  }
  return inside;
};

// The drawn System popup: 352 x 228 under a top bar.
const W = 352, H = 228;
const cases = [];
const t = (name, fn) => cases.push([name, fn]);

t("the brow outline is the drawn one: apex, top cuts, a 9 px lean, chin cuts and the notch", () => {
  const pts = plain(cuts.brow(W, H, 0, 1, "", false));
  assert.deepStrictEqual(pts[0], pts[pts.length - 1], "closed");
  assert.ok(area(pts) > 0, "clockwise on screen");
  assert.deepStrictEqual(bounds(pts), { x0: 0, x1: W, y0: 1, y1: H }, "the arch rises 5 px over the corners at 6");
  assert.ok(has(pts, 7, 6) && has(pts, 345, 6) && has(pts, 0, 13) && has(pts, 352, 13), "7 px top cuts");
  assert.ok(has(pts, 343, H - 14) && has(pts, 329, H), "the right side leans in 9 px, then the 14 px chin cut");
  assert.ok(has(pts, 9, H - 14) && has(pts, 23, H), "and the left mirrors it");
  for (const [x, y] of [[222, H], [214, H - 6], [138, H - 6], [130, H]]) assert.ok(has(pts, x, y), "notch point " + x);
});

t("the lean follows the height between 6 and 15 px, and every size follows the text size only upwards", () => {
  assert.strictEqual(cuts.brow_metrics(182, 1, "").lean, 7);
  assert.strictEqual(cuts.brow_metrics(100, 1, "").lean, 6);
  assert.strictEqual(cuts.brow_metrics(495, 1, "").lean, 15);
  assert.strictEqual(cuts.brow_metrics(2 * H, 2, "").lean, 18, "twice the text is twice the lean, not a taller popup's");
  assert.strictEqual(cuts.brow_unit(8), 1);
  assert.strictEqual(cuts.brow_unit(16), 1);
  assert.strictEqual(cuts.brow_unit(32), 2);
  assert.ok(has(plain(cuts.brow(2 * W, 2 * H, 0, 2, "", false)), 14, 12), "the cut and corner double with the unit");
});

t("beside a side bar the sides are straight and the bar side is square", () => {
  const left = plain(cuts.brow(W, 227, 0, 1, "left", false));
  assert.ok(has(left, 0, 5) && has(left, 0, 227), "square against a left bar");
  assert.ok(has(left, W, 12) && has(left, W, 213) && has(left, W - 14, 227), "the far side keeps both cuts and does not lean");
  assert.deepStrictEqual(bounds(left), { x0: 0, x1: W, y0: 0, y1: 227 }, "the arch just reaches the window's top");
  const right = plain(cuts.brow(W, 227, 0, 1, "right", false));
  assert.ok(has(right, W, 5) && has(right, W, 227) && has(right, 0, 12) && has(right, 14, 227));
});

t("over a bottom bar the outline is mirrored and still clockwise", () => {
  const top = plain(cuts.brow(W, H, 0, 1, "", false)), bottom = plain(cuts.brow(W, H, 0, 1, "", true));
  assert.deepStrictEqual(bottom.slice().reverse(), top.map(p => [p[0], H - p[1]]));
  assert.ok(area(bottom) > 0);
});

t("the ticks' edge follows the leaning side", () => {
  assert.strictEqual(cuts.brow_lean_at(H, 13, 1, "", false), 0);
  assert.strictEqual(cuts.brow_lean_at(H, H - 14, 1, "", false), 9);
  assert.strictEqual(cuts.brow_lean_at(H, 14, 1, "", true), 9, "mirrored over a bottom bar");
  assert.strictEqual(cuts.brow_lean_at(H, H - 14, 1, "left", false), 0);
});

t("the open effects' outline is the pane's own, and never leaves it", () => {
  for (const [side, flip, u] of [["", false, 1], ["", true, 1], ["left", false, 1], ["right", false, 2]]) {
    const shape = { kind: "brow", w: W * u, h: H * u, unit: u, side: side, flip: flip };
    const skin = plain(outline.fill_outline(shape, 0));
    assert.deepStrictEqual(skin, plain(cuts.brow(shape.w, shape.h, 0, u, side, flip)));
    for (const inset of [1, 3, 6, 12])
      for (const p of plain(outline.area_outline(shape, inset))) assert.ok(within(skin, [p[0] + inset, p[1] + inset]), side + " " + flip + " inset " + inset + " " + JSON.stringify(p));
  }
});

t("each frame's padding gives the drawn heights round the System view's 180 and 134 px", () => {
  const height = (variant, body) => { const p = visor.pads(variant, false); return p.head + body + p.foot; };
  assert.strictEqual(height("visor", 180), 228);
  assert.strictEqual(height("visor", 134), 182);
  assert.strictEqual(height("drawer", 180), 220);
  assert.strictEqual(height("side", 180), 227);
  assert.strictEqual(visor.width - visor.column, 72);
});

t("the tick run is counted from the bottom, and a list's window has the top of the list at the top", () => {
  assert.ok(visor.tick_lit(0, 20, 0, 0.5) && visor.tick_lit(9, 20, 0, 0.5) && !visor.tick_lit(11, 20, 0, 0.5));
  assert.deepStrictEqual(plain(visor.list_window(0, 5, 20)), { from: 0.75, to: 1 });
  assert.deepStrictEqual(plain(visor.list_window(15, 5, 20)), { from: 0, to: 0.25 });
  assert.deepStrictEqual(plain(visor.list_window(0, 8, 3)), { from: 0, to: 1 });
});

t("popup_views is empty by default and only Metroid asks for the visor", () => {
  const schema = vm.createContext({});
  vm.runInContext(read("theme/StyleSchema.js").replace(/^\.pragma.*$/m, "") + "\nthis.tokens = tokens;", schema);
  const token = schema.tokens.find(k => k.name === "popup_views");
  assert.ok(token && token.value === "");
  const setters = fs.readdirSync(path.join(qs, "styles"), { withFileTypes: true })
    .filter(d => d.isDirectory() && fs.existsSync(path.join(qs, "styles", d.name, "tokens.js")))
    .filter(d => /\bpopup_views\b/.test(read("styles/" + d.name + "/tokens.js")))
    .map(d => d.name);
  assert.deepStrictEqual(setters, ["metroid"]);
  assert.match(read("styles/metroid/tokens.js"), /popup_views: "visor"/);
});

t("a popup takes the visor only when it has a view and the style asks for it", () => {
  const popup = read("features/popups/frames/Popup.qml");
  assert.match(popup, /readonly property bool visor: root\.has_visor_view && root\.st\.popup_views === "visor"\n/);
});

t("a key-help entry naming several keys gets a cap each, and one that only holds a slash stays whole", () => {
  assert.deepStrictEqual(plain(visor.help_caps("b/Enter")), ["b", "Enter"]);
  assert.deepStrictEqual(plain(visor.help_caps("Ctrl+h/l")), ["Ctrl", "h", "l"]);
  for (const key of ["/", "1-9", "+", "?"]) assert.deepStrictEqual(plain(visor.help_caps(key)), [key]);
});

t("key help steps by whole rows, with a cue at each cut end and nothing left out at either", () => {
  // Two sections of five rows, laid out as the view does: 16 px headings, 22 px rows.
  const lines = [];
  let y = 0;
  for (const row of [false, true, true, true, true, true, false, true, true, true, true, true]) {
    lines.push({ top: y, bottom: y + (row ? 22 : 16), row: row });
    y += row ? 24 : 20;
  }
  const end = lines[lines.length - 1].bottom;
  const whole = visor.help_window(lines, 0, end, 18);
  assert.deepStrictEqual(plain([whole.first, whole.last, whole.max_first, whole.above, whole.more]), [0, 11, 0, 0, 0]);
  const start = visor.help_window(lines, 0, 150, 18);
  assert.ok(start.more > 0 && start.above === 0 && lines[start.last].bottom <= 150 - 18);
  const bottom = visor.help_window(lines, 99, 150, 18);
  assert.strictEqual(bottom.first, start.max_first, "a first line past the end clamps");
  assert.ok(bottom.last === 11 && bottom.more === 0 && bottom.above > 0 && end - lines[bottom.first].top <= 150 - 18);
});

let failed = 0;
for (const [name, fn] of cases) {
  try { fn(); console.log("ok   " + name); } catch (e) { failed++; console.log("FAIL " + name + "\n  " + e.message); }
}
process.exit(failed ? 1 : 0);
