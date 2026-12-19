"""Lifecycle checks for features/lock/skins/ui/SkinWatch.qml in a headless qs.

Each scenario runs shell.qml with SCENARIO set: the real SkinWatch follows the real log of that qs while the shell logs,
loads a broken skin, removes the log, stops the watch, reloads the config or kills qs. Judged from the event list the
shell saves (played in order through ../Sequencer.qml, so a busy machine slows a case down instead of reordering it), the
qs output and the processes left afterwards. qs runs with a core limit of 1, so a follower that aborts (the bug this
guards, Quickshell issue 1489) leaves no dump on the machine.

  python3 -B run.py [scenario...]
"""

import json
import os
import resource
import shutil
import signal
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
# SKIN_WATCH_DIR points the run at another copy of SkinWatch.qml and .js, to see a case fail on older code.
SKIN_DIR = os.environ.get("SKIN_WATCH_DIR") or os.path.join(HERE, "..", "..", ".config", "quickshell", "features", "lock", "skins", "ui")
SEQUENCER = os.path.join(HERE, "..", "Sequencer.qml")


def socket_base_dir():
    """Short base for a test root: qs binds its socket below it and unix socket paths stop at 107 bytes, which
    the long check TMPDIR leaves little room for. Inlined in each run.py because they run under python3 -I."""
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
    if runtime_dir and os.path.isdir(runtime_dir) and os.access(runtime_dir, os.W_OK):
        return runtime_dir
    return "/tmp"


def survivors(work, grace_s=3.0):
    """Waits up to `grace_s` for every process that inherited this run's WORK to be gone and returns the ones still
    alive, each as "pid cmdline", after killing them. A follower dies a moment after qs does (its parent-death
    signal or --pid poll lands asynchronously), hence the wait."""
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


def no_core_dump():
    """Limits core files to 1 byte, which writes none. Only the soft limit moves: a hard limit inherited from the
    caller (even 0) stays as it is, since an unprivileged process cannot raise it."""
    _, hard = resource.getrlimit(resource.RLIMIT_CORE)
    resource.setrlimit(resource.RLIMIT_CORE, (min(1, hard), hard))


def run_qs(scenario, root_dir):
    """Runs the harness shell once; returns (result or None, qs output, survivors, qs exit code)."""
    cfg = os.path.join(root_dir, "cfg")
    work = os.path.join(root_dir, "work")
    os.makedirs(cfg)
    os.makedirs(work)
    with open(os.path.join(work, "generation"), "w") as f:
        f.write("1\n")
    shutil.copy(os.path.join(HERE, "shell.qml"), cfg)
    # The log names a file by its path below the config, so the skin sits where the lock's skins do.
    os.makedirs(os.path.join(cfg, "features", "lock", "skins"))
    shutil.copy(os.path.join(HERE, "Broken.qml"), os.path.join(cfg, "features", "lock", "skins"))
    shutil.copy(SEQUENCER, cfg)
    for name in ("SkinWatch.qml", "SkinWatch.js"):
        shutil.copy(os.path.join(SKIN_DIR, name), cfg)
    env = {k: v for k, v in os.environ.items() if k != "WAYLAND_DISPLAY"}
    env.update(
        QT_QPA_PLATFORM="offscreen",
        SCENARIO=scenario,
        WORK=work,
        CFG=cfg,
        XDG_STATE_HOME=os.path.join(root_dir, "state"),
        XDG_RUNTIME_DIR=os.path.join(root_dir, "run"),
        HOME=os.path.join(root_dir, "home"),
    )
    for name in ("state", "run", "home"):
        os.makedirs(os.path.join(root_dir, name), mode=0o700, exist_ok=True)
    proc = subprocess.Popen(["qs", "-p", cfg], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, preexec_fn=no_core_dump)
    try:
        stdout, stderr = proc.communicate(timeout=40)
        timed_out = ""
    except subprocess.TimeoutExpired:
        proc.kill()
        stdout, stderr = proc.communicate()
        timed_out = "qs still running after 40 s, killed\n"
    finally:
        left = survivors(work)
    out = timed_out + "qs exit code %d\n" % proc.returncode + stdout + stderr
    try:
        with open(os.path.join(root_dir, "state", "result.json")) as f:
            return json.load(f), out, left, proc.returncode
    except (FileNotFoundError, ValueError):
        return None, out, left, proc.returncode


def failed_events(result):
    return [e for e in result["events"] if e["kind"] == "failed"]


def judge(name, result, out, left, returncode):
    problems = []
    if "qs still running after" in out:
        # The watchdog killed qs: no result, and for kill_qs a KILL exit code that would pass for the case's own.
        return ["qs did not end by itself: " + out.splitlines()[0]] + ["left running: " + entry for entry in left]
    if name in ("kill_qs", "term_qs"):
        want = signal.SIGKILL if name == "kill_qs" else signal.SIGTERM
        if returncode != -want:
            problems.append("qs exit code: got %r, want %d" % (returncode, -want))
        return problems + ["left running: " + entry for entry in left]
    if result is None:
        return ["no result saved"] + ["left running: " + entry for entry in left]
    if result.get("missed"):
        missed = result["missed"]
        problems.append("step %d never saw %r within %d ms" % (missed["step"], missed["until"], missed["limit_ms"]))
    failed = failed_events(result)
    if name in ("noisy", "partial_record"):
        if len(failed) != 1:
            problems.append("failed signals: got %d, want 1" % len(failed))
        elif "TypeError" not in failed[0]["first_line"]:
            problems.append("the reported line is no TypeError: %r" % failed[0]["first_line"])
    else:
        if failed:
            problems.append("failed signals: got %d, want 0" % len(failed))
    if name == "reload" and out.count("SkinWatch Lock start") != 2:
        problems.append("the reloaded shell's watcher did not start: %d start markers, want 2" % out.count("SkinWatch Lock start"))
    if name == "missing_file" and "log watch unavailable" not in out:
        problems.append("no 'log watch unavailable' warning")
    if name != "missing_file" and ("log watch unavailable" in out or "log watch ended" in out):
        problems.append("the watch ended early: " + [line for line in out.splitlines() if "log watch" in line][0])
    return problems + ["left running: " + entry for entry in left]


SCENARIOS = ["noisy", "partial_record", "multi_line", "missing_file", "stop_start", "reload", "term_qs", "kill_qs"]


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    names = sys.argv[1:] or SCENARIOS
    failed = 0
    for name in names:
        root_dir = tempfile.mkdtemp(prefix="df-sw-", dir=socket_base_dir())
        try:
            result, out, left, returncode = run_qs(name, root_dir)
        finally:
            shutil.rmtree(root_dir, ignore_errors=True)
        problems = judge(name, result, out, left, returncode)
        print(("FAIL " if problems else "ok   ") + name)
        for problem in problems:
            print("     " + problem)
        if problems:
            print("     result: " + json.dumps(result))
            # The noisy case logs hundreds of long lines; keep the ones that say something.
            shown = [line[:200] for line in out.splitlines() if "noise " not in line]
            print("     " + "\n     ".join(shown[-40:]))
        failed += bool(problems)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
