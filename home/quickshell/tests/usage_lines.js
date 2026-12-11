// Runs UsageLines.js under node: the `claude -p /usage` line formats ClaudeUsageState turns into rows.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/keeptabs/UsageLines.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { parse };", context);
const parse = text => JSON.parse(JSON.stringify(context.api.parse(text)));

const cases = [
  ["an extra clause before the reset", "Current week (Fable): 6% used · day 1 of 7 · resets Dec 18, 5am", [{ label: "Current week (Fable)", percent: 6, resets: "Dec 18, 5am" }]],
  ["the old dot format", "Current session: 15% used · resets Aug 31, 11pm (America/New_York)", [{ label: "Current session", percent: 15, resets: "Aug 31, 11pm (America/New_York)" }]],
  ["the dash format", "Current week (all models): 40% used - resets Nov 2, 9am", [{ label: "Current week (all models)", percent: 40, resets: "Nov 2, 9am" }]],
  ["no reset", "Current week (Opus): 3% used", [{ label: "Current week (Opus)", percent: 3, resets: "" }]],
  ["a line that is not usage", "Hello there\nTotal cost: $1.00", []],
];

let failed = 0;
for (const [name, text, expected] of cases) {
  try {
    assert.deepStrictEqual(parse(text), expected);
  } catch (e) {
    failed++;
    console.error("FAIL " + name + ": " + e.message.split("\n")[0]);
  }
}
if (failed > 0) {
  console.error(failed + " failed");
  process.exit(1);
}
console.log("usage_lines: " + cases.length + " ok");
