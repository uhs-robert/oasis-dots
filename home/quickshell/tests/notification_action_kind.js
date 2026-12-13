// Runs NotificationActionKind.js under node: the meaning color of a notification action.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/notifications/NotificationActionKind.js"), "utf8");
const T = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { classify };", T);
const K = T.api;

const cases = [
  ["every positive word", () => ["accept", "ok", "yes", "confirm", "allow", "approve", "join", "answer"].map(w => K.classify("x", w)), Array(8).fill("positive")],
  ["every negative word", () => ["reject", "cancel", "decline", "deny", "dismiss", "no", "ignore", "block", "delete", "remove"].map(w => K.classify("x", w)), Array(10).fill("negative")],
  ["case-insensitive", () => [K.classify("", "ACCEPT"), K.classify("", "Delete")], ["positive", "negative"]],
  ["unlisted label is neutral", () => K.classify("open", "Open"), "neutral"],
  ["Notify is not no", () => K.classify("", "Notify"), "neutral"],
  ["whole words inside a phrase", () => [K.classify("", "Yes, join"), K.classify("", "Block sender")], ["positive", "negative"]],
  ["mixed label: red wins", () => K.classify("", "Don't allow"), "negative"],
  ["negations are red", () => [K.classify("", "Do not allow"), K.classify("", "Never join"), K.classify("", "Don\u2019t allow".replace("\u2019", "'"))], ["negative", "negative", "negative"]],
  ["label first over the identifier", () => K.classify("cancel", "Accept"), "positive"],
  ["identifier is the fallback", () => [K.classify("accept", "Go"), K.classify("cancel_all", "Go"), K.classify("open", "Go")], ["positive", "negative", "neutral"]],
  ["empty and missing input", () => [K.classify("", ""), K.classify(undefined, null)], ["neutral", "neutral"]],
];

let failed = 0;
for (const [name, run, want] of cases) {
  try {
    assert.deepStrictEqual(run(), want);
    console.log("ok   " + name);
  } catch (err) {
    failed++;
    console.log("FAIL " + name + ": " + err.message);
  }
}
process.exit(failed ? 1 : 0);
