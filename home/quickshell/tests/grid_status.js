// Source and schema checks for the grid gaps: grid_spacing token, popup title status, tile art room, clock art date.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const qs = path.join(__dirname, "../.config/quickshell");
const read = rel => fs.readFileSync(path.join(qs, rel), "utf8");

const T = vm.createContext({});
vm.runInContext(read("theme/StyleSchema.js").replace(/^\.pragma.*$/m, "") + "\nthis.tokens = tokens;", T);
const token = name => T.tokens.find(k => k.name === name);

const cases = [
  ["grid_spacing token exists", () => token("grid_spacing") !== undefined, true],
  ["grid_spacing defaults to 0, following label_spacing", () => token("grid_spacing") && token("grid_spacing").value, 0],
  ["grid_tracking reads the resolved spacing", () => /grid_tracking: root\.grid_upper \? root\.grid_spacing_resolved/.test(read("theme/Style.qml")), true],
  ["grid_sub_tracking reads the resolved spacing", () => /grid_sub_tracking: root\.grid_sub_upper \? root\.grid_spacing_resolved/.test(read("theme/Style.qml")), true],
  ["spacing falls back to label_spacing on 0", () => /grid_spacing > 0 \? root\.active\.grid_spacing : root\.label_spacing/.test(read("theme/Style.qml")), true],
  ["clock head hides its date when the art takes it", () => /visible: !art_loader\.item \|\| !art_loader\.item\.takes_date/.test(read("features/clock/ReticleClockHead.qml")), true],
  ["goldeneye clock art takes the date", () => /takes_date: true/.test(read("styles/goldeneye/widgets/GridClockArt.qml")), true],
  ["terminal clock art leaves the date to the head", () => !/takes_date/.test(read("styles/terminal/widgets/GridBlockClock.qml")), true],
  ["schema documents takes_date", () => /takes_date/.test(read("theme/StyleSchema.js")), true],
  ["GridTile reads lead_room from its tile art", () => /art_room:.*art_loader\.item\.lead_room/.test(read("ui/grid/GridTile.qml")), true],
  ["CardSlot adds the art room to its left margin", () => /leftMargin:.*tile\.art_room/.test(read("styles/reticle/widgets/CardSlot.qml")), true],
  ["goldeneye scope art declares lead_room", () => /lead_room:/.test(read("styles/goldeneye/widgets/GridScope.qml")), true],
  ["tray grid status is cased and singular-aware", () => /grid_cased\(root\.items\.length > 0 \? root\.items\.length \+ \(root\.items\.length === 1 \? " app" : " apps"\) : "Empty"\)/.test(read("features/tray/TrayPopup.qml")), true],
];
// Every grid popup gives the title a non-empty grid value and turns the status on under the same gate.
for (const [file, gate] of [["features/start/StartPopup.qml", "grid_active"], ["features/media/VolumePopup.qml", "grid_active"], ["features/system/SystemPopup.qml", "grid_active"], ["features/power/BatteryPopup.qml", "grid_active"], ["features/bluetooth/BluetoothPopup.qml", "grid_active"], ["features/tray/TrayPopup.qml", "grid_layout"]]) {
  const src = read(file);
  const value = src.match(/title_value:.*/), status = src.match(/title_status:.*/);
  cases.push([file + " sets a grid title value", () => !!value && value[0].includes(gate) && !/\? ""/.test(value[0]), true]);
  cases.push([file + " turns the title status on for the grid", () => !!status && status[0].includes(gate), true]);
}
// gameboy asks for 1px, the value the owner chose for its titles and sub lines.
cases.push(["gameboy sets grid_spacing 1", () => /grid_spacing:\s*1\b/.test(read("styles/gameboy/tokens.js")), true]);

let failed = 0;
for (const [name, run, want] of cases) {
  let got;
  try { got = run(); } catch (e) { got = "threw " + e.message; }
  try { assert.deepStrictEqual(got, want); } catch (e) { failed++; console.error("FAIL " + name + ": got " + JSON.stringify(got) + ", want " + JSON.stringify(want)); }
}
if (failed) process.exit(1);
console.log(cases.length + " grid status checks passed");
