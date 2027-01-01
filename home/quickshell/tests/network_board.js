// GoldenEye's network board under node: the list's order, the tally, the groups and where a refresh leaves the cursor.
"use strict";
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const config = path.join(__dirname, "../.config/quickshell");
function load(file, names, globals) {
  const source = fs.readFileSync(path.join(config, file), "utf8");
  const context = vm.createContext(Object.assign({}, globals));
  vm.runInContext(source.replace(/^\.(pragma|import).*$/gm, "") + `\nthis.api = { ${names} };`, context);
  return context.api;
}

const Lines = load("styles/goldeneye/BoardLines.js", "lines");
const Rows = load("features/network/BoardRows.js", "order, counts, lines, cursor_key, follow, empty_reason, enter_word, speed_text", { Lines });

const net = (name, signalStrength, known, connected) => ({ name, signalStrength, known: !!known, connected: !!connected });
const advanced = { advanced: true };
const scan = [net("cafe", 0.9), net("home", 0.4, true, true), net("shed", 0.2, true), net("attic", 0.7, true), net("bus", 0.95)];
const rows = Rows.order(scan).concat([advanced]);
const names = list => list.map(n => n.advanced ? "+" : n.name);
const followed = (before, index, after) => Rows.follow(after, index, Rows.cursor_key(before, index));
const stronger = Rows.order(scan.concat([net("new", 0.8, true)])).concat([advanced]);

const cases = [
  ["linked, saved, then in range, each strongest first", () => names(Rows.order(scan)), ["home", "attic", "shed", "bus", "cafe"]],
  ["the tally leaves the linked network out of both counts", () => Rows.counts(scan), { saved: 2, range: 2 }],
  ["one heading per group, rows keeping their cursor index",
    () => Rows.lines(rows).map(l => l.head ? "# " + l.state : l.index),
    ["# linked", 0, "# saved", 1, 2, "# range", 3, 4, "# hand", 5]],
  ["the cursor stays on its network", () => stronger[followed(rows, 2, stronger)].name, "shed"],
  ["the cursor stays on Advanced", () => names(stronger)[followed(rows, 5, stronger)], "+"],
  ["the switch keeps the cursor", () => followed(rows, -1, stronger), -1],
  ["a network that left hands the cursor to its place, inside the list", () => [followed(rows, 2, [rows[0], advanced]), followed(rows, 1, rows.filter(r => r.name !== "attic"))], [1, 1]],
  ["an empty list does not hold the cursor on Advanced", () => followed([advanced], 0, rows), 0],
  ["an empty list says why",
    () => [Rows.empty_reason("No Wi-Fi adapter", false), Rows.empty_reason("", false), Rows.empty_reason("", true)],
    ["NO RADIO · NO SIGNALS", "UPLINK OFF · NO SIGNALS", "NO SIGNALS IN RANGE"]],
  ["Enter is spelled out as it acts",
    () => [Rows.enter_word(rows[0], false), Rows.enter_word(rows[1], false), Rows.enter_word(rows[3], true), Rows.enter_word(rows[3], false), Rows.enter_word(advanced, false)],
    ["ENTER DISCONNECTS", "ENTER LINKS", "ENTER LINKS", "ENTER ASKS ACCESS CODE", "ENTER OPENS NMTUI"]],
  ["a speed nmcli does not know is left out", () => ["866 Mb/s\n", "unknown\n", "\n"].map(Rows.speed_text), ["866 MB/S", "", ""]],
];

let failed = 0;
for (const [name, fn, want] of cases) {
  try {
    assert.deepStrictEqual(JSON.parse(JSON.stringify(fn())), want);
  } catch (e) {
    failed++;
    console.error("FAIL " + name + ": " + e.message);
  }
}
if (failed) process.exit(1);
console.log("network_board: " + cases.length + " cases ok");
