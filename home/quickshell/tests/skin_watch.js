// Runs the lock skin watcher's matcher and key rule (features/lock/skins/ui/SkinWatch.js) under node, against log lines
// in the format of the bar's log.log file, the one SkinWatch.qml follows with tail.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const file = path.join(__dirname, "../.config/quickshell/features/lock/skins/ui/SkinWatch.js");
const context = vm.createContext({});
vm.runInContext(fs.readFileSync(file, "utf8").replace(/^\.pragma library$/m, ""), context);
const { new_state, scan, strip_ansi, offer_key } = context;

const marker = "SkinWatch Lock start 4242-1-1796962695547";
const lines = {
  marker: "2026-12-18 21:11:56.430  INFO qml: " + marker,
  hit: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/Broken.qml[26:-1]: TypeError: Cannot read property 'field' of undefined",
  reference: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/Goldeneye.qml[812:13]: ReferenceError: watch is not defined",
  range: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/goldeneye/Watch.qml[40:9]: RangeError: Invalid array length",
  shared_ui: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/ui/Loop.qml[18:5]: TypeError: Cannot read property 't' of null",
  shared_saver: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/screensavers/Starfield.qml[30:5]: TypeError: Cannot read property 'x' of undefined",
  shared_sound: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/sound/SkinSound.qml[12:5]: ReferenceError: ctx is not defined",
  colored: "2026-12-18 21:11:56.430  \x1b[33mWARN\x1b[97m scene\x1b[0m: @features/lock/skins/Broken.qml[26:-1]: TypeError: Cannot read property 'field' of undefined",
  other_skin: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/Other.qml[10:5]: TypeError: Cannot read property 'a' of undefined",
  other_folder: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/ff7/Menu.qml[10:5]: TypeError: Cannot read property 'a' of undefined",
  unable_to_assign: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/Goldeneye.qml[120:9]: Unable to assign [undefined] to QString",
  component_load: "2026-12-18 21:11:56.430  WARN scene: @features/lock/skins/goldeneye/ArmIntro.qml[3:1]: module \"QtQuick3D\" is not installed",
  reload_style: "2026-12-18 21:11:56.430  WARN scene: @features/lock/LockSkins.qml[19:5]: ReferenceError: Style is not defined",
  reload_ctx: "2026-12-18 21:11:56.430  WARN scene: @features/lock/LockCtx.qml[44:5]: ReferenceError: Style is not defined",
  info_level: "2026-12-18 21:11:56.430  INFO scene: @features/lock/skins/Broken.qml[26:-1]: TypeError: Cannot read property 'field' of undefined",
  handle_key_catch: "2026-12-18 21:11:56.430  WARN qml: Lock: skin handle_key failed: TypeError: Cannot read property 'field' of undefined",
  own_swap_line: "2026-12-18 21:11:56.430  WARN qml: Lock: skin Broken.qml failed at runtime (WARN scene: @features/lock/skins/Broken.qml[26:-1]: TypeError: x), showing the generic screen",
  object_warning: "2026-12-18 21:11:56.430  WARN scene: QML FileView at @features/lock/skins/Broken.qml[15:5]: Read of /x failed: File does not exist.",
};
const opts = { skin_file: "Broken.qml" };

// Feeds `seq` (keys of `lines`, or raw strings) to a fresh watcher; returns the first lines that hit.
function run(seq, skin_file) {
  let state = new_state(marker);
  const hits = [];
  for (const item of seq) {
    const r = scan(state, item in lines ? lines[item] : item, { skin_file: skin_file === undefined ? opts.skin_file : skin_file });
    state = r.state;
    if (r.hit) hits.push(r.first_line);
  }
  return hits;
}
const hits = (seq, skin_file) => run(seq, skin_file).length;

const cases = [
  ["a TypeError from the skin's file after the marker hits", () => hits(["marker", "hit"]), 1],
  ["the hit reports its line without the timestamp", () => run(["marker", "hit"])[0], lines.hit.replace(/^\S+ \S+\s+/, "")],
  ["an error line without a timestamp is no hit (a continuation line of a multi-line message)", () => hits(["marker", lines.hit.replace(/^\S+ \S+\s+/, "  ")]), 0],
  ["a multi-line message whose second line looks like an error is no hit", () => hits(["marker", "2026-12-18 21:11:56.430  INFO qml: first line", lines.hit.replace(/^\S+ \S+\s+/, "  ")]), 0],
  ["the same line before the marker does not count", () => hits(["hit", "marker"]), 0],
  ["no marker, no hit", () => hits(["hit", "hit"]), 0],
  ["a ReferenceError from the skin's file hits", () => hits(["marker", "reference"], "Goldeneye.qml"), 1],
  ["a RangeError from the skin's own folder hits", () => hits(["marker", "range"], "Goldeneye.qml"), 1],
  ["skins/ui counts for any skin", () => hits(["marker", "shared_ui"]), 1],
  ["skins/screensavers counts for any skin", () => hits(["marker", "shared_saver"]), 1],
  ["skins/sound counts for any skin", () => hits(["marker", "shared_sound"]), 1],
  ["an ANSI-coloured hit still hits", () => hits(["marker", "colored"]), 1],
  ["strip_ansi leaves the plain line", () => strip_ansi(lines.colored), lines.hit],
  ["another skin's file is no hit", () => hits(["marker", "other_skin"]), 0],
  ["another skin's folder is no hit", () => hits(["marker", "other_folder"], "Goldeneye.qml"), 0],
  ["Unable to assign [undefined] is no hit", () => hits(["marker", "unable_to_assign"], "Goldeneye.qml"), 0],
  ["a component-load warning is no hit", () => hits(["marker", "component_load"], "Goldeneye.qml"), 0],
  ["reload lines outside skins/ are no hit", () => hits(["marker", "reload_style", "reload_ctx"]), 0],
  ["a level other than WARN is no hit", () => hits(["marker", "info_level"]), 0],
  ["the handle_key catch line is no hit (G1 handles it)", () => hits(["marker", "handle_key_catch"]), 0],
  ["the host's own swap line is no hit", () => hits(["marker", "own_swap_line"]), 0],
  ["an object warning at a skin file is no hit", () => hits(["marker", "object_warning"]), 0],
  ["one hit per run: later errors are ignored", () => hits(["marker", "hit", "hit", "reference"]), 1],
  ["another watcher's marker does not arm this one", () => hits([lines.marker.replace("Lock", "LockPreview"), "hit"]), 0],
  ["a line split by the reader: neither half hits, and the next whole line does", () => {
    const cut = lines.hit.indexOf("TypeError") + 4;
    return [hits(["marker", lines.hit.slice(0, cut), lines.hit.slice(cut)]), hits(["marker", lines.hit.slice(0, cut), lines.hit.slice(cut), "hit"])];
  }, [0, 1]],
  ["a marker split by the reader does not arm", () => hits([lines.marker.slice(0, lines.marker.length - 10), lines.marker.slice(-10), "hit"]), 0],
  ["no active skin file: only the shared folders count", () => [hits(["marker", "hit"], ""), hits(["marker", "shared_ui"], "")], [0, 1]],
];

const Key_Backspace = 0x01000003, Key_Return = 0x01000004, Key_Enter = 0x01000005, Key_I = 0x49, Key_J = 0x4a;
const key_cases = [
  ["Backspace never reaches a skin", () => offer_key(Key_Backspace, "\b", false), "host"],
  ["Ctrl+Backspace never reaches a skin", () => offer_key(Key_Backspace, "", true), "host"],
  ["i reaches the skin, then the host enters INSERT", () => offer_key(Key_I, "i", false), "both"],
  ["Ctrl+i is the skin's", () => offer_key(Key_I, "\t", true), "skin"],
  ["Enter stays with the skin's menus", () => offer_key(Key_Return, "\r", false), "skin"],
  ["keypad Enter stays with the skin's menus", () => offer_key(Key_Enter, "\r", false), "skin"],
  ["j stays with the skin", () => offer_key(Key_J, "j", false), "skin"],
];

let failed = 0;
for (const [name, run_case, want] of cases.concat(key_cases)) {
  try {
    assert.deepStrictEqual(run_case(), want);
  } catch (e) {
    failed += 1;
    console.error("FAIL " + name + "\n  " + e.message.split("\n").join("\n  "));
  }
}
const total = cases.length + key_cases.length;
if (failed) {
  console.error(failed + " of " + total + " failed");
  process.exit(1);
}
console.log("ok " + total + " cases");
