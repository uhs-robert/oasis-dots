// Runs the PS2 KeepTabs shelf layout under node: which line and column each session lands on, the h/j/k/l moves, and
// the scroll position and shelf labels while the list changes under a selected or scrolled-to session.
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

const shelves = load("features/keeptabs/views/BrowserShelves.js", "layout, nav_target, line_top, content_height, scroll_to, label_offset");
const fmt = load("features/keeptabs/views/KeeptabsFormat.js", "follow_selection, group_of, state_counts");

const order = Object.keys(fmt.state_counts([]));
let next_id = 0;
const make = (state, n) => Array.from({ length: n }, () => ({ id: "s" + next_id++, state: state }));
const plan_of = (sessions, columns = 6) => shelves.layout(sessions.map(x => fmt.group_of(x.state)), order, columns);
const plain = v => JSON.parse(JSON.stringify(v));

// A state with no sessions gets no shelf, a long one wraps, and an unknown state is idle.
const mixed = [...make("waiting", 2), ...make("running", 8), ...make("unknown", 1)];
const plan = plan_of(mixed);
assert.deepStrictEqual(plain(plan.shelves), [
  { group: "waiting", count: 2, first_line: 0, line_count: 1 },
  { group: "running", count: 8, first_line: 1, line_count: 2 },
  { group: "idle", count: 1, first_line: 3, line_count: 1 },
]);
assert.deepStrictEqual(plain(plan.lines), [[0, 1], [2, 3, 4, 5, 6, 7], [8, 9], [10]]);

// Every index maps to exactly the cube that lists it, in any list order.
for (const sessions of [[], mixed, [...mixed].reverse(), make("done", 13)]) {
  const p = plan_of(sessions);
  assert.strictEqual(p.places.length, sessions.length);
  assert.deepStrictEqual(plain(p.lines.flat()).sort((a, b) => a - b), sessions.map((_, i) => i));
  p.places.forEach((place, i) => {
    assert.strictEqual(p.lines[place.line][place.column], i);
    assert.strictEqual(p.shelves[place.shelf].group, fmt.group_of(sessions[i].state));
  });
}

// h and l step through every session and wrap.
assert.strictEqual(shelves.nav_target(plan, 1, 1, 0), 2);
assert.strictEqual(shelves.nav_target(plan, 0, -1, 0), 10);
assert.strictEqual(shelves.nav_target(plan, 10, 1, 0), 0);
// j and k keep the column, clamp to a shorter line and wrap top to bottom.
assert.strictEqual(shelves.nav_target(plan, 1, 0, 1), 3);
assert.strictEqual(shelves.nav_target(plan, 7, 0, 1), 9);
assert.strictEqual(shelves.nav_target(plan, 7, 0, -1), 1);
assert.strictEqual(shelves.nav_target(plan, 9, 0, 1), 10);
assert.strictEqual(shelves.nav_target(plan, 10, 0, 1), 0);
assert.strictEqual(shelves.nav_target(plan, 1, 0, -1), 10);
assert.strictEqual(shelves.nav_target(plan_of([]), 0, 0, 1), 0);
assert.strictEqual(shelves.nav_target(plan_of(make("done", 1)), 0, 0, 1), 0);

// Scrolling: one shelf gap per shelf above, and the selected line ends up inside the view.
const line = 50, gap = 4, view = 120;
assert.strictEqual(shelves.content_height(plan, line, gap), 4 * line + 2 * gap);
assert.strictEqual(shelves.content_height(plan_of([]), line, gap), 0);
const scroll = (p, i, y, height = view) => shelves.scroll_to(p, i, y, height, line, gap);
const in_view = (p, i, y, height = view) => {
  const top = shelves.line_top(p.places[i].line, p.places[i].shelf, line, gap);
  return top >= y && top + line <= y + height;
};
const long = [...make("waiting", 3), ...make("done", 7), ...make("running", 25), ...make("idle", 4)];
const long_plan = plan_of(long);
let y = 0;
for (const i of [38, 0, 20, 21, 9, 38, 3]) {
  y = scroll(long_plan, i, y);
  assert.ok(in_view(long_plan, i, y), "session " + i + " at " + y);
}
assert.strictEqual(scroll(long_plan, 0, 300), 0);
// A view that is not laid out yet does not move.
assert.strictEqual(scroll(long_plan, 38, 0, 0), 0);

// It moves as little as possible: not at all for a line already in view, and only until a line below is flush with
// the bottom. Session 3 is on the second shelf's first line.
const second = shelves.line_top(1, 1, line, gap);
assert.strictEqual(scroll(long_plan, 3, second - 20), second - 20);
assert.strictEqual(scroll(long_plan, 3, 0, second + line - 1), 0 + 1);

// j and k keep the column and clamp at any number of cubes per line.
for (let columns = 1; columns <= 7; columns++) {
  const p = plan_of(long, columns);
  p.places.forEach((place, i) => {
    assert.strictEqual(p.lines[place.line][place.column], i);
    for (const dy of [1, -1]) {
      const to = p.places[shelves.nav_target(p, i, 0, dy)];
      assert.strictEqual(to.line, (place.line + dy + p.lines.length) % p.lines.length);
      assert.strictEqual(to.column, Math.min(place.column, p.lines[to.line].length - 1));
    }
  });
}

// The label follows the scroll down a wrapped shelf and stops on its last line.
assert.strictEqual(shelves.label_offset(100, 3, 0, line), 0);
assert.strictEqual(shelves.label_offset(100, 3, 130, line), 30);
assert.strictEqual(shelves.label_offset(100, 3, 900, line), 2 * line);
assert.strictEqual(shelves.label_offset(100, 1, 130, line), 0);
// Whatever is selected, once scrolled to, its shelf's label is wholly in view.
for (let i = 0, at = 0; i < long.length; i++) {
  at = scroll(long_plan, (i * 17) % long.length, at);
  const place = long_plan.places[(i * 17) % long.length];
  const shelf = long_plan.shelves[place.shelf];
  const top = shelves.line_top(shelf.first_line, place.shelf, line, gap);
  const label = top + shelves.label_offset(top, shelf.line_count, at, line);
  assert.ok(label >= at && label + line <= at + view, "label for " + i);
}

// A refresh while a session is selected: the cursor stays on its id and the view follows it to its new line.
function refresh(before, after, selected, at) {
  const next = fmt.follow_selection(after, before[selected].id, selected);
  const p = plan_of(after);
  return { index: next, plan: p, y: scroll(p, next, at) };
}
const last = long.length - 1;
const bottom = scroll(long_plan, last, 0);
// It changes state, so it moves to another shelf.
const finished = long.filter((_, i) => i !== last);
finished.splice(3, 0, { id: long[last].id, state: "done" });
let out = refresh(long, finished, last, bottom);
assert.strictEqual(finished[out.index].id, long[last].id);
assert.strictEqual(out.plan.shelves[out.plan.places[out.index].shelf].group, "done");
assert.ok(in_view(out.plan, out.index, out.y));
// A session appears above it.
const grown = [...make("waiting", 5), ...long];
out = refresh(long, grown, last, bottom);
assert.strictEqual(grown[out.index].id, long[last].id);
assert.ok(in_view(out.plan, out.index, out.y));
// It ends, and with it the last shelf: the cursor keeps its place and the scroll comes back inside the content.
const shrunk = long.slice(0, 10);
out = refresh(long, shrunk, last, bottom);
assert.strictEqual(out.index, shrunk.length - 1);
assert.ok(in_view(out.plan, out.index, out.y));
assert.ok(out.y <= Math.max(0, shelves.content_height(out.plan, line, gap) - view));
// Every session ends.
out = refresh(long, [], last, bottom);
assert.strictEqual(out.y, 0);

console.log("keeptabs_shelves: ok");
