// The order Tooltip.commit() assigns in. TooltipShelf's Text is bound to `text` and `plain` and reparses on each
// assignment, so a stranger's text must never stand beside plain = false, even between two lines.
"use strict";
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/popups/Tooltip.qml"), "utf8");
const commit = source.match(/^    function commit\(\) \{\n[\s\S]*?^    \}\n/m)[0];

const markup = "<img src=probe.png>";
const state = { text: "", plain: false };
const root = new Proxy(state, {
  set(target, key, value) {
    target[key] = value;
    assert(target.plain || target.text !== markup, "markup is parsed as rich text after setting " + key);
    return true;
  },
});
const context = vm.createContext({ root, Popups: { open_name: "" } });
vm.runInContext(commit, context);

Object.assign(state, { island_of: () => ({ parent: {} }), screen_of: () => "" });
const show = (text, plain) => {
  Object.assign(state, { pending_text: text, pending_plain: plain, pending_title: "", pending_item: {} });
  context.commit();
  assert.strictEqual(state.text, text);
  assert.strictEqual(state.plain, plain);
};
// Arriving from a rich tooltip, then leaving for one.
show("<b>rich</b>", false);
show(markup, true);
show("<b>rich</b>", false);
console.log("tooltip_plain ok");
