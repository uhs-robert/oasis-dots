// Tests which cards a render animates, by cutting the plan out of board.html between the lock-on markers. The rule
// that matters: a live update, a filter or a scroll restore rebuilds every card and must never replay a lock-on.
// Run: node home/plans/tests/card_motion.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const board_path = join(dirname(fileURLToPath(import.meta.url)), "../.local/lib/plans/plans/board.html");
const block = readFileSync(board_path, "utf8").split("// lock-on:start")[1].split("// lock-on:end")[0];
const { new_card_motion, plan_card_motion, request_flare, MOTION_MS, STAGGER_TOTAL_MS } = new Function(
  `${block}\nreturn { new_card_motion, plan_card_motion, request_flare, MOTION_MS, STAGGER_TOTAL_MS };`)();

const kinds = (plan) => Object.fromEntries([...plan].map(([path, motion]) => [path, motion.kind]));

let state = new_card_motion();
let plan = plan_card_motion(state, ["a", "b", "hidden"], ["a", "b"], 1000);
assert.deepEqual(kinds(plan), { a: "lock-on", b: "lock-on" }, "the first paint locks on every shown card");
assert.ok(plan.get("b").delay > plan.get("a").delay, "the cards stagger");

plan = plan_card_motion(state, ["a", "b", "hidden"], ["a", "b"], 1100);
assert.deepEqual(kinds(plan), { a: "lock-on", b: "lock-on" }, "a render mid-motion gives the motion back");
assert.equal(plan.get("a").delay, -100, "with a negative delay, so it carries on instead of restarting");

plan = plan_card_motion(state, ["a", "b", "hidden"], ["a", "b"], 1000 + MOTION_MS["lock-on"] + 100);
assert.deepEqual(kinds(plan), {}, "a live update after the motion replays nothing");
assert.equal(state.running.size, 0, "finished motions are dropped");

plan = plan_card_motion(state, ["a", "b", "hidden"], ["a", "b", "hidden"], 5000);
assert.deepEqual(kinds(plan), {}, "a filter that reveals a doc the board already held animates nothing");

plan = plan_card_motion(state, ["a", "b", "hidden", "new"], ["a", "b", "hidden", "new"], 6000);
assert.deepEqual(kinds(plan), { new: "row-add" }, "a doc new in a live update flickers in, not a lock-on");
assert.equal(plan.get("new").delay, 0);

plan = plan_card_motion(state, ["a", "b", "hidden", "new"], ["a", "new"], 6100);
assert.deepEqual(kinds(plan), { new: "row-add" }, "a filter mid-flicker keeps the flicker on the shown card");
plan = plan_card_motion(state, ["a", "b", "hidden", "new"], ["a", "new"], 6000 + MOTION_MS["row-add"]);
assert.deepEqual(kinds(plan), {}, "and it ends on time");

request_flare(state, "a", 7000);
plan = plan_card_motion(state, ["a", "b"], ["b"], 7100);
assert.deepEqual(kinds(plan), {}, "a flare waits while its card is not shown");
plan = plan_card_motion(state, ["a", "b"], ["a", "b"], 7300);
assert.deepEqual(kinds(plan), { a: "flare" }, "and starts when the moved card shows");
assert.equal(plan.get("a").delay, 0);
plan = plan_card_motion(state, ["a", "b"], ["a", "b"], 7300 + MOTION_MS.flare);
assert.deepEqual(kinds(plan), {}, "a flare plays once");

plan_card_motion(state, ["b"], ["b"], 7900);
plan = plan_card_motion(state, ["a", "b"], ["a", "b"], 8000);
assert.deepEqual(kinds(plan), { a: "row-add" }, "a doc removed and recreated at the same path flickers in");
plan_card_motion(state, ["a", "b"], ["a", "b"], 8000 + MOTION_MS["row-add"]);

request_flare(state, "gone", 8000);
plan_card_motion(state, ["a"], ["a"], 20000);
assert.ok(!state.running.has("gone"), "a flare whose card never shows is dropped");

state = new_card_motion();
plan = plan_card_motion(state, [], [], 0);
assert.equal(state.painted, false, "an empty first board does not count as the first paint");
const many = Array.from({ length: 300 }, (_, index) => `doc-${index}`);
plan = plan_card_motion(state, many, many, 50);
assert.equal(plan.get("doc-0").kind, "lock-on", "the first board with cards locks on");
assert.ok(plan.get("doc-299").delay <= STAGGER_TOTAL_MS, "the stagger stays inside its cap on a big board");

console.log("card motion ok");
