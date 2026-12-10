// Runs the pure sums in features/clock/PeakCalendar.js: month progress, the week strip, the timeline span, block
// positions, the NOW line and overlap lanes.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/clock/PeakCalendar.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma library/m, "") + "\nthis.api = { month_progress, week_of, hours_of, hours_on_day, span_start, block_rect, now_y, lanes, window_start, hour_label };", context);
const api = context.api;
const plain = value => JSON.parse(JSON.stringify(value));

const cases = [
  ["month progress on the 9th of a 31-day month", () => plain(api.month_progress(new Date(2026, 11, 9))), { day: 9, days: 31, fraction: 9 / 31 }],
  ["month progress in a leap February", () => api.month_progress(new Date(2028, 1, 29)).days, 29],
  ["week of a Wednesday, sunday first", () => plain(api.week_of(new Date(2026, 11, 9), 0).map(d => d.getDate())), [6, 7, 8, 9, 10, 11, 12]],
  ["week of a Wednesday, monday first", () => plain(api.week_of(new Date(2026, 11, 9), 1).map(d => d.getDate())), [7, 8, 9, 10, 11, 12, 13]],
  ["week of a Sunday, monday first, reaches back", () => plain(api.week_of(new Date(2026, 11, 6), 1).map(d => d.getDate())), [30, 1, 2, 3, 4, 5, 6]],
  ["week crosses a month end", () => plain(api.week_of(new Date(2026, 11, 30), 0).map(d => d.getMonth())), [11, 11, 11, 11, 11, 0, 0]],
  ["hours of 13:30", () => api.hours_of(new Date(2026, 0, 1, 13, 30)), 13.5],
  ["overnight event on its first day runs to midnight", () => [api.hours_on_day(new Date(2026, 11, 9, 22, 0), new Date(2026, 11, 9)), api.hours_on_day(new Date(2026, 11, 10, 1, 0), new Date(2026, 11, 9))], [22, 24]],
  ["overnight event on its second day starts at midnight", () => [api.hours_on_day(new Date(2026, 11, 9, 22, 0), new Date(2026, 11, 10)), api.hours_on_day(new Date(2026, 11, 10, 1, 0), new Date(2026, 11, 10))], [0, 1]],
  ["multi-day event fills the middle day", () => [api.hours_on_day(new Date(2026, 11, 8, 10, 0), new Date(2026, 11, 9)), api.hours_on_day(new Date(2026, 11, 10, 10, 0), new Date(2026, 11, 9))], [0, 24]],
  ["overnight event is not outside a late span and NOW sits inside it", () => {
    const start = api.hours_on_day(new Date(2026, 11, 9, 22, 0), new Date(2026, 11, 9));
    const end = api.hours_on_day(new Date(2026, 11, 10, 1, 0), new Date(2026, 11, 9));
    const first = api.span_start(start, 23, 6, -1, -1);
    return [first, api.block_rect(start, end, first, 6, 600, 0) !== null, api.now_y(23, first, 6, 600)];
  }, [18, true, 500]],
  ["span defaults to 9", () => api.span_start(-1, -1), 9],
  ["span keeps 9 for events inside it", () => api.span_start(10, 13), 9],
  ["span moves earlier for an early event", () => api.span_start(7.5, -1), 7],
  ["span keeps an hour of look-ahead after now", () => api.span_start(-1, 15), 11],
  ["span follows a late now", () => api.span_start(-1, 17.2), 13],
  ["span prefers now when the first event cannot fit with it", () => api.span_start(8, 20), 16],
  ["span includes the first event when now still fits", () => api.span_start(8, 11), 8],
  ["span clamps at the end of the day", () => api.span_start(-1, 23.5), 18],
  ["span moves to a late first event on a day without now", () => api.span_start(16.5, -1), 16],
  ["span shows a chosen event that lies after the span", () => api.span_start(-1, 15, 6, 17.3, 18.3), 13],
  ["span shows a chosen event that lies before the span", () => api.span_start(-1, 15, 6, 8.5, 9), 8],
  ["span leaves a chosen event already inside alone", () => api.span_start(-1, 15, 6, 12, 13), 11],
  ["span shows a long chosen event from its start", () => api.span_start(-1, -1, 6, 9, 20), 9],
  ["block inside the span", () => plain(api.block_rect(11, 12, 9, 6, 120, 10)), { y: 40, h: 20 }],
  ["block clamped at the top", () => plain(api.block_rect(8, 10, 9, 6, 120, 10)), { y: 0, h: 20 }],
  ["block clamped at the bottom", () => plain(api.block_rect(14, 16, 9, 6, 120, 10)), { y: 100, h: 20 }],
  ["short block gets the minimum height", () => plain(api.block_rect(10, 10.1, 9, 6, 120, 10)), { y: 20, h: 10 }],
  ["minimum height stays inside the timeline", () => plain(api.block_rect(14.95, 15, 9, 6, 120, 10)), { y: 110, h: 10 }],
  ["block outside the span is null", () => [api.block_rect(6, 8, 9, 6, 120, 10), api.block_rect(15, 16, 9, 6, 120, 10)], [null, null]],
  ["now line position", () => api.now_y(11, 9, 6, 120), 40],
  ["now line outside the span", () => [api.now_y(8.9, 9, 6, 120), api.now_y(15, 9, 6, 120)], [-1, -1]],
  ["lanes for separate events", () => plain(api.lanes([{ start: 9, end: 10 }, { start: 10, end: 11 }])), [{ lane: 0, lanes: 1 }, { lane: 0, lanes: 1 }]],
  ["lanes for two overlapping events", () => plain(api.lanes([{ start: 9, end: 11 }, { start: 10, end: 12 }])), [{ lane: 0, lanes: 2 }, { lane: 1, lanes: 2 }]],
  ["lanes reuse a freed lane in one cluster", () => plain(api.lanes([{ start: 9, end: 12 }, { start: 9.5, end: 10 }, { start: 10, end: 11 }])), [{ lane: 0, lanes: 2 }, { lane: 1, lanes: 2 }, { lane: 1, lanes: 2 }]],
  ["lanes of a later cluster start over", () => plain(api.lanes([{ start: 9, end: 11 }, { start: 10, end: 12 }, { start: 13, end: 14 }])), [{ lane: 0, lanes: 2 }, { lane: 1, lanes: 2 }, { lane: 0, lanes: 1 }]],
  ["lanes of nothing", () => plain(api.lanes([])), []],
  ["window keeps the index in view", () => [api.window_start(0, 10, 5), api.window_start(7, 10, 5), api.window_start(9, 10, 5)], [0, 3, 5]],
  ["window with fewer items than rows", () => api.window_start(1, 3, 5), 0],
  ["hour label", () => [api.hour_label(9), api.hour_label(14)], ["09:00", "14:00"]],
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
console.log("peak_calendar: " + cases.length + " ok");
