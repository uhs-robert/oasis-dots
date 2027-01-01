// Runs the Job console grouping in KeeptabsFormat.js under node: which rows carry a section rule, and its label.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/keeptabs/views/KeeptabsFormat.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { rule_for };", context);
const { rule_for } = context.api;

const rules = (...states) => {
  const sessions = states.map(state => ({ state }));
  return sessions.map((_, i) => {
    const rule = rule_for(sessions, i);
    return rule ? rule.label : null;
  });
};

const cases = [
  ["each group gets one rule with its count", () => rules("waiting", "done", "done", "running", "idle"),
    ["NEEDS YOU · 1", "DONE · 2", null, "RUNNING · 1", "IDLE · 1"]],
  ["an empty group has no rule", () => rules("running", "running"), ["RUNNING · 2", null]],
  ["unknown and missing states count as idle", () => rules("idle", "paused", undefined), ["IDLE · 3", null, null]],
  ["only the waiting rule is marked", () => ["waiting", "done"].map(state => rule_for([{ state }], 0).waiting), [true, false]],
  ["out of range has no rule", () => [rule_for([], 0), rule_for([{ state: "done" }], 1)], [null, null]],
];

let failed = 0;
for (const [name, fn, want] of cases) {
  try {
    assert.deepStrictEqual(JSON.parse(JSON.stringify(fn())), want);
  } catch (e) {
    failed++;
    console.error("FAIL " + name + ": " + e.message);
  }
}
if (failed) process.exit(1);
console.log("keeptabs_groups: " + cases.length + " cases ok");
