// Runs the [ and ] section jump in KeeptabsFormat.js under node: which row the cursor lands on.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/keeptabs/views/KeeptabsFormat.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { section_jump };", context);
const { section_jump } = context.api;

const jump = (states, i, step) => section_jump(states.map(state => ({ state })), i, step);
const mixed = ["waiting", "waiting", "done", "done", "done", "running", "idle", "idle"];
const gaps = ["waiting", "idle", "idle"];

const cases = [
  ["] from mid-section goes to the next section's first row", jump(mixed, 3, 1), 5],
  ["[ from mid-section goes to the previous section's first row", jump(mixed, 3, -1), 0],
  ["] from a section's first row", jump(mixed, 2, 1), 5],
  ["] wraps from the last section", jump(mixed, 7, 1), 0],
  ["[ wraps from the first section", jump(mixed, 1, -1), 6],
  ["] skips states with no sessions", jump(gaps, 0, 1), 1],
  ["[ skips states with no sessions", jump(gaps, 2, -1), 0],
  ["] in the only section goes to its first row", jump(["running", "running", "running"], 2, 1), 0],
  ["[ in the only section goes to its first row", jump(["running", "running", "running"], 1, -1), 0],
  ["unknown states share the idle section", jump(["done", "idle", "paused"], 0, -1), 1],
  ["an empty list keeps the index", jump([], 0, 1), 0],
];

let failed = 0;
for (const [name, got, want] of cases) {
  try {
    assert.strictEqual(got, want);
  } catch (e) {
    failed++;
    console.error("FAIL " + name + ": " + e.message);
  }
}
if (failed) process.exit(1);
console.log("keeptabs_sections: " + cases.length + " cases ok");
