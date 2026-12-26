// The network popup's pure helpers in Network.js. The file is a QML `.pragma library`, so it is loaded as a script.
"use strict";
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/network/Network.js"), "utf8");
const net = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, ""), net);

// A weak network still lights one step, and only a strong one lights all four.
for (const [percent, lit] of [[0, 1], [18, 1], [28, 1], [47, 2], [61, 3], [77, 3], [84, 4], [100, 4]]) {
  assert.strictEqual(net.signal_steps(percent / 100), lit, percent + "%");
}
// Break points only after colons, and nothing visible added, across each address of a multi-line value.
const address = "2001:db8::7348/64\nfd00::1/64";
assert.strictEqual(net.breakable_address(address).split("\u200b").join(""), address);
assert.deepStrictEqual(Array.from(net.breakable_address("2001:db8::1").split("\u200b")), ["2001:", "db8:", ":", "1"]);
console.log("network ok");
