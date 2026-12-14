"""Checks the lock-on animation's lifecycle (features/popups/frames/LockOn.qml) in a headless qs.

Each scenario runs shell.qml with SCENARIO set against the real LockOn.qml (with a stub PowerSource) and is judged
here from the samples the shell saves. The animation must not start on battery, with anim_scale 0, for an ineligible
surface or a style without the token; must stop at the settled frame (lockon and lockon_content at 1) when mains
power is lost or finish is called; and must replay from the start after an interruption.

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
FRAMES = os.path.join(HERE, "..", "..", ".config", "quickshell", "features", "popups", "frames")


def socket_base_dir():
    """Short base for a test root: qs binds its socket below it and unix socket paths stop at 107 bytes, which
    the long check TMPDIR leaves little room for. Inlined in each run.py because they run under python3 -I."""
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
    if runtime_dir and os.path.isdir(runtime_dir) and os.access(runtime_dir, os.W_OK):
        return runtime_dir
    return "/tmp"


def run_qs(scenario, root_dir):
    """Runs the harness shell once; returns (sample list or None, qs output)."""
    cfg = os.path.join(root_dir, "cfg")
    shutil.copytree(os.path.join(HERE, "stubs"), cfg)
    shutil.copy(os.path.join(FRAMES, "LockOn.qml"), cfg)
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
    try:
        proc = subprocess.run(["qs", "-p", cfg], env=env, capture_output=True, text=True, timeout=30, check=False)
    except subprocess.TimeoutExpired:
        return None, "qs did not finish within 30 s"
    out = "qs exit code %d\n" % proc.returncode + proc.stdout + proc.stderr
    try:
        with open(os.path.join(root_dir, "state", "result.json")) as f:
            return json.load(f), out
    except (FileNotFoundError, ValueError):
        return None, out


def sample(samples, t):
    return [s for s in samples if s["t"] == t][0]


def settled(s):
    return s["lockon"] == 1 and s["content"] == 1 and not s["running"]


def playing(s):
    return s["lockon"] < 1 and s["running"]


def expect(label, ok, s):
    return [] if ok else ["%s: got %r" % (label, s)]


def judge_runs(samples):
    mid, end = sample(samples, 80), sample(samples, 700)
    return expect("playing at 80 ms", playing(mid) and mid["content"] == 0, mid) + expect("settled at 700 ms", settled(end), end)


def judge_keeps_content(samples):
    s = sample(samples, 50)
    return expect("brackets replay over content already shown", playing(s) and s["content"] == 0.7, s)


def judge_never_plays(times):
    return lambda samples: [p for t in times for p in expect("settled at %d ms" % t, settled(sample(samples, t)), sample(samples, t))]


def judge_ac_lost(samples):
    return expect("playing at 60 ms", playing(sample(samples, 60)), sample(samples, 60)) + [
        p for t in (150, 500) for p in expect("settled at %d ms" % t, settled(sample(samples, t)), sample(samples, t))
    ]


def judge_restart(samples):
    return (
        expect("settled while interrupted", settled(sample(samples, 150)), sample(samples, 150))
        + expect("replaying at 250 ms", playing(sample(samples, 250)) and sample(samples, 250)["content"] == 0, sample(samples, 250))
        + expect("settled at 800 ms", settled(sample(samples, 800)), sample(samples, 800))
    )


SCENARIOS = {
    "runs": judge_runs,
    "keeps_content": judge_keeps_content,
    "battery": judge_never_plays([100, 300]),
    "scale_zero": judge_never_plays([50, 300]),
    "ineligible": judge_never_plays([100, 300]),
    "no_token": judge_never_plays([100, 300]),
    "ac_lost": judge_ac_lost,
    "ac_regained": judge_never_plays([150, 400]),
    "finish_mid": judge_ac_lost,
    "restart": judge_restart,
}


def main():
    # The runner stops a step with TERM, which skips finally; exiting lets the root folder be removed.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    names = sys.argv[1:] or list(SCENARIOS)
    failed = 0
    for name in names:
        root_dir = tempfile.mkdtemp(prefix="df-lo-", dir=socket_base_dir())
        try:
            samples, out = run_qs(name, root_dir)
        finally:
            shutil.rmtree(root_dir, ignore_errors=True)
        problems = ["no result saved"] if samples is None else SCENARIOS[name](samples)
        print(("FAIL " if problems else "ok   ") + name)
        for problem in problems:
            print("     " + problem)
        if problems:
            print("     samples: " + json.dumps(samples))
            print("     " + out.replace("\n", "\n     "))
        failed += bool(problems)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
