// Runs the pure maths in features/tray/PeakTray.js: the grid's rows and cells and the menu list's row stepping and
// digit picks. The grid's own h/j/k/l step is Popup.qml's grid_index, covered by grid_index.js.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/tray/PeakTray.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma library/m, "") + "\nthis.api = { columns, row_count, cell_pos, selectable, step_row, first_row, pick_row, row_number };", context);
const api = context.api;
const plain = value => JSON.parse(JSON.stringify(value));

const row = (enabled = true, separator = false) => ({ enabled, separator });
const menu = [row(), row(true, true), row(), row(false), row(), row()];

const cases = [
  ["three columns", () => api.columns, 3],
  ["rows of a grid", () => [0, 1, 3, 4, 6, 7].map(n => api.row_count(n, 3)), [0, 1, 1, 2, 2, 3]],
  ["cell position", () => [0, 2, 3, 7].map(i => plain(api.cell_pos(i, 3))), [{ row: 0, col: 0 }, { row: 0, col: 2 }, { row: 1, col: 0 }, { row: 2, col: 1 }]],
  ["a separator and a disabled row are not selectable", () => menu.map(api.selectable), [true, false, true, false, true, true]],
  ["step down skips a separator", () => api.step_row(menu, 0, 1), 2],
  ["step down skips a disabled row", () => api.step_row(menu, 2, 1), 4],
  ["step down wraps to the first row", () => api.step_row(menu, 5, 1), 0],
  ["step up wraps to the last row", () => api.step_row(menu, 0, -1), 5],
  ["step up skips a disabled row", () => api.step_row(menu, 4, -1), 2],
  ["step from nothing lands on the first row down and the last up", () => [api.step_row(menu, -1, 1), api.step_row(menu, -1, -1)], [0, 5]],
  ["step stays when nothing else can be picked", () => api.step_row([row(), row(false)], 0, 1), 0],
  ["step over an empty list stays", () => api.step_row([], 0, 1), 0],
  ["first row", () => [api.first_row(menu), api.first_row([row(true, true), row(false), row()]), api.first_row([])], [0, 2, -1]],
  ["digits pick the nth selectable row", () => [1, 2, 3, 4, 5].map(d => api.pick_row(menu, d)), [0, 2, 4, 5, -1]],
  ["digit zero and ten pick nothing", () => [api.pick_row(menu, 0), api.pick_row(menu, 10)], [-1, -1]],
  ["row numbers follow the selectable count", () => menu.map((r, i) => api.row_number(menu, i)), [1, 0, 2, 0, 3, 4]],
  ["row numbers stop after nine", () => api.row_number(Array.from({ length: 12 }, () => row()), 10), 0],
];

let failed = 0;
for (const [name, run, expected] of cases) {
  try {
    assert.deepStrictEqual(plain(run()), expected);
  } catch (e) {
    failed++;
    console.log("FAIL " + name + ": " + e.message.split("\n").slice(0, 6).join(" "));
  }
}
if (failed) process.exit(1);
console.log("peak_tray: " + cases.length + " ok");
