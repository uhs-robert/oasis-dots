// Runs NotificationRows.js under node: the toast digit keys and the rows of the Reticle notification center.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/notifications/NotificationRows.js"), "utf8");
const T = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { action_for_digit, visible_rows, group_entries, owning_app, step, unread_count, latest_app };", T);
const R = T.api;

const e = (id, read, critical) => ({ entry: { id, read, critical: !!critical }, type: "entry" });
const crit = entry => entry.critical;
const unread = entry => !entry.read;
const rows = [
  { type: "app_header", name: "mail", icon: "m", count: 2 },
  e(1, false), e(2, true),
  { type: "app_header", name: "ci", icon: "", count: 2 },
  e(3, false, true), e(4, false),
  { type: "app_header", name: "updates", icon: "", count: 1 },
  e(5, true),
];
const as_ids = list => list.map(r => (r.type === "app" ? r.name : r.entry.id));

const cases = [
  ["action_for_digit: 1 is the first action", () => R.action_for_digit(["a", "b"], "1"), "a"],
  ["action_for_digit: past the end is null", () => R.action_for_digit(["a"], "2"), null],
  ["action_for_digit: 0 and non-digits are null", () => [R.action_for_digit(["a"], "0"), R.action_for_digit(["a"], "x"), R.action_for_digit(["a"], "")], [null, null, null]],
  ["action_for_digit: 9 is the last key", () => R.action_for_digit(Array.from({ length: 12 }, (_, i) => i), "9"), 8],
  ["visible_rows: apps tab, all collapsed", () => as_ids(R.visible_rows(rows, true, "", crit, unread)), ["mail", "ci", "updates"]],
  ["visible_rows: the expanded app shows its entries", () => as_ids(R.visible_rows(rows, true, "ci", crit, unread)), ["mail", "ci", 3, 4, "updates"]],
  ["visible_rows: app row counts unread and flags unread critical from collapsed entries", () => {
    const apps = R.visible_rows(rows, true, "", crit, unread).map(r => [r.unread, r.critical]);
    return apps;
  }, [[1, false], [2, true], [0, false]]],
  ["visible_rows: a read critical entry does not flag its app", () => R.visible_rows([{ type: "app_header", name: "x", icon: "", count: 1 }, e(1, true, true)], true, "", crit, unread)[0].critical, false],
  ["visible_rows: flat tabs drop the headers", () => as_ids(R.visible_rows([{ type: "day", label: "Today" }, e(7, false), e(8, true)], false, "", crit, unread)), [7, 8]],
  ["visible_rows: no rows, no output", () => R.visible_rows([], true, "x", crit, unread), []],
  ["group_entries: an app's entries, collapsed or not", () => R.group_entries(rows, "ci").map(x => x.id), [3, 4]],
  ["group_entries: an unknown app has none", () => R.group_entries(rows, "nope"), []],
  ["owning_app: from an entry to its app row", () => R.owning_app(R.visible_rows(rows, true, "ci", crit, unread), 3), 1],
  ["owning_app: an app row is its own", () => R.owning_app(R.visible_rows(rows, true, "ci", crit, unread), 4), 4],
  ["owning_app: none in a flat list", () => R.owning_app(R.visible_rows([e(1, false)], false, "", crit, unread), 0), -1],
  ["unread_count: an id read only by opening still counts", () => R.unread_count([{ id: 1, read: true }, { id: 2, read: true }], [1]), 1],
  ["unread_count: a dismissed entry no longer counts", () => R.unread_count([{ id: 2, read: true }], [1, 2]), 1],
  ["unread_count: a replacement reusing an id counts once", () => R.unread_count([{ id: 1, read: false }], [1]), 1],
  ["latest_app: the newest entry's app", () => R.latest_app([{ notification: { appName: "ci" } }, { notification: { appName: "mail" } }]), "ci"],
  ["latest_app: no history is empty, no notification is Unknown", () => [R.latest_app([]), R.latest_app([{ notification: null }])], ["", "Unknown"]],
  ["step: clamps at both ends", () => [R.step(3, 0, -1), R.step(3, 2, 1), R.step(3, 1, 1)], [0, 2, 2]],
  ["step: an empty list stays at 0", () => R.step(0, 5, 1), 0],
];

let failed = 0;
for (const [name, fn, expected] of cases) {
  try {
    assert.deepStrictEqual(JSON.parse(JSON.stringify(fn())), expected);
  } catch (err) {
    failed += 1;
    console.log("FAIL " + name + "\n     " + String(err.message).split("\n").join("\n     "));
  }
}
if (failed > 0) process.exit(1);
console.log("notification rows: " + cases.length + " checks passed");
