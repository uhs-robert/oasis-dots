// Runs features/bar/Effects.js under node: which leading folders a directory change leaves standing.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const file = path.join(__dirname, "../.config/quickshell/features/bar/Effects.js");
const ctx = vm.createContext({});
vm.runInContext(fs.readFileSync(file, "utf8").replace(/^\.pragma.*$/m, ""), ctx);

const cases = [
  ["a sibling keeps the parents", "~/site/src", "~/site/public", "~/site/"],
  ["a subfolder keeps the old path", "~/site", "~/site/img", "~/site/"],
  ["going up keeps the whole new path", "~/site/src", "~/site", "~/site"],
  ["another tree keeps nothing", "~/notes", "/etc", ""],
  ["a folder that only starts alike is not shared", "~/site", "~/site-old", "~/"],
  ["paths elided to different starts keep nothing", "…ite/src/app", "…e/src/lib", ""],
  ["an empty path keeps nothing", "", "~/site", ""],
  ["a path that first appears keeps no root slash", "", "/etc", ""],
  ["the root keeps its slash", "/", "/etc", "/"],
];

let failed = 0;
for (const [name, before, after, want] of cases) {
  try {
    assert.strictEqual(ctx.shared_folders(before, after), want);
  } catch (e) {
    failed++;
    console.error("FAIL " + name + ": " + e.message);
  }
}
if (failed) process.exit(1);
console.log("directory effects: " + cases.length + " cases passed");
