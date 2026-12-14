// Runs the pure maths in features/tray/ReticleTray.js: the grid's rows and cells, the menu list's row stepping and
// digit picks, and how a delayed pick finds its entry again. The grid's own h/j/k/l step is Popup.qml's grid_index, covered by
// grid_index.js.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/tray/ReticleTray.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma library/m, "") + "\nthis.api = { columns, columns_for, cell_width, selectable, step_row, first_row, pick_row, row_number, resolve_entry, norm, find_window };", context);
const api = context.api;
const plain = value => JSON.parse(JSON.stringify(value));

const row = (enabled = true, separator = false) => ({ enabled, separator });
const menu = [row(), row(true, true), row(), row(false), row(), row()];
const entry_a = { id: "a", text: "Open", enabled: true };
const entry_b = { id: "b", text: "Quit", enabled: true };
const entry_c = { id: "c", text: "Open", enabled: true };
const entry_d = { id: "d", text: "Open", enabled: true };

const cases = [
  ["three columns", () => api.columns, 3],
  ["a wide cell keeps three columns", () => api.columns_for(400, 8, 100), 3],
  ["a cell exactly at the minimum keeps three columns", () => api.columns_for(3 * 100 + 2 * 8, 8, 100), 3],
  ["a cell one pixel under the minimum drops to two columns", () => api.columns_for(3 * 100 + 2 * 8 - 3, 8, 100), 2],
  ["a narrow popup drops to two columns", () => api.columns_for(270, 8, 100), 2],
  ["a grid not laid out yet keeps three columns", () => api.columns_for(0, 8, 100), 3],
  ["a cell is a column's share, so three cells and their gaps fill the width", () => 3 * api.cell_width(400, 8, 3) + 2 * 8, 400],
  ["two columns split the width in halves", () => api.cell_width(300, 8, 2), 146],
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
  ["resolve finds the same entry wherever it moved", () => api.resolve_entry([entry_b, entry_a], entry_a, 0, "Open"), entry_a],
  ["resolve finds a rebuilt entry by the same text at the index", () => api.resolve_entry([entry_c, entry_b], entry_a, 0, "Open"), entry_c],
  ["resolve drops a look-alike when the text is not unique", () => api.resolve_entry([entry_c, entry_d], entry_a, 0, "Open"), null],
  ["resolve finds the one entry with that text at the index", () => api.resolve_entry([entry_b, entry_c], entry_a, 1, "Open"), entry_c],
  ["resolve drops a pick whose entry and text are gone", () => [api.resolve_entry([entry_b], entry_a, 0, "Open"), api.resolve_entry([], null, 0, "Open")], [null, null]],
  ["resolve drops a disabled entry", () => api.resolve_entry([{ text: "Open", enabled: false }], null, 0, "Open"), null],
  ["find_window matches a class by the id without its tray suffix", () => api.find_window(["kitty", "eu.betterbird.Betterbird"], "Betterbird_systray_icon", ""), 1],
  ["find_window matches the title exactly when the id does not", () => api.find_window(["kitty", "slack"], "x", "Slack"), 1],
  ["find_window skips windows with no class", () => api.find_window(["", "kitty"], "kitty", ""), 1],
  ["find_window finds nothing for an app with no window", () => [api.find_window(["kitty"], "discord", "Discord"), api.find_window([], "discord", "")], [-1, -1]],
  ["find_window does not let a short id claim a window", () => api.find_window(["kitty"], "k", ""), -1],
  ["find_window prefers the class that is the id over a short class inside it", () => api.find_window(["St", "steam"], "steam", "Steam"), 1],
  ["find_window does not match an app with only a short class inside its id", () => api.find_window(["St"], "steam", "Steam"), -1],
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
console.log("reticle_tray: " + cases.length + " ok");
