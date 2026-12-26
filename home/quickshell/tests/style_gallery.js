// The Settings style gallery: every style has a place in Style.order, a description and a shipped picture, and the
// cursor math of features/settings/GalleryMoves.js.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const qs = path.join(__dirname, "../.config/quickshell");
const read = file => fs.readFileSync(path.join(qs, file), "utf8");

const M = vm.createContext({});
vm.runInContext(read("features/settings/GalleryMoves.js").replace(/^\.pragma.*$/m, "") + "\nthis.api = { step, page, half_page_cells };", M);
const { step, page, half_page_cells } = M.api;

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

  ["every style has a shipped picture, shot by demo/style-pictures.sh", () => built.filter(n => !fs.existsSync(path.join(qs, "assets/style-previews", n + ".webp"))), []],

  ["h leaves from the first style", () => step(0, "h", 16), -1],
  ["h and l walk the strip", () => [step(5, "h", 16), step(5, "l", 16)], [4, 6]],
  ["l stops at the last style", () => step(15, "l", 16), 15],
  ["j and k do not move", () => [step(5, "j", 16), step(5, "k", 16)], [5, 5]],
  ["a page stops at both ends", () => [page(5, 2, 16), page(5, -2, 16), page(1, -4, 16), page(14, 4, 16)], [7, 3, 0, 15]],
  ["half a page follows the visible cells", () => [4, 6, 9].map(n => half_page_cells(n * 140, 140)), [2, 3, 4]],
  ["half a page is at least one cell", () => [half_page_cells(140, 140), half_page_cells(0, 140)], [1, 1]],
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
