// Runs Style.look_group and Style.ordered_choices, read from Style.qml, against made-up styles: which values of a Theme
// options list are style looks, and the order they are listed and stepped in.
"use strict";
const fs = require("fs");
const path = require("path");
const assert = require("assert");

const style = fs.readFileSync(path.join(__dirname, "../.config/quickshell/theme/Style.qml"), "utf8");
const source = name => {
  const found = style.match(new RegExp(`^    function ${name}\\([^]*?^    \\}$`, "m"));
  assert.ok(found, `Style.qml has no ${name}`);
  return found[0];
};
const literal = name => new Function("return " + style.match(new RegExp(`readonly property var ${name}: (.*)$`, "m"))[1])();

const root = {
  made_for_style: literal("made_for_style"),
  ungrouped_rows: literal("ungrouped_rows"),
  borrow_names: { workspace_art: {}, overview_skin: {}, grid_layout: {} },
  names: ["crt", "terminal", "nes"],
  saved_name: "crt",
  styles: {
    crt: { workspace_art: "tubes", overview_skin: "", grid_layout: "grid" },
    terminal: { workspace_art: "", overview_skin: "scope", grid_layout: "grid" },
    nes: { workspace_art: "slimes", overview_skin: "", grid_layout: "grid" }
  }
};
new Function("root", `${source("look_group")}\n${source("ordered_choices")}\nroot.look_group = look_group; root.ordered_choices = ordered_choices;`)(root);

const arts = ["", "slimes", "keycaps", "qblock", "tubes"];
assert.deepStrictEqual(root.ordered_choices("workspace_art", arts), ["tubes", "slimes", "qblock", "", "keycaps"]);
assert.deepStrictEqual(arts, ["", "slimes", "keycaps", "qblock", "tubes"], "the source array was reordered");
assert.strictEqual(root.look_group("workspace_art", arts, "qblock"), "style", "a look made for a style that does not default to it");
assert.strictEqual(root.look_group("workspace_art", arts, ""), "generic", "the plain look, though a style defaults to it");

// CRT's own overview is the plain one: nothing moves above the other styles' looks, and it leads the rest.
assert.deepStrictEqual(root.ordered_choices("overview_skin", ["", "night", "scope"]), ["scope", "", "night"]);

assert.deepStrictEqual(root.ordered_choices("grid_layout", ["", "list", "grid"]), ["", "list", "grid"]);
assert.strictEqual(root.look_group("grid_layout", ["", "list", "grid"], "grid"), "", "an ungrouped row has no headings");
assert.strictEqual(root.look_group("font_family", ["VT323"], "VT323"), "", "a row that borrows nothing has no headings");

// A made-for entry whose value was renamed would silently fall back to Generic.
for (const [key, values] of Object.entries(root.made_for_style)) {
  const names = style.slice(style.indexOf("borrow_names")).match(new RegExp(`${key}: \\{([^}]*)\\}`))[1];
  for (const value of values) assert.ok(new RegExp(`(^|[ ,])${value}: "`).test(names), `made_for_style.${key} "${value}" has no label`);
}

console.log("look_order: ok");
