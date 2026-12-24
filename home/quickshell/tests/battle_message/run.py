"""Checks that features/weather/views/shared/BattleMessage.qml never cuts a title it has room for, in a headless qs.

shell.qml starts the message narrow, as the popup's open animation does, and widens it: a text width that feeds on
itself stays at the narrow size. It then gives it a title too long for one line, which wraps to a second, and one too
long for two, which ends in an ellipsis. Only BattleMessage is the real file; its theme and state imports are stubs.

  python3 -B run.py
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE = os.path.join(HERE, "..", "..", ".config", "quickshell", "features", "weather", "views", "shared", "BattleMessage.qml")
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
    views = os.path.join(cfg, "features", "weather", "views", "shared")
    os.makedirs(views)
    shutil.copy(SOURCE, views)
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


def judge(result, out):
    if result is None or result.get("missed"):
        return ["no full result saved"]
    samples = {s["label"]: s for s in result["samples"]}
    problems = []

    def expect(label, what, got, want):
        if got != want:
            problems.append("%s: %s: got %r, want %r" % (label, what, got, want))

    for label, title_lines, title_cut in (("widened", 1, False), ("two_lines", 2, False), ("too_long", 2, True)):
        title, ends = samples[label]["lines"]
        expect(label, "title lines", title["line_count"], title_lines)
        expect(label, "title cut", title["truncated"], title_cut)
        expect(label, "second line cut", ends["truncated"], False)
        expect(label, "second line", ends["text"], "until 7:00am  +1 more")
    # The row spacing is 6 px; a title row stretched across the box leaves the orb far from its text.
    expect("widened", "orb beside the title", abs(samples["widened"]["lines"][0]["gap"] - 6) < 2, True)
    one, two, long = (samples[label]["box_height"] for label in ("widened", "two_lines", "too_long"))
    # A line of this title is well over 8 px high.
    expect("two_lines", "box grew by a line", two - one > 8, True)
    expect("too_long", "box stops at two lines", long, two)
    if "Binding loop" in out:
        problems.append("qs log reports a binding loop")
    return problems


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    root_dir = tempfile.mkdtemp(prefix="df-bm-", dir=socket_base_dir())
    try:
        result, out = run_qs(root_dir)
    finally:
        shutil.rmtree(root_dir, ignore_errors=True)
    problems = judge(result, out)
    print(("FAIL " if problems else "ok   ") + "battle_message")
    for problem in problems:
        print("     " + problem)
    if problems:
        print("     result: " + json.dumps(result))
        print("     " + out.replace("\n", "\n     "))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
