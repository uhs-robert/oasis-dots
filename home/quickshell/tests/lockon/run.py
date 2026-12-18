"""Checks the open effect's lifecycle (features/popups/frames/LockOn.qml and ui/frames/OpenFx.qml) in a headless qs.

Each scenario runs shell.qml with SCENARIO set against the real LockOn.qml and OpenFx.qml (with a stub PowerSource and
a test-only probe effect, ProbeFx.qml, that is not in the shipped registry) and is judged here from the samples the
shell saves. The shell plays its steps in order through ../Sequencer.qml and takes each sample where the effect's progress
is in the phase the check needs, so a stalled event loop delays a sample but cannot move it into another phase; a sample
that never comes fails its case by name. An effect must not start on battery, with anim_scale 0, hidden, for an ineligible surface, a style without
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
SEQUENCER = os.path.join(HERE, "..", "Sequencer.qml")


def socket_base_dir():
    """Short base for a test root: qs binds its socket below it and unix socket paths stop at 107 bytes, which
    the long check TMPDIR leaves little room for. Inlined in each run.py because they run under python3 -I."""
    runtime_dir = os.environ.get("XDG_RUNTIME_DIR", "")
    if runtime_dir and os.path.isdir(runtime_dir) and os.access(runtime_dir, os.W_OK):
        return runtime_dir
    return "/tmp"


def run_qs(scenario, root_dir):
    """Runs the harness shell once; returns (result or None, qs output). The result holds the labelled samples, the
    Sequencer's log, the number of starts, and `missed` when a wait ran out."""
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
    shutil.copy(SEQUENCER, cfg)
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


class MissingSample(Exception):
    pass


def sample(samples, label):
    found = [s for s in samples if s["label"] == label]
    if not found:
        raise MissingSample(label)
    return found[0]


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


def starts(result, want):
    return [] if result["starts"] == want else ["started %d times, want %d" % (result["starts"], want)]


# The shell's lockon_content_delay is 100 ms. The content rises at the first frame after it, which a stall can only make
# later; the 10 ms below it allow for the animation clock starting at the frame before the start call.
CONTENT_DELAY_LOW = 90


def content_delay(result, nth):
    """Problems unless the content first rose from 0 no sooner than the delay after the nth start."""
    start = result["start_times"][nth]
    rises = [t for t in result["content_rises"] if t >= start]
    if not rises:
        return ["the content never rose after start %d" % nth]
    if rises[0] - start < CONTENT_DELAY_LOW:
        return ["content rose %d ms after start %d, want its %d ms delay first" % (rises[0] - start, nth, CONTENT_DELAY_LOW + 10)]
    return []


def judge_runs(result):
    samples = result["samples"]
    delay, end = sample(samples, "delay"), sample(samples, "end")
    # The lock-on kind is not a host kind: the clock and the Loader stay at rest.
    host_idle = [p for s in samples for p in expect("host idle at %s" % s["label"], s["open"] == 1 and not s["host_active"] and not s["item"], s)]
    return expect("brackets playing", playing(delay), delay) + content_delay(result, 0) + expect("settled at the end", settled(end), end) + host_idle


def judge_keeps_content(result):
    s = sample(result["samples"], "playing")
    return expect("brackets replay over content already shown", playing(s) and s["content"] == 0.7, s)


def judge_never_plays(result):
    samples = result["samples"]
    return [p for label in ("first", "second") for p in expect("settled at the %s sample" % label, settled(sample(samples, label)), sample(samples, label))] + starts(result, 0)


def judge_fx_rests(result):
    samples = result["samples"]
    return [p for label in ("first", "second") for p in expect("at rest at the %s sample" % label, at_rest(sample(samples, label)), sample(samples, label))] + starts(result, 0)


def judge_regained(rest):
    """Played, stopped by the power loss, and never started again by its return."""
    def judge(result):
        samples = result["samples"]
        return [p for label in ("first", "second") for p in expect("at rest at the %s sample" % label, rest(sample(samples, label)), sample(samples, label))] + starts(result, 1)
    return judge


def judge_out(play, rest):
    """Playing, then settled at once by the interruption, and still settled once the whole effect would have run."""
    def judge(result):
        samples = result["samples"]
        p, after, later = sample(samples, "playing"), sample(samples, "after"), sample(samples, "later")
        return expect("playing", play(p), p) + expect("settled at once", rest(after), after) + expect("still settled later", rest(later), later) + starts(result, 1)
    return judge


def judge_restart(result):
    samples = result["samples"]
    interrupted, replay, end = sample(samples, "interrupted"), sample(samples, "replay"), sample(samples, "end")
    return (
        expect("settled while interrupted", settled(interrupted), interrupted)
        + expect("replaying", playing(replay), replay)
        + content_delay(result, 1)
        + expect("settled at the end", settled(end), end)
        + starts(result, 2)
    )


def judge_fx_restart(result):
    samples = result["samples"]
    interrupted, replay, end = sample(samples, "interrupted"), sample(samples, "replay"), sample(samples, "end")
    return (
        expect("at rest while interrupted", at_rest(interrupted), interrupted)
        + expect("replaying", fx_playing(replay), replay)
        + expect("at rest at the end", at_rest(end), end)
        + starts(result, 2)
    )


def follows(s):
    """The effect item shows the clock's progress."""
    return abs(s["item_progress"] - s["open"]) < 1e-6


def judge_fx_runs(result):
    """A covered start, a mid-play frame that follows the clock, then rest. The steps sample early below 0.2 and mid
    between 0.2 and 0.9, so these bounds hold the shell to them."""
    samples = result["samples"]
    early, mid, end = sample(samples, "early"), sample(samples, "mid"), sample(samples, "rest")
    return (
        expect("covered start", fx_playing(early) and early["open"] < 0.2 and early["item_progress"] < 0.2, early)
        + expect("mid-play", fx_playing(mid) and 0.2 < mid["open"] < 0.9 and mid["item_progress"] > 0 and follows(mid), mid)
        + expect("at rest at the end", at_rest(end), end)
    )


def judge_fx_drawer(result):
    samples = result["samples"]
    mid, end = sample(samples, "mid"), sample(samples, "rest")
    return expect("plays in a drawer", fx_playing(mid), mid) + expect("at rest", at_rest(end), end)


def judge_scan_drawer_cut(result):
    mid = sample(result["samples"], "mid")
    return judge_fx_drawer(result) + expect("the effect receives the outline", mid["item_outline"] > 5, mid)


# The settle scenarios bind a content layer offset by (10, 5) and a host inset of 12, so the crop is the host's
# 354 by 500 rectangle inside the inset, in the content layer's coordinates.
SETTLE_CROP = [2, 7, 330, 476]


def judge_settle_runs(result):
    mid = sample(result["samples"], "mid")
    return judge_fx_runs(result) + expect("crop is the content area inside the inset", mid["crop"] == SETTLE_CROP, mid)


def judge_vector_cut(result):
    """The octagon path runs, and the scan glow and edge have a finite x and width (a NaN is lost in JSON as null)."""
    out = judge_fx_runs(result)
    mid = sample(result["samples"], "mid")
    scan = mid.get("scan") or {}
    ok = all(name in scan and all(isinstance(v, (int, float)) and v == v for v in scan[name]) and scan[name][1] > 0 for name in ("scan_glow", "scan_edge"))
    return out + expect("scan glow and edge have a finite x and width mid-play", ok, scan)


def judge_outline(result):
    """A cut or slant frame: the effect plays as usual and receives the host's outline, a closed loop of more than a box's points."""
    mid = sample(result["samples"], "mid")
    return judge_fx_runs(result) + expect("the effect receives the frame outline mid-play", mid["item_outline"] > 5, mid)


def judge_vector_deep(result):
    """The scan edge geometry stays finite and the host hands the trace its own edge outline, which a deep inset does not flatten."""
    mid = sample(result["samples"], "mid")
    return judge_vector_cut(result) + expect("the effect receives the edge outline mid-play", mid["item_edge"] > 5, mid)


def judge_vector_outline(result):
    """A vector under a cut, slant or drawer: the outline and the edge outline arrive and the scan edge geometry stays finite."""
    return judge_outline(result) + judge_vector_deep(result)


def judge_float_outline(result):
    """A float under a cut, slant or drawer: the outline arrives, and so does the border's centre line."""
    mid = sample(result["samples"], "mid")
    return judge_outline(result) + expect("the effect receives the border outline mid-play", mid["item_border"] > 5, mid)


def judge_fx_reopen(result):
    samples = result["samples"]
    first, replayed = sample(samples, "first"), sample(samples, "replayed")
    # The second start comes a third of the way in or later, and is sampled in the same step: back at the start and
    # still playing.
    return (
        expect("playing past a third", fx_playing(first) and first["open"] > 0.3, first)
        + expect("replayed from zero", fx_playing(replayed) and replayed["open"] < 0.5 and replayed["open"] < first["open"], replayed)
        + expect("at rest at the end", at_rest(sample(samples, "rest")), sample(samples, "rest"))
    )


# DitherFx's threshold is progress times its 17 Bayer levels. The level is compared with the progress it was sampled
# at, so a sample taken a little later than planned still has to agree with it.
DITHER_LEVELS = 17


def judge_dither_runs(result):
    samples = result["samples"]
    early, mid, end = sample(samples, "early"), sample(samples, "mid"), sample(samples, "rest")

    def tracks(s):
        return abs(s["level"] - DITHER_LEVELS * s["item_progress"]) < 0.5

    # From near nothing at the covered start, and in step with progress mid-play.
    return (
        expect("playing early with a low level that follows progress", fx_playing(early) and early["level"] < 0.2 * DITHER_LEVELS and tracks(early), early)
        + expect("mid-play with a level that follows progress", fx_playing(mid) and 0.2 < mid["item_progress"] < 0.9 and tracks(mid), mid)
        + expect("at rest at the end", at_rest(end), end)
    )


def judge_pending(result, play, end_ok):
    """A start while the surface is hidden waits, then plays once it is shown."""
    samples = result["samples"]
    hidden, shown = sample(samples, "hidden"), sample(samples, "shown")
    return (
        expect("waits while hidden", end_ok(hidden) and hidden["starts"] == 0, hidden)
        + expect("plays once shown", play(shown), shown)
        + expect("at rest at the end", end_ok(sample(samples, "end")), sample(samples, "end"))
    )


def judge_plays(result):
    samples = result["samples"]
    return expect("playing", fx_playing(sample(samples, "playing")), sample(samples, "playing")) + expect("at rest at the end", at_rest(sample(samples, "rest")), sample(samples, "rest"))


def judge_key_then_reopen(result):
    samples = result["samples"]
    after, again, end = sample(samples, "after_key"), sample(samples, "reopened"), sample(samples, "end")
    return (
        expect("settled after the key", settled(after) and after["starts"] == 0, after)
        + expect("playing after the next opening", playing(again), again)
        + expect("settled at the end", settled(end), end)
    )


def judge_open_key(result):
    samples = result["samples"]
    p, after = sample(samples, "playing"), sample(samples, "after")
    return expect("playing", fx_playing(p), p) + expect("at rest at once after the key", at_rest(after), after)


def clock_rest(s):
    return s["open"] == 1 and not s["fx_running"]


def clock_playing(s):
    return 0 < s["open"] < 1 and s["fx_running"]


SCENARIOS = {
    "runs": judge_runs,
    "keeps_content": judge_keeps_content,
    "battery": judge_never_plays,
    "scale_zero": judge_never_plays,
    "ineligible": judge_never_plays,
    "no_token": judge_never_plays,
    "ac_lost": judge_out(playing, settled),
    "ac_regained": judge_regained(settled),
    "finish_mid": judge_out(playing, settled),
    "restart": judge_restart,
    "lockon_drawer": judge_runs,
    "lockon_drawer_pending": lambda result: judge_pending(result, playing, settled),
    "lockon_drawer_battery": judge_never_plays,
    "lockon_hidden": judge_never_plays,
    "key_in_line": judge_never_plays,
    "fx_key_in_line": judge_fx_rests,
    "key_then_reopen": judge_key_then_reopen,
    "fx_runs": judge_fx_runs,
    "fx_battery": judge_fx_rests,
    "fx_scale_zero": judge_fx_rests,
    "fx_hidden": judge_fx_rests,
    "fx_unknown": judge_fx_rests,
    "fx_ineligible": judge_fx_rests,
    "fx_ac_lost": judge_out(fx_playing, at_rest),
    "fx_ac_regained": judge_regained(at_rest),
    "fx_hide_mid": judge_out(fx_playing, at_rest),
    "fx_finish_mid": judge_out(fx_playing, at_rest),
    "fx_restart": judge_fx_restart,
    "fx_reopen": judge_fx_reopen,
    "fx_drawer_ok": judge_fx_drawer,
    "fx_drawer_excluded": judge_fx_rests,
    "fx_drawer_appears": judge_out(fx_playing, at_rest),
    "dither_runs": judge_dither_runs,
    "dither_drawer": judge_fx_drawer,
    "dither_battery": judge_fx_rests,
    "dither_scale_zero": judge_fx_rests,
    "dither_hidden": judge_fx_rests,
    "sweep_runs": judge_fx_runs,
    "sweep_drawer": judge_fx_drawer,
    "sweep_battery": judge_fx_rests,
    "sweep_scale_zero": judge_fx_rests,
    "sweep_hidden": judge_fx_rests,
    "sweep_key": judge_out(fx_playing, at_rest),
    "wipe_runs": judge_fx_runs,
    "wipe_drawer": judge_fx_drawer,
    "wipe_battery": judge_fx_rests,
    "wipe_scale_zero": judge_fx_rests,
    "wipe_hidden": judge_fx_rests,
    "wipe_key": judge_out(fx_playing, at_rest),
    "rows_runs": judge_fx_runs,
    "rows_drawer": judge_fx_drawer,
    "rows_battery": judge_fx_rests,
    "rows_scale_zero": judge_fx_rests,
    "rows_hidden": judge_fx_rests,
    "rows_key": judge_out(fx_playing, at_rest),
    "motes_runs": judge_fx_runs,
    "motes_drawer": judge_fx_drawer,
    "motes_battery": judge_fx_rests,
    "motes_scale_zero": judge_fx_rests,
    "motes_hidden": judge_fx_rests,
    "motes_key": judge_out(fx_playing, at_rest),
    "mosaic_runs": judge_fx_runs,
    "mosaic_drawer": judge_fx_drawer,
    "mosaic_battery": judge_fx_rests,
    "mosaic_scale_zero": judge_fx_rests,
    "mosaic_hidden": judge_fx_rests,
    "mosaic_key": judge_out(fx_playing, at_rest),
    "band_runs": judge_fx_runs,
    "band_drawer": judge_fx_drawer,
    "band_battery": judge_fx_rests,
    "band_scale_zero": judge_fx_rests,
    "band_hidden": judge_fx_rests,
    "band_key": judge_out(fx_playing, at_rest),
    "sync_runs": judge_fx_runs,
    "sync_drawer": judge_fx_drawer,
    "sync_battery": judge_fx_rests,
    "sync_scale_zero": judge_fx_rests,
    "sync_hidden": judge_fx_rests,
    "sync_key": judge_out(fx_playing, at_rest),
    "settle_runs": judge_settle_runs,
    "settle_drawer": judge_fx_drawer,
    "settle_battery": judge_fx_rests,
    "settle_scale_zero": judge_fx_rests,
    "settle_hidden": judge_fx_rests,
    "settle_key": judge_out(fx_playing, at_rest),
    "float_runs": judge_fx_runs,
    "float_drawer": judge_fx_drawer,
    "float_battery": judge_fx_rests,
    "float_scale_zero": judge_fx_rests,
    "float_hidden": judge_fx_rests,
    "float_key": judge_out(fx_playing, at_rest),
    "vector_runs": judge_fx_runs,
    "vector_drawer": judge_fx_drawer,
    "vector_battery": judge_fx_rests,
    "vector_scale_zero": judge_fx_rests,
    "vector_hidden": judge_fx_rests,
    "vector_key": judge_out(fx_playing, at_rest),
    "vector_cut": judge_vector_deep,
    "vector_cut_flat": judge_vector_deep,
    "scan_runs": judge_fx_runs,
    "scan_drawer": judge_fx_drawer,
    "scan_drawer_cut": judge_scan_drawer_cut,
    "scan_battery": judge_fx_rests,
    "scan_scale_zero": judge_fx_rests,
    "scan_hidden": judge_fx_rests,
    "scan_key": judge_out(fx_playing, at_rest),
    "shimmer_runs": judge_fx_runs,
    "shimmer_drawer": judge_fx_drawer,
    "shimmer_battery": judge_fx_rests,
    "shimmer_scale_zero": judge_fx_rests,
    "shimmer_hidden": judge_fx_rests,
    "shimmer_key": judge_out(fx_playing, at_rest),
    "print_runs": judge_fx_runs,
    "print_drawer": judge_fx_drawer,
    "print_battery": judge_fx_rests,
    "print_scale_zero": judge_fx_rests,
    "print_hidden": judge_fx_rests,
    "print_key": judge_out(fx_playing, at_rest),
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
    "open_late_start": judge_fx_rests,
    "open_start": judge_plays,
    "open_pending": lambda result: judge_pending(result, clock_playing, clock_rest),
    "open_pending_late": lambda result: judge_pending(result, clock_playing, clock_rest),
    "open_pending_key": judge_fx_rests,
    "late_start_open": judge_fx_rests,
    "now_late": judge_plays,
    "now_open": judge_plays,
    "open_key": judge_open_key,
}


def missed_text(missed):
    if "past" in missed:
        return "step %d: the run reached %r before %r, a stall may have skipped the window" % (missed["step"], missed["past"], missed["until"])
    return "step %d never saw %r within %d ms" % (missed["step"], missed["until"], missed["limit_ms"])


# A run never ends before its length is up; the margin is for the animation clock starting at the frame before the
# start call, as for CONTENT_DELAY_LOW.
RUN_LOW_SLACK = 20


def full_runs_too_short(result):
    """Problems for each run that ended by itself sooner than the kind's length (the deadline caps the other side)."""
    return ["a run ended %d ms after its start, want the kind's %d ms" % (run["end"] - run["start"], result["nominal_ms"])
            for run in result["runs"] if "end" in run and not run["cut"] and run["end"] - run["start"] < result["nominal_ms"] - RUN_LOW_SLACK]


def judge(name, result):
    """The scenario's problems. A wait that ran out or a missing sample fails this case by name; the rest still run."""
    if result is None:
        return ["no result saved"]
    late = ["%r did not hold within %d ms of step %d (the run's limit)" % (d["until"], d["within_ms"], d["step"]) for d in result["late"]]
    late += full_runs_too_short(result)
    if result.get("missed"):
        return [missed_text(result["missed"])] + late
    try:
        return SCENARIOS[name](result) + late
    except MissingSample as missing:
        return ["no sample %r" % missing.args[0]] + late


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
            result, out = run_qs(name, root_dir)
        finally:
            shutil.rmtree(root_dir, ignore_errors=True)
        problems = judge(name, result)
        problems += effect_log_errors(name, out)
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
