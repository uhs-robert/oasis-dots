// The System popup's dials layout (features/system/SystemDials.qml): which style turns it on, and that its card is sized
// by the same values as the Weather popup's, which it has to measure the same as.
"use strict";
const fs = require("fs");
const path = require("path");
const assert = require("assert");

const qs = path.join(__dirname, "../.config/quickshell");
const read = rel => fs.readFileSync(path.join(qs, rel), "utf8");
const pick = (text, pattern) => {
    const found = text.match(pattern);
    assert.ok(found, "no match for " + pattern);
    return found[1];
};

const styles = fs.readdirSync(path.join(qs, "styles"), { withFileTypes: true }).filter(e => e.isDirectory()).map(e => e.name);
const dialled = styles.filter(name => /system_layout: "dials"/.test(read(`styles/${name}/tokens.js`)));
assert.deepStrictEqual(dialled, ["metroid"]);

const weather = read("features/weather/WeatherPopup.qml");
const system = read("features/system/SystemPopup.qml");
assert.strictEqual(pick(system, /preferred_width: root\.dials \? (\d+)/), pick(weather, /preferred_width: (\d+)/));
// Weather's first value is its watch dial's, which Metroid does not draw.
assert.strictEqual(pick(system, /min_width: root\.dials \? (\d+)/), pick(weather, /min_width: root\.mission \|\| root\.bench \? \d+ : (\d+)/));
assert.strictEqual(pick(weather, /fit_island: (\w+)/), "true");
assert.strictEqual(pick(system, /fit_island: ([\w.]+)/), "root.dials");

console.log("system dials ok");
