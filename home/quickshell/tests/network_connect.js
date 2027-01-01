// Runs NetworkPopup.qml's own handlers under node against fake networks: what the header says through a connect, when
// the board reports a failed one, and which network the board's cursor stays on from the moment the popup opens.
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
const function_source = name => code(new RegExp("^    (function " + name + "\\([^]*?^    })$", "m"), name);
// A change handler of the popup itself, braced or on one line.
const handler = name => code(new RegExp("^    " + name + ": (?:if \\(is_open\\) )?(\\{[^]*?^    }|.*)$", "m"), name);
const connections = [...popup.matchAll(/^    Connections \{\n        target: root\.(\w+)\n([^]*?)^    }$/gm)].map(m => ({
  target: m[1],
  on: Object.fromEntries([...m[2].matchAll(/^        function on(\w+)\((.*?)\) (\{[^]*?^        })$/gm)].map(f => [f[1], [f[2], f[3]]])),
}));

const states = { Connecting: 1, Connected: 2, Disconnected: 4 };

function popup_root() {
  const root = { status_text: "", password_mode: false, password_target: null, link_target: null, failure: null, nav_rows: [],
    board_view: true, no_wifi_reason: "" };
  const context = vm.createContext({
    root, Rows, ConnectionState: states, Networking: { wifiEnabled: true },
    ThemeAudio: { play() {} }, WifiSecurityType: { Open: 0 }, ConnectionFailReason: { toString: reason => reason },
  });
  for (const name of ["connect_to", "submit_password", "cancel_password", "toggle_wifi"]) {
    root[name] = vm.runInContext("(" + function_source(name) + ")", context);
  }
  // Delivers a fake network's signal to every Connections block that is watching that network.
  root.emit = (network, signal, ...args) => {
    for (const block of connections) {
      if (root[block.target] !== network || !block.on[signal]) continue;
      const [params, body] = block.on[signal];
      vm.runInContext("(function (" + params + ") " + body + ")", context)(...args);
    }
  };
  let selected = 0;
  Object.defineProperty(root, "selected", {
    get: () => selected,
    set: value => {
      if (value === selected) return;
      selected = value;
      vm.runInContext(handler("onSelectedChanged"), context);
    },
  });
  let anchor = null;
  Object.defineProperty(root, "cursor_anchor", {
    get: () => anchor,
    set: value => {
      if (value === anchor) return;
      anchor = value;
      vm.runInContext(handler("onCursor_anchorChanged"), context);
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
  return Object.assign({ name, signalStrength: 0.5, known: true, connected: false, security: 1, state: states.Disconnected,
    connect() {}, connectWithPsk() {}, disconnect() {} }, fields);
}

// What NetworkManager does to a network, signal by signal.
function settle(root, net, connected) {
  net.state = connected ? states.Connected : states.Disconnected;
  net.connected = connected;
  root.emit(net, "StateChanged");
  root.emit(net, "ConnectedChanged");
}

function connecting(net) {
  const root = popup_root();
  root.connect_to(net);
  net.state = states.Connecting;
  root.emit(net, "StateChanged");
  return root;
}

function fail(root, net, reason) {
  settle(root, net, false);
  root.emit(net, "ConnectionFailed", reason || "wrong password");
}

// An open popup listing "a" then "b", Enter pressed on "a" and the attempt under way.
function attempt() {
  const a = network("a", { signalStrength: 0.9 });
  const b = network("b");
  const root = popup_root();
  root.open([a, b, advanced]);
  root.connect_to(a);
  a.state = states.Connecting;
  root.emit(a, "StateChanged");
  return { root, a, b };
}
const shown = root => root.failure && root.failure.name + ": " + root.failure.reason;

const advanced = { advanced: true };
const under_cursor = root => root.nav_rows[root.selected].name;

const cases = [
  ...[["a saved network", {}], ["an open network", { known: false, security: 0 }]].map(([what, fields]) =>
    [what + " that connects ends the linking state", () => {
      const net = network("a", fields);
      const root = connecting(net);
      const during = root.status_text;
      settle(root, net, true);
      return [during, root.status_text];
    }, ["Connecting…", "Connected"]]),
  ["a later disconnect drops the word", () => {
    const net = network("a");
    const root = connecting(net);
    settle(root, net, true);
    settle(root, net, false);
    return root.status_text;
  }, ""],
  ["a failed connect says why, whichever signal comes first", () => [true, false].map(state_first => {
    const net = network("a");
    const root = connecting(net);
    if (state_first) settle(root, net, false);
    root.emit(net, "ConnectionFailed", "auth timeout");
    if (!state_first) settle(root, net, false);
    return root.status_text;
  }), ["auth timeout", "auth timeout"]],
  ["an attempt called off with no failure ends the linking state", () => {
    const net = network("a");
    const root = connecting(net);
    settle(root, net, false);
    return root.status_text;
  }, ""],
  ["a password join reports success and closes the field", () => {
    const net = network("a", { known: false });
    const root = popup_root();
    root.connect_to(net);
    root.submit_password();
    settle(root, net, true);
    return [root.status_text, root.password_mode];
  }, ["Connected", false]],
  ["a connect that lands late leaves another network's password field open", () => {
    const first = network("a");
    const root = connecting(first);
    root.connect_to(network("b", { known: false }));
    settle(root, first, true);
    return [root.password_mode, root.status_text];
  }, [true, ""]],
  ["a cancelled password join ignores the network afterwards", () => {
    const net = network("a", { known: false });
    const root = popup_root();
    root.connect_to(net);
    root.submit_password();
    root.cancel_password();
    settle(root, net, true);
    return root.status_text;
  }, ""],
  ["a failed connect is reported against its network", () => {
    const { root, a } = attempt();
    fail(root, a);
    return shown(root);
  }, "a: wrong password"],
  ["it names the failed network even when the cursor had moved on", () => {
    const { root, a } = attempt();
    root.selected = 1;
    fail(root, a);
    return shown(root);
  }, "a: wrong password"],
  ["it stays through a refresh that reorders the list", () => {
    const { root, a, b } = attempt();
    fail(root, a);
    root.refresh([b, a, advanced]);
    return [root.selected, shown(root)];
  }, [1, "a: wrong password"]],
  ["moving the cursor to another network drops it", () => {
    const { root, a } = attempt();
    fail(root, a);
    root.selected = 1;
    const moved = root.failure;
    root.selected = 0;
    return [moved, root.failure];
  }, [null, null]],
  ["a new attempt, a password prompt and reopening each drop it", () => [
    (root, a) => root.connect_to(a),
    root => root.connect_to(network("c", { known: false })),
    root => root.open(root.nav_rows),
  ].map(next => {
    const { root, a } = attempt();
    fail(root, a);
    next(root, a);
    return root.failure;
  }), [null, null, null]],
  ["a network that connects after all drops it", () => {
    const { root, a } = attempt();
    fail(root, a);
    settle(root, a, true);
    return root.failure;
  }, null],
  ["a cancelled attempt reports nothing, even if it then fails", () => [
    root => root.cancel_password(),
    root => root.toggle_wifi(),
    (root, b) => root.connect_to(b),
  ].map(cancel => {
    const { root, a, b } = attempt();
    cancel(root, b);
    fail(root, a, "client disconnected");
    return root.failure;
  }), [null, null, null]],
  ["an attempt called off with no failure signal reports nothing", () => {
    const { root, a } = attempt();
    settle(root, a, false);
    return root.failure;
  }, null],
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
