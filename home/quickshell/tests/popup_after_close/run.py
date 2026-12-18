"""Checks when Popups.after_close runs its queue, in a headless qs.

Each scenario runs shell.qml with SCENARIO set against the real features/popups/Popups.qml (with stub Theme and
BarSettings singletons) and is judged here from the timed list of runs the shell saves. The queue must run exactly
once per action, in order, and never while a popup holds the keyboard: the window an action opens is then left
unfocused. A hands-off or hover-opened popup takes no keyboard and does not hold the queue. The shell plays its steps in
order through ../Sequencer.qml and waits for a state that comes after a delay, so a stalled event loop slows a case down
but does not reorder it; how soon a delayed state came is judged from the event times.

  python3 -B run.py [scenario...]
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
POPUPS = os.path.join(HERE, "..", "..", ".config", "quickshell", "features", "popups")
SEQUENCER = os.path.join(HERE, "..", "Sequencer.qml")


def socket_base_dir():
    """Short base for a test root: qs binds its socket below it and unix socket paths stop at 107 bytes, which
    the long check TMPDIR leaves little room for. Inlined in each run.py because they run under python3 -I."""
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
    if runtime_dir and os.path.isdir(runtime_dir) and os.access(runtime_dir, os.W_OK):
        return runtime_dir
    return "/tmp"


def run_qs(scenario, root_dir):
    """Runs the harness shell once; returns (result or None, qs output). The result holds the events and the
    Sequencer's log, and `missed` when a wait ran out."""
    cfg = os.path.join(root_dir, "cfg")
    shutil.copytree(os.path.join(HERE, "stubs"), cfg)
    os.makedirs(os.path.join(cfg, "features", "popups"))
    os.makedirs(os.path.join(cfg, "features", "popups", "frames"))
    for name in ("Popups.qml", "HoverPolicy.js", "HoverPopup.qml", "LazyPopup.qml"):
        shutil.copy(os.path.join(POPUPS, name), os.path.join(cfg, "features", "popups"))
    shutil.copy(os.path.join(POPUPS, "frames", "PopupWarm.qml"), os.path.join(cfg, "features", "popups", "frames"))
    shutil.copy(os.path.join(HERE, "StubPopup.qml"), os.path.join(cfg, "features", "popups", "frames"))
    shutil.copy(os.path.join(HERE, "shell.qml"), cfg)
    shutil.copy(SEQUENCER, cfg)
    env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
    env.update(
        QT_QPA_PLATFORM="offscreen",
        SCENARIO=scenario,
        XDG_STATE_HOME=os.path.join(root_dir, "state"),
        XDG_RUNTIME_DIR=os.path.join(root_dir, "run"),
        HOME=os.path.join(root_dir, "home"),
    )
    for name in ("state", "run", "home"):
        os.makedirs(os.path.join(root_dir, name), mode=0o700, exist_ok=True)
    proc = subprocess.run(["qs", "-p", cfg], env=env, capture_output=True, text=True, timeout=30)
    out = "qs exit code %d\n" % proc.returncode + proc.stdout + proc.stderr
    try:
        with open(os.path.join(root_dir, "state", "result.json")) as f:
            return json.load(f), out
    except (FileNotFoundError, ValueError):
        return None, out


def at(events, name, nth=0):
    """Time of the nth action called name."""
    return [e["t"] for e in events if e["kind"] == "action" and e["name"] == name][nth]


# How late a run may land after the moment it waits for. Generous, because a loaded parallel check delays qs timers,
# yet below the 1000 ms fallback, so a run from the fallback still fails a check that wants the closelayer.
SLACK = 400


def judge(events, tags, after, delay=0):
    """Problems unless the runs are `tags` in order, none while a popup holds the keyboard, each between `delay` ms
    after the action `after` names as (name, nth) and SLACK ms later. A delay (the fallback) may also come up to 100 ms
    early."""
    runs = [e for e in events if e["kind"] == "ran"]
    p = []
    if [r["tag"] for r in runs] != tags:
        p.append("runs: got %r, want %r" % ([r["tag"] for r in runs], tags))
    start = at(events, *after) + delay
    low = start - (100 if delay else 0)
    for r in runs:
        if r.get("holds_keyboard"):
            p.append("%s ran while popup %r held the keyboard" % (r["tag"], r["open_name"]))
        if not low <= r["t"] <= start + SLACK:
            p.append("%s ran at %d ms, want %d..%d" % (r["tag"], r["t"], low, start + SLACK))
    return p


def probe_at(events, n):
    """The nth probe event."""
    return [e for e in events if e["kind"] == "probe"][n]


def expect(got, want, what):
    """One problem line when the fields in `want` differ in `got`."""
    bad = {k: got.get(k) for k, v in want.items() if got.get(k) != v}
    return [] if not bad else ["%s: got %r, want %r" % (what, bad, {k: want[k] for k in bad})]


NONE = {"active": False, "built": False, "visible": False}
UP = {"active": True, "built": True, "visible": True, "warmed": True, "maps": 1, "unmaps": 0}


def changes(events):
    """The warm and built events: when the warm moved and when a popup was built or dropped."""
    return [e for e in events if e["kind"] in ("warm", "built")]


# The hover dwell before a warm (HoverPopup.warm_delay). A coarse Qt timer may fire up to 5% early.
WARM_DWELL = 90
WARM_DWELL_LOW = 85


def judge_warm_sweep(e):
    p = probe_at(e, 0)
    return (expect(p, {"warm": ""}, "warm_name") + expect(p["a"], NONE, "a") + expect(p["b"], NONE, "b")
            + ["%s while the pointer only swept: %r" % (c["kind"], c) for c in changes(e)])


def judge_warm_dwell(e):
    up, gone = probe_at(e, 0), probe_at(e, 1)
    enter = at(e, "enter")
    early = ["a %s %r %d ms after the enter, before the %d ms dwell" % (c["kind"], c["value"], c["t"] - enter, WARM_DWELL)
             for c in changes(e) if c["t"] - enter < WARM_DWELL_LOW]
    return (early + expect(up, {"warm": "a"}, "after the dwell") + expect(up["a"], UP, "a after the dwell")
            + expect(gone, {"warm": ""}, "after the leave") + expect(gone["a"], NONE, "a after the leave"))


def judge_warm_open(e):
    up, opened = probe_at(e, 0), probe_at(e, 1)
    return (expect(up["a"], UP, "a warm") + expect(opened, {"open": "a", "warm": ""}, "after the open")
            + expect(opened["a"], {"visible": True, "warmed": False, "maps": 1, "unmaps": 0}, "a after the open"))


def judge_warm_screen_change(e):
    p = probe_at(e, 0)
    return expect(p["a"], {"visible": True, "warmed": False, "maps": 2, "unmaps": 1, "held_screen": "TEST-9"}, "a unmapped and mapped on the other screen")


def judge_warm_battery(e):
    up, off = probe_at(e, 0), probe_at(e, 1)
    return expect(up["a"], UP, "a warm") + expect(off, {"warm": ""}, "after the battery switch") + expect(off["a"], NONE, "a on battery")


def judge_warm_relatch_screen(e):
    p = probe_at(e, 0)
    return expect(p["a"], {"visible": True, "warmed": True, "maps": 2, "unmaps": 1, "held_screen": "TEST-9", "anchor_is": "b"}, "a re-latched to another screen")


def judge_warm_relatch_color(e):
    p = probe_at(e, 0)
    return expect(p["a"], {"visible": True, "maps": 1, "unmaps": 0, "color": "#ff0000", "anchor_is": "b"}, "a re-latched with the new color")


def judge_warm_then_other_popup(e):
    p = probe_at(e, 0)
    return expect(p, {"warm": "", "open": "b"}, "state") + expect(p["a"], NONE, "a") + expect(p["b"], {"visible": True, "warmed": False}, "b")


def judge_warm_late_leave(e):
    first, late = probe_at(e, 0), probe_at(e, 1)
    return (expect(first, {"warm": "b"}, "b took the warm") + expect(first["a"], NONE, "a unmapped") + expect(first["b"], UP, "b")
            + expect(late, {"warm": "b"}, "after a's late leave") + expect(late["b"], UP, "b kept")
            + expect(late["a"], NONE, "a"))


def judge_warm_disable(e):
    up, off = probe_at(e, 0), probe_at(e, 1)
    return expect(up["a"], UP, "a warm") + expect(off, {"warm": ""}, "after disable") + expect(off["a"], NONE, "a disabled")


def judge_warm_after_close(e):
    p = probe_at(e, 0)
    problems = expect(p, {"warm": ""}, "warm while the queue waits") + expect(p["b"], NONE, "b while the queue waits")
    return problems + judge(e, ["x"], ("closelayer",))


def judge_warm_in_fold(e):
    p = probe_at(e, 0)
    return expect(p, {"warm": "b"}, "the warm") + expect(p["b"], {"visible": True, "warmed": True}, "b mapped once the fold ended")


def judge_warm_relatch(e):
    p = probe_at(e, 0)
    return expect(p["a"], {"visible": True, "warmed": True, "maps": 1, "unmaps": 0, "latches": 2, "anchor_is": "b"}, "a re-latched")


def judge_nothing_warm(e):
    p = probe_at(e, 0)
    return expect(p, {"warm": ""}, "warm_name") + expect(p["a"], NONE, "a")


def judge_warm_then_close(e):
    p = probe_at(e, 0)
    return expect(p, {"warm": "", "open": ""}, "state") + expect(p["a"], NONE, "a")


SCENARIOS = {
    "warm_sweep": judge_warm_sweep,
    "warm_dwell": judge_warm_dwell,
    "warm_open": judge_warm_open,
    "warm_screen_change": judge_warm_screen_change,
    "warm_battery": judge_warm_battery,
    "warm_relatch": judge_warm_relatch,
    "warm_in_fold": judge_warm_in_fold,
    "warm_relatch_screen": judge_warm_relatch_screen,
    "warm_relatch_color": judge_warm_relatch_color,
    "warm_then_other_popup": judge_warm_then_other_popup,
    "warm_late_leave": judge_warm_late_leave,
    "warm_disable": judge_warm_disable,
    "warm_after_close": judge_warm_after_close,
    "warm_floating": judge_nothing_warm,
    "warm_over_open": lambda e: [] if probe_at(e, 0)["warm"] == "" and not probe_at(e, 0)["a"]["built"] else ["warm over an open popup"],
    "warm_then_close": judge_warm_then_close,
    "reopen_in_fold": lambda e: judge(e, ["x"], ("closelayer",)),
    "reopen_close_again": lambda e: judge(e, ["x"], ("closelayer",)),
    "fallback_nothing_open": lambda e: judge(e, ["x"], ("after_close",), 1000),
    "several_queued": lambda e: judge(e, ["x", "y", "z"], ("closelayer",)),
    "swap_no_closelayer": lambda e: judge(e, ["x"], ("closelayer",)),
    "swap_outgoing_closelayer": lambda e: judge(e, ["x"], ("closelayer", 1)),
    "rearm_late_close": lambda e: judge(e, ["x"], ("close",), 1000),
    "rearm_early_close": lambda e: judge(e, ["x"], ("close",), 1000),
    "hands_off_closelayer": lambda e: judge(e, ["x"], ("closelayer",)),
    "hands_off_fallback": lambda e: judge(e, ["x"], ("open_hands_off",), 1000),
    "swap_to_hands_off": lambda e: judge(e, ["x"], ("open_hands_off",), 1000),
    "hover_closelayer": lambda e: judge(e, ["x"], ("closelayer",)),
    "hover_pinned": lambda e: judge(e, ["x"], ("closelayer", 1)),
    "swap_to_hover": lambda e: judge(e, ["x"], ("hover_open",), 1000),
    "nothing_open": lambda e: judge(e, ["x"], ("after_close",)),
}


def judge_case(name, result):
    """The scenario's problems; a wait that ran out fails the case by name instead of being judged."""
    if result is None:
        return ["no result saved"]
    late = ["%r did not hold within %d ms of step %d" % (d["until"], d["within_ms"], d["step"]) for d in result["late"]]
    if result.get("missed"):
        missed = result["missed"]
        if "past" in missed:
            return ["step %d: %r came before %r, the case's order did not hold" % (missed["step"], missed["past"], missed["until"])] + late
        return ["step %d never saw %r within %d ms" % (missed["step"], missed["until"], missed["limit_ms"])] + late
    return SCENARIOS[name](result["events"]) + late


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    names = sys.argv[1:] or list(SCENARIOS)
    failed = 0
    for name in names:
        root_dir = tempfile.mkdtemp(prefix="df-pac-", dir=socket_base_dir())
        try:
            result, out = run_qs(name, root_dir)
        finally:
            shutil.rmtree(root_dir, ignore_errors=True)
        problems = judge_case(name, result)
        print(("FAIL " if problems else "ok   ") + name)
        for problem in problems:
            print("     " + problem)
        if problems:
            print("     result: " + json.dumps(result))
            print("     " + out.replace("\n", "\n     "))
        failed += bool(problems)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
