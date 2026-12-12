// Runs features/overview/OverviewHints.js under node: the Reticle footer's title, key groups and closing keys for every
// overview mode, and that the keys match the ones the matching Overview.footer_text branch lists.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const file = path.join(__dirname, "../.config/quickshell/features/overview/OverviewHints.js");
const ctx = vm.createContext({});
vm.runInContext(fs.readFileSync(file, "utf8").replace(/^\.pragma.*$/m, "") + "\nthis.api = { compute };", ctx);

const base = { help_open: false, save_mode: false, naming: false, typing: false, share_mode: false, ws_mode: "", screen_pick: false, swap_address: "", carrying: false, marks: 0, esc_closes_search: false, ws_name: "3" };
const hints = over => JSON.parse(JSON.stringify(ctx.api.compute(Object.assign({}, base, over))));
const caps = h => h.groups.concat([{ keys: h.footer }]).flatMap(g => g.keys.map(k => k[0]));
const labels = h => h.groups.concat([{ keys: h.footer }]).flatMap(g => g.keys.map(k => k[1])).join(" | ");

// Each mode's exact keys, group by group then the footer block, as "cap label". A dropped or mislabeled key fails here.
const modes = [
  ["help", { help_open: true }, "HELP", ["? back", "Esc back", "q close"]],
  ["help in share", { help_open: true, share_mode: true }, "HELP", ["? back", "Esc back", "q cancel share"]],
  ["save", { save_mode: true }, "SAVE", ["Space mark", "V mark all here", "Enter name and save", "hjkl move", "[ ] window", "Tab special", "f view", "? help", "Esc cancel"]],
  ["save naming", { save_mode: true, naming: true }, "SAVE", ["Enter save", "Esc back to marking"]],
  ["search", { typing: true }, "SEARCH", ["Enter focus", "Tab/Down next", "S-Tab/Up previous", "? help", "Esc clear"]],
  ["search sharing", { typing: true, share_mode: true }, "SEARCH", ["Enter share", "Tab/Down next", "S-Tab/Up previous", "? help", "Esc clear"]],
  ["send workspace", { ws_mode: "monitor" }, "SEND WS", ["Enter send workspace 3 here", "hjkl monitor", "Ctrl hjkl monitor", "Ctrl 1-9 monitor", "? help", "w/s/Esc back", "q close"]],
  ["swap workspace", { ws_mode: "swap" }, "SWAP WS", ["Enter/W swap workspace 3 here", "hjkl workspace", "Ctrl hjkl monitor", "1-9 workspace", "Ctrl 1-9 monitor", "? help", "Esc cancel", "q close"]],
  ["screen pick", { screen_pick: true }, "SCREEN", ["Enter focus screen", "hjkl monitor", "Ctrl hjkl monitor", "Ctrl 1-9 monitor", "f view", "? help", "s/Esc back", "q close"]],
  ["screen pick sharing", { screen_pick: true, share_mode: true }, "SCREEN", ["Enter share screen", "r region", "hjkl monitor", "Ctrl hjkl monitor", "Ctrl 1-9 monitor", "f view", "? help", "s/Esc back", "q cancel"]],
  ["screen pick carrying", { screen_pick: true, carrying: true }, "SCREEN", ["m/Enter drop on screen", "hjkl monitor", "Ctrl hjkl monitor", "Ctrl 1-9 monitor", "f view", "? help", "s/Esc back", "q close"]],
  ["share", { share_mode: true }, "SHARE", ["hjkl move", "Ctrl hjkl monitor", "1-9 workspace", "Ctrl 1-9 monitor", "[ ] window", "Enter share window", "s screen", "r region", "Tab special", "/ search", "f view", "? help", "Esc cancel"]],
  ["swap window", { swap_address: "0xa" }, "SWAP WIN", ["m/Enter swap", "[ ] other window", "hjkl workspace", "? help", "Esc cancel"]],
  ["carry", { carrying: true }, "CARRY", ["hjkl workspace", "Ctrl hjkl monitor", "1-9 workspace", "Ctrl 1-9 monitor", "[ ] window", "s screen", "Tab special", "m/Enter drop", "? help", "Esc cancel"]],
  ["marks", { marks: 2 }, "MARK", ["Space mark", "V mark all", "m move 2", "x close 2", "hjkl move", "? help", "Esc clear marks"]],
  ["normal", {}, "NORMAL", ["hjkl tile", "Ctrl hjkl monitor", "1-9 workspace", "Ctrl 1-9 monitor", "[ ] cycle", "Enter focus", "m carry", "x close", "Space mark", "s screen", "w ws to monitor", "W swap ws", "/ search", "f filmstrip", "Tab special", "? help", "Esc/q close"]],
];
const pairs = h => h.groups.concat([{ keys: h.footer }]).flatMap(g => g.keys.map(k => k[0] + " " + k[1]));

const cases = [];
for (const [name, over, title, keys] of modes) {
  cases.push(["title of " + name, () => hints(over).title, title]);
  cases.push(["keys of " + name, () => pairs(hints(over)), keys]);
  cases.push(["shape of " + name, () => {
    const h = hints(over);
    return h.groups.length > 0 && h.groups.every(g => g.name && g.keys.length > 0 && g.keys.every(k => k.length === 2 && k[0] && k[1])) && Array.isArray(h.footer);
  }, true]);
}
// ReticleHintBar wraps whole groups, so a group longer than this overflows a portrait monitor instead of wrapping.
cases.push(["no group holds more than five caps", () => modes.filter(m => hints(m[1]).groups.some(g => g.keys.length > 5)).map(m => m[0]), []]);
cases.push(["normal puts help and close in the view group", () => hints({}).groups.find(g => g.name === "view").keys.map(k => k[0]), ["/", "f", "Tab", "?", "Esc/q"]]);
cases.push(["normal has no footer block", () => hints({}).footer, []]);
cases.push(["other modes close through the footer", () => caps(hints({ carrying: true })).slice(-2), ["?", "Esc"]]);
cases.push(["marks show their count", () => labels(hints({ marks: 3 })).indexOf("move 3") >= 0 && labels(hints({ marks: 3 })).indexOf("close 3") >= 0, true]);
cases.push(["marks win over normal but not carry", () => [hints({ marks: 2, carrying: true }).title, hints({ marks: 2 }).title], ["CARRY", "MARK"]]);
cases.push(["save wins over search and carry", () => hints({ save_mode: true, typing: true, carrying: true }).title, "SAVE"]);
cases.push(["help wins over everything", () => hints({ help_open: true, save_mode: true, typing: true }).title, "HELP"]);
cases.push(["a workspace mode names the workspace", () => [hints({ ws_mode: "monitor" }), hints({ ws_mode: "swap" })].map(h => labels(h).indexOf("workspace 3") >= 0), [true, true]]);
cases.push(["search Esc closes from a fresh search, else clears", () => [hints({ typing: true, esc_closes_search: true }).footer[1][1], hints({ typing: true }).footer[1][1]], ["close", "clear"]]);
cases.push(["search Enter follows share, carry, focus", () => [hints({ typing: true, share_mode: true }), hints({ typing: true, carrying: true }), hints({ typing: true })].map(h => h.groups[0].keys[0][1]), ["share", "drop here", "focus"]]);
cases.push(["screen pick offers region only while sharing", () => [hints({ screen_pick: true, share_mode: true }), hints({ screen_pick: true })].map(h => caps(h).indexOf("r") >= 0), [true, false]]);
cases.push(["carry drops with m or Enter", () => caps(hints({ carrying: true })).indexOf("m/Enter") >= 0, true]);

let failed = 0;
for (const [name, run, want] of cases) {
  try {
    assert.deepStrictEqual(run(), want);
  } catch (e) {
    failed++;
    console.log("FAIL " + name + ": " + e.message.split("\n").slice(0, 6).join(" "));
  }
}
console.log((cases.length - failed) + "/" + cases.length + " overview hints cases pass");
process.exit(failed > 0 ? 1 : 0);
