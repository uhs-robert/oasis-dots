"""Checks the open effect's lifecycle (features/popups/frames/LockOn.qml and ui/frames/OpenFx.qml) in a headless qs.

Each scenario runs shell.qml with SCENARIO set against the real LockOn.qml and OpenFx.qml (with a stub PowerSource and
a test-only probe effect, ProbeFx.qml, that is not in the shipped registry) and is judged here from the samples the
shell saves. An effect must not start on battery, with anim_scale 0, hidden, for an ineligible surface, a style without
the token or an unknown kind; must stop at the settled frame (clock at rest, effect item destroyed) when mains power is
lost, the surface hides, a drawer appears on a kind that skips drawers or finish is called; must replay from the start
after an interruption; and lock-on must play in a drawer on the same clock and gates.

  python3 -B run.py [scenario...]
"""

import json
import re
import os
import shutil
import signal
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
QS = os.path.join(HERE, "..", "..", ".config", "quickshell")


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
    # The same layout as the real tree, so LockOn's relative import of OpenEffects.js and the host's open/ folder resolve.
    for rel in ("features/popups/frames/LockOn.qml", "ui/frames/OpenEffects.js", "ui/frames/Corners.js", "ui/frames/PanelCuts.js", "ui/frames/IslandOutlines.js", "ui/frames/BandGeometry.js", "ui/frames/DrawerGeometry.js", "ui/frames/FrameOutline.js", "ui/frames/OpenFx.qml", "ui/frames/open/DitherFx.qml", "ui/frames/open/dither.frag.qsb"):
        os.makedirs(os.path.dirname(os.path.join(cfg, rel)), exist_ok=True)
        shutil.copy(os.path.join(QS, rel), os.path.join(cfg, rel))
    os.makedirs(os.path.join(cfg, "ui", "frames", "open"), exist_ok=True)
    shutil.copy(os.path.join(HERE, "ProbeFx.qml"), os.path.join(cfg, "ui", "frames", "open", "ProbeFx.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/CornerMask.qml"), os.path.join(cfg, "ui", "frames", "open", "CornerMask.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/SweepFx.qml"), os.path.join(cfg, "ui", "frames", "open", "SweepFx.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/WipeFx.qml"), os.path.join(cfg, "ui", "frames", "open", "WipeFx.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/RowsFx.qml"), os.path.join(cfg, "ui", "frames", "open", "RowsFx.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/MotesFx.qml"), os.path.join(cfg, "ui", "frames", "open", "MotesFx.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/MosaicFx.qml"), os.path.join(cfg, "ui", "frames", "open", "MosaicFx.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/BandFx.qml"), os.path.join(cfg, "ui", "frames", "open", "BandFx.qml"))
    for name in ("SyncFx.qml", "sync.frag.qsb"):
        shutil.copy(os.path.join(QS, "ui/frames/open", name), os.path.join(cfg, "ui", "frames", "open", name))
    shutil.copy(os.path.join(QS, "ui/frames/open/SettleFx.qml"), os.path.join(cfg, "ui", "frames", "open", "SettleFx.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/FloatFx.qml"), os.path.join(cfg, "ui", "frames", "open", "FloatFx.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/VectorFx.qml"), os.path.join(cfg, "ui", "frames", "open", "VectorFx.qml"))
    shutil.copy(os.path.join(QS, "ui/frames/open/AmberFx.qml"), os.path.join(cfg, "ui", "frames", "open", "AmberFx.qml"))
    for name in ("ShimmerFx.qml", "shimmer.frag.qsb"):
        shutil.copy(os.path.join(QS, "ui/frames/open", name), os.path.join(cfg, "ui", "frames", "open", name))
    for name in ("PrintLinesFx.qml", "print_ink.frag.qsb", "print_plan.frag.qsb", "print_cover.frag.qsb"):
        shutil.copy(os.path.join(QS, "ui/frames/open", name), os.path.join(cfg, "ui", "frames", "open", name))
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


def at_rest(s):
    """The host kinds' rest: the clock is 1 and stopped, the Loader inactive and no effect item alive, and lock-on untouched."""
    return s["open"] == 1 and not s["fx_running"] and not s["host_active"] and not s["item"] and settled(s)


def fx_playing(s):
    return 0 <= s["open"] < 1 and s["fx_running"] and s["host_active"] and s["item"] and s["item_st"] and s["lockon"] == 1 and s["content"] == 1


def judge_runs(samples):
    mid, end = sample(samples, 80), sample(samples, 700)
    # The lock-on kind is not a host kind: the clock and the Loader stay at rest.
    host_idle = [p for s in samples for p in expect("host idle at %d ms" % s["t"], s["open"] == 1 and not s["host_active"] and not s["item"], s)]
    return expect("playing at 80 ms", playing(mid) and mid["content"] == 0, mid) + expect("settled at 700 ms", settled(end), end) + host_idle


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


def judge_fx_rests(times):
    return lambda samples: [p for t in times for p in expect("at rest at %d ms" % t, at_rest(sample(samples, t)), sample(samples, t))]


def judge_fx_runs(samples):
    early, mid, end = sample(samples, 20), sample(samples, 100), sample(samples, 450)
    return (
        expect("covered start at 20 ms", fx_playing(early) and early["open"] < 0.5 and early["item_progress"] < 0.5, early)
        + expect("mid-play at 100 ms", fx_playing(mid) and 0.1 < mid["open"] < 0.9 and mid["item_progress"] > 0, mid)
        + expect("at rest at 450 ms", at_rest(end), end)
    )


# The settle scenarios bind a content layer offset by (10, 5) and a host inset of 12, so the crop is the host's
# 354 by 500 rectangle inside the inset, in the content layer's coordinates.
SETTLE_CROP = [2, 7, 330, 476]


def judge_settle_runs(samples):
    mid = sample(samples, 140)
    return judge_fx_runs_at(20, 140, 450)(samples) + expect("crop is the content area inside the inset", mid["crop"] == SETTLE_CROP, mid)


def judge_fx_runs_at(early_at, mid_at, rest_at):
    def judge(samples):
        early, mid, end = sample(samples, early_at), sample(samples, mid_at), sample(samples, rest_at)
        return (
            expect("covered start at %d ms" % early_at, fx_playing(early) and early["open"] < 0.2 and early["item_progress"] < 0.2, early)
            + expect("mid-play at %d ms" % mid_at, fx_playing(mid) and 0.2 < mid["open"] < 0.9 and mid["item_progress"] > 0, mid)
            + expect("at rest at %d ms" % rest_at, at_rest(end), end)
        )
    return judge


def judge_vector_cut(samples):
    """The octagon path runs, and the scan glow and edge have a finite x and width (a NaN is lost in JSON as null)."""
    out = judge_fx_runs_at(20, 140, 450)(samples)
    mid = sample(samples, 140)
    scan = mid.get("scan") or {}
    ok = all(name in scan and all(isinstance(v, (int, float)) and v == v for v in scan[name]) and scan[name][1] > 0 for name in ("scan_glow", "scan_edge"))
    return out + expect("scan glow and edge have a finite x and width at 140 ms", ok, scan)


def judge_outline(samples):
    """A cut or slant frame: the effect plays as usual and receives the host's outline, a closed loop of more than a box's points."""
    mid = sample(samples, 140)
    return judge_fx_runs_at(20, 140, 450)(samples) + expect("the effect receives the frame outline at 140 ms", mid["item_outline"] > 5, mid)


def judge_vector_deep(samples):
    """The scan edge geometry stays finite and the host hands the trace its own edge outline, which a deep inset does not flatten."""
    mid = sample(samples, 140)
    return judge_vector_cut(samples) + expect("the effect receives the edge outline at 140 ms", mid["item_edge"] > 5, mid)


def judge_vector_outline(samples):
    """A vector under a cut, slant or drawer: the outline and the edge outline arrive and the scan edge geometry stays finite."""
    return judge_outline(samples) + judge_vector_deep(samples)


def judge_float_outline(samples):
    """A float under a cut, slant or drawer: the outline arrives, and so does the border's centre line."""
    mid = sample(samples, 140)
    return judge_outline(samples) + expect("the effect receives the border outline at 140 ms", mid["item_border"] > 5, mid)


def judge_fx_out(playing_at, rest_at):
    """Playing at the first time, then at rest (clock, Loader and item) at the others."""
    return lambda samples: expect("playing at %d ms" % playing_at, fx_playing(sample(samples, playing_at)), sample(samples, playing_at)) + [
        p for t in rest_at for p in expect("at rest at %d ms" % t, at_rest(sample(samples, t)), sample(samples, t))
    ]


def judge_fx_restart(samples):
    return (
        expect("at rest while interrupted", at_rest(sample(samples, 150)), sample(samples, 150))
        + expect("replaying at 250 ms", fx_playing(sample(samples, 250)), sample(samples, 250))
        + expect("at rest at 800 ms", at_rest(sample(samples, 800)), sample(samples, 800))
    )


def judge_fx_reopen(samples):
    early, mid = sample(samples, 60), sample(samples, 150)
    # Restarted at 100 ms, so at 150 ms it is about a quarter in, behind where the first run was at 100 ms.
    return (
        expect("playing at 60 ms", fx_playing(early), early)
        + expect("replayed from zero at 150 ms", fx_playing(mid) and mid["open"] < 0.5 and mid["open"] < early["open"] + 0.5, mid)
        + expect("at rest at 500 ms", at_rest(sample(samples, 500)), sample(samples, 500))
    )


def judge_dither_runs(samples):
    early, mid, end = sample(samples, 20), sample(samples, 170), sample(samples, 450)
    # 340 ms: the threshold climbs with progress, from near nothing to about half-way at 170 ms.
    return (
        expect("playing at 20 ms with a low level", fx_playing(early) and 0 <= early["level"] < 2, early)
        + expect("half-way at 170 ms", fx_playing(mid) and 6 < mid["level"] < 11, mid)
        + expect("at rest at 450 ms", at_rest(end), end)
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
    "lockon_drawer": judge_runs,
    "lockon_drawer_pending": lambda samples: expect("waits while hidden", settled(sample(samples, 30)), sample(samples, 30))
    + expect("plays once shown", playing(sample(samples, 150)), sample(samples, 150))
    + expect("settled at the end", settled(sample(samples, 700)), sample(samples, 700)),
    "lockon_drawer_battery": judge_never_plays([100, 300]),
    "lockon_hidden": judge_never_plays([100, 300]),
    "key_in_line": judge_never_plays([150, 300]),
    "fx_key_in_line": judge_fx_rests([150, 300]),
    "key_then_reopen": lambda samples: expect("settled after the key", settled(sample(samples, 150)), sample(samples, 150))
    + expect("playing after the next opening", playing(sample(samples, 300)), sample(samples, 300))
    + expect("settled at the end", settled(sample(samples, 800)), sample(samples, 800)),
    "fx_runs": judge_fx_runs,
    "fx_battery": judge_fx_rests([100, 300]),
    "fx_scale_zero": judge_fx_rests([50, 300]),
    "fx_hidden": judge_fx_rests([50, 300]),
    "fx_unknown": judge_fx_rests([50, 300]),
    "fx_ineligible": judge_fx_rests([50, 300]),
    "fx_ac_lost": judge_fx_out(60, [150, 500]),
    "fx_ac_regained": judge_fx_rests([150, 400]),
    "fx_hide_mid": judge_fx_out(60, [150, 500]),
    "fx_finish_mid": judge_fx_out(60, [150, 500]),
    "fx_restart": judge_fx_restart,
    "fx_reopen": judge_fx_reopen,
    "fx_drawer_ok": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 100)), sample(samples, 100)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "fx_drawer_excluded": judge_fx_rests([100, 300]),
    "fx_drawer_appears": judge_fx_out(60, [150, 500]),
    "dither_runs": judge_dither_runs,
    "dither_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 100)), sample(samples, 100)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "dither_battery": judge_fx_rests([100, 450]),
    "dither_scale_zero": judge_fx_rests([100, 450]),
    "dither_hidden": judge_fx_rests([100, 450]),
    "sweep_runs": judge_fx_runs_at(20, 140, 450),
    "sweep_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "sweep_battery": judge_fx_rests([100, 300]),
    "sweep_scale_zero": judge_fx_rests([50, 300]),
    "sweep_hidden": judge_fx_rests([50, 300]),
    "sweep_key": judge_fx_out(60, [150, 500]),
    "wipe_runs": judge_fx_runs_at(20, 140, 450),
    "wipe_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "wipe_battery": judge_fx_rests([100, 300]),
    "wipe_scale_zero": judge_fx_rests([50, 300]),
    "wipe_hidden": judge_fx_rests([50, 300]),
    "wipe_key": judge_fx_out(60, [150, 500]),
    "rows_runs": judge_fx_runs_at(20, 140, 450),
    "rows_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "rows_battery": judge_fx_rests([100, 300]),
    "rows_scale_zero": judge_fx_rests([50, 300]),
    "rows_hidden": judge_fx_rests([50, 300]),
    "rows_key": judge_fx_out(60, [150, 500]),
    "motes_runs": judge_fx_runs_at(20, 140, 450),
    "motes_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "motes_battery": judge_fx_rests([100, 300]),
    "motes_scale_zero": judge_fx_rests([50, 300]),
    "motes_hidden": judge_fx_rests([50, 300]),
    "motes_key": judge_fx_out(60, [150, 500]),
    "mosaic_runs": judge_fx_runs_at(20, 140, 450),
    "mosaic_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "mosaic_battery": judge_fx_rests([100, 300]),
    "mosaic_scale_zero": judge_fx_rests([50, 300]),
    "mosaic_hidden": judge_fx_rests([50, 300]),
    "mosaic_key": judge_fx_out(60, [150, 500]),
    "band_runs": judge_fx_runs_at(20, 140, 450),
    "band_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "band_battery": judge_fx_rests([100, 300]),
    "band_scale_zero": judge_fx_rests([50, 300]),
    "band_hidden": judge_fx_rests([50, 300]),
    "band_key": judge_fx_out(60, [150, 500]),
    "sync_runs": judge_fx_runs_at(20, 140, 450),
    "sync_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "sync_battery": judge_fx_rests([100, 300]),
    "sync_scale_zero": judge_fx_rests([50, 300]),
    "sync_hidden": judge_fx_rests([50, 300]),
    "sync_key": judge_fx_out(60, [150, 500]),
    "settle_runs": judge_settle_runs,
    "settle_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "settle_battery": judge_fx_rests([100, 300]),
    "settle_scale_zero": judge_fx_rests([50, 300]),
    "settle_hidden": judge_fx_rests([50, 300]),
    "settle_key": judge_fx_out(60, [150, 500]),
    "float_runs": judge_fx_runs_at(20, 140, 450),
    "float_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "float_battery": judge_fx_rests([100, 300]),
    "float_scale_zero": judge_fx_rests([50, 300]),
    "float_hidden": judge_fx_rests([50, 300]),
    "float_key": judge_fx_out(60, [150, 500]),
    "vector_runs": judge_fx_runs_at(20, 140, 450),
    "vector_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "vector_battery": judge_fx_rests([100, 300]),
    "vector_scale_zero": judge_fx_rests([50, 300]),
    "vector_hidden": judge_fx_rests([50, 300]),
    "vector_key": judge_fx_out(60, [150, 500]),
    "vector_cut": judge_vector_deep,
    "vector_cut_flat": judge_vector_deep,
    "scan_runs": judge_fx_runs_at(20, 140, 450),
    "scan_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "scan_drawer_cut": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("the effect receives the outline", sample(samples, 140)["item_outline"] > 5, sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "scan_battery": judge_fx_rests([100, 300]),
    "scan_scale_zero": judge_fx_rests([50, 300]),
    "scan_hidden": judge_fx_rests([50, 300]),
    "scan_key": judge_fx_out(60, [150, 500]),
    "shimmer_runs": judge_fx_runs_at(20, 140, 450),
    "shimmer_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "shimmer_battery": judge_fx_rests([100, 300]),
    "shimmer_scale_zero": judge_fx_rests([50, 300]),
    "shimmer_hidden": judge_fx_rests([50, 300]),
    "shimmer_key": judge_fx_out(60, [150, 500]),
    "print_runs": judge_fx_runs_at(20, 140, 450),
    "print_drawer": lambda samples: expect("plays in a drawer", fx_playing(sample(samples, 140)), sample(samples, 140)) + expect("at rest", at_rest(sample(samples, 450)), sample(samples, 450)),
    "print_battery": judge_fx_rests([100, 300]),
    "print_scale_zero": judge_fx_rests([50, 300]),
    "print_hidden": judge_fx_rests([50, 300]),
    "print_key": judge_fx_out(60, [150, 500]),
    "sweep_cut": judge_outline,
    "sweep_slant": judge_outline,
    "wipe_cut": judge_outline,
    "wipe_slant": judge_outline,
    "rows_cut": judge_outline,
    "rows_slant": judge_outline,
    "motes_cut": judge_outline,
    "motes_slant": judge_outline,
    "mosaic_cut": judge_outline,
    "mosaic_slant": judge_outline,
    "band_cut": judge_outline,
    "band_slant": judge_outline,
    "scan_cut": judge_outline,
    "scan_slant": judge_outline,
    "print_cut": judge_outline,
    "print_slant": judge_outline,
    "shimmer_cut": judge_outline,
    "shimmer_slant": judge_outline,
    "shimmer_drawer_round": judge_outline,
    "shimmer_drawer_pixel": judge_outline,
    "vector_octagon": judge_vector_outline,
    "vector_slant": judge_vector_outline,
    "vector_drawer_round": judge_vector_outline,
    "vector_drawer_pixel": judge_vector_outline,
    "float_cut": judge_float_outline,
    "float_slant": judge_float_outline,
    "float_drawer_round": judge_float_outline,
    "float_drawer_pixel": judge_float_outline,
    "open_late_start": judge_fx_rests([50, 300]),
    "open_start": judge_fx_out(100, [450]),
    "open_pending": lambda samples: expect("waits while hidden", at_rest(sample(samples, 30)), sample(samples, 30))
    + expect("plays once shown", 0 < sample(samples, 150)["open"] < 1 and sample(samples, 150)["fx_running"], sample(samples, 150))
    + expect("clock at rest", sample(samples, 450)["open"] == 1 and not sample(samples, 450)["fx_running"], sample(samples, 450)),
    "open_pending_late": lambda samples: expect("waits while hidden", at_rest(sample(samples, 30)), sample(samples, 30))
    + expect("plays once shown", 0 < sample(samples, 150)["open"] < 1 and sample(samples, 150)["fx_running"], sample(samples, 150)),
    "open_pending_key": judge_fx_rests([100, 300]),
    "late_start_open": judge_fx_rests([50, 300]),
    "now_late": judge_fx_out(100, [450]),
    "now_open": judge_fx_out(100, [450]),
    "open_key": judge_fx_out(30, [150]),
}


# Scenario name prefixes whose captured log must hold no QML error from an open-effect file. The lifecycle checks do not
# read an effect's own bindings, so a binding that fails on a missing token would otherwise pass. Add a kind's prefix
# here once the fixture's st carries every token that kind reads.
STRICT_EFFECT_LOG = ("band_", "sync_", "settle_", "float_", "vector_", "scan_", "shimmer_", "print_", "sweep_", "wipe_", "rows_", "motes_", "mosaic_")
EFFECT_LOG_ERROR = re.compile(r"ui/frames/open/\w+(Fx\.qml|\.frag|Mask\.qml).*(TypeError|ReferenceError|Binding loop|Unable to assign|Cannot )|(TypeError|ReferenceError|Cannot ).*ui/frames/open/\w+(Fx\.qml|\.frag|Mask\.qml)|OpenFx\.qml.*does not exist")


def effect_log_errors(name, out):
    if not name.startswith(STRICT_EFFECT_LOG):
        return []
    return ["effect log: " + line.strip() for line in out.splitlines() if EFFECT_LOG_ERROR.search(line)]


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
        problems += effect_log_errors(name, out)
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
