// Runs NetworkPopup.qml's own handlers under node against fake networks: which network the board's cursor stays on from the moment the popup opens.
"use strict";
const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const config = path.join(__dirname, "../.config/quickshell");
const read = file => fs.readFileSync(path.join(config, file), "utf8");
function load(file, globals) {
  const context = vm.createContext(Object.assign({}, globals));
  vm.runInContext(read(file).replace(/^\.(pragma|import).*$/gm, ""), context);
  return context;
}
const Rows = load("features/network/BoardRows.js", { Lines: load("styles/goldeneye/BoardLines.js") });

const popup = read("features/network/NetworkPopup.qml");
const code = (pattern, what) => {
  const found = popup.match(pattern);
  assert.ok(found, "NetworkPopup.qml no longer has " + what);
  return found[1];
};
// A change handler of the popup itself, braced or on one line.
const handler = name => code(new RegExp("^    " + name + ": (?:if \\(is_open\\) )?(\\{[^]*?^    }|.*)$", "m"), name);
function popup_root() {
  const root = { nav_rows: [], board_view: true };
  const context = vm.createContext({ root, Rows });
  let selected = 0;
  Object.defineProperty(root, "selected", {
    get: () => selected,
    set: value => {
      if (value === selected) return;
      selected = value;
      vm.runInContext(handler("onSelectedChanged"), context);
    },
  });
  root.open = rows => {
    root.nav_rows = rows;
    root.start_scan = root.refresh_ip = () => {};
    vm.runInContext(handler("onIs_openChanged"), context);
  };
  root.refresh = rows => {
    root.nav_rows = rows;
    vm.runInContext(handler("onNav_rowsChanged"), context);
  };
  return root;
}

function network(name, fields) {
  return Object.assign({ name, signalStrength: 0.5, known: true, connected: false }, fields);
}

const advanced = { advanced: true };
const under_cursor = root => root.nav_rows[root.selected].name;

const cases = [
  ["the first refresh after opening keeps the network under the cursor", () => {
    const root = popup_root();
    root.open([network("a"), advanced]);
    root.refresh([network("stronger"), network("a"), advanced]);
    return under_cursor(root);
  }, "a"],
  ["opening on an empty list lands on the first network found, then follows it", () => {
    const root = popup_root();
    root.open([advanced]);
    root.refresh([network("a"), advanced]);
    const first = under_cursor(root);
    root.refresh([network("stronger"), network("a"), advanced]);
    return [first, under_cursor(root)];
  }, ["a", "a"]],
];

let failed = 0;
for (const [name, fn, want] of cases) {
  try {
    assert.deepStrictEqual(JSON.parse(JSON.stringify(fn())), want);
  } catch (e) {
    failed++;
    console.error("FAIL " + name + ": " + e.message.replace(/\s+/g, " "));
  }
}
if (failed) process.exit(1);
console.log("network_connect: " + cases.length + " cases ok");
