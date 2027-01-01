// Runs GoldenEye's status board logic under node: the tally's order, the table's headings, and when context and limits warn.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const views = path.join(__dirname, "../.config/quickshell/features/keeptabs/views");
function load(file, names, globals) {
  const source = fs.readFileSync(path.join(views, file), "utf8");
  const context = vm.createContext(Object.assign({}, globals));
  vm.runInContext(source.replace(/^\.(pragma|import).*$/gm, "") + `\nthis.api = { ${names} };`, context);
  return context.api;
}

const Fmt = load("KeeptabsFormat.js", "group_of, context_hot");
const Lines = load("../../../styles/goldeneye/BoardLines.js", "lines");
const { order, words, lines, limit_tag } = load("BoardState.js", "order, words, lines, limit_tag", { Fmt, Lines });

const of = (...states) => states.map(state => ({ state }));
const table = (...states) => lines(of(...states)).map(l => l.head ? "# " + l.state : l.index);

const cases = [
  ["each run of one state gets one heading, and rows keep their session index",
    () => table("waiting", "done", "running", "running"),
    ["# waiting", 0, "# done", 1, "# running", 2, 3]],
  ["unknown and missing states join standby", () => table("idle", "paused", undefined), ["# idle", 0, 1, 2]],
  ["no sessions, no lines", () => table(), []],
  ["the tally reads in keeptabs-pick's list order, each state with its word",
    () => order.map(s => s + ": " + words[s]),
    ["waiting: AWAITING ORDERS", "done: COMPLETED", "running: IN PROGRESS", "idle: STANDBY"]],
  ["context is hot from 85%", () => [null, 84, 85, 100].map(Fmt.context_hot), [false, false, true, true]],
  ["a limit is tagged once Claude warns, and as hit from 100%",
    () => [limit_tag(false, 79), limit_tag(true, 80), limit_tag(true, 99), limit_tag(true, 100), limit_tag(true, 104)],
    ["", "NEAR LIMIT", "NEAR LIMIT", "LIMIT HIT", "LIMIT HIT"]],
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
console.log("keeptabs_board: " + cases.length + " cases ok");
