// Runs ReticleNetwork.js and ReticleBluetooth.js under node: the stair steps at the strength edges, the header text sums,
// the two-column detail split, the battery block counts, the slot state labels and the slot reading order.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

function load(file, names) {
    const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features", file), "utf8");
    const context = vm.createContext({});
    vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { " + names.join(", ") + " };", context);
    return context.api;
}

const net = load("network/ReticleNetwork.js", ["stair_steps", "percent_text", "address_line", "security_line", "split_details"]);
const bt = load("bluetooth/ReticleBluetooth.js", ["battery_blocks", "slot_label", "empty_text", "slot_cells"]);

const detail = labels => labels.map(l => ({ label: l, value: "x" }));
const device = (paired, connected, link) => ({ paired: paired, connected: connected, link: link || "" });

const cases = [
  ["stair steps at the strength edges", () => [0, 0.2, 0.4, 0.6, 0.8, 1].map(net.stair_steps), [0, 1, 2, 3, 4, 5]],
  ["stair steps just past an edge", () => [0.01, 0.21, 0.41, 0.61, 0.81].map(net.stair_steps), [1, 2, 3, 4, 5]],
  ["stair steps clamp out-of-range and missing strengths", () => [-1, 2, undefined, NaN].map(net.stair_steps), [0, 5, 0, 0]],
  ["percent text rounds the strength", () => [0, 0.874, 0.875, 1].map(net.percent_text), ["0%", "87%", "88%", "100%"]],
  ["address line with speed", () => net.address_line("192.168.1.42", "866 Mbit/s"), "192.168.1.42 / 866 Mbit/s"],
  ["address line without speed is the IP alone", () => net.address_line("192.168.1.42", ""), "192.168.1.42"],
  ["address line without an IP is empty", () => net.address_line("", "866 Mbit/s"), ""],
  ["security line with and without a band", () => [net.security_line("WPA2", "2.4 GHz"), net.security_line("WPA2", ""), net.security_line("", "")], ["WPA2 / 2.4 GHz", "WPA2", ""]],
  ["details split into network facts and address facts", () => {
    const s = net.split_details(detail(["SSID", "Security", "Signal", "Band", "Channel", "BSSID", "Profile", "IPv4", "Gateway", "DNS", "IPv6", "MAC", "Speed"]));
    return [s.left.map(r => r.label), s.right.map(r => r.label)];
  }, [["SSID", "Security", "Signal", "Band", "Channel", "BSSID", "Profile"], ["IPv4", "Gateway", "DNS", "IPv6", "MAC", "Speed"]]],
  ["a disconnected network has no right column", () => net.split_details(detail(["SSID", "Security", "Signal"])).right.length, 0],

  ["battery blocks at the edges", () => [0, 0.04, 0.05, 0.54, 1].map(b => bt.battery_blocks(b, true)), [0, 0, 1, 5, 10]],
  ["battery blocks with no reading", () => bt.battery_blocks(0.9, false), 0],
  ["battery blocks clamp", () => [bt.battery_blocks(-1, true), bt.battery_blocks(3, true)], [0, 10]],
  ["slot label for every state", () => [
    bt.slot_label(device(true, true), ""),
    bt.slot_label(device(true, false), ""),
    bt.slot_label(device(true, false, "connecting"), ""),
    bt.slot_label(device(true, true, "disconnecting"), ""),
    bt.slot_label(device(false, false), ""),
    bt.slot_label(device(false, false), "pairing"),
    bt.slot_label(device(true, false), "connecting"),
    bt.slot_label(device(false, false), "failed"),
  ], ["CONNECTED", "PAIRED", "CONNECTING", "DISCONNECTING", "NEARBY", "PAIRING", "CONNECTING", "FAILED"]],
  ["empty slot text", () => [bt.empty_text(false), bt.empty_text(true)], ["Press s to scan", "Scanning..."]],
  ["five paired devices end in an empty slot, six do not", () => [5, 6].map(n => bt.slot_cells(n, 1, false).paired.some(c => c.kind === "empty")), [true, false]],
  ["an odd paired count ends in the empty slot", () => bt.slot_cells(5, 2, true).paired[5], { kind: "empty", text: "Scanning..." }],
  ["an even paired count with nearby devices has no empty slot", () => bt.slot_cells(4, 2, true).paired.some(c => c.kind === "empty"), false],
  ["an even paired count with nothing nearby gets an empty slot", () => bt.slot_cells(4, 0, false).paired[4], { kind: "empty", text: "Press s to scan" }],
  ["the empty slot follows the column count", () => [4, 5, 6].map(n => bt.slot_cells(n, 1, false, 3).paired.some(c => c.kind === "empty")), [true, true, false]],
  ["no paired devices is one empty slot", () => bt.slot_cells(0, 0, false), { paired: [{ kind: "empty", text: "Press s to scan" }], nearby: [] }],
  ["slots read paired then nearby, row by row", () => {
    const c = bt.slot_cells(3, 2, true);
    return c.paired.concat(c.nearby).filter(x => x.kind === "device").map(x => x.row);
  }, [0, 1, 2, 3, 4]],
];

for (const [name, run, want] of cases) {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(run())), want, name);
}
console.log("reticle_net_bt: " + cases.length + " ok");
