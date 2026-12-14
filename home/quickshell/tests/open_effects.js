// Checks the open-effect registry (ui/frames/OpenEffects.js) and its wiring: every Style.open_effects choice has a
// row, a label and an effect file, the Settings row sits after Tray layout, and frame_lockon is gone.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const root = path.join(__dirname, "../.config/quickshell");
const read = rel => fs.readFileSync(path.join(root, rel), "utf8");
const O = vm.createContext({});
vm.runInContext(read("ui/frames/OpenEffects.js").replace(/^\.pragma.*$/gm, "") + "\nthis.rows = rows;", O);
const style = read("theme/Style.qml");
const cases = [];
const t = (name, fn) => cases.push([name, fn]);

const choices = JSON.parse(style.match(/readonly property var open_effects: (\[[^\]]*\])/)[1]);

t("every choice but None has a registry row, a label and a file that exists", () => {
  const labels = style.match(/open_effect: (\{[^}]*\})/)[1];
  assert.strictEqual(choices[0], "", "None comes first");
  for (const kind of choices.slice(1)) {
    assert.ok(O.known(kind), kind + " has a row");
    assert.match(labels, new RegExp("\\b" + kind + ":"), kind + " has a label");
    const file = O.file_of(kind);
    if (file !== "") assert.ok(fs.existsSync(path.join(root, "ui/frames/open", file)), file + " exists");
    if (kind !== "lockon") assert.ok(O.ms_of(kind, {}) > 0 && Number.isInteger(O.ms_of(kind, {})), kind + " has its own length");
  }
  for (const kind of Object.keys(O.rows)) assert.ok(choices.includes(kind), kind + " is a Settings choice");
});

t("lock-on stays out of drawers and reads the style's own timing", () => {
  assert.strictEqual(O.drawer_ok("lockon"), false);
  assert.strictEqual(O.ms_of("lockon", { lockon_ms: 520 }), 520);
  assert.strictEqual(O.drawer_ok("nope"), false);
  assert.strictEqual(O.known(""), false);
  assert.strictEqual(O.ms_of("", { lockon_ms: 520 }), 0);
});

t("a registry passed in adds a kind without touching the shipped rows", () => {
  const extra = Object.assign({}, O.rows, { probe: { file: "ProbeFx.qml", ms: 200, drawer: true } });
  assert.ok(O.drawer_ok("probe", extra));
  assert.strictEqual(O.ms_of("probe", {}, extra), 200);
  assert.strictEqual(O.known("probe"), false);
  assert.strictEqual(O.known("constructor"), false, "no prototype keys");
});

t("the Open effect row follows Tray layout in the schema, settings_for and the Skins group", () => {
  const rows = style.split("\n").filter(l => /out\.push\(\{ key: "/.test(l)).map(l => l.match(/key: "(\w+)"/)[1]);
  assert.strictEqual(rows[rows.indexOf("tray_layout") + 1], "open_effect");
  const section = read("features/settings/sections/ThemeOptionsSection.qml");
  assert.match(section, /"tray_layout", "open_effect", "keeptabs_layout"/);
  assert.match(section, /\n\s+open_effect: "/, "a note");
  assert.match(read("theme/StyleSchema.js"), /tok\("open_effect", "string", ""/);
});

t("Reticle sets lock-on and frame_lockon is gone", () => {
  assert.match(read("styles/reticle/tokens.js"), /open_effect: "lockon"/);
  const walk = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]);
  const left = walk(root).concat(walk(__dirname)).filter(f => /\.(qml|js|py)$/.test(f) && f !== __filename && fs.readFileSync(f, "utf8").includes("frame_lockon"));
  assert.deepStrictEqual(left, []);
});

t("the host is the last child of the frame and sits inside its clip, margin 0 in a drawer", () => {
  const frame = read("features/popups/frames/StyledFrame.qml");
  assert.match(frame, /OpenFx \{\s*anchors\.fill: parent\s*anchors\.margins: root\.drawer \? 0 : root\.st\.frame_border_width[\s\S]*?\n    \}\n\}\s*$/);
  const host = read("ui/frames/OpenFx.qml");
  assert.match(host, /active: root\.running && root\.visible && root\.file !== ""/, "inactive at rest, hidden or without a file");
});

t("bootfade and static are registered with their own length, drawer play and start time", () => {
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.bootfade)), { file: "BootFadeFx.qml", ms: 360, drawer: true, at_open: false });
  assert.deepStrictEqual(JSON.parse(JSON.stringify(O.rows.static)), { file: "StaticFx.qml", ms: 150, drawer: true, at_open: true });
  assert.strictEqual(O.at_open("static"), true);
  assert.strictEqual(O.at_open("bootfade"), false);
  assert.strictEqual(O.at_open("lockon"), false);
  assert.strictEqual(O.at_open("nope"), false);
  assert.match(style, /open_effect: \{[^}]*bootfade: "Boot fade"[^}]*static: "Static"/);
});

t("PS1 sets bootfade, GoldenEye sets static and open_fx is gone", () => {
  assert.match(read("styles/ps1/tokens.js"), /open_effect: "bootfade"/);
  assert.match(read("styles/goldeneye/tokens.js"), /open_effect: "static"/);
  const walk = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]);
  const left = walk(root).concat(walk(__dirname)).filter(f => /\.(qml|js|py)$/.test(f) && f !== __filename && /\bopen_fx\b/.test(fs.readFileSync(f, "utf8")));
  assert.deepStrictEqual(left, []);
  assert.doesNotMatch(read("ui/frames/OpenFx.qml"), /qs-path: optional/, "the open/ folder holds effect files now");
});

t("the boot fade is a posterize shader over the frame's content layer, and the static effect covers the panel's inner screen", () => {
  const fade = read("ui/frames/open/BootFadeFx.qml");
  assert.match(fade, /depths: \[2, 3, 4, 8, 0\]/, "colour depth rises 2, 3, 4, 8 levels, then the full depth");
  assert.match(fade, /brightness: \[0\.35, 0\.55, 0\.75, 0\.9, 1\]/);
  assert.match(fade, /Math\.floor\(root\.progress \* root\.depths\.length\)/, "stepped, no smooth ramp");
  assert.doesNotMatch(fade, /Animation|Timer/);
  assert.match(read("ui/frames/open/posterize.frag"), /floor\(rgb \* \(levels - 1\.0\) \+ 0\.5\) \/ \(levels - 1\.0\)/);
  assert.ok(fs.existsSync(path.join(root, "ui/frames/open/posterize.frag.qsb")));
  assert.match(read("features/popups/frames/StyledFrame.qml"), /source_item: glow_layer/, "the host hands the effect the content layer");
  assert.ok(!fs.existsSync(path.join(root, "ui/frames/open/MemcardFx.qml")), "memcard is gone");
  const burst = read("ui/frames/open/StaticFx.qml");
  assert.match(burst, /anchors\.margins: root\.inset/);
  assert.doesNotMatch(burst, /Animation|Timer/);
  // The popup and the which-key hand the host the offsets their own overlay had.
  assert.match(read("features/popups/frames/Popup.qml"), /open_inset: root\.st\.inset_pad \+ root\.st\.lcd_margin/);
  assert.match(read("features/popups/WhichKey.qml"), /open_inset: 5/);
});

t("every effect file declares the host's whole property contract, so no binding hits a missing property", () => {
  for (const file of fs.readdirSync(path.join(root, "ui/frames/open")).filter(f => f.endsWith(".qml"))) {
    const src = read("ui/frames/open/" + file);
    for (const prop of ["progress", "st", "inset", "source_item"]) assert.match(src, new RegExp("property \\w+ " + prop + "\\b"), file + " declares " + prop);
  }
});

let failed = 0;
for (const [name, fn] of cases) {
  try { fn(); console.log("ok   " + name); } catch (e) { failed++; console.log("FAIL " + name + "\n  " + e.message); }
}
process.exit(failed ? 1 : 0);
