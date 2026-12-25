// Runs the day timeline's pure sums in features/clock/ReticleCalendar.js.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/clock/ReticleCalendar.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma library/m, "") + "\nthis.api = { day_span, rail_hours, place, wait_text };", context);
const api = context.api;

// Local Dates on 2026-12-25 (day 24 is the eve, 26 the day after).
const day = new Date(2026, 11, 25);
const at = (h, m = 0, d = 25) => new Date(2026, 11, d, h, m).getTime();
const plain = (value) => JSON.parse(JSON.stringify(value));
const spans = (...events) => events.map(([start, end], i) => Object.assign({ i }, api.day_span(start, end, day)));
const rail = (...events) => plain(api.rail_hours(spans(...events)));
// Each placed block as [lane, lanes, wide, start, end], on a rail with a quarter-hour minimum block and a 0.75h title.
const lay = (...events) => {
  const list = spans(...events);
  return plain(api.place(list, api.rail_hours(list), 0.25, 0.75)).map((p) => [p.lane, p.lanes, p.wide, p.s, p.en]);
};

// Each placed block as [lane, span, lanes].
const widths = (...events) => {
  const list = spans(...events);
  return plain(api.place(list, api.rail_hours(list), 0.25, 0.75)).map((p) => [p.lane, p.span, p.lanes]);
};

const cases = [
  ["an empty day keeps working hours", () => rail(), { first: 8, last: 18 }],
  ["an early flight and a late dinner stretch the rail", () => rail([at(5, 40), at(7)], [at(20, 30), at(22, 15)]), { first: 5, last: 23 }],
  ["an event past midnight stops at the day's end", () => plain(api.day_span(at(22), at(1, 0, 26), day)),
    { s: 22, en: 24, from_before: false, to_after: true, whole_day: false }],
  ["an event from the night before starts at midnight", () => plain(api.day_span(at(22, 0, 24), at(1), day)),
    { s: 0, en: 1, from_before: true, to_after: false, whole_day: false }],
  ["a multi-day event's middle day is all day", () => api.day_span(at(9, 0, 24), at(17, 0, 26), day).whole_day, true],
  ["the night before reaches the rail's top", () => rail([at(22, 0, 24), at(1)]), { first: 0, last: 18 }],
  ["an event ending at noon from days ago does not stretch the rail", () => rail([at(9, 0, 23), at(12)]), { first: 8, last: 18 }],
  ["an event running on only asks for its first hour", () => rail([at(20), at(9, 0, 27)]), { first: 8, last: 21 }],
  ["a late overnight event reaches midnight", () => rail([at(23, 30), at(2, 0, 26)]), { first: 8, last: 24 }],
  ["apart events each take the width", () => lay([at(9), at(10)], [at(11), at(12)]),
    [[0, 1, false, 9, 10], [0, 1, false, 11, 12]]],
  ["a late nested event sits on a full-width one", () => lay([at(13), at(16)], [at(14), at(14, 30)], [at(15), at(15, 30)]),
    [[0, 2, true, 13, 16], [1, 2, false, 14, 14.5], [1, 2, false, 15, 15.5]]],
  ["close starts split the width", () => lay([at(9), at(11)], [at(9, 30), at(10)]),
    [[0, 2, false, 9, 11], [1, 2, false, 9.5, 10]]],
  ["a chain reuses the freed lane", () => lay([at(9), at(10)], [at(9, 30), at(10, 30)], [at(10, 15), at(11)]),
    [[0, 2, false, 9, 10], [1, 2, false, 9.5, 10.5], [0, 2, false, 10.25, 11]]],
  ["three at once take three lanes", () => lay([at(9), at(10)], [at(9), at(10)], [at(9), at(10)]),
    [[0, 3, false, 9, 10], [1, 3, false, 9, 10], [2, 3, false, 9, 10]]],
  ["blocks that would touch on screen overlap", () => lay([at(9), at(9)], [at(9, 10), at(9, 20)]),
    [[0, 2, false, 9, 9.25], [1, 2, false, 9 + 10 / 60, 9 + 10 / 60 + 0.25]]],
  ["a short block gives up height to the next one", () => {
    const list = spans([at(10, 30), at(11, 15)], [at(11, 15), at(11, 45)]);
    return plain(api.place(list, api.rail_hours(list), 0.8, 0.9, 0.6)).map((p) => [p.lanes, p.en]);
  }, [[1, 11.25], [1, 11.25 + 0.8]]],
  ["a cut event is drawn to the rail's edges", () => lay([at(9, 0, 23), at(12)], [at(17), at(9, 0, 27)]),
    [[0, 1, false, 8, 12], [0, 1, false, 17, 18]]],
  ["a block spans the lanes freed to its right", () => widths([at(9), at(12)], [at(9), at(10)], [at(9), at(10)], [at(10), at(11)]),
    [[0, 1, 3], [1, 1, 3], [2, 1, 3], [1, 2, 3]]],
  ["a block stops at the first lane taken during any of its time", () => widths([at(9), at(10)], [at(9), at(9, 30)], [at(9), at(10, 30)], [at(9, 45), at(10, 15)]),
    [[0, 1, 3], [1, 1, 3], [2, 1, 3], [1, 1, 3]]],
  ["wait text", () => [api.wait_text(59), api.wait_text(61), api.wait_text(327)], ["59m", "1h 01m", "5h 27m"]],
];

let failed = 0;
for (const [name, run, expected] of cases) {
  try {
    assert.deepStrictEqual(run(), expected);
  } catch (e) {
    failed++;
    console.log("FAIL " + name + ": " + e.message.split("\n").slice(0, 6).join(" "));
  }
}
if (failed) process.exit(1);
console.log("reticle_calendar: " + cases.length + " ok");
