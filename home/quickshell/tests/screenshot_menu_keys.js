// The screenshot popup shows Screenshot.menu_rows' keys, but the Hyprland Screenshot submap is what presses them.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const read = rel => fs.readFileSync(path.join(__dirname, "../..", rel), "utf8");
const block = (source, open, close) => {
  const start = source.indexOf(open);
  const end = source.indexOf(close, start);
  assert(start >= 0 && end > start, "block not found: " + open);
  return source.slice(start + open.length, end);
};

const rows = vm.runInNewContext("[" + block(read("quickshell/.config/quickshell/features/screenshot/Screenshot.qml"), "property var menu_rows: [", "\n    ]") + "]");
const submap = block(read("hypr/.config/hypr/keymaps/submaps/screenshot/init.lua"), "binds = {", "\n  },")
  .split("\n").map(line => line.trim()).filter(line => line && !line.startsWith("--"));
const binds = submap.map(line => {
  const m = line.match(/^row\("(SHIFT \+ )?([A-Z])",\s*"(\w)"/);
  assert(m, "a submap bind this test cannot read: " + line);
  return { typed: m[1] ? m[2] : m[2].toLowerCase(), menu_key: m[3] };
});

const menu_keys = rows.flatMap(r => r.alt_key ? [r.key, r.alt_key] : [r.key]);
const sorted = keys => [...new Set(keys)].sort();
assert.deepStrictEqual(sorted(binds.map(b => b.menu_key)), sorted(menu_keys), "the submap and menu_rows name different keys");
// A key the menu shows must run its own row; only a key it does not show (Z) may stand in for another.
for (const b of binds) {
  if (menu_keys.includes(b.typed)) assert.strictEqual(b.menu_key, b.typed, "the submap key " + b.typed + " runs another row");
}
// The sets above still match when a shown key has no bind of its own and an alias (Z sends r) covers for it.
for (const key of menu_keys) {
  assert(binds.some(b => b.typed === key && b.menu_key === key), "no submap bind types " + key + " for its row");
}
console.log(binds.length + " screenshot submap keys match the menu");
