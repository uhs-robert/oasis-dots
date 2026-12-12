// Runs BluetoothPopup.qml's reticle_step under node, over Popup.qml's real grid_index: the power row, the crossing
// between the paired and nearby grids in both directions, the column held across it, and an empty paired grid.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const qml = rel => fs.readFileSync(path.join(__dirname, "../.config/quickshell/features", rel), "utf8");
const pick = (source, name) => source.match(new RegExp("^    function " + name + "\\([^]*?^    }$", "m"))[0].replace(/^    function /, "function ");
const popup = qml("popups/frames/Popup.qml");
const bluetooth = qml("bluetooth/BluetoothPopup.qml");

// `root` stands in for the popup: reticle_step reads its state and calls its grid_index.
const context = vm.createContext({});
vm.runInContext([pick(popup, "wrap_index"), pick(popup, "grid_index"), pick(bluetooth, "reticle_step"),
  "const root = { selected: 0, devices: [], rows: [], has_adapter: true, reticle_columns: 2, grid_index };",
  "this.api = { root, step: (s, dx, dy, paired, nearby, adapter = true) => { root.selected = s; root.devices = new Array(paired); root.rows = new Array(paired + nearby); root.has_adapter = adapter; return reticle_step(dx, dy); } };"].join("\n"), context);
const step = context.api.step;

const cases = [
  ["j from the power row enters the first device", () => step(-1, 0, 1, 3, 2), 0],
  ["j from the power row with no devices stays", () => step(-1, 0, 1, 0, 0), -1],
  ["h and l on the power row stay", () => [step(-1, 1, 0, 3, 2), step(-1, -1, 0, 3, 2)], [-1, -1]],
  ["k from the first paired row goes to the power row", () => step(1, 0, -1, 4, 2), -1],
  ["k from the first paired row stays when the adapter is missing", () => step(1, 0, -1, 4, 2, false), 1],
  ["j inside the paired grid moves a row", () => step(0, 0, 1, 4, 2), 2],
  ["j from the last paired row crosses to nearby, same column", () => [step(2, 0, 1, 4, 3), step(3, 0, 1, 4, 3)], [4, 5]],
  ["j crossing clamps to the last nearby cell", () => step(3, 0, 1, 4, 1), 4],
  ["j from a short last paired row crosses to nearby", () => step(4, 0, 1, 5, 2), 5],
  ["j with no nearby devices stays on the last paired row", () => step(3, 0, 1, 4, 0), 3],
  ["k from the first nearby row crosses back, same column", () => [step(4, 0, -1, 4, 3), step(5, 0, -1, 4, 3)], [2, 3]],
  ["k crossing back clamps to the last paired cell", () => step(4, 0, -1, 3, 4), 2],
  ["k from the first nearby row with no paired devices goes to the power row", () => step(0, 0, -1, 0, 3), -1],
  ["k from nearby with no paired devices and no adapter stays", () => step(0, 0, -1, 0, 3, false), 0],
  ["j inside the nearby grid moves a row", () => step(2, 0, 1, 2, 4), 4],
  ["h and l move within a nearby row", () => [step(2, 1, 0, 2, 3), step(3, -1, 0, 2, 3)], [3, 2]],
  ["a column round trip returns to the start", () => { const there = step(3, 0, 1, 4, 3); return step(there, 0, -1, 4, 3); }, 3],
];

for (const [name, run, want] of cases) {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(run())), want, name);
}
console.log("reticle_bt_step: " + cases.length + " ok");
