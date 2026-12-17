// Checks that every style sets a valid toggle_form for its Settings ON/OFF value, and that toggle_off_selected is set only where needed.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const qs = path.join(__dirname, "../.config/quickshell");
const forms = ["box", "pill", "brackets", "glyph"];
const lifted = ["ps2", "goldeneye", "oasis", "crt", "tie"];

const T = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(qs, "theme/StyleSchema.js"), "utf8").replace(/^\.pragma.*$/m, "") + "\nthis.tokens = tokens;", T);
const schema = name => T.tokens.find(k => k.name === name);

const cases = [
  ["toggle_form defaults to box", () => schema("toggle_form") && schema("toggle_form").value, "box"],
  ["the Reticle-only toggle_box is gone", () => schema("toggle_box"), undefined],
  ["toggle_off_selected defaults to transparent, keeping toggle_off", () => schema("toggle_off_selected") && schema("toggle_off_selected").value, "transparent"],
];

// A style's tokens.js (goldeneye keeps its in watch_tokens.js) sets the form as a literal.
for (const style of fs.readdirSync(path.join(qs, "styles"))) {
  const dir = path.join(qs, "styles", style);
  if (!fs.statSync(dir).isDirectory()) continue;
  const text = fs.readdirSync(dir).filter(f => f.endsWith("tokens.js")).map(f => fs.readFileSync(path.join(dir, f), "utf8")).join("\n");
  const set = [...text.matchAll(/toggle_form:\s*"([^"]*)"/g)].map(m => m[1]);
  cases.push([style + " sets toggle_form", () => set.length > 0, true]);
  cases.push([style + " toggle_form is valid", () => set.every(f => forms.includes(f)), true]);
  // Only the styles whose toggle_off is too faint on their selection fill lift it.
  cases.push([style + " toggle_off_selected only where the OFF value needs it", () => /toggle_off_selected:/.test(text), lifted.includes(style)]);
}

let failed = 0;
for (const [name, fn, want] of cases) {
  try { assert.deepStrictEqual(fn(), want); } catch (e) { failed++; console.error("FAIL " + name + ": " + e.message); }
}
if (failed) process.exit(1);
console.log("toggle_form: " + cases.length + " cases ok");
