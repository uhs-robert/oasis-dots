// Runs core/SpecialWorkspaces.js under node: the special workspace each monitor shows, seeded from `hyprctl -j monitors`
// and followed by `activespecialv2` data (`ID,NAME,MONITOR`; a closed special has an empty name).
"use strict";
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const script = fs.readFileSync(path.join(__dirname, "../.config/quickshell/core/SpecialWorkspaces.js"), "utf8").replace(/^\.pragma.*$/gm, "");
const S = vm.createContext({ Object, Array, String, Number });
vm.runInContext(script, S);

const event = (name, monitor) => name + "," + name + "," + monitor;
const closed = (monitor) => ",," + monitor;
// A vm context's objects have another Object.prototype, so compare through JSON.
const plain = (value) => JSON.parse(JSON.stringify(value));
const apply = (state, ...datas) => datas.reduce((s, d) => S.follow(s, d), state);

// Open, then hide.
let state = apply({}, event("special:scratchpad", "DP-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "special:scratchpad");
assert.strictEqual(S.open_on(state, "HDMI-A-1"), "", "another monitor stays closed");
state = apply(state, closed("DP-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "");

// The last window closes while the special is open: the same empty event, and the destroy that follows changes nothing.
state = apply({}, event("special:scratchpad", "DP-1"), closed("DP-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "");

// A move to another monitor: Hyprland closes it on the old one, then opens it on the new one.
state = apply({}, event("special:scratchpad", "DP-1"), closed("DP-1"), event("special:scratchpad", "HDMI-A-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "");
assert.strictEqual(S.open_on(state, "HDMI-A-1"), "special:scratchpad");

// Two monitors keep their own special.
state = apply({}, event("special:scratchpad", "DP-1"), event("special:notes", "HDMI-A-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "special:scratchpad");
assert.strictEqual(S.open_on(state, "HDMI-A-1"), "special:notes");
state = apply(state, closed("HDMI-A-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "special:scratchpad", "closing one leaves the other");

// Straight from one special to another on one monitor, with no empty event between.
state = apply({}, event("special:scratchpad", "DP-1"), event("special:notes", "DP-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "special:notes");

// A name with a comma: the name is both ID and NAME, so the data holds it twice.
state = apply({}, event("special:a,b", "DP-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "special:a,b");
// The bytes Hyprland 0.57 sent in a shadow for toggle_special("a,b"), the one comma name it let through.
state = apply({}, "special:a,b,special:a,b,HL2");
assert.strictEqual(S.open_on(state, "HL2"), "special:a,b");
state = apply({}, event("special:a,b,c", "DP-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "special:a,b,c");
state = apply(state, closed("DP-1"));
assert.strictEqual(S.open_on(state, "DP-1"), "");
// A numeric ID that differs from the name still splits at the first comma.
state = apply({}, "-99,special:x,DP-1");
assert.strictEqual(S.open_on(state, "DP-1"), "special:x");

// Data that cannot be read leaves the state as it was, and the same object when nothing changed.
const before = apply({}, event("special:scratchpad", "DP-1"));
for (const bad of ["", "garbage", ",", undefined, null, "a,b,"]) assert.strictEqual(S.follow(before, bad), before, JSON.stringify(bad));
assert.strictEqual(S.follow(before, event("special:scratchpad", "DP-1")), before);

// Following never edits the state it was given.
const frozen = Object.freeze({ "DP-1": "special:scratchpad" });
assert.doesNotThrow(() => S.follow(frozen, closed("DP-1")));
assert.strictEqual(frozen["DP-1"], "special:scratchpad");

// Seed from hyprctl: an open special, a closed one (empty name) and a monitor with no field.
const monitors = [
  { name: "DP-1", specialWorkspace: { id: -98, name: "special:scratchpad" } },
  { name: "HDMI-A-1", specialWorkspace: { id: 0, name: "" } },
  { name: "eDP-1" },
];
state = S.seed({}, monitors);
assert.deepStrictEqual(plain(state), { "DP-1": "special:scratchpad", "HDMI-A-1": "", "eDP-1": "" });
assert.deepStrictEqual(plain(S.seed({}, null)), {});
assert.deepStrictEqual(plain(S.seed({}, [null, { specialWorkspace: {} }])), {});

// An event that arrives before the seed read finishes wins, whether it opened or closed the special.
state = S.seed(apply({}, closed("DP-1")), monitors);
assert.strictEqual(S.open_on(state, "DP-1"), "", "a close before the seed is not undone by a stale seed");
state = S.seed(apply({}, event("special:notes", "HDMI-A-1")), monitors);
assert.strictEqual(S.open_on(state, "HDMI-A-1"), "special:notes");
assert.strictEqual(S.open_on(state, "DP-1"), "special:scratchpad", "monitors with no event still take the seed");
// A seed applied twice, or after every monitor spoke, changes nothing.
assert.strictEqual(S.seed(state, monitors), state);

// A monitor that is removed loses its entry.
state = S.forget(S.seed({}, monitors), "DP-1");
assert.strictEqual(S.open_on(state, "DP-1"), "");
assert.ok(!("DP-1" in state));
assert.strictEqual(S.forget(state, "nope"), state);

assert.strictEqual(S.short_name("special:scratchpad"), "scratchpad");
assert.strictEqual(S.short_name("special:a,b"), "a,b");

// The toggle chunk focuses the bar's monitor, then toggles; quotes, backslashes, commas and control characters stay inside the strings.
assert.strictEqual(S.toggle_lua("special:scratchpad", "DP-1"), 'hl.dispatch(hl.dsp.focus({ monitor = "DP-1" })); hl.dispatch(hl.dsp.workspace.toggle_special("scratchpad"))');
assert.strictEqual(S.toggle_lua("special:a,b", "HL2"), 'hl.dispatch(hl.dsp.focus({ monitor = "HL2" })); hl.dispatch(hl.dsp.workspace.toggle_special("a,b"))');
assert.strictEqual(S.toggle_lua('special:say "hi"\\x', "DP-1"), 'hl.dispatch(hl.dsp.focus({ monitor = "DP-1" })); hl.dispatch(hl.dsp.workspace.toggle_special("say \\"hi\\"\\\\x"))');
assert.strictEqual(S.lua_quote("a\nb"), '"a\\010b"');
// Lua reads up to three digits after a backslash, so a digit after a control character needs the padding.
assert.strictEqual(S.lua_quote("a\n1"), '"a\\0101"');

// `hyprctl -j workspaces`: only special workspaces count, and they have no numeric id.
const homes = S.homes_of([
  { id: 1, name: "1", monitor: "DP-1" },
  { name: "special:scratchpad", monitor: "DP-1" },
  { name: "special:notes", monitor: "HDMI-A-1" },
  { name: "special:lost", monitor: "" },
  null,
]);
assert.deepStrictEqual(plain(homes), { "special:scratchpad": "DP-1", "special:notes": "HDMI-A-1" });
assert.deepStrictEqual(plain(S.homes_of(null)), {});

// Hidden, each special is on the bar of the monitor Hyprland reports, sorted by name.
const names = ["special:scratchpad", "special:notes"];
assert.deepStrictEqual(plain(S.names_on(names, {}, homes, "DP-1", true)), ["special:scratchpad"]);
assert.deepStrictEqual(plain(S.names_on(names, {}, homes, "HDMI-A-1", true)), ["special:notes"]);
assert.deepStrictEqual(plain(S.names_on(names, {}, { "special:scratchpad": "DP-1", "special:notes": "DP-1" }, "DP-1", true)), ["special:notes", "special:scratchpad"]);
// Open on another monitor before the next read: it is on the bar of the monitor showing it, and on that one only.
state = apply({}, event("special:scratchpad", "HDMI-A-1"));
assert.deepStrictEqual(plain(S.names_on(names, state, homes, "DP-1", true)), []);
assert.deepStrictEqual(plain(S.names_on(names, state, homes, "HDMI-A-1", true)), ["special:notes", "special:scratchpad"]);
// One without windows is not among the names, and one no monitor is known for is on no bar.
assert.deepStrictEqual(plain(S.names_on([], state, homes, "HDMI-A-1", true)), []);
assert.deepStrictEqual(plain(S.names_on(["special:new"], {}, homes, "DP-1", true)), []);

// With hidden ones turned off, only an open one is listed, on the monitor showing it.
assert.deepStrictEqual(plain(S.names_on(names, {}, homes, "DP-1", false)), []);
assert.deepStrictEqual(plain(S.names_on(names, state, homes, "HDMI-A-1", false)), ["special:scratchpad"]);
assert.deepStrictEqual(plain(S.names_on(names, state, homes, "DP-1", false)), []);

// Which entry looks focused ("*") or only shown ("+") on DP-1, for the list its bar draws.
const look = (listed, shown_special) => {
  const open = S.open_among(listed, apply({}, shown_special ? event(shown_special, "DP-1") : closed("DP-1")), "DP-1");
  const normal = [{ name: "1", focused: true, active: true }, { name: "2", focused: false, active: false }];
  return normal.concat(listed.map(name => ({ name: name, focused: false, active: false }))).map(ws => {
    const s = S.entry_state(ws, open);
    return S.letter(ws.name) + (s.focused ? "*" : s.active ? "+" : "");
  }).join(" ");
};
assert.strictEqual(look(["special:scratchpad"], ""), "1* 2 S", "hidden");
assert.strictEqual(look(["special:scratchpad"], "special:scratchpad"), "1+ 2 S*", "open: the normal one under it is only shown");
assert.strictEqual(look([], "special:scratchpad"), "1* 2", "open without windows: not listed, so the normal one keeps the focus look");
assert.strictEqual(look(["special:notes", "special:scratchpad"], "special:scratchpad"), "1+ 2 N S*", "two specials, one open");
// The look above cannot show this one: an open special is active as well as focused, which the arts read to open its pill.
assert.deepStrictEqual(plain(S.entry_state({ name: "special:scratchpad", focused: false, active: false }, "special:scratchpad")), { focused: true, active: true });
assert.deepStrictEqual(plain(S.entry_state({ name: "special:scratchpad", focused: false, active: false }, "")), { focused: false, active: false });
// A monitor without the focus: its normal workspace is shown, never focused.
assert.deepStrictEqual(plain(S.entry_state({ name: "4", focused: false, active: true }, "")), { focused: false, active: true });

assert.ok(S.is_special("special:notes"));
for (const normal of ["1", "special", "", undefined, null]) assert.ok(!S.is_special(normal), String(normal));
assert.strictEqual(S.letter("special:scratchpad"), "S");

console.log("special_workspaces: ok");
