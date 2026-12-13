// Runs features/overview/Layout.js under node: the filmstrip tile never collapses at any area height or label size, and
// the Reticle tile header gives up its parts, name first, before the window canvas drops under its floor.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const file = path.join(__dirname, "../.config/quickshell/features/overview/Layout.js");
const ctx = vm.createContext({});
vm.runInContext(fs.readFileSync(file, "utf8").replace(/^\.pragma.*$/m, "") + "\nthis.api = { compute, header_parts: typeof header_parts === 'function' ? header_parts : null };", ctx);

const groups = [{ x: 0, y: 0, w: 1920, h: 1080, tiles: [0, 1, 2] }];
const tiles = [{ group: 0 }, { group: 0 }, { group: 0 }];
const metrics = label_px => ({ gap: 10, pad: 10, label: label_px, group_gap: 22, strip: 150 });
const filmstrip = (area_h, label_px) => JSON.parse(JSON.stringify(ctx.api.compute(true, groups, tiles, 1600, area_h, metrics(label_px), 0)));

const cases = [];
cases.push(["filmstrip tile is positive on a short area at font 32", () => filmstrip(150, 50).tile_rects[0].h > 0, true]);
cases.push(["filmstrip tile keeps a floor for every area and label size", () => {
  const bad = [];
  for (let area_h = 150; area_h <= 1400; area_h += 25) {
    for (let label_px = 20; label_px <= 50; label_px += 5) {
      const th = filmstrip(area_h, label_px).tile_rects[0].h;
      if (!(th >= 16)) bad.push(area_h + "/" + label_px + "=" + th);
    }
  }
  return bad;
}, []]);
cases.push(["filmstrip tile is unchanged where the label fits", () => filmstrip(1080, 22).tile_rects[0].h, 150 - 22 - 10]);
cases.push(["filmstrip tile ends on the area's bottom edge", () => { const o = filmstrip(400, 50); return o.tile_rects[0].y + o.tile_rects[0].h; }, 400]);

const k = (over = {}) => Object.assign({ margin: 14, gap: 2, row_h: 10, row_mark_h: 16, name_h: 20, floor: 24, want_name: true, want_mark: true, want_count: true }, over);
const parts = (h, over) => { const p = ctx.api.header_parts(h, k(over)); return [p.name, p.mark, p.count, p.label].map(Boolean).join(","); };
// The full header takes 14 + 16 + 2 + 20 + 2 = 54 above the canvas, so it needs 78. Without the name it takes 32, so
// 56. The label alone takes 14 + 10 + 2 = 26, so 50.
cases.push(["a tall tile shows every part", () => parts(200), "true,true,true,true"]);
cases.push(["the name goes first", () => parts(77), "false,true,true,true"]);
cases.push(["then the mark and the count", () => parts(55), "false,false,false,true"]);
cases.push(["then the label", () => parts(49), "false,false,false,false"]);
cases.push(["the canvas keeps the floor at every level that shows a row", () => {
  const bad = [];
  for (let h = 0; h <= 300; h++) {
    const p = ctx.api.header_parts(h, k());
    if (p.label && p.canvas < 24) bad.push(h);
  }
  return bad;
}, []]);
cases.push(["a bigger font drops parts at a taller tile", () => parts(100, { row_h: 14, row_mark_h: 24, name_h: 40 }), "false,true,true,true"]);
cases.push(["an unnamed tile never asks for a name", () => parts(200, { want_name: false }), "false,true,true,true"]);
cases.push(["a new tile has no mark or count", () => parts(200, { want_mark: false, want_count: false }), "true,false,false,true"]);

let failed = 0;
for (const [name, run, want] of cases) {
  try {
    assert.deepStrictEqual(run(), want);
  } catch (e) {
    failed++;
    console.log("FAIL " + name + ": " + e.message.split("\n").slice(0, 6).join(" "));
  }
}
console.log((cases.length - failed) + "/" + cases.length + " overview layout cases pass");
process.exit(failed > 0 ? 1 : 0);
