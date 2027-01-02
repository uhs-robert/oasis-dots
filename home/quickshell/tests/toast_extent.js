// Runs ToastExtent.js under node: the toast drawer's window depth, stack height and hover settling, and the places and
// steps of a floating stack that moves.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/notifications/ToastExtent.js"), "utf8");
const T = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { window_depth, stack_height, opening, duration, hover_action, next_places, stepped };", T);
const X = T.api;

// Places as "key:id", a leaving one with a "-"; `steps` are the ids shown after each change.
function places_after(keeps_leaving, ...steps) {
  let last_key = 0;
  let places = [];
  for (const ids of steps) places = X.next_places(places, ids.map(id => ({ id })), keeps_leaving, () => ++last_key);
  return places.map(place => place.key + ":" + place.entry.id + (place.leaving ? "-" : "")).join(" ");
}

const cases = [
  ["next_places: a new one goes on top, the rest keep their card", () => places_after(true, ["a"], ["b", "a"]), "2:b 1:a"],
  ["next_places: a gone one keeps its place", () => places_after(true, ["c", "b", "a"], ["c", "a"]), "1:c 2:b- 3:a"],
  ["next_places: a new one goes over a leaving top one", () => places_after(true, ["b", "a"], ["a"], ["c", "a"]), "3:c 1:b- 2:a"],
  ["next_places: the last one leaves from the end", () => places_after(true, ["b", "a"], ["c", "b"]), "3:c 1:b 2:a-"],
  ["next_places: all leave in order", () => places_after(true, ["b", "a"], []), "1:b- 2:a-"],
  ["next_places: one that returns gets a new card, and the old one is dropped", () => places_after(true, ["b", "a"], ["b"], ["a", "b"]), "3:a 1:b"],
  ["next_places: without a motion a gone one is gone", () => places_after(false, ["b", "a"], ["a"]), "2:a"],
  ["stepped: even steps near the asked size, from the whole way to none", () => [100, 80, 60, 20, 8, 0].map(distance => X.stepped(distance, 100, 24)), [100, 75, 50, 25, 0, 0]],
  ["stepped: the same the other way", () => [X.stepped(-100, -100, 24), X.stepped(-40, -100, 24)], [-100, -50]],
  ["stepped: no way to go", () => X.stepped(0, 0, 24), 0],
  ["window_depth: five tall cards on a tall screen", () => X.window_depth(5000), 5 * 226 + 4 * 8 + 16],
  ["window_depth: a short screen caps it", () => X.window_depth(500), 500],
  ["window_depth: never negative", () => X.window_depth(-4), 0],
  ["stack_height: follows the content", () => X.stack_height(300, 2, 10, 900), 300],
  ["stack_height: capped, the last card clips", () => X.stack_height(1200, 7, 10, 900), 900],
  ["stack_height: an empty stack holds the last height", () => X.stack_height(0, 0, 240, 900), 240],
  ["stack_height: a removed card shrinks it below the last height", () => X.stack_height(100, 1, 220, 900), 100],
  ["stack_height: just under, at and over the cap", () => [X.stack_height(899, 5, 0, 900), X.stack_height(900, 5, 0, 900), X.stack_height(901, 5, 0, 900)], [899, 900, 900]],
  ["window_depth: just under, at and over five tall cards", () => [X.window_depth(1177), X.window_depth(1178), X.window_depth(1179)], [1177, 1178, 1178]],
  ["duration: opening takes longer than folding or holding", () => [X.duration(100, 0), X.duration(0, 100), X.duration(50, 50)], [190, 120, 120]],
  ["hover_action: ignored while moving", () => [X.hover_action(true, true, false), X.hover_action(true, false, true)], ["none", "none"]],
  ["hover_action: settles after the move", () => [X.hover_action(false, true, false), X.hover_action(false, false, true)], ["pause", "resume"]],
  ["hover_action: nothing to do when already in step", () => [X.hover_action(false, true, true), X.hover_action(false, false, false)], ["none", "none"]],
];

let failed = 0;
for (const [name, fn, expected] of cases) {
  try {
    assert.deepStrictEqual(JSON.parse(JSON.stringify(fn())), expected);
  } catch (e) {
    failed++;
    console.log("FAIL " + name + "\n  " + e.message.split("\n")[0]);
  }
}
if (failed) process.exit(1);
console.log("toast extent: " + cases.length + " checks passed");
