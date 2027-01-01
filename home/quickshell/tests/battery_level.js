// Runs BatteryLevel.js under node: which level icon a charge picks.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/power/BatteryLevel.js"), "utf8");
const B = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, ""), B);

const cases = [[0, 0], [12, 0], [13, 1], [18, 1], [37, 1], [38, 2], [40, 2], [62, 2], [63, 3], [81, 3], [87, 3], [88, 4], [100, 4]];
for (const [percent, step] of cases)
  assert.strictEqual(B.icon_step(percent), step, `${percent}%`);

console.log(`battery_level: ${cases.length} passed`);
