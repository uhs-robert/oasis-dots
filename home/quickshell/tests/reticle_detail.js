// Runs ReticleDetail.js under node: pollutant bands and bars against the WHO values, the alert time share, the
// sun and moon track (up segments, lit cells, now marker), axis labels, phase index and day length.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/weather/views/reticle/ReticleDetail.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { who, share_of, band_of, pollutant_lit, elapsed_share, day_length, minutes_since, up_segments, lit_cells, marker_cell, axis_hours, phase_index };", context);
const { who, share_of, band_of, pollutant_lit, elapsed_share, day_length, minutes_since, up_segments, lit_cells, marker_cell, axis_hours, phase_index } = context.api;

const lit_run = lit => lit.map(b => (b ? "#" : ".")).join("");

const cases = [
  ["WHO guideline values", () => who, { pm25: 15, pm10: 45, ozone: 100 }],
  ["no reading has no share and no band", () => [share_of(null, 15), share_of(undefined, 15), share_of(NaN, 15), band_of(null)], [null, null, null, "none"]],
  ["band edges: below 0.5 good, 0.5 and 1.0 moderate, above 1.0 high", () => [0.49, 0.5, 1, 1.01].map(band_of), ["good", "moderate", "moderate", "high"]],
  ["board readings fall in the board's bands", () => [share_of(6.2, who.pm25), share_of(14.2, who.pm10), share_of(48, who.ozone), share_of(88.5, who.ozone), share_of(47.3, who.pm25), share_of(71, who.pm10)].map(band_of), ["good", "good", "good", "moderate", "high", "high"]],
  ["pollutant bar lights round(share * 10), capped", () => [0, 0.04, 0.05, 0.5, 0.96, 1, 3.2, null].map(pollutant_lit), [0, 0, 1, 5, 10, 10, 10, 0]],
  ["alert share: not started", () => elapsed_share(1000, 2000, 500), 0],
  ["alert share: midway", () => elapsed_share(1000, 3000, 2000), 0.5],
  ["alert share: over", () => elapsed_share(1000, 2000, 9000), 1],
  ["alert share: no end or bad window is empty", () => [elapsed_share(1000, NaN, 1500), elapsed_share(1000, null, 1500), elapsed_share(2000, 1000, 1500)], [0, 0, 0]],
  ["day length", () => [day_length("07:08", "16:28"), day_length("07:00", "07:00"), day_length("", "16:00"), day_length("07:00", "bad")], ["9h 20m", "—", "—", "—"]],
  ["instant to minutes after midnight", () => [minutes_since(3600000 * 7, 0), minutes_since(null, 0), minutes_since(60000 * 90 + 5000, 5000)], [420, null, 90]],
  ["segments: rise then set", () => up_segments(420, 960, false, false), [[420, 960]]],
  ["segments: set before rise gives two stretches (midnight wrap)", () => up_segments(1320, 180, false, false), [[0, 180], [1320, 1440]]],
  ["segments: only a rise lights to the day's end", () => up_segments(600, null, false, false), [[600, 1440]]],
  ["segments: only a set lights from the day's start", () => up_segments(null, 690, false, false), [[0, 690]]],
  ["segments: always up lights all, always down none", () => [up_segments(null, null, true, false), up_segments(null, null, false, true), up_segments(null, null, false, false)], [[[0, 1440]], [], []]],
  ["lit cells: 24 cells of an hour, 06:00 to 09:00", () => lit_run(lit_cells([[360, 540]], 24)), "......###..............."],
  ["lit cells: wrap lights both ends", () => lit_run(lit_cells([[0, 120], [1320, 1440]], 24)), "##....................##"],
  ["lit cells: all and none", () => [lit_run(lit_cells([[0, 1440]], 8)), lit_run(lit_cells([], 8))], ["########", "........"],],
  ["marker cell: edges and none", () => [marker_cell(0, 48), marker_cell(29, 48), marker_cell(30, 48), marker_cell(1439, 48), marker_cell(1440, 48), marker_cell(null, 48), marker_cell(-1, 48)], [0, 0, 1, 47, -1, -1, -1]],
  ["axis hours: eight, three apart", () => axis_hours(), [0, 3, 6, 9, 12, 15, 18, 21]],
  ["phase index at the eight boundaries", () => [0, 0.0624, 0.0625, 0.1875, 0.3125, 0.4375, 0.5625, 0.6875, 0.8125, 0.9375, 0.9999].map(phase_index), [0, 0, 1, 2, 3, 4, 5, 6, 7, 0, 0]],
  ["phase index at the eight centers", () => [0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875].map(phase_index), [0, 1, 2, 3, 4, 5, 6, 7]],
];

// JSON turns a NaN into null, so null and NaN are named before the round trip and cannot pass for each other.
function plain(v) {
  if (v === null) return "<null>";
  if (typeof v === "number" && Number.isNaN(v)) return "<NaN>";
  if (Array.isArray(v)) return Array.from(v, plain);
  if (v && typeof v === "object") return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, plain(x)]));
  return v;
}

let failed = 0;
for (const [name, run, want] of cases) {
  try {
    assert.deepStrictEqual(plain(run()), plain(want));
  } catch (e) {
    failed++;
    console.error("FAIL " + name + "\n" + e.message);
  }
}
if (failed > 0) {
  console.error(failed + " failed");
  process.exit(1);
}
console.log("reticle_detail: " + cases.length + " ok");
