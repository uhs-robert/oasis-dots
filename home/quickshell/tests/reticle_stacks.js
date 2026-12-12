// Runs ReticleStacks.js under node: the 12-hour window (clamped at both ends, following the cursor), each
// sub-view's scale, the fraction a value fills and the figure text.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/weather/views/reticle/ReticleStacks.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { temp, precip, wind, uv, humid, air, window_start, value_of, range_of, fraction, value_text };", context);
const { temp, precip, wind, uv, humid, air, window_start, value_of, range_of, fraction, value_text } = context.api;

const row = { temp: 72.4, precip: 0.19, wind_speed: 6.2, uv_index: 5.24, humidity: 91, aqi: 31 };

const cases = [
  ["window starts at 0 with the cursor on now", () => window_start(0, 168, 12), 0],
  ["cursor walks right before the window moves", () => [1, 2, 6].map(c => window_start(c, 168, 12)), [0, 0, 0]],
  ["window follows the cursor past the middle", () => [7, 8, 50].map(c => window_start(c, 168, 12)), [1, 2, 44]],
  ["window stops at the end", () => [162, 167].map(c => window_start(c, 168, 12)), [156, 156]],
  ["fewer hours than the span stay at 0", () => window_start(5, 9, 12), 0],
  ["24 air hours clamp at 12", () => [0, 12, 23].map(c => window_start(c, 24, 12)), [0, 6, 12]],
  ["a cursor past the data still clamps", () => window_start(500, 24, 12), 12],
  ["each sub-view reads its own field", () => [temp, precip, wind, uv, humid, air].map(s => value_of(s, row)), [72.4, 0.19, 6.2, 5.24, 91, 31]],
  ["temperature scale pads the data range", () => range_of(temp, [55, 72], 0.2), { lo: 55 - 2.55, hi: 72 + 2.55 }],
  ["temperature scale pads at least 2 degrees", () => range_of(temp, [60, 60], 0.2), { lo: 58, hi: 62 }],
  ["precip scale is the full-stack amount", () => range_of(precip, [0.01, 0.4], 0.2), { lo: 0, hi: 0.2 }],
  ["humidity scale is 0-100", () => range_of(humid, [40, 60], 0.2), { lo: 0, hi: 100 }],
  ["UV scale tops at 12, or one over a rare high", () => [range_of(uv, [3, 5], 0.2), range_of(uv, [13], 0.2)], [{ lo: 0, hi: 12 }, { lo: 0, hi: 14 }]],
  ["wind scale tops at 10 or the strongest hour", () => [range_of(wind, [3], 0.2), range_of(wind, [24], 0.2)], [{ lo: 0, hi: 10 }, { lo: 0, hi: 24 }]],
  ["air scale tops at 100 or the worst hour", () => [range_of(air, [31], 0.2), range_of(air, [180], 0.2)], [{ lo: 0, hi: 100 }, { lo: 0, hi: 180 }]],
  ["no data gives a safe range", () => range_of(wind, [], 0.2), { lo: 0, hi: 1 }],
  ["fraction clamps to 0-1", () => [fraction(-5, { lo: 0, hi: 10 }), fraction(5, { lo: 0, hi: 10 }), fraction(99, { lo: 0, hi: 10 }), fraction(1, { lo: 3, hi: 3 })], [0, 0.5, 1, 0]],
  ["figure text per sub-view", () => [temp, precip, wind, uv, humid, air].map(s => value_text(s, value_of(s, row))), ["72°", "0.19", "6", "5.2", "91%", "31"]],
  ["rain amount of 1 or more keeps one decimal", () => value_text(precip, 1.234), "1.2"],
];

let failed = 0;
for (const [name, run, want] of cases) {
  try {
    assert.deepStrictEqual(JSON.parse(JSON.stringify(run())), JSON.parse(JSON.stringify(want)));
  } catch (e) {
    failed++;
    console.error("FAIL " + name + "\n" + e.message);
  }
}
if (failed > 0) {
  console.error(failed + " failed");
  process.exit(1);
}
console.log("reticle_stacks: " + cases.length + " ok");
