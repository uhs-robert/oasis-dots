"""Checks when Popups.after_close runs its queue, in a headless qs.

Each scenario runs shell.qml with SCENARIO set against the real features/popups/Popups.qml (with stub Theme and
BarSettings singletons) and is judged here from the timed list of runs the shell saves. The queue must run exactly
once per action, in order, and never while a popup holds the keyboard: the window an action opens is then left
unfocused. A hands-off or hover-opened popup takes no keyboard and does not hold the queue.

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


def socket_base_dir():
    """Short base for a test root: qs binds its socket below it and unix socket paths stop at 107 bytes, which
    the long check TMPDIR leaves little room for. Inlined in each run.py because they run under python3 -I."""
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
    if runtime_dir and os.path.isdir(runtime_dir) and os.access(runtime_dir, os.W_OK):
        return runtime_dir
    return "/tmp"


def run_qs(scenario, root_dir):
    """Runs the harness shell once; returns (event list or None, qs output)."""
    cfg = os.path.join(root_dir, "cfg")
    shutil.copytree(os.path.join(HERE, "stubs"), cfg)
    os.makedirs(os.path.join(cfg, "features", "popups"))
    for name in ("Popups.qml", "HoverPolicy.js"):
        shutil.copy(os.path.join(POPUPS, name), os.path.join(cfg, "features", "popups"))
    shutil.copy(os.path.join(HERE, "shell.qml"), cfg)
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


def probes_are(events, want):
    """Problems unless the probes read `want`, a list of (warm_name, open_name) in order."""
    got = [(e["warm"], e["open"]) for e in events if e["kind"] == "probe"]
    return [] if got == want else ["probes: got %r, want %r" % (got, want)]


SCENARIOS = {
    "warm_then_leave": lambda e: probes_are(e, [("a", ""), ("", "")]),
    "warm_then_open_same": lambda e: probes_are(e, [("", "a")]),
    "warm_then_open_other": lambda e: probes_are(e, [("", "b")]),
    "warm_then_close": lambda e: probes_are(e, [("", "")]),
    # Another module's late leave cannot cancel a newer warm: unwarm_a at 40 finds b the owner.
    "warm_rapid": lambda e: probes_are(e, [("b", ""), ("", "")]),
    "warm_on_battery": lambda e: probes_are(e, [("", "")]),
    "warm_over_open": lambda e: probes_are(e, [("", "b")]),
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


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    names = sys.argv[1:] or list(SCENARIOS)
    failed = 0
    for name in names:
        root_dir = tempfile.mkdtemp(prefix="df-pac-", dir=socket_base_dir())
        try:
            events, out = run_qs(name, root_dir)
        finally:
            shutil.rmtree(root_dir, ignore_errors=True)
        problems = ["no result saved"] if events is None else SCENARIOS[name](events)
        print(("FAIL " if problems else "ok   ") + name)
        for problem in problems:
            print("     " + problem)
        if problems:
            print("     events: " + json.dumps(events))
            print("     " + out.replace("\n", "\n     "))
        failed += bool(problems)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
