// Runs PackageNote.js under node: the note the NES and PS1 updates popups show for a package.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const assert = require("assert");

const source = fs.readFileSync(path.join(__dirname, "../.config/quickshell/features/updates/PackageNote.js"), "utf8");
const context = vm.createContext({});
vm.runInContext(source.replace(/^\.pragma.*$/m, "") + "\nthis.api = { note };", context);
const note = context.api.note;

assert.strictEqual(note("linux", true), "Kernel and modules. Restart to use.", "a kernel warns whatever its source");
assert.strictEqual(note("linux-headers", false), "From the official repos.", "only the kernel packages themselves warn");
assert.strictEqual(note("notes-bin", true, { official: "a", aur: "b" }), "b", "a style's own wording");

// The NES description window reserves the kernel note's height for every package.
assert.ok(note("linux", false).length >= Math.max(note("x", false).length, note("x", true).length), "the kernel note is the longest");
