// Runs MediaRing.js under node: where a click or drag on the Metroid media disc seeks to.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/media/MediaRing.js"), "utf8");
const T = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, ""), T);

const clamp = v => Math.max(0, Math.min(1, v));
// The seek positions a drag through these ratios produces.
const dragged = ratios => {
  let position = ratios[0];
  return ratios.slice(1).map((r, i) => clamp(position = T.drag(position, ratios[i], r)));
};
const near = (got, want) => assert.ok(got.length === want.length && got.every((v, i) => Math.abs(v - want[i]) < 1e-9), got + " is not " + want);

const cases = [
  ["12, 3, 6 and 9 o'clock are the quarters", () => near([T.ratio_at(0, -50), T.ratio_at(50, 0), T.ratio_at(0, 50), T.ratio_at(-50, 0)], [0, 0.25, 0.5, 0.75])],
  ["only the ring takes a press, not the art or the text beside it", () => assert.deepStrictEqual([0, 42, 53, 70].map(r => T.on_ring(r, 0, 40, 64)), [false, true, true, false])],
  ["a drag follows the pointer", () => near(dragged([0.2, 0.3, 0.25]), [0.3, 0.25])],
  ["a drag clockwise past 12 stays at the end until it comes back", () => near(dragged([0.9, 0.97, 0.05, 0.1, 0.95]), [0.97, 1, 1, 0.95])],
  ["a drag anticlockwise past 12 stays at the start until it comes back", () => near(dragged([0.05, 0.95, 0.9, 0.1]), [0, 0, 0.1])],
];

let failed = 0;
for (const [name, fn] of cases) {
  try { fn(); console.log("ok   " + name); } catch (e) { failed++; console.log("FAIL " + name + "\n  " + e.message); }
}
process.exit(failed ? 1 : 0);
