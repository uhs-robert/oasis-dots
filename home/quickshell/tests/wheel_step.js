// Runs WheelStepper.qml's stepping and Popup.qml's take_wheel under node, on events shaped as Qt's Wayland backend
// sends them: a wheel has pixelDelta too and no phase, a touchpad scroll has one.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const qml = file => fs.readFileSync(path.join(__dirname, "../.config/quickshell", file), "utf8");
const pick = (source, name) => source.match(new RegExp("^    function " + name + "\\([^]*?^    }$", "m"))[0].replace(/^    function /, "function ");

const stepper_source = qml("ui/WheelStepper.qml");
const names = ["consume", "swipe_pixels", "travel", "consume_event"];
const Qt = { NoScrollPhase: 0, ScrollUpdate: 2, point: (x, y) => ({ x, y }) };

function stepper() {
  const context = vm.createContext({ Qt, root: { accumulated: 0 } });
  vm.runInContext(names.map(n => pick(stepper_source, n)).join("\n") + "\nObject.assign(root, { " + names.join(", ") + " });", context);
  return context.root;
}

function popup() {
  const steps = [];
  const root = { cursor_key: () => 0, play_if_moved: () => {}, wheel_stepped: (dir, horizontal) => steps.push([dir, horizontal]) };
  const context = vm.createContext({ Qt, root, wheel_stepper: stepper() });
  vm.runInContext(pick(qml("features/popups/frames/Popup.qml"), "take_wheel") + "\nthis.take = take_wheel;", context);
  return { take: context.take, steps };
}

const event = (phase, px, py, ax, ay) => ({ phase, pixelDelta: { x: px, y: py }, angleDelta: { x: ax, y: ay }, modifiers: 0 });
const notch = event(Qt.NoScrollPhase, 0, -15, 0, -120);
const quarter_notch = event(Qt.NoScrollPhase, 0, -4, 0, -30);
const tilt = event(Qt.NoScrollPhase, -15, 0, -120, 0);
const swipe = event(Qt.ScrollUpdate, 0, -15, 0, -180);
const side_swipe = event(Qt.ScrollUpdate, -15, 0, -180, 0);

const counts = events => { const s = stepper(); return events.map(e => s.consume_event(e)); };
const popup_steps = events => { const p = popup(); events.forEach(p.take); return p.steps; };

const cases = [
  ["one wheel notch is one step", () => counts([notch]), [-1]],
  ["a high-resolution wheel adds up to a step a notch", () => counts(Array(8).fill(quarter_notch)), [0, 0, 0, -1, 0, 0, 0, -1]],
  ["a swipe steps once per 60px", () => counts(Array(4).fill(swipe)), [0, 0, 0, -1]],
  ["popup: one notch or tilt is one row", () => popup_steps([notch, tilt]), [[1, false], [1, true]]],
  ["popup: a swipe steps once per 60px on either axis", () => popup_steps([...Array(4).fill(swipe), ...Array(4).fill(side_swipe)]), [[1, false], [1, true]]],
];

let failed = 0;
for (const [name, fn, want] of cases) {
  try { assert.deepStrictEqual(JSON.parse(JSON.stringify(fn())), want); console.log("ok   " + name); } catch (e) { failed++; console.log("FAIL " + name + "\n  " + e.message); }
}
process.exit(failed ? 1 : 0);
