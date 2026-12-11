// Runs Lock.key and Greeter.key under node: a held Enter, F11 or F12 reaches the skin and the greeter's power()
// once, so no "press again" step confirms on the key's own auto-repeat; other held keys still repeat. Also pins the key
// guards: a skin cannot swallow `i` or Backspace, and a throwing handle_key swaps the skin.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const repo = path.join(__dirname, "../../..");
const source = rel => fs.readFileSync(path.join(repo, rel), "utf8");
const pick = (text, name) => {
  const found = text.match(new RegExp("^    function " + name + "\\([^]*?^    }$", "m"));
  return found ? found[0].replace(/^    function /, "function ") : "";
};
const lock = source("home/quickshell/.config/quickshell/features/lock/Lock.qml");
const greeter = source("system/etc/greetd/quickshell/Greeter.qml");
const skin_rules = source("home/quickshell/.config/quickshell/features/lock/skins/ui/SkinWatch.js").replace(/^\.pragma library$/m, "");

const Qt = {
  Key_Return: 0x01000004, Key_Enter: 0x01000005, Key_Escape: 0x01000000, Key_Backspace: 0x01000003,
  Key_CapsLock: 0x01000024, Key_U: 0x55, Key_J: 0x4a, Key_F2: 0x01000031, Key_F10: 0x01000039,
  Key_F11: 0x0100003a, Key_F12: 0x0100003b, ControlModifier: 0x04000000, AltModifier: 0x08000000, ShiftModifier: 0x02000000,
};
const timer = () => ({ running: false, restart() {}, stop() {} });

// Each host's key() over a stub root; `calls` records what reached the skin, submit and power.
function host(text, extra_root) {
  const context = vm.createContext({ Qt, key_grace_timer: timer(), typing_timer: timer(), unlock_timer: timer(), launch_timer: timer() });
  context.SkinRules = vm.runInContext("(() => {" + skin_rules + "\nreturn { offer_key };})()", context);
  vm.runInContext([pick(text, "held_confirm_key"), pick(text, "key"), "this.key = key;"].join("\n"), context);
  return state => {
    const calls = [];
    const root = Object.assign({
      granted: false, insert: false, checking: false, buffer: "", prompt: "", typing: false, caps_lock: false, failed: false,
      wake() {}, arm_music() {}, finish_unlock() {}, launch() {}, fallback() {}, skin_fail() {},
      skin_key_result: event => { calls.push("skin"); return event.key === Qt.Key_Return || event.key === Qt.Key_J ? "taken" : "no"; },
      submit: () => calls.push("submit"),
      power: action => calls.push(action),
    }, extra_root, state);
    if (typeof context.held_confirm_key === "function") root.held_confirm_key = context.held_confirm_key;
    context.root = root;
    const press = (key, repeat, text = "") => {
      const event = { key, text, modifiers: 0, isAutoRepeat: repeat, accepted: false };
      context.key(event, {});
      return event.accepted;
    };
    return { root, calls, press };
  };
}
const lock_host = host(lock, {});
const greeter_host = host(greeter, { session_index: 0, sessions: [{}], preview: false });

const hold = (make, key, state, text) => {
  const h = make(state);
  const accepted = [h.press(key, false, text), h.press(key, true, text), h.press(key, true, text)];
  return { calls: h.calls, accepted, buffer: h.root.buffer };
};

const cases = [
  ["lock: held Enter in NORMAL reaches the skin once", () => hold(lock_host, Qt.Key_Return).calls, ["skin"]],
  ["lock: held keypad Enter on a typed password submits once", () => hold(lock_host, Qt.Key_Enter, { insert: true, buffer: "pw" }).calls, ["submit"]],
  ["lock: held F11 reaches the skin once", () => hold(lock_host, Qt.Key_F11).calls, ["skin"]],
  ["lock: dropped repeats are accepted", () => hold(lock_host, Qt.Key_F12).accepted.slice(1), [true, true]],
  ["lock: held j still repeats to the skin", () => hold(lock_host, Qt.Key_J, {}, "j").calls, ["skin", "skin", "skin"]],
  ["lock: held Backspace still repeats", () => hold(lock_host, Qt.Key_Backspace, { insert: true, buffer: "abcd" }).buffer, "a"],
  ["greeter: held F11 arms reboot once", () => hold(greeter_host, Qt.Key_F11).calls, ["skin", "reboot"]],
  ["greeter: held F12 while typing arms power off once", () => hold(greeter_host, Qt.Key_F12, { insert: true, buffer: "pw" }).calls, ["poweroff"]],
  ["greeter: held Enter in NORMAL reaches the skin once", () => hold(greeter_host, Qt.Key_Return).calls, ["skin"]],
  ["greeter: fresh F11 presses still confirm", () => {
    const h = greeter_host({});
    h.press(Qt.Key_F11, false);
    h.press(Qt.Key_F11, false);
    return h.calls;
  }, ["skin", "reboot", "skin", "reboot"]],
];

// The key guards (G1, G3): a skin that takes every key or throws cannot stop the password from starting.
const greedy = calls => ({ skin_key_result: () => { calls.push("skin"); return "taken"; } });
const guard = (make, key, text, skin, state) => {
  const calls = [];
  const h = make(Object.assign({ skin_fail: reason => calls.push("fail:" + reason) }, skin(calls), state));
  const accepted = h.press(key, false, text);
  return { calls, accepted, insert: h.root.insert, buffer: h.root.buffer };
};
for (const [label, make] of [["lock", lock_host], ["greeter", greeter_host]]) {
  cases.push(
    [label + ": a skin taking every key still lets i enter INSERT", () => guard(make, 0x49, "i", greedy).insert, true],
    [label + ": Backspace never reaches the skin", () => guard(make, Qt.Key_Backspace, "\b", greedy).calls, []],
    [label + ": a skin's true still consumes j", () => guard(make, Qt.Key_J, "j", greedy).buffer, ""],
    [label + ": a throwing handle_key swaps and the key still types", () => {
      const r = guard(make, 0x41, "a", calls => ({ skin_key_result: () => { calls.push("skin"); return "threw"; } }));
      return [r.calls, r.buffer];
    }, [["skin", "fail:handle_key threw"], "a"]],
  );
}

let failed = 0;
for (const [name, run, want] of cases) {
  try {
    assert.deepStrictEqual(run(), want);
  } catch (e) {
    failed += 1;
    console.error("FAIL " + name + "\n  " + e.message.split("\n").join("\n  "));
  }
}
if (failed) {
  console.error(failed + " of " + cases.length + " failed");
  process.exit(1);
}
console.log("ok " + cases.length + " cases");
