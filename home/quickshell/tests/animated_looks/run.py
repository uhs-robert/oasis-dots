"""Plays workspace and window changes at the bar's workspace looks, in a headless qs.

shell.qml puts a list of workspaces through the changes Hyprland makes, among them the ones that land in the middle of
an animation, and samples a small AnimatedLook and a generic SwitchingLook. The looks and WorkspaceIcon are the real
files; the Workspaces module, the theme and the window list are stubs.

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
FEATURES = os.path.join(HERE, "..", "..", ".config", "quickshell", "features")
LOOKS = ("AnimatedCell.qml", "AnimatedIcon.qml", "AnimatedIcons.qml", "AnimatedLook.qml", "IconRun.qml", "KeyedModel.qml", "Progress.qml", "Retained.js", "RetainedKeys.qml", "SwitchingCell.qml", "Switching.js", "SwitchingLook.qml", "WorkspaceCell.qml", "WorkspaceLook.qml")
SOURCES = tuple((name, "bar/looks") for name in LOOKS) + (("WorkspaceIcon.qml", "windows"),)
HARNESS = ("shell.qml", "FakeHost.qml", "ProbeLook.qml", "CappedLook.qml")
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
    for source, folder in SOURCES:
        target = os.path.join(cfg, "features", folder)
        os.makedirs(target, exist_ok=True)
        shutil.copy(os.path.join(FEATURES, folder, source), target)
    for name in HARNESS:
        shutil.copy(os.path.join(HERE, name), cfg)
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


# What each sample must hold; a key left out is not checked.
EXPECTED = {
    "start": {"cells": "1[a b] 2[c] 3[]", "focused": "1", "moves": "->1", "settled": True, "empty": "3"},
    "opening": {"cells": "1[a b x] 2[c] 3[]", "same_icon": True, "same_capped_icon": True},
    "opened": {"cells": "1[a b x] 2[c] 3[]", "same_icon": True},
    "closing": {"cells": "1[a b x-] 2[c] 3[]", "same_icon": True, "same_capped_icon": True},
    "closed": {"cells": "1[a b] 2[c] 3[]", "same_icon": True, "second_icon_same": True},
    "reopened": {"cells": "1[a b] 2[c] 3[]", "second_icon_same": True},
    "fast": {"focused": "2", "moves": "1>2 2>3 3>1 1>2"},
    "fast settled": {"focused": "2", "moves": "", "settled": True},
    "none shown": {"focused": "2", "moves": ""},
    "focus elsewhere": {"focused": None, "moves": ""},
    "focus back": {"focused": "3", "moves": "->3"},
    "new focused": {"cells": "1[a b] 2[c] 3[] 5[e]", "focused": "5", "moves": "3>5", "settled": False},
    "focused goes": {"cells": "1[a b] 2[c] 3[] 5-[e-]", "focused": "1", "moves": "5>1", "clicks": "", "empty": "3"},
    "came back": {"cells": "1[a b] 2[c] 3[] 5[e]", "kept_cell_held": True, "settled": True, "empty": "3"},
    "gone": {"cells": "1[a b] 2[c] 3[]", "settled": True},
    "clicked": {"clicks": "open 2, focus b"},
    "alert mid switch": {"attention": True, "alert_live": True, "focused": "3", "settled": False},
    "alert on battery": {"attention": True, "alert_live": False},
    "cleared by a switch on battery": {"attention": False, "focused": "2", "moves": "3>2", "live": True, "settled": False},
    "alerted goes": {"cells": "1[a b] 2-[c-] 3[]", "alert_live": False},
    "special": {"cells": "1[a b] 2[c] 3[] special:term[s]"},
    "special goes": {"cells": "1[a b] 2[c] 3[] special:term-[s-]"},
    "hidden while it goes": {"cells": "1[a b] 2[c] 3[]", "live": False, "settled": True},
    "hidden mid switch": {"focused": "2", "moves": "1>2", "live": False, "settled": True},
    "look changed": {"cells": "1[a b] 3[]", "focused": "1", "live": False, "settled": True},
    "filled late": {"cells": "1[a b] 2[c] 3[]", "focused": "1", "settled": True},
    "back in the middle": {"cells": "1[a b] 2[c] 3[]", "previous": "- 1 2", "last_icons": "b c -"},
    "icons swapped": {"cells": "1[b a] 2[c] 3[]", "last_icons": "a c -"},
    "came back empty": {"cells": "1[a b] 2[c] 3[] 5[]", "empty": "3 5"},
    "capped": {"icons_with_room": "2 1 0 4"},
    "capped goes": {"cells": "1[a b] 2[c] 3[] 6-[p- q- r- s- t- u-]", "icons_with_room": "2 1 0 4"},
}


def judge(result):
    if result is None:
        return ["no result saved"]
    problems = []
    if result.get("missed"):
        problems.append("the run stopped waiting: " + json.dumps(result["missed"]))
    samples = {sample["label"]: sample for sample in result["samples"]}
    for label, expected in EXPECTED.items():
        sample = samples.get(label)
        if sample is None:
            problems.append(label + ": not reached")
            continue
        for key, value in expected.items():
            if sample[key] != value:
                problems.append("%s: %s is %r, not %r" % (label, key, sample[key], value))
    return problems


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    root_dir = tempfile.mkdtemp(prefix="df-al-", dir=socket_base_dir())
    try:
        result, out = run_qs(root_dir)
    finally:
        shutil.rmtree(root_dir, ignore_errors=True)
    problems = judge(result)
    print(("FAIL " if problems else "ok   ") + "animated_looks")
    for problem in problems:
        print("     " + problem)
    if problems:
        print("     result: " + json.dumps(result))
        print("     " + out.replace("\n", "\n     "))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
