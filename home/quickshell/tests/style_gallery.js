// The Settings style gallery: every style has a place in Style.order and a description, and the cursor math of
// features/settings/GalleryMoves.js.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const qs = path.join(__dirname, "../.config/quickshell");
const read = file => fs.readFileSync(path.join(qs, file), "utf8");

const M = vm.createContext({});
vm.runInContext(read("features/settings/GalleryMoves.js").replace(/^\.pragma.*$/m, "") + "\nthis.api = { step, page, columns_for, half_page_rows };", M);
const { step, page, columns_for, half_page_rows } = M.api;

const order = JSON.parse(/property var order: (\[[^\]]*\])/.exec(read("theme/Style.qml"))[1]);
// The names Styles.build returns.
const built = [...read("styles/index.js").matchAll(/^\s*"(\w+)": style\(/gm)].map(m => m[1]);
// A style's tokens.js sets its blurb as a literal.
const blurb = name => {
  const file = "styles/" + name + "/tokens.js";
  const found = fs.existsSync(path.join(qs, file)) && /\bblurb: "([^"]+)"/.exec(read(file));
  return found ? found[1] : "";
};

const cases = [
  ["styles are found", () => built.length >= 16, true],
  ["every style has a place in Style.order", () => built.filter(n => !order.includes(n)), []],
  ["every name in Style.order is a style", () => order.filter(n => !built.includes(n)), []],
  ["every style has a description", () => built.filter(n => !blurb(n)), []],
  ["no two styles share a description", () => new Set(built.map(blurb)).size, built.length],

  ["h leaves from the first column", () => [0, 4, 12].map(i => step(i, "h", 4, 16)), [-1, -1, -1]],
  ["h and l move along a row", () => [step(5, "h", 4, 16), step(5, "l", 4, 16)], [4, 6]],
  ["l stops at the last column", () => step(3, "l", 4, 16), 3],
  ["j and k move between rows", () => [step(5, "j", 4, 16), step(5, "k", 4, 16)], [9, 1]],
  ["j and k stop at the edges", () => [step(13, "j", 4, 16), step(2, "k", 4, 16)], [13, 2]],
  ["j into a short last row takes its last card", () => step(7, "j", 4, 10), 9],
  ["j on a short last row stays", () => step(8, "j", 4, 10), 8],
  ["l stops at the last card", () => step(9, "l", 4, 10), 9],
  ["a page stays in its column", () => [page(1, 2, 4, 16), page(13, -2, 4, 16), page(1, 9, 4, 16)], [9, 5, 13]],
  ["half a page follows the visible rows", () => [4, 3, 6, 8].map(n => half_page_rows(n * 150 - 8, 142, 8)), [2, 1, 3, 4]],
  ["half a page is at least one row", () => [half_page_rows(142, 142, 8), half_page_rows(0, 142, 8)], [1, 1]],
  ["columns follow the width", () => [columns_for(900, 150, 8, 4), columns_for(400, 150, 8, 4), columns_for(100, 150, 8, 4)], [4, 2, 1]],
];

let failed = 0;
for (const [name, run, want] of cases) {
  try {
    assert.deepStrictEqual(JSON.parse(JSON.stringify(run())), want);
  } catch (e) {
    failed++;
    console.error("FAIL " + name + ": " + e.message);
  }
}
if (failed) process.exit(1);
console.log("style gallery: " + cases.length + " checks passed");
