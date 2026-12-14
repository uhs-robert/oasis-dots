// Runs KeeptabsCompact.js under node: which glyph and count the compact KeepTabs module shows.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/bar/KeeptabsCompact.js"), "utf8");
const T = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { total_sessions, compact_group };", T);
const K = T.api;
const plain = v => JSON.parse(JSON.stringify(v));

const wait = { glyph: "W", count: "1", color: "#a" };
const done = { glyph: "D", count: "2", color: "#b" };
const run = { glyph: "R", count: "3", color: "#c", rise: 1024 };
const idle = { glyph: "I", count: "", color: "#d" };
const tip = "WAITING\tt (a)\nDONE\tt (b)\nDONE\tt (c)\nRUNNING\tt (d)\nIDLE\tt (e)\n\nusage: 5%";

const cases = [
  ["total counts every session line, idle included", () => K.total_sessions(tip), 5],
  ["usage rows are not sessions", () => K.total_sessions("\n\n5h: 40%"), 0],
  ["waiting wins over done and running", () => K.compact_group([wait, done, run], tip).glyph, "W"],
  ["done wins over running", () => K.compact_group([done, run], tip).glyph, "D"],
  ["running shows with its bob", () => plain(K.compact_group([run], "RUNNING\tt (a)")), { glyph: "R", count: "1", color: "#c", rise: 1024 }],
  ["idle alone shows the total", () => plain(K.compact_group([idle], "IDLE\ta\nIDLE\tb")), { glyph: "I", count: "2", color: "#d" }],
  ["the count is the total, not the winner's", () => K.compact_group([wait, done], tip).count, "5"],
  ["no tooltip falls back to the group counts", () => K.compact_group([wait, done], "").count, "3"],
  ["an idle group with no tooltip counts as one", () => K.compact_group([idle], "").count, "1"],
  ["no groups shows nothing", () => K.compact_group([], tip), null],
  ["the input groups are not changed", () => { const g = [wait]; K.compact_group(g, tip); return g[0].count; }, "1"],
];

let failed = 0;
for (const [name, fn, want] of cases) {
  try {
    assert.deepStrictEqual(fn(), want);
  } catch (e) {
    failed++;
    console.error("FAIL " + name + ": " + e.message);
  }
}
if (failed) process.exit(1);
console.log("keeptabs_compact: " + cases.length + " cases ok");
