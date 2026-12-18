"""Pins how core/PolledFile.qml reads, fails, follows a path change and keeps time, in a headless qs.

It guards the FileView behaviour the component relies on: a missing file arrives as `load_failed` (FileNotFound)
without a line in the qs log, and a changed path reads the new file, also with blockLoading. Each scenario runs
shell.qml with SCENARIO set and is judged here from the timed event list the shell saves. The shell plays its steps in
order through ../Sequencer.qml, waiting for a read where a check needs one, so a stalled event loop delays a step but
cannot move it past the next.

FileView reads a file once by itself when its path is first set, so every scenario starts with one read that is not
the component's doing. The shell starts its clock at that read (t = 0) and holds the plan back until it arrives, so
slow startup cannot put it inside the plan. A timer's own first tick may follow it, so reads before STARTUP_MS (the
shell's startup_ms) are startup too; the checks see the reads after that, except interval_start, which also needs to
know that the tick came.

  python3 -B run.py [scenario...]
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile

STARTUP_MS = 100
HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(HERE, "..", "..", ".config", "quickshell", "core", "PolledFile.qml")
SEQUENCER = os.path.join(HERE, "..", "Sequencer.qml")


def socket_base_dir():
    """Short base for a test root: qs binds its socket below it and unix socket paths stop at 107 bytes, which
    the long check TMPDIR leaves little room for. Inlined in each run.py because they run under python3 -I."""
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
    if runtime_dir and os.path.isdir(runtime_dir) and os.access(runtime_dir, os.W_OK):
        return runtime_dir
    return "/tmp"


def run_qs(scenario, state_home):
    """Runs the harness shell once; returns (result or None, qs output). The result holds the events and the
    Sequencer's log, and `missed` when a wait ran out."""
    cfg = os.path.join(state_home, "cfg")
    data = os.path.join(state_home, "data")
    os.makedirs(cfg)
    os.makedirs(data)
    for name, text in (("a.txt", "alpha\n"), ("b.txt", "beta\n")):
        with open(os.path.join(data, name), "w") as f:
            f.write(text)
    shutil.copy(os.path.join(HERE, "shell.qml"), cfg)
    shutil.copy(SOURCE, cfg)
    shutil.copy(SEQUENCER, cfg)
    env = {k: v for k, v in os.environ.items() if k != "WAYLAND_DISPLAY"}
    env.update(
        QT_QPA_PLATFORM="offscreen",
        SCENARIO=scenario,
        DATA=data,
        XDG_STATE_HOME=os.path.join(state_home, "state"),
        XDG_RUNTIME_DIR=os.path.join(state_home, "run"),
        HOME=os.path.join(state_home, "home"),
    )
    for name in ("state", "run", "home"):
        os.makedirs(os.path.join(state_home, name), mode=0o700, exist_ok=True)
    proc = subprocess.run(["qs", "-p", cfg], env=env, capture_output=True, text=True, timeout=30)
    out = "qs exit code %d\n" % proc.returncode + proc.stdout + proc.stderr
    try:
        with open(os.path.join(state_home, "state", "result.json")) as f:
            return json.load(f), out
    except (FileNotFoundError, ValueError):
        return None, out


def read_events(result):
    return [e for e in result["events"] if e["kind"] in ("loaded", "load_failed")]


def actions(result):
    return [e for e in result["events"] if e["kind"] == "action"]


def after_startup(events):
    return [e for e in events if e["t"] >= STARTUP_MS]


def expect(problems, label, got, want):
    if got != want:
        problems.append("%s: got %r, want %r" % (label, got, want))


def reads(events):
    """(kind, file) per read, with the text for a load."""
    return [(e["kind"], e["path"], e.get("text")) for e in events]


def check_loaded(result, out):
    problems = []
    events = after_startup(read_events(result))
    expect(problems, "reads", reads(events), [("loaded", "a.txt", "alpha\n")])
    return problems


def check_missing(result, out):
    problems = []
    events = after_startup(read_events(result))
    expect(problems, "reads", [(e["kind"], e["not_found"]) for e in events], [("load_failed", True)])
    # The read that fails is expected here, so the log must stay quiet about it. Only lines about the file or its
    # FileView count: qs logs unrelated warnings in some environments (e.g. the IPC server failing to start).
    for line in out.splitlines():
        if "missing.txt" in line or "FileView" in line:
            problems.append("qs log mentions the read: %r" % line.strip())
    return problems


def check_path_change(result, out):
    problems = []
    events = read_events(result)
    # A path change may itself start a read, so only the last read after each poll is judged: the file is the new one.
    expect(problems, "last read", reads(events)[-1], ("loaded", "a.txt", "alpha\n"))
    by_path = {}
    for e in events:
        by_path.setdefault(e["path"], []).append(e)
    expect(problems, "b.txt texts", sorted({e.get("text") for e in by_path.get("b.txt", [])}), ["beta\n"])
    expect(problems, "a.txt texts", sorted({e.get("text") for e in by_path.get("a.txt", [])}), ["alpha\n"])
    expect(problems, "missing kinds", sorted({e["kind"] for e in by_path.get("missing.txt", [])}), ["load_failed"])
    # No read of a file may carry another file's text or a stale outcome.
    for e in events:
        if e["kind"] == "loaded" and e["path"] == "b.txt" and e["text"] != "beta\n":
            problems.append("stale read for b.txt: %r" % e)
    # Each explicit poll must have produced a read of the then-current path before the next action.
    steps = actions(result)
    path = "a.txt"
    for index, step in enumerate(steps):
        if step["name"] != "poll":
            path = step["name"]
            continue
        until = steps[index + 1]["t"] if index + 1 < len(steps) else float("inf")
        if not [e for e in events if step["t"] <= e["t"] < until and e["path"] == path]:
            problems.append("no read of %s after the poll at %d ms" % (path, step["t"]))
    expect(problems, "polls", [s["name"] for s in steps].count("poll"), 4)
    return problems


def check_disabled(result, out):
    problems = []
    poll = [s["t"] for s in actions(result) if s["name"] == "poll"]
    # The one read is the poll's, which comes no sooner than 500 ms in; the timer stays off before and after it.
    expect(problems, "reads", [(e["kind"], bool(poll) and e["t"] >= poll[0] >= 500) for e in after_startup(read_events(result))], [("loaded", True)])
    return problems


def check_enabled_late(result, out):
    problems = []
    times = [e["t"] for e in after_startup(read_events(result))]
    enable = [s["t"] for s in actions(result) if s["name"] == "enable"]
    # Enabled with run_on_start: a read at once (the shell's deadline), then one a tick; disabled after the third, so a
    # fourth would be a tick the disable failed to stop.
    expect(problems, "count", len(times), 3)
    if times and enable:
        expect(problems, "none before enable", min(times) >= enable[0] >= 400, True)
    # Against the timer's schedule from the enable, not each gap: a late tick can be followed by one on that schedule,
    # but a tick never comes ahead of it. The 30 ms are the frame tolerance of on_schedule.
    if len(times) == 3 and enable and times[2] < enable[0] + 2 * 250 - 30:
        problems.append("third read %d ms after the enable, want two 250 ms ticks first" % (times[2] - enable[0]))
    return problems


def on_schedule(times, interval=200):
    """Problems unless tick n comes no sooner than n intervals in. Gaps between ticks are not judged: a timer that
    missed ticks during a stall fires them back to back, but never one ahead of its schedule."""
    return ["read %d at %d ms, want no sooner than %d" % (n, t, n * interval - 30) for n, t in enumerate(times, 1) if t < n * interval - 30]


def check_interval_start(result, out):
    problems = []
    events = read_events(result)
    # The tick at 0 may or may not be told apart from the startup read; what shows is the ticks after it.
    times = [e["t"] for e in after_startup(events)]
    expect(problems, "count", len(times), 3)  # 200, 400, 600
    expect(problems, "read at start", bool([e for e in events if e["t"] < STARTUP_MS]), True)
    return problems + on_schedule(times)


def check_interval_no_start(result, out):
    problems = []
    times = [e["t"] for e in after_startup(read_events(result))]
    expect(problems, "count", len(times), 3)  # 200, 400, 600
    if times:
        expect(problems, "first after one interval", times[0] >= 170, True)
    # The shell's deadlines cap the first and the third tick.
    return problems + on_schedule(times)


def check_no_interval(result, out):
    events = after_startup(read_events(result))
    return [] if not events else ["unexpected reads: %r" % events]


def judge(name, result, out):
    """The scenario's problems; a wait that ran out fails the case by name instead of being judged."""
    if result is None:
        return ["no result saved"]
    late = ["%r did not hold within %d ms of step %d" % (d["until"], d["within_ms"], d["step"]) for d in result["late"]]
    if result.get("missed"):
        missed = result["missed"]
        return ["step %d never saw %r within %d ms" % (missed["step"], missed["until"], missed["limit_ms"])] + late
    return SCENARIOS[name](result, out) + late


SCENARIOS = {
    "loaded": check_loaded,
    "loaded_blocking": check_loaded,
    "missing": check_missing,
    "missing_blocking": check_missing,
    "path_change": check_path_change,
    "path_change_blocking": check_path_change,
    "disabled": check_disabled,
    "enabled_late": check_enabled_late,
    "interval_start": check_interval_start,
    "interval_no_start": check_interval_no_start,
    "no_interval": check_no_interval,
}


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    names = sys.argv[1:] or list(SCENARIOS)
    failed = 0
    for name in names:
        state_home = tempfile.mkdtemp(prefix="df-pf-", dir=socket_base_dir())
        try:
            result, out = run_qs(name, state_home)
        finally:
            shutil.rmtree(state_home, ignore_errors=True)
        problems = judge(name, result, out)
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
