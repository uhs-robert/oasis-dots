// Runs Popup.qml's wrap_index and grid_index under node: list wrap with one column, edge-stopping moves in a grid,
// the short last row and the row above the grid.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/popups/frames/Popup.qml"), "utf8");
const pick = name => source.match(new RegExp("^    function " + name + "\\([^]*?^    }$", "m"))[0].replace(/^    function /, "function ");
const context = vm.createContext({});
vm.runInContext(pick("wrap_index") + "\n" + pick("grid_index") + "\nthis.api = { grid_index };", context);
const g = context.api.grid_index;

const cases = [
  ["one column wraps j and k", () => [g(2, 0, 1, 3, 1, 0), g(0, 0, -1, 3, 1, 0)], [0, 2]],
  ["one column with a switch row wraps through -1", () => [g(0, 0, -1, 3, 1, -1), g(-1, 0, -1, 3, 1, -1), g(2, 0, 1, 3, 1, -1)], [-1, 2, -1]],
  ["one column ignores h and l", () => [g(1, 1, 0, 3, 1, 0), g(1, -1, 0, 3, 1, 0)], [1, 1]],
  ["grid j and k move a row", () => [g(0, 0, 1, 5, 2, 0), g(3, 0, -1, 5, 2, 0)], [2, 1]],
  ["grid j from the row above a short row lands on its last item", () => g(3, 0, 1, 5, 2, 0), 4],
  ["grid j at the last row stays", () => [g(4, 0, 1, 5, 2, 0), g(3, 0, 1, 4, 2, 0)], [4, 3]],
  ["grid h and l move within a row and stop at its ends", () => [g(0, 1, 0, 5, 2, 0), g(1, 1, 0, 5, 2, 0), g(1, -1, 0, 5, 2, 0), g(0, -1, 0, 5, 2, 0)], [1, 1, 0, 0]],
  ["grid l stops at the end of a short row", () => g(4, 1, 0, 5, 2, 0), 4],
  ["grid k from the top row goes to the row above, if any", () => [g(1, 0, -1, 4, 2, -1), g(1, 0, -1, 4, 2, 0)], [-1, 1]],
  ["grid j from the row above enters item 0", () => [g(-1, 0, 1, 4, 2, -1), g(-1, 0, 1, 0, 2, -1)], [0, -1]],
  ["two columns with a partial last row: j keeps the column, l stops on a lone last item, k returns, j from the row above lands on it", () => [g(3, 0, 1, 7, 2, 0), g(6, 1, 0, 7, 2, 0), g(6, 0, -1, 7, 2, 0), g(5, 0, 1, 7, 2, 0)], [5, 6, 4, 6]],
];

for (const [name, run, want] of cases) {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(run())), want, name);
}
console.log("grid_index: " + cases.length + " ok");
