"""Checks that features/power/PowerConfirm.qml is not answered by the input that raised its question, in a headless qs.

shell.qml shows the prompt the ways a user meets it (first shown, its popup opening again, another action, another
question) and presses keys on it at once and again later. A repeated or too-early Enter and a too-early click must do
nothing; y and Esc always answer. PowerConfirm is the real file; its imports are stubs, and the Power stub cannot run
anything.

  python3 -B run.py [PowerConfirm.qml]
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(HERE, "..", "..", ".config", "quickshell", "features", "power", "PowerConfirm.qml")
SEQUENCER = os.path.join(HERE, "..", "Sequencer.qml")


def socket_base_dir():
    """Short base for a test root: qs binds its socket below it and unix socket paths stop at 107 bytes, which
    the long check TMPDIR leaves little room for. Inlined in each run.py because they run under python3 -I."""
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
    if runtime_dir and os.path.isdir(runtime_dir) and os.access(runtime_dir, os.W_OK):
        return runtime_dir
    return "/tmp"


def run_qs(root_dir):
    """Runs the harness shell once; returns (result or None, qs output)."""
    cfg = os.path.join(root_dir, "cfg")
    shutil.copytree(os.path.join(HERE, "stubs"), cfg)
    source = sys.argv[1] if len(sys.argv) > 1 else SOURCE
    shutil.copy(source, os.path.join(cfg, "features", "power", "PowerConfirm.qml"))
    shutil.copy(os.path.join(HERE, "shell.qml"), cfg)
    shutil.copy(SEQUENCER, cfg)
    env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE")}
    env.update(
        QT_QPA_PLATFORM="offscreen",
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


def judge(result):
    if result is None or result.get("missed"):
        return ["no full result saved"]
    problems = []
    for sample in result["samples"]:
        label = sample["label"]
        early = label.endswith("at once")
        enter = "" if early else "yes"
        want = {"enter": enter, "keypad_enter": enter, "held_enter": "", "y": "yes", "escape": "no"}
        for name, expected in want.items():
            if sample[name] != expected:
                problems.append("%s: %s answered %r, want %r" % (label, name, sample[name], expected))
        # All five targets exist whichever view is drawn: the tiles' stub, the watch boxes and the text Yes and No.
        want_clicks = 0 if early else 5
        if sample["clicks"] != want_clicks:
            problems.append("%s: %d click targets live, want %d" % (label, sample["clicks"], want_clicks))
    return problems


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    root_dir = tempfile.mkdtemp(prefix="df-pc-", dir=socket_base_dir())
    try:
        result, out = run_qs(root_dir)
    finally:
        shutil.rmtree(root_dir, ignore_errors=True)
    problems = judge(result)
    print(("FAIL " if problems else "ok   ") + "power_confirm")
    for problem in problems:
        print("     " + problem)
    if problems:
        print("     result: " + json.dumps(result))
        print("     " + out.replace("\n", "\n     "))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
