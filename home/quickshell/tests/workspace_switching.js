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
const idle = { from: -1, to: -1, key: "", keys: [], t: 1 };
const go = (state, keys, marked, live = true) => S.retarget(state, keys, marked, live);
const keys = ["1", "2", "3", "4", "5"];
const at = (from, to, t, list = keys) => ({ from, to, key: list[to], keys: list, t });
const run = (state) => [state.from, state.to, state.t, state.restart];

// The first state, and one behind a hidden bar, are drawn in place.
let state = go(idle, keys, "2");
assert.deepStrictEqual(run(state), [1, 1, 1, false]);
assert.deepStrictEqual(run(go(state, keys, "4", false)), [3, 3, 1, false]);

// A switch runs from where the marker is.
state = go(state, keys, "4");
assert.deepStrictEqual(run(state), [1, 3, 0, true]);
assert.strictEqual(S.position(state), 1);

// One that interrupts it starts at the marker, not at the old target.
const halfway = Object.assign({}, state, { t: 0.5 });
assert.deepStrictEqual(run(go(halfway, keys, "1")), [2, 0, 0, true]);

// A workspace appearing ahead of the marker moves the whole switch along, without restarting it.
const grown = go(at(2, 4, 0.5), ["0", "1", "2", "3", "4", "5"], "5");
assert.deepStrictEqual(run(grown), [3, 5, 0.5, false]);
assert.strictEqual(grown.move(2.5), 3.5);
// At rest it only follows.
assert.deepStrictEqual(run(go(at(1, 1, 1, ["1", "2"]), ["0", "1", "2"], "2")), [2, 2, 1, false]);

// An empty workspace is destroyed on leaving it, halfway through the switch. Neither side of it lights up: leaving 6
// leftwards for 5 must not touch 7, nor rightwards the workspace before.
const six = ["1", "2", "3", "5", "6", "7"];
const leftward = go(at(4, 3, 0.3, six), ["1", "2", "3", "5", "7"], "5");
assert.deepStrictEqual(run(leftward), [3, 3, 0.3, false]);
assert.strictEqual(S.near(S.position(leftward), 4), 0, "7 stays dark");
const rightward = go(at(1, 2, 0.3), ["1", "3", "4", "5"], "3");
assert.strictEqual(S.near(S.position(rightward), 0), 0, "1 stays dark");
// Further from the target it starts on the neighbour that is on the way.
assert.deepStrictEqual(run(go(at(4, 1, 0.3, six), ["1", "2", "3", "5", "7"], "2")), [3, 1, 0.3, false]);
// A workspace vanishing behind the switch keeps the marker where it is between the ones it crosses.
assert.deepStrictEqual(run(go(at(2, 4, 0.5), ["2", "3", "4", "5"], "5")), [1, 3, 0.5, false]);
// Destroyed in the same change as the switch.
assert.deepStrictEqual(run(go(at(1, 1, 1), ["1", "3", "4"], "4")), [1, 2, 0, true]);
// Switching from an empty workspace to a new one, which takes its place.
assert.deepStrictEqual(run(go(at(1, 1, 1, ["1", "2"]), ["1", "9"], "9")), [1, 1, 0, true]);
// Switching to a new workspace, which appears in the same change.
assert.deepStrictEqual(run(go(at(1, 1, 1, ["1", "2"]), ["1", "2", "9"], "9")), [1, 2, 0, true]);

// Nothing marked in passing keeps the target; a target that left the bar clears the marker.
assert.deepStrictEqual(run(go(at(1, 1, 1), keys, "")), [1, 1, 1, false]);
assert.strictEqual(go(at(1, 1, 1), ["1", "3"], "").to, -1);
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
