// Runs features/bar/looks/Switching.js under node: where the marker of a workspace look is while switches interrupt each
// other and workspaces come and go, and how long a capped icon run is. Also that every listed workspace art has a label.
"use strict";
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const root = path.join(__dirname, "../.config/quickshell");
const script = fs.readFileSync(path.join(root, "features/bar/looks/Switching.js"), "utf8").replace(/^\.pragma.*$/gm, "");
const S = vm.createContext({ Math });
vm.runInContext(script, S);

const plain = (value) => JSON.parse(JSON.stringify(value));
const idle = { from: -1, to: -1, key: "", t: 1 };
const go = (state, keys, marked, live = true) => S.retarget(state, keys, marked, live);
const keys = ["1", "2", "3", "4", "5"];

// The first state, and one behind a hidden bar, are drawn in place.
let state = go(idle, keys, "2");
assert.deepStrictEqual([state.from, state.to, state.t, state.restart], [1, 1, 1, false]);
assert.deepStrictEqual([go(state, keys, "4", false).t, go(state, keys, "4", false).to], [1, 3]);

// A switch runs from where the marker is.
state = go(state, keys, "4");
assert.deepStrictEqual([state.from, state.to, state.t, state.restart], [1, 3, 0, true]);
assert.strictEqual(S.position(state), 1);

// One that interrupts it starts at the marker, not at the old target.
const halfway = Object.assign({}, state, { t: 0.5 });
const turned = go(halfway, keys, "1");
assert.deepStrictEqual([turned.from, turned.to, turned.restart], [2, 0, true]);

// A workspace appearing ahead of the marker moves the whole switch along, without restarting it.
const grown = go(Object.assign({}, halfway, { from: 2, to: 4, key: "5" }), ["0", "1", "2", "3", "4", "5"], "5");
assert.deepStrictEqual([grown.from, grown.to, grown.t, grown.restart, grown.shift], [3, 5, 0.5, false, 1]);
// At rest it only follows.
const shifted = go({ from: 1, to: 1, key: "2", t: 1 }, ["0", "1", "2"], "2");
assert.deepStrictEqual([shifted.from, shifted.to, shifted.restart], [2, 2, false]);

// Leaving an empty workspace destroys it: the switch already under way goes on.
const gone = go({ from: 1, to: 2, key: "3", t: 0.5 }, ["1", "3", "4"], "3");
assert.deepStrictEqual([gone.from, gone.to, gone.t, gone.restart], [0, 1, 0.5, false]);
// Destroyed in the same change as the switch: the marker starts between its old neighbours.
const both = go({ from: 1, to: 1, key: "2", t: 1 }, ["1", "3", "4"], "4");
assert.deepStrictEqual([both.from, both.to, both.restart], [0.5, 2, true]);

// Switching to a new workspace, which appears in the same change.
const made = go({ from: 1, to: 1, key: "2", t: 1 }, ["1", "2", "9"], "9");
assert.deepStrictEqual([made.from, made.to, made.restart], [1, 2, true]);

// Nothing marked in passing keeps the target; a target that left the bar clears the marker.
assert.deepStrictEqual(plain(go({ from: 1, to: 1, key: "2", t: 1 }, keys, "")), { from: 1, to: 1, key: "2", t: 1, shift: 0, restart: false });
assert.strictEqual(go({ from: 1, to: 1, key: "2", t: 1 }, ["1", "3"], "").to, -1);
assert.strictEqual(S.position({ from: -1, to: -1, t: 1 }), -1);

assert.strictEqual(S.near(-1, 0), 0, "no marker is near nothing");
assert.deepStrictEqual([S.near(1.25, 1), S.near(1.25, 2), S.near(1.25, 3)], [0.75, 0.25, 0]);
assert.deepStrictEqual([S.at([0, 10, 30], 1.5), S.at([0, 10, 30], 9), S.at([], 1)], [20, 30, 0]);

// Four icons and the mark at rest, all of them when shown.
assert.deepStrictEqual(plain(S.run_lengths(0, 18, 3, 4, 13)), { capped: 0, full: 0 });
assert.deepStrictEqual(plain(S.run_lengths(4, 18, 3, 4, 13)), { capped: 81, full: 81 });
assert.deepStrictEqual(plain(S.run_lengths(6, 18, 3, 4, 13)), { capped: 97, full: 123 });

const style = fs.readFileSync(path.join(root, "theme/Style.qml"), "utf8");
const arts = JSON.parse(style.match(/readonly property var workspace_arts: (\[[^\]]*\])/)[1]);
const labels = style.slice(style.indexOf("borrow_names")).match(/workspace_art: \{([^}]*)\}/)[1];
for (const art of arts) assert.ok(new RegExp(`(^|[ ,])(${art}|""): "`).test(labels), `workspace art "${art}" has no label`);
// A look without an entry in the module's table silently draws pills.
const bar_module = fs.readFileSync(path.join(root, "features/bar/modules/Workspaces.qml"), "utf8");
const looks = bar_module.match(/readonly property var looks: \(\{([^}]*)\}\)/)[1].split(",").map(entry => entry.split(":")[0].trim());
for (const name of looks) assert.ok(arts.includes(name), `look "${name}" is not in Style.workspace_arts`);

console.log("workspace_switching: ok");
