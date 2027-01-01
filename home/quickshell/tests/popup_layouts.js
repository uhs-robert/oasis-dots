// Checks the Weather and KeepTabs layout tables under node. The popups load views by name from those tables, so
// neither qmllint nor qml-paths sees a mistake: a missing table entry silently draws the plain shared view, and a
// missing file or header entry leaves that part blank. Also runs Style.qml's load_options on a removed saved layout.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const root = path.join(__dirname, "../.config/quickshell");
const read = rel => fs.readFileSync(path.join(root, rel), "utf8");
const found = (text, pattern) => {
  const match = text.match(pattern);
  assert(match, "not found: " + pattern);
  return match[1];
};
const evaluate = source => JSON.parse(JSON.stringify(vm.runInNewContext("(" + source + ")")));

const style_qml = read("theme/Style.qml");
const weather_popup = read("features/weather/WeatherPopup.qml");
const keeptabs_popup = read("features/keeptabs/KeeptabsPopup.qml");

const layouts_of = name => evaluate(found(style_qml, new RegExp("property var " + name + ": (\\[.*\\])")));
const labelled = key => Object.keys(evaluate(found(style_qml, new RegExp("\\n +" + key + ": (\\{.*\\}),")))).sort();
const table_of = popup => evaluate(found(popup, /property var layout_views: \((\{[\s\S]*?\n    \})\)/));
const weather_layouts = layouts_of("weather_layouts");
const keeptabs_layouts = layouts_of("keeptabs_layouts");
const weather_table = table_of(weather_popup);
const keeptabs_table = table_of(keeptabs_popup);
// The header is picked by its own inline map, layout name to Component id.
const headers = Object.fromEntries(found(weather_popup, /sourceComponent: \(\{(.*)\}\)\[Style\.weather_header\]/)
  .split(",").map(pair => pair.split(":").map(part => part.trim())));

const defaults_of = token => fs.readdirSync(path.join(root, "styles"), { withFileTypes: true })
  .filter(entry => entry.isDirectory())
  .flatMap(entry => [...read("styles/" + entry.name + "/tokens.js").matchAll(new RegExp("\\b" + token + ": \"([^\"]*)\"", "g"))]
    .map(match => ({ style: entry.name, layout: match[1] })));

const named = layouts => layouts.filter(name => name !== "").sort();
const unlisted = (token, layouts) => defaults_of(token).filter(d => !layouts.includes(d.layout));
const missing_files = (table, file_of) => Object.entries(table)
  .flatMap(([layout, own]) => [...new Set(own.views.concat(Object.keys(own.files || {})))].map(view => file_of(layout, own, view)))
  .filter(file => !fs.existsSync(path.join(root, file)));

const saved_layouts_after_load = saved => {
  const body = name => found(style_qml, new RegExp("\\n    (function " + name + "\\([\\s\\S]*?\\n    \\})\\n"));
  const choices = { weather_header: weather_layouts, keeptabs_layout: keeptabs_layouts };
  const warnings = [];
  const context = vm.createContext({ console: { warn: m => warnings.push(m), log: m => warnings.push(m) } });
  context.root = {
    styles: { crt: {} },
    settings_for: () => Object.entries(choices).map(([key, list]) => ({ key, type: "choice", choices: list })),
    drops_default: () => false,
    save_options: () => warnings.push("rewrote the file"),
  };
  vm.runInContext(body("valid_option") + "\n" + body("load_options") + "\nroot.valid_option = valid_option;", context);
  context.load_options({ version: 7, crt: saved });
  return { values: context.root.theme_values, warnings };
};

const cases = [
  ["the defaults were found", () => [defaults_of("weather_header").length > 1, defaults_of("keeptabs_layout").length > 1], [true, true]],
  ["every Weather layout has a view entry", () => Object.keys(weather_table).sort(), named(weather_layouts)],
  ["every Weather layout has a header", () => Object.keys(headers).sort(), named(weather_layouts)],
  ["every Weather header is a declared Component", () => Object.values(headers).filter(id => !new RegExp("\\bid: " + id + "\\b").test(weather_popup)), []],
  ["every Weather layout has a label", () => labelled("weather_header"), [...weather_layouts].sort()],
  ["every KeepTabs layout has a label", () => labelled("keeptabs_layout"), [...keeptabs_layouts].sort()],
  ["every KeepTabs layout has a view entry", () => Object.keys(keeptabs_table).sort(), named(keeptabs_layouts)],
  ["every style's Weather default is a listed layout", () => unlisted("weather_header", weather_layouts), []],
  ["every style's KeepTabs default is a listed layout", () => unlisted("keeptabs_layout", keeptabs_layouts), []],
  ["every Weather view file exists", () => missing_files(weather_table,
    (layout, own, view) => "features/weather/views/" + layout + "/" + own.prefix + view + ".qml"), []],
  ["every KeepTabs view file exists", () => missing_files(keeptabs_table,
    (layout, own, view) => "features/keeptabs/views/" + ((own.files || {})[view] || own.prefix + view) + ".qml"), []],
  ["a saved layout that was removed is dropped quietly, leaving the style's own", () => saved_layouts_after_load(
    { weather_header: "weatherstar", keeptabs_layout: "weatherstar" }), { values: {}, warnings: [] }],
  ["a saved layout that still exists is kept", () => saved_layouts_after_load({ weather_header: "memcard", keeptabs_layout: "" }),
    { values: { crt: { weather_header: "memcard", keeptabs_layout: "" } }, warnings: [] }],
];

let failed = 0;
for (const [name, fn, want] of cases) {
  try {
    assert.deepStrictEqual(JSON.parse(JSON.stringify(fn())), want);
  } catch (e) {
    failed++;
    console.log("FAIL " + name + ": " + e.message);
  }
}
console.log(cases.length - failed + "/" + cases.length + " passed");
process.exit(failed ? 1 : 0);
