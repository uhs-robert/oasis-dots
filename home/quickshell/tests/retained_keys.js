// Runs Retained.js under node: how the bar's workspace looks hold a closed window or workspace until its leave ends.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/bar/looks/Retained.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { retain, is_leaving, workspace_order };", context);
const R = context.api;

const LEAVE = 200;
// How much longer a workspace's leave is than its icons': the rule in RetainedKeys.qml.
const WORKSPACE_MARGIN = 50;

// A list driven through time. `show` marks a leaving key with a trailing "-".
function list(leave_ms = LEAVE, order = null) {
  const self = {
    last: { entries: [], next_deadline: 0 },
    at(now, keys, leave = leave_ms) {
      self.last = JSON.parse(JSON.stringify(R.retain(self.last.entries, keys, leave, now, order)));
      const held = self.last.entries.map(e => e.key);
      assert.strictEqual(new Set(held).size, held.length, "a key is held twice: " + held);
      const deadlines = self.last.entries.filter(e => e.leaving).map(e => e.until);
      assert.strictEqual(self.last.next_deadline, deadlines.length ? Math.min(...deadlines) : 0, "next_deadline is not the earliest");
      return self.last.entries.map(e => e.key + (e.leaving ? "-" : "")).join(" ");
    },
  };
  return self;
}

const cases = {
  "a closed key keeps its place until its deadline"() {
    const l = list();
    assert.strictEqual(l.at(0, ["a", "b", "c"]), "a b c");
    assert.deepStrictEqual(l.last.added, ["a", "b", "c"]);
    assert.strictEqual(l.at(10, ["a", "c"]), "a b- c");
    assert.strictEqual(l.last.next_deadline, 210);
    assert.strictEqual(l.at(209, ["a", "c"]), "a b- c");
    assert.deepStrictEqual(l.last.removed, []);
    assert.strictEqual(l.at(210, ["a", "c"]), "a c");
    assert.deepStrictEqual(l.last.removed, ["b"]);
  },
  "first, last and adjacent leavers keep their order, also beside new keys"() {
    const l = list();
    l.at(0, ["a", "b", "c", "d", "e"]);
    assert.strictEqual(l.at(1, ["c", "f"]), "a- b- c d- e- f");
    assert.strictEqual(l.at(2, ["c", "g", "f"]), "a- b- c d- e- g f");
  },
  "leavers follow their neighbour when the wanted keys are reordered"() {
    const l = list();
    l.at(0, ["a", "b", "c"]);
    l.at(1, ["a", "c"]);
    assert.strictEqual(l.at(2, ["c", "a"]), "c a b-");
  },
  "nothing changes while nothing changes"() {
    const l = list();
    assert.strictEqual(l.at(0, []), "");
    assert.strictEqual(l.last.changed, false);
    l.at(0, ["a", "b"]);
    assert.strictEqual(l.last.changed, true);
    l.at(5000, ["a", "b"]);
    assert.deepStrictEqual([l.last.changed, l.last.next_deadline, l.last.added, l.last.removed], [false, 0, [], []]);
    l.at(5001, ["a"]);
    l.at(5050, ["a"]);
    assert.strictEqual(l.last.changed, false, "an update during a leave does not move its deadline");
  },
  "a key that returns before its deadline is revived in place, and leaves in full next time"() {
    const l = list();
    l.at(0, ["a", "b", "c"]);
    l.at(10, ["a", "c"]);
    assert.strictEqual(l.at(100, ["a", "b", "c"]), "a b c");
    assert.deepStrictEqual([l.last.added, l.last.removed, l.last.next_deadline], [[], [], 0]);
    assert.strictEqual(l.at(210, ["a", "b", "c"]), "a b c", "the old deadline is forgotten");
    l.at(300, ["a", "c"]);
    assert.strictEqual(l.last.next_deadline, 500);
  },
  "a key that returns in the update that arrives past its deadline is revived"() {
    const l = list();
    l.at(0, ["a", "b"]);
    l.at(10, ["a"]);
    assert.strictEqual(l.at(400, ["a", "b"]), "a b");
    assert.deepStrictEqual([l.last.added, l.last.removed], [[], []]);
  },
  "one update can drop a key past its deadline, start a leave and add a key"() {
    const l = list();
    l.at(0, ["a", "b", "c"]);
    l.at(10, ["a", "c"]);
    assert.strictEqual(l.at(400, ["a", "d"]), "a c- d");
    assert.deepStrictEqual([l.last.added, l.last.removed, l.last.next_deadline], [["d"], ["b"], 600]);
  },
  "a leaver whose neighbour is dropped keeps its place"() {
    const l = list();
    l.at(0, ["a", "b", "c", "d"]);
    l.at(10, ["a", "c", "d"]);
    l.at(100, ["a", "d"]);
    assert.strictEqual(l.at(210, ["a", "d"]), "a c- d");
  },
  "keys leaving at different times each go at their own deadline"() {
    const l = list();
    l.at(0, ["a", "b", "c"]);
    l.at(0, ["b", "c"]);
    l.at(50, ["c"]);
    assert.strictEqual(l.at(120, []), "a- b- c-");
    assert.strictEqual(l.last.next_deadline, 200);
    assert.strictEqual(l.at(200, []), "b- c-");
    assert.strictEqual(l.last.next_deadline, 250);
    assert.strictEqual(l.at(250, []), "c-");
    assert.strictEqual(l.at(320, []), "");
    assert.strictEqual(l.last.next_deadline, 0);
  },
  "fast open and close"() {
    const l = list();
    l.at(0, ["a"]);
    for (let now = 10; now <= 100; now += 20) {
      assert.strictEqual(l.at(now, ["a", "b"]), "a b");
      assert.strictEqual(l.at(now + 10, ["a"]), "a b-");
    }
    assert.strictEqual(l.at(299, ["a"]), "a b-", "the last close sets the deadline");
    assert.strictEqual(l.at(300, ["a"]), "a");
    assert.strictEqual(l.at(301, ["a", "w1"]), "a w1");
    assert.strictEqual(l.at(302, ["a", "w2"]), "a w1- w2", "a reopened app is a new window beside the old one");
  },
  "a window moves to another workspace and back"() {
    const from = list(), to = list();
    from.at(0, ["a", "w", "b"]);
    to.at(0, ["c"]);
    assert.deepStrictEqual([from.at(10, ["a", "b"]), to.at(10, ["w", "c"])], ["a w- b", "w c"]);
    assert.deepStrictEqual([from.at(60, ["a", "w", "b"]), to.at(60, ["c"])], ["a w b", "w- c"]);
    assert.deepStrictEqual([from.at(260, ["a", "w", "b"]), to.at(260, ["c"])], ["a w b", "c"]);
  },
  "a workspace goes while its windows leave, whichever is reported first"() {
    for (const [windows_at, workspace_at] of [[10, 12], [12, 10], [10, 10]]) {
      const workspaces = list(LEAVE + WORKSPACE_MARGIN), windows = list();
      workspaces.at(0, ["1", "2", "3"]);
      windows.at(0, ["a", "b"]);
      assert.strictEqual(windows.at(windows_at, []), "a- b-");
      assert.strictEqual(workspaces.at(workspace_at, ["1", "3"]), "1 2- 3");
      assert.strictEqual(windows.at(windows_at + LEAVE, []), "");
      assert.strictEqual(workspaces.at(windows_at + LEAVE, ["1", "3"]), "1 2- 3");
      assert.strictEqual(workspaces.at(workspace_at + LEAVE + WORKSPACE_MARGIN, ["1", "3"]), "1 3");
    }
  },
  "a list that empties can fill again during the leave"() {
    const l = list();
    l.at(0, ["a", "b"]);
    assert.strictEqual(l.at(10, []), "a- b-");
    assert.strictEqual(l.at(20, ["c"]), "a- b- c");
    assert.strictEqual(l.at(210, ["c"]), "c");
  },
  "duplicate, empty and missing keys"() {
    const l = list();
    assert.strictEqual(l.at(0, ["a", "", "b", "a", null, undefined, "b"]), "a b");
    assert.strictEqual(l.at(1, [""]), "a- b-");
    assert.strictEqual(l.at(2, undefined), "a- b-");
    assert.strictEqual(l.at(3, [2, "2", "__proto__", "constructor"]), "a- b- 2 __proto__ constructor");
  },
  "no leave time drops at once, also keys already leaving"() {
    for (const none of [0, -5, NaN, undefined]) {
      const l = list(none);
      l.last = JSON.parse(JSON.stringify(R.retain([], ["a", "b"], none, 0)));
      const next = R.retain(l.last.entries, ["a"], none, 0);
      assert.deepStrictEqual([next.entries.length, next.next_deadline, [...next.removed]], [1, 0, ["b"]]);
    }
    const l = list();
    l.at(0, ["a", "b"]);
    l.at(10, ["a"]);
    assert.strictEqual(l.at(20, ["a"], 0), "a");
  },
  "a clock set back does not hold a key for longer than one leave"() {
    const l = list();
    l.at(1000000, ["a", "b"]);
    l.at(1000010, ["a"]);
    assert.strictEqual(l.at(500, ["a"]), "a b-");
    assert.strictEqual(l.last.next_deadline, 700);
  },
  "a new workspace lands on the right side of a leaving one"() {
    const l = list(LEAVE, R.workspace_order);
    l.at(0, ["1", "3", "5"]);
    assert.strictEqual(l.at(10, ["1", "2", "5"]), "1 2 3- 5");
    assert.strictEqual(l.at(20, ["1", "4", "5"]), "1 2- 3- 4 5");
    assert.strictEqual(l.at(30, ["1", "3", "5"]), "1 2- 3 4- 5", "a revived one is where it was");
    assert.strictEqual(l.at(500, ["1", "3", "5"]), "1 3 5");
  },
  "leaving workspaces at the ends, past 9 and among the special ones"() {
    const l = list(LEAVE, R.workspace_order);
    l.at(0, ["2", "9", "special:b", "special:d"]);
    assert.strictEqual(l.at(10, ["1", "10", "special:a", "special:c"]), "1 2- 9- 10 special:a special:b- special:c special:d-");
    assert.strictEqual(l.at(20, []), "1- 2- 9- 10- special:a- special:b- special:c- special:d-");
    assert.strictEqual(l.at(30, ["3", "special:bb"]), "1- 2- 3 9- 10- special:a- special:b- special:bb special:c- special:d-");
  },
  "an order places only the leaving keys, wanted ones keep the caller's"() {
    const l = list(LEAVE, R.workspace_order);
    assert.strictEqual(l.at(0, ["3", "1"]), "3 1");
  },
  "without an order a new key stays after the leaving one before it"() {
    const l = list();
    l.at(0, ["1", "3", "5"]);
    assert.strictEqual(l.at(10, ["1", "2", "5"]), "1 3- 2 5");
  },
  "is_leaving"() {
    const l = list();
    l.at(0, ["1", "2"]);
    l.at(1, ["1"]);
    assert.deepStrictEqual(["1", 1, "2", "gone"].map(key => R.is_leaving(l.last.entries, key)), [false, false, true, true]);
  },
};

let failed = 0;
for (const [name, run] of Object.entries(cases)) {
  try { run(); console.log("ok   " + name); } catch (e) { failed++; console.log("FAIL " + name + "\n  " + e.message); }
}
process.exit(failed ? 1 : 0);
