// Runs the Job console grouping in KeeptabsFormat.js under node: which rows carry a section rule, its label, and
// the count per state.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/keeptabs/views/KeeptabsFormat.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { rule_for, state_counts, group_label };", context);
const { rule_for, state_counts, group_label } = context.api;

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
  ["a rule names its group, for its color", () => ["waiting", "paused"].map(state => rule_for([{ state }], 0).group), ["waiting", "idle"]],
  ["out of range has no rule", () => [rule_for([], 0), rule_for([{ state: "done" }], 1)], [null, null]],
  ["no sessions leaves every state at zero, in list order", () => Object.entries(state_counts([])),
    [["waiting", 0], ["done", 0], ["running", 0], ["idle", 0]]],
  ["counts follow the grouping rules, unknown and missing as idle", () => state_counts(["waiting", "done", "done", "paused", undefined].map(state => ({ state }))),
    { waiting: 1, done: 2, running: 0, idle: 2 }],
  ["a two digit count", () => state_counts(Array.from({ length: 12 }, () => ({ state: "running" }))).running, 12],
  ["a state's label is its group's", () => ["waiting", "paused"].map(group_label), ["NEEDS YOU", "IDLE"]],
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
