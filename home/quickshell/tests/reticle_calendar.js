// Runs the pure sum in features/clock/ReticleCalendar.js: the agenda window.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/clock/ReticleCalendar.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma library/m, "") + "\nthis.api = { window_start };", context);
const api = context.api;

const cases = [
  ["window keeps the index in view", () => [api.window_start(0, 10, 5), api.window_start(7, 10, 5), api.window_start(9, 10, 5)], [0, 3, 5]],
  ["window with fewer items than rows", () => api.window_start(1, 3, 5), 0],
];

let failed = 0;
for (const [name, run, expected] of cases) {
  try {
    assert.deepStrictEqual(run(), expected);
  } catch (e) {
    failed++;
    console.log("FAIL " + name + ": " + e.message.split("\n").slice(0, 6).join(" "));
  }
}
if (failed) process.exit(1);
console.log("reticle_calendar: " + cases.length + " ok");
