// Runs the HEV KeepTabs maths under node: slots and cursor moves, the row window, the panel height (which must not
// depend on the selection), the readout texts, and the cursor following its session across a refresh.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

function load(file, names) {
  const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell", file), "utf8");
  const context = vm.createContext({});
  vm.runInContext(source.replace(/^\.pragma.*$/m, "") + `\nthis.api = { ${names} };`, context);
  return context.api;
}

const hev = load("features/keeptabs/views/WeaponFormat.js", "slots, nav_target, window_top, agents_layout, duration, since_text, common_zone, reset_text, limit_name, recharge_note");
const { follow_selection } = load("features/keeptabs/views/KeeptabsFormat.js", "follow_selection");

const sizes = { gap: 6, slots: 30, row: 46, selected_row: 80, row_gap: 3, more: 13, warning: 21, hud: 82, footer: 24, empty: 90 };
let next_id = 0;
const make = (state, n, pct = 20) => Array.from({ length: n }, () => ({ id: "s" + next_id++, state: state, context_pct: pct }));
const lists = {
  none: [],
  one: make("waiting", 1),
  uneven: [...make("waiting", 2), ...make("done", 1), ...make("running", 9), ...make("idle", 2)],
  critical: [...make("waiting", 1), ...make("running", 3), ...make("idle", 1, 90)],
  no_context: [...make("running", 2, null), ...make("unknown", 1, null)],
};
const plain = v => JSON.parse(JSON.stringify(v));
// What the view stacks for one selection, which must fit in the height reserved for every selection.
const drawn = plan => {
  const rows = plan.rows.length;
  const more = plan.scrolls ? 2 * (sizes.more + sizes.row_gap) : 0;
  return rows * sizes.row + (rows - 1) * sizes.row_gap + (sizes.selected_row - sizes.row) + more;
};

const cases = [
  ["moving the selection never changes the height", () => {
    for (const [name, list] of Object.entries(lists)) {
      const heights = new Set();
      for (let selected = 0; selected < Math.max(1, list.length); selected++)
        for (const top of [0, 3, 99]) heights.add(hev.agents_layout(list, selected, top, sizes).height);
      assert.strictEqual(heights.size, 1, name + ": " + [...heights]);
    }
    return true;
  }, true],
  ["every slot fits the reserved list height", () => Object.values(lists).filter(l => l.length).every(list =>
    list.every((_, selected) => { const plan = hev.agents_layout(list, selected, 0, sizes); return drawn(plan) <= plan.list_height; })), true],
  ["rows cap at five, with the rest counted", () => { const p = hev.agents_layout(lists.uneven, 3, 2, sizes); return [p.open, p.rows.length, p.above, p.below, p.scrolls]; }, [2, 5, 2, 2, true]],
  ["a short slot keeps the fullest slot's height and shows its own rows", () => { const p = hev.agents_layout(lists.uneven, 0, 4, sizes); return [p.rows.length, p.above, p.below, p.list_height]; }, [2, 0, 0, 5 * 46 + 4 * 3 + 34 + 2 * 16]],
  ["the warning room follows any session, the warning only the selected one", () => [0, 4].map(i => { const p = hev.agents_layout(lists.critical, i, 0, sizes); return [p.warning_room, p.warning]; }), [[true, false], [true, true]]],
  ["85 is critical and 84 is not", () => [84, 85].map(pct => hev.agents_layout(make("idle", 1, pct), 0, 0, sizes).warning_room), [false, true]],
  ["a slot's sessions keep their list index", () => hev.slots(lists.no_context).map(s => s.items.map(i => i.index)), [[], [], [0, 1], [2]]],
  ["h and l skip empty slots and keep the row", () => [hev.nav_target(lists.uneven, 1, 1, 0), hev.nav_target(lists.uneven, 1, -1, 0), hev.nav_target(lists.uneven, 5, 1, 0), hev.nav_target(lists.one, 0, 1, 0)], [2, 13, 13, 0]],
  ["j and k walk across slots and wrap", () => [hev.nav_target(lists.uneven, 1, 0, 1), hev.nav_target(lists.uneven, 0, 0, -1)], [2, 13]],
  ["the window moves only as far as it takes", () => [hev.window_top(0, 4, 9), hev.window_top(0, 5, 9), hev.window_top(4, 3, 9), hev.window_top(7, -1, 9), hev.window_top(3, -1, 2)], [0, 1, 3, 4, 0]],
  ["durations", () => [41, 1080, 18720, 7200, 90000, 172800].map(s => Object.values(hev.duration(s)).join(" ")), ["41 SEC", "18 MIN", "5 HR 12", "2 HR", "1 DAY 1H", "2 DAY"]],
  ["since names the day only before today", () => {
    const now = new Date(2026, 11, 25, 14, 0).getTime();
    return [new Date(2026, 11, 25, 13, 13), new Date(2026, 11, 24, 13, 13)].map(d => hev.since_text(d.getTime(), now, () => "1:13pm"));
  }, ["SINCE 1:13PM", "SINCE THU 1:13PM"]],
  ["one shared zone moves to the status line", () => [
    hev.common_zone([{ resets: "Dec 29, 9am (America/New_York)" }, { resets: "" }, { resets: "Jan 1, 9am (America/New_York)" }]),
    hev.common_zone([{ resets: "Dec 29, 9am (America/New_York)" }, { resets: "Jan 1, 9am (UTC)" }]),
    hev.reset_text("Dec 29, 9am (America/New_York)", "America/New_York"),
    hev.reset_text("Dec 29, 9am (UTC)", ""),
  ], ["America/New_York", "", "DEC 29, 9AM", "DEC 29, 9AM (UTC)"]],
  ["limit names", () => ["Current session", "Current week (all models)", "Current week (Opus)"].map(hev.limit_name), ["SESSION", "WEEK", "WEEK (OPUS)"]],
  ["recharge notes", () => [
    hev.recharge_note(100, { shown: true, over: true, when: "Sun 11am" }, false),
    hev.recharge_note(42, { shown: false }, false),
    hev.recharge_note(63, { shown: true, over: false, end_percent: 70 }, false),
    hev.recharge_note(63, { shown: true, over: true, when: "Sun 11am" }, false),
    hev.recharge_note(96, { shown: true, over: true, when: "Fri 4pm" }, true),
  ], ["DEPLETED", "", "~70% USED AT RECHARGE", "DEPLETED BY SUN 11AM", "DEPLETED BY TODAY 4PM"]],
  ["the cursor follows its session, and keeps its place when it is gone", () => {
    const list = [{ id: "a" }, { id: "b" }, { id: "c" }];
    return [follow_selection([list[1], list[2], list[0]], "a", 0), follow_selection([list[0], list[2]], "b", 1), follow_selection([list[0]], "c", 2), follow_selection([], "a", 2), follow_selection(list, "", 0)];
  }, [2, 1, 0, 0, 0]],
];

let failed = 0;
for (const [name, run, want] of cases) {
  try {
    assert.deepStrictEqual(plain(run()), want);
  } catch (e) {
    failed++;
    console.error("FAIL " + name + "\n" + e.message);
  }
}
console.log(`${cases.length - failed}/${cases.length} passed`);
process.exit(failed ? 1 : 0);
