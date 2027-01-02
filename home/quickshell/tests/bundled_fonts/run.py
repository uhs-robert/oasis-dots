"""Checks which Nunito and Oxanium file each font weight draws from, in a headless qs.

Qt registers only the default instance of a variable font loaded from a file, without a warning, so every weight then
draws the same face. The files and their list are the real ones; shell.qml loads them as BundledFonts does.

  python3 -B run.py
"""

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
from xml.sax.saxutils import escape

HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG = os.path.join(HERE, "..", "..", ".config", "quickshell")

# Family, then QFont weight to the style name of the file that has to draw it.
WANT = {
    "Nunito": {
        "300": "Medium",
        "400": "Medium",
        "500": "Medium",
        "600": "SemiBold",
        "700": "Bold",
        "800": "ExtraBold",
        "900": "ExtraBold",
    },
    "Oxanium": {
        "300": "Regular",
        "400": "Regular",
        "500": "Regular",
        "600": "Bold",
        "700": "Bold",
        "800": "Bold",
        "900": "Bold",
    },
}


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
    shutil.copytree(os.path.join(CONFIG, "assets", "fonts"), os.path.join(cfg, "fonts"))
    shutil.copy(os.path.join(CONFIG, "theme", "FontFiles.js"), cfg)
    shutil.copy(os.path.join(HERE, "shell.qml"), cfg)
    # A Fontconfig with no font directories: a system-wide copy of a family would otherwise answer weights the bundled files lack.
    fonts_conf = os.path.join(root_dir, "fonts.conf")
    with open(fonts_conf, "w") as f:
        f.write("<fontconfig><cachedir>%s</cachedir></fontconfig>\n" % escape(os.path.join(root_dir, "fc-cache")))
    hidden = ("DISPLAY", "WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "FONTCONFIG_SYSROOT")
    env = {k: v for k, v in os.environ.items() if k not in hidden}
    env.update(
        FONT_FAMILIES=json.dumps(list(WANT)),
        QT_QPA_PLATFORM="offscreen",
        FONTCONFIG_FILE=fonts_conf,
        XDG_STATE_HOME=os.path.join(root_dir, "state"),
        XDG_RUNTIME_DIR=os.path.join(root_dir, "run"),
        XDG_DATA_HOME=os.path.join(root_dir, "data"),
        HOME=os.path.join(root_dir, "home"),
    )
    for name in ("state", "run", "data", "home"):
        os.makedirs(os.path.join(root_dir, name), mode=0o700, exist_ok=True)
    proc = subprocess.run(["qs", "-p", cfg], env=env, capture_output=True, text=True, timeout=30)
    out = "qs exit code %d\n" % proc.returncode + proc.stdout + proc.stderr
    try:
        with open(os.path.join(root_dir, "state", "result.json")) as f:
            return json.load(f), out
    except (FileNotFoundError, ValueError):
        return None, out


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    root_dir = tempfile.mkdtemp(prefix="df-bf-", dir=socket_base_dir())
    try:
        result, out = run_qs(root_dir)
    finally:
        shutil.rmtree(root_dir, ignore_errors=True)
    print(("ok   " if result == WANT else "FAIL ") + "bundled_fonts")
    if result != WANT:
        print("     got:  " + json.dumps(result))
        print("     want: " + json.dumps(WANT))
        print("     " + out.replace("\n", "\n     "))
    return 0 if result == WANT else 1


if __name__ == "__main__":
    sys.exit(main())
