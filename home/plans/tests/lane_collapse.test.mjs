// Tests the project fold logic, cut out of board.html between the lane-collapse markers.
// Run: node home/plans/tests/lane_collapse.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const board_path = join(dirname(fileURLToPath(import.meta.url)), "../.local/lib/plans/plans/board.html");
const block = readFileSync(board_path, "utf8").split("// lane-collapse:start")[1].split("// lane-collapse:end")[0];
const { parse_collapsed, toggled_lane, selection_after_collapse } = new Function(
  `${block}\nreturn { parse_collapsed, toggled_lane, selection_after_collapse };`)();

assert.deepEqual([...parse_collapsed('["a\\nb","c"]')], ["a\nb", "c"]);
assert.equal(parse_collapsed(null).size, 0, "no saved value is an empty set");
assert.equal(parse_collapsed("{oops").size, 0, "a broken value is an empty set");
assert.equal(parse_collapsed('{"a":1}').size, 0, "a non-array is an empty set");
assert.deepEqual([...parse_collapsed('["a", 3, null]')], ["a"], "only string keys survive");

const once = toggled_lane(new Set(), "x");
assert.ok(once.has("x"));
assert.ok(!toggled_lane(once, "x").has("x"), "a second toggle opens the lane");
assert.ok(once.has("x") && once.size === 1, "toggling does not mutate the old set");

const cards = [
  { path: "a", lane: "L1", column: 0 }, { path: "b", lane: "L1", column: 1 },
  { path: "c", lane: "L2", column: 0 }, { path: "d", lane: "L2", column: 1 },
];
assert.equal(selection_after_collapse("a", cards, new Set(["L2"])), "a", "an open selection stays");
assert.equal(selection_after_collapse("a", cards, new Set(["L1"])), "c", "moves to the next open card in its column");
assert.equal(selection_after_collapse("c", cards, new Set(["L2"])), "a", "else the previous one");
assert.equal(selection_after_collapse("a", [cards[0], cards[1]], new Set(["L1"])), null, "all folded leaves no selection");
assert.equal(selection_after_collapse(null, cards, new Set(["L1"])), "c", "no selection takes the first open card");
assert.equal(selection_after_collapse(null, cards, new Set()), "a", "also when a lane just opened");
assert.equal(selection_after_collapse(null, cards, new Set(["L1", "L2"])), null, "or none when all are folded");
const other_column = [{ path: "a", lane: "L1", column: 0 }, { path: "d", lane: "L2", column: 1 }];
assert.equal(selection_after_collapse("a", other_column, new Set(["L1"])), "d", "else the first open card");
console.log("lane_collapse ok");
