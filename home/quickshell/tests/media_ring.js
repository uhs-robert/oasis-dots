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
const pressed = (dx, dy, current) => JSON.parse(JSON.stringify(T.press(dx, dy, current, 53, 9)));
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
  ["a press on the ring away from the knob seeks to the pointer", () => assert.deepStrictEqual(pressed(50, 0, 0), { position: 0.25, seek: true })],
  // Either half of the knob at 12 o'clock, which reads as the far end of the track on one side.
  ["a press on the knob at the start stays there, and drags on from there", () => [-5, 5].forEach(dx => {
    assert.deepStrictEqual(pressed(dx, -53, 0), { position: 0, seek: false });
    near([clamp(T.drag(0, T.ratio_at(dx, -53), 0.25))], [dx < 0 ? 0.25 + 1 - T.ratio_at(dx, -53) : 0.25 - T.ratio_at(dx, -53)]);
  })],
  ["a press on the knob at the end stays there, and drags back from there", () => [-5, 5].forEach(dx => {
    assert.deepStrictEqual(pressed(dx, -53, 1), { position: 1, seek: false });
    near([clamp(T.drag(1, T.ratio_at(dx, -53), 0.75))], [dx < 0 ? 1 - (T.ratio_at(dx, -53) - 0.75) : 1 - (T.ratio_at(dx, -53) + 0.25)]);
  })],
];

let failed = 0;
for (const [name, fn] of cases) {
  try { fn(); console.log("ok   " + name); } catch (e) { failed++; console.log("FAIL " + name + "\n  " + e.message); }
}
process.exit(failed ? 1 : 0);
