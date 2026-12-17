// Runs core/AttentionMarks.js under node: which windows asked for attention (bell, urgent) and are not yet looked at.
"use strict";
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const script = fs.readFileSync(path.join(__dirname, "../.config/quickshell/core/AttentionMarks.js"), "utf8").replace(/^\.pragma.*$/gm, "");
const M = vm.createContext({ Object, Array, String, Number });
vm.runInContext(script, M);

// A vm context's objects have another Object.prototype, so compare through JSON.
const plain = (value) => JSON.parse(JSON.stringify(value));
const feed = (state, ...events) => events.reduce((s, [name, data]) => M.follow(s, name, data), state);
const marked = (state) => Object.keys(state.marked).sort();
// Two windows on workspace 1, one on 2, one in the scratchpad.
const windows = [
  { address: "aaa1", workspace: { id: 1, name: "1" } },
  { address: "aaa2", workspace: { id: 1, name: "1" } },
  { address: "bbb1", workspace: { id: 2, name: "2" } },
  { address: "ccc1", workspace: { id: -1, name: "special:scratchpad" } },
];
const where = M.workspace_map(windows);
const settle = (state, keys, active = "") => M.settle(state, where, keys, active);

// A bell and an urgent event mark; repeats are one mark, with the same state object.
let state = feed(M.initial(), ["bell", "bbb1"]);
assert.deepStrictEqual(marked(state), ["bbb1"]);
assert.strictEqual(feed(state, ["bell", "bbb1"]), state, "a repeated bell changes nothing");
assert.strictEqual(feed(state, ["urgent", "bbb1"]), state, "a bell and an urgent event are one mark");
state = feed(state, ["bell", "bbb1"], ["bell", "bbb1"], ["bell", "bbb1"], ["urgent", "aaa1"]);
assert.deepStrictEqual(marked(state), ["aaa1", "bbb1"]);

// The address is matched without 0x and case.
assert.deepStrictEqual(marked(feed(M.initial(), ["bell", "0xBBB1"])), ["bbb1"]);
assert.deepStrictEqual(marked(feed(M.initial(), ["bell", ""])), [], "an empty address marks nothing");

// Focusing the window clears it and only it.
state = feed(state, ["activewindowv2", "bbb1"]);
assert.deepStrictEqual(marked(state), ["aaa1"]);

// An event from the focused window makes no mark: its focus came first, or came with its bell.
assert.deepStrictEqual(marked(feed(M.initial(), ["activewindowv2", "aaa2"], ["bell", "aaa2"], ["urgent", "aaa2"])), []);
assert.deepStrictEqual(marked(feed(M.initial(), ["bell", "aaa2"], ["activewindowv2", "aaa2"])), [], "the bell just before its focus");
// Once the focus moves on, the same window can mark.
assert.deepStrictEqual(marked(feed(M.initial(), ["activewindowv2", "aaa2"], ["activewindowv2", "bbb1"], ["bell", "aaa2"])), ["aaa2"]);
// No window focused (empty data): nothing is exempt.
assert.deepStrictEqual(marked(feed(M.initial(), ["activewindowv2", ""], ["bell", "aaa2"])), ["aaa2"]);

// A window that closes loses its mark, and a close of an unmarked one changes nothing.
state = feed(M.initial(), ["bell", "aaa1"], ["bell", "bbb1"]);
assert.deepStrictEqual(marked(feed(state, ["closewindow", "aaa1"])), ["bbb1"]);
assert.strictEqual(feed(state, ["closewindow", "zzz"]), state);

// Events that carry nothing for the marks, and a bell without data, leave the state alone.
assert.strictEqual(feed(state, ["openwindow", "aaa1,1,foot,foot"]), state);
assert.strictEqual(feed(state, ["bell", undefined]), state);

// Focusing a workspace clears the marks of its windows, and only those.
const track = (s, ...events) => feed(s, ...events);
state = track(M.initial(), ["workspacev2", "1,1"], ["bell", "aaa1"], ["bell", "bbb1"], ["bell", "ccc1"]);
assert.strictEqual(state.focused_workspace, "1");
let keys = M.focus_keys(state, "", "");
assert.deepStrictEqual(plain(keys), ["1"]);
// aaa1 sits on the focused workspace 1: no mark, whichever window of it rang.
assert.deepStrictEqual(marked(settle(state, keys)), ["bbb1", "ccc1"]);
// Focusing workspace 2 clears bbb1 and keeps ccc1 (hidden scratchpad).
state = feed(state, ["workspacev2", "2,2"]);
assert.deepStrictEqual(marked(settle(state, M.focus_keys(state, "", ""))), ["aaa1", "ccc1"], "workspace 2 focused: its own window clears, the rest stay");
// The scratchpad open over workspace 2: the special clears its own window, the covered workspace 2 keeps its mark.
// Opening the scratchpad (activespecialv2 gives its name) clears its window.
assert.deepStrictEqual(marked(settle(state, M.focus_keys(state, "special:scratchpad", ""))), ["aaa1", "bbb1"]);
// settle returns the same object when nothing is seen.
const quiet = feed(M.initial(), ["workspacev2", "3,3"], ["bell", "bbb1"]);
assert.strictEqual(settle(quiet, M.focus_keys(quiet, "", "")), quiet);

// The focused window clears through settle too, for a mark that came before the first activewindowv2 was seen.
state = feed(M.initial(), ["bell", "bbb1"]);
assert.deepStrictEqual(marked(settle(state, [], "BBB1")), []);

// Two monitors: only the focused monitor's workspace clears. Workspace 1 on monitor A, 2 on monitor B.
state = feed(M.initial(), ["focusedmonv2", "A,1"], ["bell", "bbb1"], ["bell", "aaa1"]);
assert.strictEqual(state.focused_monitor, "A");
state = settle(state, M.focus_keys(state, "", ""));
assert.deepStrictEqual(marked(state), ["bbb1"], "workspace 2 on the other monitor keeps its mark");
state = feed(state, ["focusedmonv2", "B,2"]);
assert.deepStrictEqual(marked(settle(state, M.focus_keys(state, "", ""))), [], "the focus moved to monitor B and its workspace 2");
// focusedmonv2 into a monitor showing nothing known keeps the earlier workspace.
assert.strictEqual(feed(state, ["focusedmonv2", "C,"]).focused_workspace, "2");
// The model fallback serves only until an event named a workspace.
assert.deepStrictEqual(plain(M.focus_keys(M.initial(), "", "4")), ["4"]);
assert.deepStrictEqual(plain(M.focus_keys(feed(M.initial(), ["workspacev2", "1,1"]), "", "4")), ["1"]);
// A special workspace is not a focused normal one.
assert.strictEqual(feed(M.initial(), ["workspacev2", "-98,special:scratchpad"]).focused_workspace, "");

// Drawing resolves the workspace: the key set follows a moved window, and an unknown window shows nowhere.
state = feed(M.initial(), ["bell", "aaa1"], ["bell", "ccc1"], ["bell", "nowhere"]);
assert.deepStrictEqual(plain(M.marked_keys(state, where)), { "1": true, "special:scratchpad": true });
const moved = M.workspace_map([{ address: "aaa1", workspace: { id: 2, name: "2" } }]);
assert.deepStrictEqual(plain(M.marked_keys(state, moved)), { "2": true });
assert.deepStrictEqual(plain(M.marked_keys(M.initial(), where)), {});

// An open special workspace covers the normal one: only the special counts as seen, so a bell from a window under it stays.
state = feed(M.initial(), ["workspacev2", "1,1"], ["bell", "aaa1"], ["bell", "ccc1"]);
state = settle(state, M.focus_keys(state, "special:scratchpad", ""));
assert.deepStrictEqual(marked(state), ["aaa1"], "the covered workspace keeps its mark, the open special clears its own");
// Closing the special puts the focus back on workspace 1, which clears it.
assert.deepStrictEqual(marked(settle(state, M.focus_keys(state, "", ""))), []);
// Its window getting the focus, or closing, clears it while the special is still open.
assert.deepStrictEqual(marked(settle(feed(state, ["activewindowv2", "aaa1"]), M.focus_keys(state, "special:scratchpad", ""))), []);
assert.deepStrictEqual(marked(feed(state, ["closewindow", "aaa1"])), []);

// Marked, the owner focuses that workspace, moves away: the mark does not come back.
state = feed(M.initial(), ["workspacev2", "2,2"], ["bell", "aaa1"]);
state = settle(state, M.focus_keys(state, "", ""));
assert.deepStrictEqual(marked(state), ["aaa1"]);
state = feed(state, ["workspacev2", "1,1"]);
state = settle(state, M.focus_keys(state, "", ""));
assert.deepStrictEqual(marked(state), [], "focusing workspace 1 clears it");
state = feed(state, ["workspacev2", "2,2"]);
state = settle(state, M.focus_keys(state, "", ""));
assert.deepStrictEqual(marked(state), [], "moving away does not bring it back");
assert.deepStrictEqual(plain(M.marked_keys(state, where)), {});

// Turning the mark off drops the marks and keeps what the focus events taught.
state = feed(M.initial(), ["activewindowv2", "aaa1"], ["workspacev2", "3,3"], ["bell", "bbb1"]);
const off = M.cleared(state);
assert.deepStrictEqual(marked(off), []);
assert.strictEqual(off.focused_address, "aaa1");
assert.strictEqual(off.focused_workspace, "3");
assert.strictEqual(M.cleared(off), off);

// A bad payload must not throw.
assert.doesNotThrow(() => feed(M.initial(), ["bell", null], ["activewindowv2", undefined], ["workspacev2", "x"], ["focusedmonv2", "nocomma"]));

console.log("attention_marks: ok");
