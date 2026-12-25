"""Checks that ui/menu/TabRows.qml keeps chips that fit on one row, in a headless qs.

shell.qml starts two columns at no width, as a popup does while it opens, then gives one room for every chip and the
other too little: a row whose own layout caps it at its widest chip stays at one chip per row, and the narrow one must
still wrap. TabRows and KeyHints.js are the real files; the theme and MenuTab are stubs.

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
UI = os.path.join(HERE, "..", "..", ".config", "quickshell", "ui")
SOURCES = (("TabRows.qml", "menu"), ("KeyHints.js", "keys"))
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
        target = os.path.join(cfg, "ui", folder)
        os.makedirs(target, exist_ok=True)
        shutil.copy(os.path.join(UI, folder, source), target)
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
    rows = result["samples"][0]
    problems = []
    if rows["wide"] != 1:
        problems.append("wide: chips that fit one row split into %r rows" % rows["wide"])
    if rows["narrow"] < 2:
        problems.append("narrow: chips that cannot fit one row did not wrap")
    return problems


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    root_dir = tempfile.mkdtemp(prefix="df-tr-", dir=socket_base_dir())
    try:
        result, out = run_qs(root_dir)
    finally:
        shutil.rmtree(root_dir, ignore_errors=True)
    problems = judge(result)
    print(("FAIL " if problems else "ok   ") + "tab_rows")
    for problem in problems:
        print("     " + problem)
    if problems:
        print("     result: " + json.dumps(result))
        print("     " + out.replace("\n", "\n     "))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
