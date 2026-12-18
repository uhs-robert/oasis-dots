"""Lifecycle checks for core/RestartingStream.qml in a headless qs.

Each scenario runs shell.qml with SCENARIO set against a stub stream and probe (shell commands in a work dir) and is
judged here from the timed event list the shell saves, the qs log (warnings) and the probe log. The shell plays its
steps in order through ../Sequencer.qml and waits for what a step depends on (the stream up or gone, a kill or rm
finished, a check reported), so a busy machine slows a case down instead of reordering it. Delays are scaled
down: initial 200 ms, so a counted quick failure doubles it to 400 ms.

  python3 -B run.py [scenario...]
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(HERE, "..", "..", ".config", "quickshell", "core", "RestartingStream.qml")
SEQUENCER = os.path.join(HERE, "..", "Sequencer.qml")
# Scenarios that start with the probed tool missing.
ABSENT_AT_START = {"missing_then_installed", "probe_in_flight"}


def socket_base_dir():
    """Short base for a test root: qs binds its socket below it and unix socket paths stop at 107 bytes, which
    the long check TMPDIR leaves little room for. Inlined in each run.py because they run under python3 -I."""
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
    if runtime_dir and os.path.isdir(runtime_dir) and os.access(runtime_dir, os.W_OK):
        return runtime_dir
    return "/tmp"


def survivors(work, grace_s=3.0):
    """Waits up to `grace_s` for every process the scenario started to be gone and returns the ones still alive,
    each as "pid cmdline", after killing them. A stream is found by the WORK it inherited, which no other process
    has. A stream dies a moment after qs does (its parent-death signal lands asynchronously), hence the wait."""
    marker = b"WORK=" + work.encode() + b"\0"
    deadline = time.monotonic() + grace_s
    while True:
        left = []
        for pid in filter(str.isdigit, os.listdir("/proc")):
            try:
                with open("/proc/%s/environ" % pid, "rb") as f:
                    found = marker in f.read() + b"\0"
                with open("/proc/%s/cmdline" % pid, "rb") as f:
                    cmdline = f.read().replace(b"\0", b" ").decode(errors="replace").strip()
            except OSError:
                continue
            if found:
                left.append((int(pid), cmdline))
        if not left or time.monotonic() >= deadline:
            break
        time.sleep(0.05)
    for pid, _ in left:
        try:
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    return ["%d %s" % entry for entry in left]


def run_qs(scenario, root_dir):
    """Runs the harness shell once; returns (result or None, qs output, probe count, after). `after` holds the
    processes left once qs ended (`left`), qs's exit code (`returncode`) and whether the scenario got as far as
    sending TERM to qs (`term_sent`). The result holds the events and
    the Sequencer's log, and `missed` when a wait ran out."""
    cfg = os.path.join(root_dir, "cfg")
    work = os.path.join(root_dir, "work")
    os.makedirs(cfg)
    os.makedirs(work)
    if scenario not in ABSENT_AT_START:
        open(os.path.join(work, "present"), "w").close()
    shutil.copy(os.path.join(HERE, "shell.qml"), cfg)
    shutil.copy(SOURCE, cfg)
    shutil.copy(SEQUENCER, cfg)
    env = {k: v for k, v in os.environ.items() if k != "WAYLAND_DISPLAY"}
    env.update(
        QT_QPA_PLATFORM="offscreen",
        SCENARIO=scenario,
        WORK=work,
        XDG_STATE_HOME=os.path.join(root_dir, "state"),
        XDG_RUNTIME_DIR=os.path.join(root_dir, "run"),
        HOME=os.path.join(root_dir, "home"),
    )
    for name in ("state", "run", "home"):
        os.makedirs(os.path.join(root_dir, name), mode=0o700, exist_ok=True)
    try:
        proc = subprocess.run(["qs", "-p", cfg], env=env, capture_output=True, text=True, timeout=30)
    finally:
        left = survivors(work)
    after = {
        "left": left,
        "returncode": proc.returncode,
        "term_sent": os.path.exists(os.path.join(work, "term_sent")),
        "stream_started": os.path.exists(os.path.join(work, "pids")),
    }
    out = "qs exit code %d\n" % proc.returncode + proc.stdout + proc.stderr
    try:
        with open(os.path.join(work, "probes")) as f:
            probes = len(f.read().split())
    except FileNotFoundError:
        probes = 0
    try:
        with open(os.path.join(root_dir, "state", "result.json")) as f:
            return json.load(f), out, probes, after
    except (FileNotFoundError, ValueError):
        return None, out, probes, after


class Run:
    def __init__(self, events, out, probes):
        self.events = events
        self.probes = probes
        self.quick_warnings = out.count("TEST-WARN-QUICK")
        self.missing_warnings = out.count("TEST-WARN-MISSING")
        self.ups = [e["t"] for e in events if e["kind"] == "line" and e["text"] == "up"]
        self.exits = [e for e in events if e["kind"] == "exited"]
        self.actions = {e["name"]: e["t"] for e in reversed(events) if e["kind"] == "action"}
        # The first action of each name, with the state the shell noted at it.
        self.at = {e["name"]: e for e in reversed(events) if e["kind"] == "action"}
        self.end = [e for e in events if e["kind"] == "end"][0]


def expect(problems, label, got, want):
    if got != want:
        problems.append("%s: got %r, want %r" % (label, got, want))


def between(problems, label, value, low, high):
    if not low <= value <= high:
        problems.append("%s: %d ms, want %d..%d" % (label, value, low, high))


def check_planned(r):
    p = []
    expect(p, "starts", len(r.ups), 2)
    expect(p, "exit delays", [e["delay"] for e in r.exits], [200])
    expect(p, "quick-failure warnings", r.quick_warnings, 0)
    if len(r.ups) == 2:
        # The restart waits out the 200 ms delay after the exit, which follows the kill; the upper bound only catches
        # a stuck restart.
        between(p, "restart after the planned exit", r.ups[1] - r.actions["kill"], 140, 1500)
    return p


def check_unplanned(r):
    p = []
    expect(p, "exit delays", [e["delay"] for e in r.exits], [400])
    expect(p, "quick-failure warnings", r.quick_warnings, 1)
    expect(p, "starts", len(r.ups), 2)
    return p


def check_stale_mark(r):
    p = []
    expect(p, "exit delays", [e["delay"] for e in r.exits], [400])
    expect(p, "quick-failure warnings", r.quick_warnings, 1)
    return p


def check_mark_after_exit(r):
    p = []
    expect(p, "stream running at the mark (it must be down)", r.at["expect_exit"]["running"], False)
    expect(p, "exit delays", [e["delay"] for e in r.exits], [400, 800])
    expect(p, "quick-failure warnings", r.quick_warnings, 1)
    return p


def check_repeated_marks(r):
    p = []
    expect(p, "exit delays", [e["delay"] for e in r.exits], [200, 400])
    expect(p, "quick-failure warnings", r.quick_warnings, 1)
    return p


def check_missing_then_installed(r):
    p = []
    expect(p, "missing warnings", r.missing_warnings, 1)
    expect(p, "starts", len(r.ups), 1)
    if r.ups:
        between(p, "start after install", r.ups[0] - r.actions["present"], 0, 1500)
    expect(p, "available at end", r.end["available"], True)
    expect(p, "probed at least 3 times", r.probes >= 3, True)
    return p


def check_probe_in_flight(r):
    p = []
    # Probes take 500 ms against a 100 ms timer: unguarded there would be about 13.
    between(p, "probe runs", r.probes, 2, 3)
    expect(p, "missing warnings", r.missing_warnings, 1)
    expect(p, "starts", len(r.ups), 0)
    return p


def check_removed_then_back(r):
    p = []
    expect(p, "starts", len(r.ups), 2)
    if len(r.ups) == 2:
        # Never before the tool is back; the upper bound allows slow re-probes and process starts.
        between(p, "start after reinstall", r.ups[1] - r.actions["present"], 0, 2500)
    expect(p, "exits", len(r.exits), 1)
    expect(p, "available at end", r.end["available"], True)
    expect(p, "probed at the restart", r.probes >= 3, True)
    return p


def check_probe_flips_while_running(r):
    p = []
    expect(p, "starts", len(r.ups), 1)
    expect(p, "exits", len(r.exits), 1)
    if r.exits:
        between(p, "the running stream lived until the kill", r.exits[0]["t"] - r.actions["kill"], 0, 2000)
    expect(p, "available at end", r.end["available"], False)
    expect(p, "running at end", r.end["running"], False)
    return p


def check_wanted_off_in_backoff(r):
    p = []
    expect(p, "starts", len(r.ups), 1)
    expect(p, "running at end", r.end["running"], False)
    return p


def check_wanted_flap_in_backoff(r):
    p = []
    expect(p, "starts", len(r.ups), 2)
    if len(r.ups) == 2 and r.exits:
        # Never before the flap, and before the backoff that follows the exit would have fired on its own.
        backoff_ends = r.exits[0]["t"] + r.exits[0]["delay"] - r.actions["wanted_true"]
        between(p, "start at the flap, not after the backoff", r.ups[1] - r.actions["wanted_true"], 0, backoff_ends)
    return p


def check_stop_leaves_nothing(r):
    p = []
    expect(p, "starts", len(r.ups), 1)
    expect(p, "process alive after stop", [e["alive"] for e in r.events if e["kind"] == "alive"], [False])
    expect(p, "running at end", r.end["running"], False)
    return p


def check_reprobe_while_running(r):
    p = []
    # Otherwise the probe could still be running at the kill, and the case would not test a pass while running.
    expect(p, "probes finished before the kill", r.at["kill"]["probes_done"], 2)
    expect(p, "starts", len(r.ups), 2)
    expect(p, "exit delays", [e["delay"] for e in r.exits], [400])
    if len(r.ups) == 2:
        # The 400 ms backoff runs from the exit, which follows the kill; a few ms under it allows for timer slack.
        between(p, "restart after the kill", r.ups[1] - r.actions["kill"], 380, 1500)
    expect(p, "probed at the restart", r.probes >= 3, True)
    return p


def check_wanted_flap_during_restart_probe(r):
    p = []
    flap = r.at["wanted_true"]
    expect(p, "the restart's probe in flight at the flap (started, finished)", (flap["probes"], flap["probes_done"]), (2, 1))
    expect(p, "starts", len(r.ups), 3)
    expect(p, "exit delays", [e["delay"] for e in r.exits], [400, 800])
    if len(r.ups) == 3 and len(r.exits) == 2:
        # The 800 ms backoff, a few ms under for timer slack.
        between(p, "restart after the second exit", r.ups[2] - r.exits[1]["t"], 780, 2000)
    return p


def check_quit_leaves_nothing(r):
    # A regression guard only: Quickshell's orderly quit already kills direct children, so this passes without the
    # fix. sigterm_leaves_nothing is the case that proves it.
    p = []
    expect(p, "starts", len(r.ups), 1)
    return p


# Not in SCENARIOS: qs dies before it saves a result, so judge() reads the evidence around the run instead.
SIGTERM_SCENARIO = "sigterm_leaves_nothing"


def judge_sigterm_leaves_nothing(after):
    """qs dies on TERM before it saves a result, so the evidence is outside it: the stream had started, the case
    sent TERM (only after the stream printed "up"), and qs ended by that signal. Without it a stream that never
    started would pass as a stream that left nothing behind."""
    p = []
    expect(p, "stream started", after["stream_started"], True)
    expect(p, "TERM sent to qs", after["term_sent"], True)
    expect(p, "qs exit code", after["returncode"], -signal.SIGTERM)
    return p


def alive_counts(r):
    return [e["count"] for e in r.events if e["kind"] == "alive_count"]


def check_wanted_flap_while_stopping(r):
    p = []
    expect(p, "starts", len(r.ups), 2)
    expect(p, "exit delays", [e["delay"] for e in r.exits], [200])
    expect(p, "quick-failure warnings", r.quick_warnings, 0)
    if len(r.ups) == 2 and r.exits:
        # Comes back at the exit; the backoff of a counted failure would hold it for 400 ms.
        between(p, "restart after the old process ended", r.ups[1] - r.exits[0]["t"], 0, 350)
    expect(p, "stream processes alive", alive_counts(r), [1])
    expect(p, "running at end", r.end["running"], True)
    return p


def check_wanted_flap_back_off_while_stopping(r):
    p = []
    expect(p, "starts", len(r.ups), 1)
    expect(p, "exits", len(r.exits), 1)
    expect(p, "quick-failure warnings", r.quick_warnings, 0)
    expect(p, "stream processes alive", alive_counts(r), [0])
    expect(p, "running at end", r.end["running"], False)
    return p


SCENARIOS = {
    "planned": check_planned,
    "unplanned": check_unplanned,
    "stale_mark": check_stale_mark,
    "mark_after_exit": check_mark_after_exit,
    "repeated_marks": check_repeated_marks,
    "missing_then_installed": check_missing_then_installed,
    "probe_in_flight": check_probe_in_flight,
    "removed_then_back": check_removed_then_back,
    "probe_flips_while_running": check_probe_flips_while_running,
    "wanted_off_in_backoff": check_wanted_off_in_backoff,
    "wanted_flap_in_backoff": check_wanted_flap_in_backoff,
    "stop_leaves_nothing": check_stop_leaves_nothing,
    "reprobe_while_running": check_reprobe_while_running,
    "wanted_flap_during_restart_probe": check_wanted_flap_during_restart_probe,
    "wanted_flap_while_stopping": check_wanted_flap_while_stopping,
    "wanted_flap_and_probe_while_stopping": check_wanted_flap_while_stopping,
    "wanted_flap_back_off_while_stopping": check_wanted_flap_back_off_while_stopping,
    "quit_leaves_nothing": check_quit_leaves_nothing,
}


def judge(name, result, out, probes, after):
    """The scenario's problems; a wait that ran out fails the case by name instead of being judged. No process the
    scenario started may outlive qs, on any scenario."""
    survived = ["survived qs: " + entry for entry in after["left"]]
    if name == SIGTERM_SCENARIO:
        return judge_sigterm_leaves_nothing(after) + survived
    if result is None:
        return ["no result saved"] + survived
    late = ["%r did not hold within %d ms of step %d" % (d["until"], d["within_ms"], d["step"]) for d in result["late"]]
    if result.get("missed"):
        missed = result["missed"]
        return ["step %d never saw %r within %d ms" % (missed["step"], missed["until"], missed["limit_ms"])] + late + survived
    return SCENARIOS[name](Run(result["events"], out, probes)) + late + survived


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    names = sys.argv[1:] or list(SCENARIOS) + [SIGTERM_SCENARIO]
    failed = 0
    for name in names:
        root_dir = tempfile.mkdtemp(prefix="df-rs-", dir=socket_base_dir())
        try:
            result, out, probes, after = run_qs(name, root_dir)
        finally:
            shutil.rmtree(root_dir, ignore_errors=True)
        problems = judge(name, result, out, probes, after)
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
